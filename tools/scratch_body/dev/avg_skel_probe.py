#!/usr/bin/env python3
"""avg_skel_probe.py: a probe of the whole-skeleton sources, run on a public GitHub runner.

It reports numbers only: what each source really holds (file lists and sizes,
counts, extents in mm, which bone each file gives). No geometry, no header text
and no picture leaves a job: the results are small .json files, a probe.txt
and a timing.json, and every job scans its own results before it ends (NORAW).

Standard library, numpy and scipy only. Its own small readers: binary and ASCII
STL, OBJ, PLY, a gzipped NIfTI-1 label file (its fixed 348-byte header only), and
a ranged zip reader (zip64 included), so a 23 GB archive is never downloaded.

Jobs:  python3 dev/avg_skel_probe.py <job> --work <scratch> --out <results>
  nih       NIH 3D entries 3DPX-016799..016838: list, read every STL, map to bones
  archive   the large CT label archive (Zenodo 10047292): central directory by range,
            the subject table (counts only), the label sums
  masks     20 subjects of that archive: label files only (never a CT file)
  others    BoneDat (Zenodo 15189761 and its part records) and the dry vertebral
            column on figshare (article 11879133)
  selftest  the guards, on made-up files (no network)
"""
import argparse
import array
import csv
import gzip
import hashlib
import io
import json
import os
import re
import shutil
import struct
import sys
import threading
import time
import tracemalloc
import urllib.error
import urllib.parse
import urllib.request
import uuid
import zipfile
import zlib

import numpy as np
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import connected_components

# The most any one reader may allocate, and the largest file read whole into memory.
BUDGET = 1 << 30
READ_CAP = 600 << 20
MAX_INFLIGHT = 4                      # at most four requests in flight, all jobs
UA = 'avg-skel-probe/1 (public research job; no personal data)'
HERE = os.path.dirname(os.path.abspath(__file__))
BONES_JSON = os.path.join(HERE, '..', 'skeleton', 'bones.json')

NIH_ENTRY = 'https://3d.nih.gov/api/entries/3DPX-%06d'
NIH_FILE = 'https://3d.nih.gov/api/submissions/%d/files/input/%d'
ZENODO = 'https://zenodo.org/api/records/%s'
ARCHIVE_RECORD = '10047292'
BONEDAT_RECORD = '15189761'
BONEDAT_PARTS = ['15188359', '15189451', '15189455', '15189459', '15189469', '15189474', '15189605']
FIGSHARE_KA25 = 'https://api.figshare.com/v2/articles/11879133'
SURF_EXT = ('.stl', '.obj', '.ply', '.off', '.iv', '.wrl', '.vtk')

LOG = []
STATS = {'requests': 0, 'bytes': 0, 'retries': 0}
_LOCK = threading.Lock()
_SEM = threading.BoundedSemaphore(MAX_INFLIGHT)
_LIMIT_SEEN = set()


class ProbeError(ValueError):
    """A clear, numbers-only refusal: a truncated, malformed or over-budget input, or a host that refused."""


def say(*parts):
    line = ' '.join(str(p) for p in parts)
    LOG.append(line)
    print(line, flush=True)


def check_budget(nbytes, what):
    # Every reader asks before it allocates, so a made-up header cannot make it allocate more than 1 GB.
    if nbytes > BUDGET:
        raise ProbeError('%s would need %d bytes, over the 1 GB limit: refused before allocating' % (what, nbytes))


# ---------------------------------------------------------------- HTTP

class _HttpsOnly(urllib.request.HTTPRedirectHandler):
    """Redirects are followed only to https addresses."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if urllib.parse.urlsplit(newurl).scheme != 'https':
            raise ProbeError('redirect (status %d) to a non-https address refused' % code)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


OPENER = urllib.request.build_opener(_HttpsOnly)


def _need_https(url):
    p = urllib.parse.urlsplit(url)
    if p.scheme != 'https' or not p.hostname:
        raise ProbeError('only https addresses are fetched')


def _host(url):
    return urllib.parse.urlsplit(url).hostname


def _note_limits(url, headers):
    # Print the host's rate-limit headers once per name, so a 429 can be explained.
    for k, v in headers.items():
        lk = k.lower()
        if lk.startswith('x-ratelimit') or lk in ('retry-after', 'ratelimit', 'ratelimit-policy'):
            key = (_host(url), lk)
            with _LOCK:
                if key in _LIMIT_SEEN:
                    continue
                _LIMIT_SEEN.add(key)
            say('rate-limit header from %s: %s = %s' % (_host(url), k, v))


def http(url, rng=None, timeout=300):
    """One request (a range is (first, last), inclusive). One pause and one retry on 429 or 5xx.
    Returns (status or None, body bytes, headers dict). A network failure gives status None."""
    _need_https(url)
    hdrs = {'User-Agent': UA, 'Accept': '*/*'}
    if rng is not None:
        hdrs['Range'] = 'bytes=%d-%d' % rng
    status, body, h = None, b'', {}
    for attempt in (0, 1):
        with _SEM:
            with _LOCK:
                STATS['requests'] += 1
            try:
                with OPENER.open(urllib.request.Request(url, headers=hdrs), timeout=timeout) as r:
                    status, body, h = r.status, r.read(), {k.lower(): v for k, v in r.headers.items()}
            except urllib.error.HTTPError as e:
                status, body = e.code, b''
                h = {k.lower(): v for k, v in e.headers.items()} if e.headers else {}
            except (urllib.error.URLError, OSError) as e:
                status, body, h = None, b'', {}
                say('network error from %s: %s' % (_host(url), str(getattr(e, 'reason', e))[:100]))
        _note_limits(url, h)
        if status is not None and (status == 429 or 500 <= status < 600) and attempt == 0:
            with _LOCK:
                STATS['retries'] += 1
            say('HTTP %s from %s: one pause, one retry' % (status, _host(url)))
            time.sleep(_pause(h))
            continue
        break
    with _LOCK:
        STATS['bytes'] += len(body)
    return status, body, h


def _pause(h):
    # the host's Retry-After when it gives one (at most 120 s), else 20 s
    try:
        return min(120.0, float(h.get('retry-after', 20)))
    except (TypeError, ValueError):
        return 20.0


def get_json(url):
    status, body, _ = http(url)
    if status != 200:
        return status, None
    return status, json.loads(body.decode('utf-8'))


def new_raw_dir(work):
    """A new, empty folder under <work>/raw, for one download. It is never reused."""
    root = os.path.join(work, 'raw')
    os.makedirs(root, exist_ok=True)
    d = os.path.join(root, uuid.uuid4().hex)
    os.makedirs(d)
    if os.listdir(d):
        raise ProbeError('download folder is not empty')
    return d


def _stream(url, path, max_bytes):
    _need_https(url)
    hdrs = {'User-Agent': UA, 'Accept': '*/*'}
    for attempt in (0, 1):
        r, status, h = None, None, {}
        with _SEM:
            with _LOCK:
                STATS['requests'] += 1
            try:
                r = OPENER.open(urllib.request.Request(url, headers=hdrs), timeout=900)
                status = r.status
            except urllib.error.HTTPError as e:
                status, h = e.code, ({k.lower(): v for k, v in e.headers.items()} if e.headers else {})
            except (urllib.error.URLError, OSError) as e:
                raise ProbeError('network error reading %s: %s' % (_host(url), str(getattr(e, 'reason', e))[:100]))
            if r is not None:
                _note_limits(url, {k.lower(): v for k, v in r.headers.items()})
                sha = hashlib.sha256()
                size = 0
                with r, open(path, 'wb') as f:
                    while True:
                        chunk = r.read(1 << 20)
                        if not chunk:
                            break
                        size += len(chunk)
                        if size > max_bytes:
                            raise ProbeError('file is over the %d-byte limit: not read' % max_bytes)
                        sha.update(chunk)
                        f.write(chunk)
                with _LOCK:
                    STATS['bytes'] += size
                return size, sha.hexdigest()
        _note_limits(url, h)
        if (status == 429 or 500 <= status < 600) and attempt == 0:
            with _LOCK:
                STATS['retries'] += 1
            say('HTTP %s from %s: one pause, one retry' % (status, _host(url)))
            time.sleep(_pause(h))
            continue
        raise ProbeError('HTTP %s from %s' % (status, _host(url)))


def with_download(url, work, max_bytes, use):
    """Download url into a new folder under work/raw, call use(path, size, sha256), then delete the folder."""
    d = new_raw_dir(work)
    try:
        size, sha = _stream(url, os.path.join(d, 'download'), max_bytes)
        return use(os.path.join(d, 'download'), size, sha)
    finally:
        shutil.rmtree(d, ignore_errors=True)


class HttpRange:
    """A remote file, read only by HTTP range requests (the archive is never downloaded)."""

    def __init__(self, url):
        self.url = url
        status, body, h = http(url, rng=(0, 0))
        if status != 206:
            raise ProbeError('range read refused (HTTP %s): the server must answer 206 to a Range request' % status)
        m = re.match(r'bytes 0-0/(\d+)$', h.get('content-range', ''))
        if not m:
            raise ProbeError('Content-Range carries no total size')
        self.size = int(m.group(1))
        say('range support: HTTP 206, total size %d bytes' % self.size)

    def read(self, start, length):
        if length <= 0:
            return b''
        if start < 0 or start + length > self.size:
            raise ProbeError('read past the end of the file: truncated or malformed zip')
        status, body, _ = http(self.url, rng=(start, start + length - 1))
        if status != 206 or len(body) != length:
            raise ProbeError('ranged read failed: HTTP %s, %d of %d bytes' % (status, len(body), length))
        return body


class LocalRange:
    """The same reader over a local file, for the self-test."""

    def __init__(self, path):
        self.path = path
        self.size = os.path.getsize(path)

    def read(self, start, length):
        if start < 0 or start + length > self.size:
            raise ProbeError('read past the end of the file: truncated or malformed zip')
        with open(self.path, 'rb') as f:
            f.seek(start)
            data = f.read(length)
        if len(data) != length:
            raise ProbeError('short read')
        return data


# ---------------------------------------------------------------- zip (central directory by range)

def inflate_limited(data, wbits, limit):
    """Inflate at most `limit` bytes; more output than that is refused (a bomb is never allocated)."""
    d = zlib.decompressobj(wbits)
    out = bytearray()
    feed = data
    for _ in range(100000):
        try:
            part = d.decompress(feed, limit + 1 - len(out))
        except zlib.error:
            raise ProbeError('compressed data is malformed')
        out += part
        if len(out) > limit:
            raise ProbeError('compressed data expands past its declared size: refused')
        if d.eof:
            break
        feed = d.unconsumed_tail
        if not part and not feed:
            break
    if not d.eof:
        raise ProbeError('compressed data ends early: truncated')
    return bytes(out)


def zip_directory(src):
    """The members of a zip (zip64 included), read from its central directory by range reads."""
    size = src.size
    tail_n = min(size, 66000)
    tail = src.read(size - tail_n, tail_n)
    i = tail.rfind(b'PK\x05\x06')
    if i < 0:
        raise ProbeError('no end-of-central-directory record: not a zip, or truncated')
    eocd_abs = size - tail_n + i
    try:
        total, cd_size, cd_off = struct.unpack_from('<HII', tail, i + 10)
        if cd_off == 0xFFFFFFFF or cd_size == 0xFFFFFFFF or total == 0xFFFF:
            loc = src.read(eocd_abs - 20, 20) if eocd_abs >= 20 else b''
            if loc[:4] != b'PK\x06\x07':
                raise ProbeError('zip64 locator missing: truncated zip')
            z64 = struct.unpack_from('<Q', loc, 8)[0]
            rec = src.read(z64, 56)
            if rec[:4] != b'PK\x06\x06':
                raise ProbeError('zip64 end record missing: truncated zip')
            total, cd_size, cd_off = struct.unpack_from('<QQQ', rec, 32)
        check_budget(cd_size, 'the central directory')
        cd = bytearray()
        while len(cd) < cd_size:
            cd += src.read(cd_off + len(cd), min(8 << 20, cd_size - len(cd)))
        members, p = [], 0
        while p + 46 <= len(cd) and len(members) < total:
            if cd[p:p + 4] != b'PK\x01\x02':
                raise ProbeError('central directory entry %d is malformed' % len(members))
            (method,) = struct.unpack_from('<H', cd, p + 10)
            (csize,) = struct.unpack_from('<I', cd, p + 20)
            (usize,) = struct.unpack_from('<I', cd, p + 24)
            (nlen, elen, clen) = struct.unpack_from('<HHH', cd, p + 28)
            (lho,) = struct.unpack_from('<I', cd, p + 42)
            name = cd[p + 46:p + 46 + nlen].decode('utf-8', 'replace')
            extra = bytes(cd[p + 46 + nlen:p + 46 + nlen + elen])
            if 0xFFFFFFFF in (usize, csize, lho):
                q = 0
                while q + 4 <= len(extra):
                    hid, hlen = struct.unpack_from('<HH', extra, q)
                    if hid == 1:
                        body, k = extra[q + 4:q + 4 + hlen], 0
                        if usize == 0xFFFFFFFF:
                            (usize,) = struct.unpack_from('<Q', body, k)
                            k += 8
                        if csize == 0xFFFFFFFF:
                            (csize,) = struct.unpack_from('<Q', body, k)
                            k += 8
                        if lho == 0xFFFFFFFF:
                            (lho,) = struct.unpack_from('<Q', body, k)
                        break
                    q += 4 + hlen
            members.append({'name': name, 'method': method, 'csize': csize, 'usize': usize, 'lho': lho})
            p += 46 + nlen + elen + clen
    except struct.error:
        raise ProbeError('zip directory is truncated or malformed')
    if len(members) != total:
        raise ProbeError('central directory holds %d entries, the record says %d' % (len(members), total))
    return members


def zip_read(src, m):
    """The bytes of one member, read by range. Refused before reading if it would exceed the budget."""
    # Both claimed sizes are checked before any read: a made-up directory cannot make us allocate its block.
    check_budget(m['usize'], 'member ' + m['name'])
    check_budget(m['csize'], 'member ' + m['name'] + ' (compressed block)')
    # one ranged read: the local header with room for its name and extra field, then the data
    want = min(30 + 1024 + m['csize'], src.size - m['lho'])
    check_budget(want, 'member ' + m['name'] + ' (read block)')
    block = src.read(m['lho'], want)
    if block[:4] != b'PK\x03\x04':
        raise ProbeError('local header missing for a member: truncated or malformed zip')
    nlen, elen = struct.unpack_from('<HH', block, 26)
    start = 30 + nlen + elen
    if start + m['csize'] > len(block):
        raise ProbeError('local header extra field is longer than the read: not read')
    raw = block[start:start + m['csize']]
    if m['method'] == 0:
        data = raw
    elif m['method'] == 8:
        data = inflate_limited(raw, -15, m['usize'])
    else:
        raise ProbeError('compression method %d is not supported' % m['method'])
    if len(data) != m['usize']:
        raise ProbeError('member holds %d bytes, its directory says %d' % (len(data), m['usize']))
    return data


# ---------------------------------------------------------------- NIfTI-1 label files

NIFTI_DT = {2: np.dtype('u1'), 4: np.dtype('<i2'), 8: np.dtype('<i4'), 16: np.dtype('<f4'),
            256: np.dtype('i1'), 512: np.dtype('<u2'), 768: np.dtype('<u4'), 64: np.dtype('<f8')}


def nifti_header(hdr):
    """Dimensions, voxel size, data type and voxel offset from the fixed 348-byte header only.
    The free-text fields (description, aux file, names) are never read."""
    if len(hdr) < 348:
        raise ProbeError('label file truncated: shorter than a NIfTI-1 header')
    if struct.unpack_from('<i', hdr, 0)[0] != 348:
        raise ProbeError('label file is not a NIfTI-1 file')
    ndim = struct.unpack_from('<h', hdr, 40)[0]
    if not 1 <= ndim <= 7:
        raise ProbeError('label header: dimension count out of range')
    dims = list(struct.unpack_from('<7h', hdr, 42))[:ndim]
    if any(d < 1 or d > 4096 for d in dims):
        raise ProbeError('label header: a dimension is outside 1..4096 (absurd label size): refused')
    dtc = struct.unpack_from('<h', hdr, 70)[0]
    if dtc not in NIFTI_DT:
        raise ProbeError('label header: data type not supported')
    dt = NIFTI_DT[dtc]
    pixdim = [float(x) for x in struct.unpack_from('<8f', hdr, 76)[1:4]]
    vox_off = int(struct.unpack_from('<f', hdr, 108)[0])
    if vox_off < 348 or vox_off > (1 << 20):
        raise ProbeError('label header: voxel offset out of range')
    n = 1
    for d in dims:
        n *= d
    need = n * dt.itemsize
    check_budget(need, 'the label volume')
    return {'dims': dims, 'pixdim': pixdim, 'dtype': dt, 'vox_offset': vox_off, 'nbytes': need}


LABEL_PIECE = 1 << 20      # the most decompressed bytes handled at one time: a label is never held whole


class _Gunzip:
    """A gzip stream read in pieces. take(n) gives up to n decompressed bytes: fewer only when the data ends."""

    def __init__(self, gz):
        self.d = zlib.decompressobj(16 + zlib.MAX_WBITS)
        self.feed = gz

    def take(self, n):
        out, got, stall = [], 0, 0
        while got < n and not self.d.eof:
            try:
                part = self.d.decompress(self.feed, min(n - got, LABEL_PIECE))
            except zlib.error:
                raise ProbeError('label file is malformed (gzip)')
            self.feed = self.d.unconsumed_tail
            if part:
                out.append(part)
                got += len(part)
                stall = 0
            else:
                stall += 1
                if stall > 100 or not self.feed:       # no more input and no more output: the data ends here
                    break
        return b''.join(out)


def _count_piece(arr, start, dims, strides, touch):
    """Voxels above zero in one piece of the volume, and the axes it reaches the edge of. The first axis runs
    fastest (Fortran order), so the piece's first voxel has the index start."""
    m = arr > 0
    c = int(np.count_nonzero(m))
    if c and len(touch) < len(dims):
        idx = np.arange(start, start + len(arr), dtype=np.int64)
        for ax, (dm, st) in enumerate(zip(dims, strides)):
            if ax in touch:
                continue
            co = (idx // st) % dm
            if bool(np.any(m & ((co == 0) | (co == dm - 1)))):
                touch.add(ax)
    return c


def label_stats(gz):
    """Voxel count and edge contact of one gzipped NIfTI-1 label file (values > 0 are the mask).
    Memory does not grow with the claimed size of the volume: the gzip stream is read in 1 MB pieces and each
    piece is counted as it arrives. A stream that ends before its volume is complete, or that is cut inside its
    trailer, is refused."""
    g = _Gunzip(gz)
    h = nifti_header(g.take(348))
    skip = h['vox_offset'] - 348
    while skip > 0:
        got = g.take(min(skip, LABEL_PIECE))
        if not got:
            raise ProbeError('label file truncated before its voxel data')
        skip -= len(got)
    item = h['dtype'].itemsize
    total = h['nbytes'] // item
    dims = h['dims']
    strides = [1]
    for dm in dims[:-1]:
        strides.append(strides[-1] * dm)
    touch, count, done = set(), 0, 0
    while done < total:
        got = g.take(min((total - done) * item, LABEL_PIECE))
        k = (len(got) // item) * item
        if k == 0:
            break
        arr = np.frombuffer(got[:k], dtype=h['dtype'])
        count += _count_piece(arr, done, dims, strides, touch)
        done += len(arr)
    if done < total:
        raise ProbeError('label file truncated: %d of %d voxels' % (done, total))
    # The volume can be complete before the gzip stream is: read on to the end of the stream (its eight-byte
    # trailer included). Output past the volume is dropped in pieces and never kept.
    while not g.d.eof:
        if not g.take(LABEL_PIECE):
            break
    if not g.d.eof:
        raise ProbeError('label gzip stream does not reach its end: the file is cut short (inside its trailer or before)')
    return {'dims': dims, 'voxel_mm': [round(x, 3) for x in h['pixdim']], 'voxels': count,
            'touches_edge': bool(touch), 'axes_touching': sorted(touch)}


# ---------------------------------------------------------------- mesh readers (return tris (n,3,3) float32)

STL_DT = np.dtype([('n', '<f4', (3,)), ('v', '<f4', (3, 3)), ('a', '<u2')])


def read_stl_bytes(data):
    size = len(data)
    if size < 84:
        raise ProbeError('STL truncated: %d bytes, less than the 84-byte binary header' % size)
    n = struct.unpack_from('<I', data, 80)[0]
    if size == 84 + 50 * n:
        if n == 0:
            raise ProbeError('binary STL holds no triangles')
        check_budget(len(data) + n * 400, 'the STL triangles')
        arr = np.frombuffer(data, dtype=STL_DT, count=n, offset=84)
        return 'binary', arr['v'].astype(np.float32)
    if data[:5] == b'solid':
        try:
            return 'ascii', _ascii_stl(data)
        except ProbeError:
            # Some binary files start with the word "solid" in their header: try binary before giving up.
            if 84 + 50 * n > size:
                raise
    if 84 + 50 * n <= size:
        check_budget(len(data) + n * 400, 'the STL triangles')
        arr = np.frombuffer(data, dtype=STL_DT, count=n, offset=84)
        return 'binary-padded', arr['v'].astype(np.float32)
    raise ProbeError('binary STL header claims %d triangles (%d bytes) but the file holds %d bytes: '
                     'truncated or malformed' % (n, 84 + 50 * n, size))


def _ascii_stl(data):
    check_budget(len(data), 'the ASCII STL text')
    pat = re.compile(r'vertex\s+(\S+)\s+(\S+)\s+(\S+)')
    parts, step, pos = [], 1 << 24, 0
    while pos < len(data):
        end = min(len(data), pos + step)
        if end < len(data):
            nl = data.find(b'\n', end)
            end = len(data) if nl < 0 else nl
        found = pat.findall(data[pos:end].decode('ascii', 'replace'))
        if found:
            try:
                parts.append(np.array(found, dtype=np.float64).astype(np.float32))
            except ValueError:
                raise ProbeError('ASCII STL vertex value is not a number')
        pos = end
    facets = data.count(b'endfacet')
    if not parts:
        raise ProbeError('ASCII STL holds no vertex lines')
    v = np.concatenate(parts)
    if len(v) != 3 * facets or len(v) % 3:
        raise ProbeError('ASCII STL is truncated or malformed: %d vertex lines for %d facets' % (len(v), facets))
    return v.reshape(-1, 3, 3)


def read_obj_bytes(data):
    # the text and its vertex and face lists are all held in memory: refused before parsing if they would not fit
    check_budget(2 * len(data) + 300 * (data.count(b'\nv ') + data.count(b'\nf ')), 'the OBJ text and its lists')
    text = data.decode('ascii', 'replace')
    try:
        vs = np.array(re.findall(r'^v\s+(\S+)\s+(\S+)\s+(\S+)', text, re.M), dtype=np.float64).astype(np.float32)
    except ValueError:
        raise ProbeError('OBJ vertex value is not a number')
    check_budget(vs.nbytes, 'the OBJ vertices')
    nv = len(vs)
    if nv == 0:
        raise ProbeError('OBJ holds no vertices')
    vs = vs.reshape(-1, 3)
    tris = []
    for line in re.findall(r'^f\s+(.+)$', text, re.M):
        idx = []
        for tok in line.split():
            try:
                k = int(tok.split('/')[0])
            except ValueError:
                raise ProbeError('OBJ face index is not an integer')
            idx.append(k - 1 if k > 0 else nv + k)
        if len(idx) < 3 or min(idx) < 0 or max(idx) >= nv:
            raise ProbeError('OBJ face refers to a vertex that is not in the file: malformed')
        for j in range(1, len(idx) - 1):
            tris.append((idx[0], idx[j], idx[j + 1]))
    if not tris:
        raise ProbeError('OBJ holds no faces')
    t = np.array(tris, dtype=np.int64)
    check_budget(t.nbytes * 3, 'the OBJ triangles')
    return vs[t]


PLY_T = {'char': 'i1', 'int8': 'i1', 'uchar': 'u1', 'uint8': 'u1', 'short': '<i2', 'int16': '<i2',
         'ushort': '<u2', 'uint16': '<u2', 'int': '<i4', 'int32': '<i4', 'uint': '<u4', 'uint32': '<u4',
         'float': '<f4', 'float32': '<f4', 'double': '<f8', 'float64': '<f8'}


def read_ply_bytes(data):
    end = data.find(b'end_header')
    if data[:3] != b'ply' or end < 0:
        raise ProbeError('PLY header missing: malformed')
    body0 = data.find(b'\n', end) + 1
    lines = data[:end].decode('ascii', 'replace').splitlines()
    fmt, elems, cur = None, [], None
    try:
        for ln in lines:
            p = ln.split()
            if not p:
                continue
            if p[0] == 'format':
                fmt = p[1]
            elif p[0] == 'element':
                cur = {'name': p[1], 'count': int(p[2]), 'props': []}
                elems.append(cur)
            elif p[0] == 'property' and cur is not None:
                cur['props'].append(p[1:])
    except (ValueError, IndexError):
        raise ProbeError('PLY header is malformed')
    ve = [e for e in elems if e['name'] == 'vertex']
    fe = [e for e in elems if e['name'] == 'face']
    if not ve or not fe:
        raise ProbeError('PLY holds no vertex or face element')
    nv, nf = ve[0]['count'], fe[0]['count']
    if nv < 0 or nf < 0:
        raise ProbeError('PLY element count is negative')
    check_budget(len(data) + nv * 60 + nf * 120, 'the PLY arrays')
    if fmt == 'ascii':
        rows = data[body0:].decode('ascii', 'replace').split('\n')
        try:
            vs = np.array([r.split()[:3] for r in rows[:nv]], dtype=np.float64).astype(np.float32)
            fs = [[int(x) for x in r.split()] for r in rows[nv:nv + nf]]
        except (ValueError, IndexError):
            raise ProbeError('PLY ascii value is not a number')
        if len(fs) != nf or len(vs) != nv:
            raise ProbeError('PLY is truncated: %d vertices and %d faces of the %d and %d declared' % (len(vs), len(fs), nv, nf))
        tri = []
        for p in fs:
            if not p or p[0] != 3 or len(p) < 4:
                raise ProbeError('PLY face is not a triangle: not read')
            tri.append(p[1:4])
        F = np.array(tri, dtype=np.int64).reshape(-1, 3)
        if F.size and (F.min() < 0 or F.max() >= nv):
            raise ProbeError('PLY face refers to a vertex that does not exist')
        return vs[F]
    if fmt != 'binary_little_endian':
        raise ProbeError('PLY format not supported')
    dt = []
    for p in ve[0]['props']:
        # each stored property is [type, name]: the type is p[0]
        if p[0] == 'list' or p[0] not in PLY_T:
            raise ProbeError('PLY vertex property not supported')
        dt.append((p[-1], PLY_T[p[0]]))
    vdt = np.dtype(dt)
    if len(data) < body0 + vdt.itemsize * nv:
        raise ProbeError('PLY is truncated in the vertex block')
    try:
        vrec = np.frombuffer(data, dtype=vdt, count=nv, offset=body0)
        vs = np.stack([vrec['x'], vrec['y'], vrec['z']], axis=1).astype(np.float32)
    except (KeyError, ValueError, TypeError):
        raise ProbeError('PLY vertex block does not hold x, y and z')
    pos = body0 + vdt.itemsize * nv
    tris = []
    for _ in range(nf):
        if pos + 13 > len(data):
            raise ProbeError('PLY is truncated in the face block')
        k = data[pos]
        if k != 3:
            raise ProbeError('PLY face is not a triangle: not read')
        tris.append(struct.unpack_from('<iii', data, pos + 1))
        pos += 13
    F = np.array(tris, dtype=np.int64).reshape(-1, 3)
    if F.size and (F.min() < 0 or F.max() >= nv):
        raise ProbeError('PLY face refers to a vertex that does not exist')
    return vs[F]


_VTK_NUM = {
    b'float': ('>f4', 4, True), b'double': ('>f8', 8, True),
    b'int': ('>i4', 4, False), b'vtktypeint32': ('>i4', 4, False),
    b'vtktypeint64': ('>i8', 8, False), b'long': ('>i8', 8, False),
    b'uchar': ('>u1', 1, False), b'unsigned_char': ('>u1', 1, False),
}


class _VtkCursor:
    """Reads one section of a legacy VTK file from a position: BINARY (big-endian) or ASCII (whitespace tokens)."""

    def __init__(self, data, mode, pos):
        self.data, self.mode, self.pos = data, mode, pos

    def numbers(self, count, word):
        """count numbers of a VTK type word; float64 for float types, int64 for the rest."""
        spec = _VTK_NUM.get(word.lower())
        if spec is None:
            raise ProbeError('VTK number type %s is not read' % word.decode('ascii', 'replace'))
        dt, item, is_float = spec
        out = np.float64 if is_float else np.int64
        if self.mode == b'BINARY':
            # skip only the newline that ends the header line: the data itself may hold byte values of 10 or 32
            if self.data[self.pos:self.pos + 1] == b'\n':
                self.pos += 1
            if self.pos + count * item > len(self.data):
                raise ProbeError('VTK section truncated')
            arr = np.frombuffer(self.data, dtype=dt, count=count, offset=self.pos)
            self.pos += count * item
            return arr.astype(out)
        # ASCII: the declared count is checked against the text before anything is parsed (a number takes at
        # least two bytes, a digit and a separator), then the text is read in pieces of about 1 MB, so no list of
        # all the tokens is ever held. The cursor is not used again after an ASCII section.
        if 2 * count > len(self.data) - self.pos:
            raise ProbeError('VTK section truncated: it declares %d numbers, more than its text can hold' % count)
        res = np.empty(count, dtype=out)
        got, i, n = 0, self.pos, len(self.data)
        while got < count:
            j = min(n, i + (1 << 20))
            while j < n and not self.data[j:j + 1].isspace():     # cut each piece at a whitespace byte
                j += 1
            toks = self.data[i:j].split()
            i = j
            if toks:
                take = min(len(toks), count - got)
                try:
                    res[got:got + take] = np.array(toks[:take]).astype(out)
                except ValueError:
                    raise ProbeError('VTK section holds a value that is not a number of its type')
                got += take
            if j >= n and got < count:
                raise ProbeError('VTK section truncated')
        self.pos = i
        return res


_VTK_VOLUME = {11, 12, 13, 14}      # voxel, hexahedron, wedge, pyramid: not read


def _cells_from_flat(flat, ncell):
    """Split a CELLS list (count, then indices, per cell) into one index array per cell."""
    cells, i = [], 0
    while i < len(flat):
        k = int(flat[i])
        if k < 0 or i + 1 + k > len(flat):
            raise ProbeError('VTK cell list is malformed')
        cells.append(flat[i + 1:i + 1 + k])
        i += 1 + k
    if ncell is not None and len(cells) != ncell:
        raise ProbeError('VTK cell list holds %d cells, the cell count says %d' % (len(cells), ncell))
    return cells


def _fan_triangles(flat, n, declared):
    """Triangles of a VTK POLYGONS list: per cell, its point count and then its point indices. A polygon of more
    than three points is fanned from its first point. The cells are found in one pass over the list, then made
    in arrays grouped by cell size, so no Python object is kept per cell. Returns (triangles (m,3), cells counted)."""
    starts, sizes = array.array('q'), array.array('q')
    i, total = 0, len(flat)
    while i < total:
        k = int(flat[i])
        if k < 0 or i + 1 + k > total:
            raise ProbeError('VTK cell list is malformed')
        starts.append(i + 1)
        sizes.append(k)
        i += 1 + k
    ncell = len(starts)
    if declared != ncell:
        raise ProbeError('VTK POLYGONS holds %d cells, its header says %d' % (ncell, declared))
    if ncell == 0:
        return np.zeros((0, 3), dtype=np.int64), 0
    st = np.frombuffer(starts, dtype=np.int64)
    sz = np.frombuffer(sizes, dtype=np.int64)
    out = []
    for k in np.unique(sz).tolist():
        if k < 3:
            continue
        idx = flat[st[sz == k][:, None] + np.arange(k)]
        a = np.repeat(idx[:, :1], k - 2, axis=1)
        out.append(np.stack([a, idx[:, 1:-1], idx[:, 2:]], axis=2).reshape(-1, 3))
    if not out:
        return np.zeros((0, 3), dtype=np.int64), ncell
    t = np.concatenate(out)
    if t.min() < 0 or t.max() >= n:
        raise ProbeError('VTK cell refers to a point that does not exist')
    return t, ncell


def read_vtk(data):
    """Legacy VTK, ASCII or BINARY. POLYDATA: POINTS and POLYGONS (fanned into triangles). UNSTRUCTURED_GRID:
    POINTS, the cells (OFFSETS and CONNECTIVITY, or CELLS) and CELL_TYPES; triangle and quad cells are the
    surface, and if the file holds tetrahedra the surface is the faces that belong to one tetrahedron only
    (the boundary of the solid). Each section is found by its own header line. Returns (tris, info); info holds
    the dataset kind, the encoding and the count of each cell type. XML forms and volume cells are refused."""
    if not data.startswith(b'# vtk DataFile'):
        raise ProbeError('VTK header missing: malformed')
    head = data[:600].split(b'\n')
    mode = head[2].strip().upper() if len(head) > 2 else b''
    if mode not in (b'ASCII', b'BINARY'):
        raise ProbeError('VTK encoding is not ASCII or BINARY: not read')
    md = re.search(rb'DATASET\s+(\w+)', data[:4096])
    kind = md.group(1).upper() if md else b''
    if kind not in (b'POLYDATA', b'UNSTRUCTURED_GRID'):
        raise ProbeError('VTK dataset %s is not read (POLYDATA or UNSTRUCTURED_GRID only)' % kind.decode('ascii', 'replace'))

    def section(pattern):
        # a VTK section keyword starts its own line: match at line starts only
        m = re.compile(pattern, re.M).search(data)
        return (m, _VtkCursor(data, mode, m.end())) if m else (None, None)

    mp, cp = section(rb'^POINTS\s+(\d+)\s+(\w+)')
    if not mp:
        raise ProbeError('VTK POINTS block missing: malformed')
    n, dt = int(mp.group(1)), mp.group(2).lower()
    if dt not in (b'float', b'double'):
        raise ProbeError('VTK point type %s is not read' % dt.decode('ascii', 'replace'))
    check_budget(n * 3 * 8, 'the VTK points')
    pts = cp.numbers(3 * n, dt).reshape(n, 3)
    info = {'dataset': kind.decode('ascii'), 'encoding': mode.decode('ascii').lower(), 'point_type': dt.decode('ascii')}
    if kind == b'POLYDATA':
        mpoly, cpoly = section(rb'^POLYGONS\s+(\d+)\s+(\d+)')
        if not mpoly:
            raise ProbeError('VTK POLYGONS block missing: no surface cells')
        declared, size = int(mpoly.group(1)), int(mpoly.group(2))
        check_budget(size * 8, 'the VTK cell list')
        tri, ncell = _fan_triangles(cpoly.numbers(size, b'int'), n, declared)
        info['cell_types'] = {'polygon': ncell}
        info['surface_from'] = 'POLYGONS'
    else:
        mt, ct = section(rb'^CELL_TYPES\s+(\d+)')
        if not mt:
            raise ProbeError('VTK CELL_TYPES block missing: not read')
        ncell = int(mt.group(1))
        check_budget(ncell * 160, 'the VTK cells')
        types = None
        if mode == b'BINARY':
            # legacy binary cell types are bytes; a value outside the VTK cell codes means four-byte ints
            tb = _VtkCursor(data, mode, ct.pos).numbers(ncell, b'uchar')
            if ncell and tb.min() >= 1 and tb.max() <= 80:
                types = tb
        if types is None:
            types = ct.numbers(ncell, b'int')
        counts = {}
        for t in types.tolist():
            counts[int(t)] = counts.get(int(t), 0) + 1
        info['cell_types'] = {str(k): v for k, v in sorted(counts.items())}
        if set(counts) & _VTK_VOLUME:
            raise ProbeError('VTK volume cell types %s are not read' % sorted(set(counts) & _VTK_VOLUME))
        mo, co = section(rb'^OFFSETS\s+(\w+)')
        if mo:
            # the VTK 5.1 layout: offsets (one more than the cells), then the connectivity they index
            offs = co.numbers(ncell + 1, mo.group(1).lower())
            mconn, cconn = section(rb'^CONNECTIVITY\s+(\w+)')
            if not mconn:
                raise ProbeError('VTK CONNECTIVITY block missing: not read')
            base, end = int(offs[0]), int(offs[-1])
            if end < base or end - base > 20000000:
                raise ProbeError('VTK connectivity size is not read')
            check_budget((end - base) * 8, 'the VTK connectivity')
            conn = cconn.numbers(end - base, mconn.group(1).lower())
            cells = [conn[int(offs[i]) - base:int(offs[i + 1]) - base] for i in range(ncell)]
            info['cell_layout'] = 'OFFSETS and CONNECTIVITY'
        else:
            mc, cc = section(rb'^CELLS\s+(\d+)\s+(\d+)')
            if not mc:
                raise ProbeError('VTK cell list missing: not read')
            n_c, size = int(mc.group(1)), int(mc.group(2))
            if n_c != ncell:
                raise ProbeError('VTK CELLS holds %d cells, CELL_TYPES %d' % (n_c, ncell))
            check_budget(size * 8, 'the VTK cell list')
            cells = _cells_from_flat(cc.numbers(size, b'int'), ncell)
            info['cell_layout'] = 'CELLS'
        tri, tets = [], []
        for t, idx in zip(types.tolist(), cells):
            k = len(idx)
            if k and (idx.min() < 0 or idx.max() >= n):
                raise ProbeError('VTK cell refers to a point that does not exist')
            if t == 5 and k == 3:
                tri.append((idx[0], idx[1], idx[2]))
            elif t == 9 and k == 4:
                tri.append((idx[0], idx[1], idx[2]))
                tri.append((idx[0], idx[2], idx[3]))
            elif t == 10 and k == 4:
                tets.append(idx)
        if tets:
            # the solid's surface: each tetrahedron face that no other tetrahedron shares
            T = np.asarray(tets, dtype=np.int64)
            faces = np.concatenate([T[:, [0, 1, 2]], T[:, [0, 1, 3]], T[:, [0, 2, 3]], T[:, [1, 2, 3]]])
            keys = np.sort(faces, axis=1)
            uniq, inv, cnt = np.unique(keys, axis=0, return_inverse=True, return_counts=True)
            tri = [tuple(r) for r in keys[cnt[inv.ravel()] == 1]]
            info['surface_from'] = 'boundary faces of the %d tetrahedra' % len(tets)
        else:
            info['surface_from'] = 'triangle and quad cells'
    if not len(tri):
        raise ProbeError('VTK file holds no surface cells: not read')
    t = np.asarray(tri, dtype=np.int64)
    check_budget(len(t) * 96, 'the VTK triangles')
    return pts[t].astype(np.float32), info


def read_vtk_bytes(data):
    return read_vtk(data)[0]


def read_mesh(fmt, data):
    if fmt == 'STL':
        return read_stl_bytes(data)[1]
    if fmt == 'OBJ':
        return read_obj_bytes(data)
    if fmt == 'PLY':
        return read_ply_bytes(data)
    if fmt == 'VTK':
        return read_vtk_bytes(data)
    raise ProbeError('format %s is not read' % fmt)


def surface_stats(tris):
    """Points, faces, extent, median edge, closed or open, separate pieces. Numbers only."""
    flat = tris.reshape(-1, 3)
    verts, inv = np.unique(flat, axis=0, return_inverse=True)
    F = inv.reshape(-1, 3)
    nv_all = len(verts)
    ok = (F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])
    degenerate = int((~ok).sum())
    F = F[ok]
    used = np.unique(F)
    e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
    e.sort(axis=1)
    key = e[:, 0].astype(np.int64) * nv_all + e[:, 1]
    uk, cnt = np.unique(key, return_counts=True)
    boundary = int((cnt == 1).sum())
    nonman = int((cnt > 2).sum())
    a, b = uk // nv_all, uk % nv_all
    el = np.linalg.norm(verts[a].astype(np.float64) - verts[b].astype(np.float64), axis=1)
    med = float(np.median(el)) if len(el) else 0.0
    g = csr_matrix((np.ones(len(a), dtype=np.int8), (a, b)), shape=(nv_all, nv_all))
    _, labels = connected_components(g, directed=False)
    pieces = int(len(np.unique(labels[used]))) if len(used) else 0
    used_v = verts[used] if len(used) else verts
    ext = used_v.max(axis=0) - used_v.min(axis=0) if len(used_v) else np.zeros(3)
    return {'points': int(len(used)), 'faces': int(len(tris)), 'degenerate_faces': degenerate,
            'extent_mm': [round(float(x), 1) for x in ext], 'median_edge_mm': round(med, 3),
            'closed': bool(boundary == 0 and nonman == 0), 'boundary_edges': boundary,
            'nonmanifold_edges': nonman, 'pieces': pieces}


# ---------------------------------------------------------------- bones: the file-name rule

BONES = json.load(open(BONES_JSON, encoding='utf-8'))['bones']
SHAPE_PAIRED = {s['shape']: s['paired'] for s in json.load(open(BONES_JSON, encoding='utf-8'))['shapes']}
ALL_IDS = [b['id'] for b in BONES]
CARPALS = ['scaphoid', 'lunate', 'triquetral', 'pisiform', 'trapezium', 'trapezoid', 'capitate', 'hamate']
RULE_TEXT = (
    'name -> bone: unquote; drop a "MySegmenter_" prefix and the extension; upper case; "-", "_" to spaces. '
    'Side: LEFT or RIGHT anywhere, else a last token L or R (also "2R"). Entries 16807-16815 are hand, '
    '16821 is foot: a phalanx or metacarpal takes its part from that. Vertebra names (CERVICAL VERT-n, '
    'THORACIC VERT-n, LUMBAR VERT-n, C1..L5) give c, t and l; RIB n gives rib n. A name of several bones '
    '(EXTREMITY, WRIST BONES, FOOTS, SPINE, RIBCAGE, RIBS, PELVIC, SKULL, SKELETON) is "combined": the '
    'bones it implies by region and side are counted as given only through that combined surface. '
    'A paired bone with no side in its name is "side unknown" and gives neither id, unless its surface is two '
    'or more connected pieces, at least one wholly on each side of the middle of its x-range and none across it '
    '(piece_sides): then it gives both ids. One surface holding both sides as one piece stays side unknown.')


def unq(name):
    return urllib.parse.unquote(name)


def norm_name(raw):
    s = unq(raw)
    s = re.sub(r'\.(stl|obj|ply)$', '', s, flags=re.I)
    s = s.replace('MySegmenter_', '')
    s = re.sub(r'[-_]', ' ', s)
    return re.sub(r'\s+', ' ', s).strip().upper()


def side_of(n):
    if re.search(r'\bLEFT\b', n):
        return 'l'
    if re.search(r'\bRIGHT\b', n):
        return 'r'
    last = n.split()[-1] if n.split() else ''
    m = re.match(r'^\d*([LR])$', last)
    return {'L': 'l', 'R': 'r'}[m.group(1)] if m else None


def ids_for(shape, side):
    """The bones.json ids of one shape: a paired shape gives its _l or _r id; no side gives both, flagged."""
    if shape not in SHAPE_PAIRED:
        return [], 'unknown shape'
    if not SHAPE_PAIRED[shape]:
        return [shape], None
    if side in ('l', 'r'):
        return ['%s_%s' % (shape, side)], None
    # no side in the name: the file gives neither id, and it is listed as side unknown
    return [], 'side unknown'


def _combined(n, side):
    sides = [side] if side else ['l', 'r']
    regs = None
    if 'EXTREMITY' in n:
        regs = ('arm', 'hand') if 'UPPER' in n else ('leg', 'foot')
        return [b['id'] for b in BONES if b['region'] in regs and b['side'] in sides]
    if 'WRIST' in n:
        return [b['id'] for b in BONES if b['region'] == 'hand' and b['id'].split('_')[0].split('_')[0] in CARPALS
                and b['side'] in ('l', 'r')]
    if 'FOOTS' in n:
        return [b['id'] for b in BONES if b['region'] == 'foot' and b['side'] in ('l', 'r')]
    if 'PELVIC' in n:
        return [i for i in ALL_IDS if i.startswith('hip_bone') or i in ('sacrum', 'coccyx')]
    if 'SKELETON' in n:
        return list(ALL_IDS)
    if 'SKULL' in n:
        return [b['id'] for b in BONES if b['region'] in ('cranium', 'face') and b['id'] != 'hyoid']
    if 'RIBCAGE' in n or 'RIBS' in n:
        got = [i for i in ALL_IDS if re.match(r'rib\d+', i)] + ['sternum']
        if 'SPINE' in n:
            got += [b['id'] for b in BONES if b['region'] == 'spine']
        return got
    if 'SPINE' in n:
        return [b['id'] for b in BONES if b['region'] == 'spine']
    return []


def classify(raw, hint=None, both_sides=False):
    """(kind, ids, note). kind: bone | combined | unmatched. hint: 'hand', 'foot' or None (entry region).
    both_sides: the caller has measured that the one surface holds both sides of a paired bone (x_halves),
    so a paired bone with no side in its name gives both of its ids, and the note says how that was decided."""
    n = norm_name(raw)
    side = side_of(n)
    if re.search(r'EXTREMITY|WRIST BONES|FOOTS|\bSPINE\b|RIBCAGE|RIBS|PELVIC|SKULL|SKELETON', n):
        return 'combined', _combined(n, side), 'combined surface'
    m = re.search(r'\b(CERVICAL|THORACIC|LUMBAR)\s+VERT\w*\s*(\d+)', n)
    if m:
        letter = {'CERVICAL': 'c', 'THORACIC': 't', 'LUMBAR': 'l'}[m.group(1)]
        return 'bone', ['%s%s' % (letter, m.group(2))], None
    m = re.match(r'^([CTL])(\d{1,2})$', n)
    if m:
        return 'bone', ['%s%s' % (m.group(1).lower(), m.group(2))], None
    if re.match(r'^SACRUM', n):
        return 'bone', ['sacrum'], None
    if re.match(r'^COCCYX', n):
        return 'bone', ['coccyx'], None
    m = re.search(r'\bRIB\s*(\d+)', n)
    if m:
        ids, note = ids_for('rib' + m.group(1), side)
        # a name such as "FLOATING RIB 12 2R" numbers one piece of a rib that is in two files
        notes = [x for x in [note, 'one piece of a rib' if re.search(r'\d+ \d+[LR]?$', n) else None] if x]
        return 'bone', ids, '; '.join(notes) or None
    shape = None
    for pat, sh in [(r'MAXILLA', 'maxilla'), (r'MANDIBLE', 'mandible'), (r'STRENUM|STERNUM|XIPHOID|MANUBRIUM', 'sternum'),
                    (r'HUMEROUS|HUMERUS', 'humerus'), (r'\bULNA\b', 'ulna'), (r'\bRADIUS\b', 'radius'),
                    (r'CLAVICLE|CLAVICULA', 'clavicle'), (r'SCAPULA\b', 'scapula'), (r'FEMUR', 'femur'),
                    (r'\bTIBIA\b', 'tibia'), (r'\bFIBULA\b', 'fibula'), (r'PATELLA', 'patella'),
                    (r'CALCANEUS|CALCANEUM', 'calcaneus'), (r'\bTALUS\b', 'talus'), (r'NAVICULAR', 'navicular'),
                    (r'\bCUBOID\b', 'cuboid'), (r'MEDIAL CUNEIFORM', 'cuneiform_medial'),
                    (r'INTERMEDIATE CUNEIFORM', 'cuneiform_intermediate'), (r'LATERAL CUNEIFORM', 'cuneiform_lateral'),
                    (r'\bHIP\b|OS COXAE|\bCOXA\b', 'hip_bone'), (r'SCAPHOID', 'scaphoid'), (r'LUNATE', 'lunate'),
                    (r'TRIQUETR', 'triquetral'), (r'PISIFORM', 'pisiform'), (r'TRAPEZIUM', 'trapezium'),
                    (r'TRAPEZOID', 'trapezoid'), (r'CAPITATE', 'capitate'), (r'HAMATE', 'hamate')]:
        if re.search(pat, n):
            shape = sh
            break
    if shape:
        ids, note = ids_for(shape, side)
        if both_sides and note == 'side unknown' and SHAPE_PAIRED.get(shape):
            ids = ['%s_l' % shape, '%s_r' % shape]
            note = 'no side in the name; two pieces, one wholly on each side (piece_sides)'
        return 'bone', ids, note
    m = re.search(r'METACARPALS?\s*(\d)', n)
    if m:
        ids, note = ids_for('mc' + m.group(1), side)
        return 'bone', ids, note
    m = re.search(r'METATARSALS?\s*(\d)', n)
    if m:
        ids, note = ids_for('mt' + m.group(1), side)
        return 'bone', ids, note
    m = re.search(r'(PROXIMAL|MIDDLE|DISTAL) PHALANX\s*(GREAT TOE|\d)?', n)
    if m:
        kind = {'PROXIMAL': 'pp', 'MIDDLE': 'mp', 'DISTAL': 'dp'}[m.group(1)]
        tok = m.group(2)
        digit = '1' if tok == 'GREAT TOE' else tok
        if digit is None:
            return 'unmatched', [], 'phalanx without a number'
        foot = hint == 'foot' or 'TOE' in n
        base = ('foot_' if foot else 'hand_') + kind + digit
        ids, note = ids_for(base, side)
        return 'bone', ids, note
    m = re.match(r'^([CTL])(\d{1,2})$', n)
    if m:
        return 'bone', ['%s%s' % (m.group(1).lower(), m.group(2))], None
    return 'unmatched', [], None


def entry_hint(entry):
    if 16807 <= entry <= 16815:
        return 'hand'
    if entry == 16821:
        return 'foot'
    return None


# ---------------------------------------------------------------- measuring one file

def x_halves(tris):
    """Whether the points fill both halves of the file's own x-range, with a thin central band between them.
    Used only for a paired bone whose name has no side: a file that holds both sides of the body is then
    given both ids. The shares are printed so the decision can be checked."""
    x = tris.reshape(-1, 3)[:, 0].astype(np.float64)
    lo, hi = float(x.min()), float(x.max())
    w = hi - lo
    if w <= 0:
        return {'two_sided': False, 'left_share': 0.0, 'right_share': 0.0, 'central_share': 1.0}
    mid = (lo + hi) / 2.0
    central = np.abs(x - mid) <= 0.05 * w
    left = (x < mid) & ~central
    right = (x > mid) & ~central
    ls, rs, cs = float(left.mean()), float(right.mean()), float(central.mean())
    # two mirror-image bones: both halves hold a similar share of the points; the middle band may hold some
    # (two maxillae meet along the palate), but not most of them
    two = ls >= 0.2 and rs >= 0.2 and cs < 0.2 and abs(ls - rs) < 0.2
    return {'two_sided': bool(two), 'left_share': round(ls, 3), 'right_share': round(rs, 3),
            'central_share': round(cs, 3),
            'rule': 'x-range split at its middle; central band 5 percent of the width; halves balanced within 0.2'}


def piece_sides(tris):
    """The connected pieces of one surface, each placed against the middle of the file's own x-range. A paired bone
    that the file holds on both sides is two or more pieces, at least one wholly on each side and none across the
    middle. A single unsided bone is one piece, and it crosses the middle. A piece within 5 percent of the width
    either side of the middle counts as across. Numbers only."""
    flat = tris.reshape(-1, 3)
    verts, inv = np.unique(flat, axis=0, return_inverse=True)
    F = inv.reshape(-1, 3).astype(np.int64)
    x = verts[:, 0].astype(np.float64)
    lo, hi = float(x.min()), float(x.max())
    w = hi - lo
    used = np.unique(F)
    rule = 'pieces: connected faces; left or right: every point beyond the middle by more than 5 percent of the width'
    if w <= 0 or len(used) == 0:
        return {'pieces': 0, 'left': 0, 'right': 0, 'across': 0, 'two_sided': False, 'rule': rule}
    mid, band = (lo + hi) / 2.0, 0.05 * w
    e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
    nv = len(verts)
    g = csr_matrix((np.ones(len(e), dtype=np.int32), (e[:, 0], e[:, 1])), shape=(nv, nv))
    _, lab = connected_components(g, directed=False)
    labs = np.unique(lab[used])
    nlab = int(lab.max()) + 1
    lmin = np.full(nlab, np.inf)
    lmax = np.full(nlab, -np.inf)
    np.minimum.at(lmin, lab[used], x[used])
    np.maximum.at(lmax, lab[used], x[used])
    left = int(np.sum(lmax[labs] < mid - band))
    right = int(np.sum(lmin[labs] > mid + band))
    across = int(len(labs)) - left - right
    return {'pieces': int(len(labs)), 'left': left, 'right': right, 'across': across,
            'two_sided': bool(left >= 1 and right >= 1 and across == 0), 'rule': rule}


def name_and_pieces(name, hint, sides):
    """classify, with an unsided paired bone given both of its ids only when piece_sides holds (two or more pieces,
    one wholly on each side of the middle, none across it). Anything else stays side unknown."""
    kind, ids, note = classify(name, hint)
    if kind == 'bone' and note == 'side unknown' and sides and sides.get('two_sided'):
        kind, ids, note = classify(name, hint, both_sides=True)
    return kind, ids, note


def measure(fmt, name, data):
    """Parse one surface file, measure it, and return the numbers and the format used. Malformed input is refused
    as a ProbeError with its reason; no other error escapes."""
    t0 = time.time()
    vinfo = None
    try:
        if fmt == 'STL':
            kind, tris = read_stl_bytes(data)
        elif fmt == 'VTK':
            kind = 'vtk'
            tris, vinfo = read_vtk(data)
        else:
            kind, tris = fmt.lower(), read_mesh(fmt, data)
    except ProbeError:
        raise
    except (ValueError, IndexError, KeyError, TypeError, OverflowError, struct.error) as e:
        raise ProbeError('%s file is malformed: %s' % (fmt, str(e)[:80]))
    if len(tris) == 0:
        raise ProbeError('%s file holds no triangles' % fmt)
    # the statistics hold several arrays per triangle: refused before they are made if they would not fit
    check_budget(len(data) + len(tris) * 400, 'the surface statistics')
    st = surface_stats(tris)
    st['x_halves'] = x_halves(tris)
    st['piece_sides'] = piece_sides(tris)
    if vinfo is not None:
        st['vtk'] = vinfo
    st.update({'format': kind, 'seconds': round(time.time() - t0, 1), 'bytes': len(data)})
    return st


# ---------------------------------------------------------------- scan of the job's own results (NORAW)

NUM_RE = re.compile(rb'[-+]?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?')


def _scan_bytes(name, data):
    bad = []
    if len(data) > 2 * 1024 * 1024:
        bad.append((name, 'over 2 MB'))
    if b'\x00' in data:
        bad.append((name, 'binary bytes'))
    if data[:5] == b'solid' or data[:4] == b'ply\n' or data[:2] == b'\x1f\x8b':
        bad.append((name, 'mesh or gzip signature at the start'))
    if len(data) > 348 and data[344:348] in (b'n+1\x00', b'ni1\x00'):
        bad.append((name, 'NIfTI signature'))
    if re.search(rb'facet normal|^v [-+\d.]+ [-+\d.]+ [-+\d.]+', data, re.M):
        bad.append((name, 'mesh text signature'))
    for i, line in enumerate(data.split(b'\n')):
        if len(NUM_RE.findall(line)) > 32:
            bad.append((name, 'line %d holds more than 32 numbers' % (i + 1)))
            break
    return bad


def noraw_scan(out, log_lines):
    viol, files = [], 0
    for name in sorted(os.listdir(out)):
        p = os.path.join(out, name)
        if not os.path.isfile(p):
            viol.append((name, 'not a flat file'))
            continue
        files += 1
        with open(p, 'rb') as f:
            viol += _scan_bytes(name, f.read())
    for i, line in enumerate(log_lines):
        viol += [('run.log line %d' % (i + 1), w) for _, w in _scan_bytes('log', line.encode('utf-8', 'replace'))]
    return {'verdict': 'PASS' if not viol else 'FAIL', 'files': files, 'log_lines': len(log_lines),
            'violations': [{'where': a, 'what': b} for a, b in viol[:50]], 'count': len(viol)}


def finish(work, out, lines, timing):
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, 'timing.json'), 'w', encoding='utf-8') as f:
        json.dump(timing, f, indent=1)
    with open(os.path.join(out, 'probe.txt'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines) + '\n')
    v = noraw_scan(out, LOG)
    say('NORAW verdict: %s; result files scanned: %d; log lines scanned: %d; violations: %d'
        % (v['verdict'], v['files'], v['log_lines'], v['count']))
    for x in v['violations'][:10]:
        say('NORAW violation:', x['where'], x['what'])
    with open(os.path.join(out, 'noraw.json'), 'w', encoding='utf-8') as f:
        json.dump(v, f, indent=1)
    shutil.rmtree(os.path.join(work, 'raw'), ignore_errors=True)
    left = os.listdir(os.path.join(work, 'raw')) if os.path.isdir(os.path.join(work, 'raw')) else []
    say('raw folder after the job: %d entries %s' % (len(left), left))


class Timer:
    def __init__(self):
        self.steps = {}

    def run(self, name, fn, *a, **k):
        t0 = time.time()
        try:
            return fn(*a, **k)
        finally:
            self.steps[name] = round(time.time() - t0, 1)


def http_summary():
    return {'requests': STATS['requests'], 'bytes': STATS['bytes'], 'retries': STATS['retries']}


def write_json(out, name, obj):
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, name), 'w', encoding='utf-8') as f:
        json.dump(obj, f, indent=1, sort_keys=False)
        f.write('\n')


# ---------------------------------------------------------------- job: nih

def job_nih(work, out):
    T = Timer()
    lines = []
    entries, files, not_read = [], [], []
    bones_seen = {}
    for n in range(16799, 16839):
        st, obj = get_json(NIH_ENTRY % n)
        if st != 200 or obj is None:
            entries.append({'entry': n, 'status': st})
            continue
        subs = obj.get('submissions') or []
        cur = [s for s in subs if s.get('submissionStatus') == 'Published'] or subs
        if not cur:
            entries.append({'entry': n, 'status': 200, 'submission': None, 'files_listed': 0})
            continue
        s = sorted(cur, key=lambda x: x.get('version', 0))[-1]
        units = (s.get('metadata') or {}).get('printUnits')
        fl = s.get('inputFiles') or []
        entries.append({'entry': n, 'status': 200, 'submission': s.get('submissionId'), 'version': s.get('version'),
                        'state': s.get('submissionStatus'), 'files_listed': len(fl),
                        'formats': sorted(set(str(f.get('fileFormat')) for f in fl)), 'print_units': units})
        for f in fl:
            fmt = f.get('fileFormat')
            if fmt in ('STL', 'OBJ', 'PLY'):
                files.append({'entry': n, 'sub': s['submissionId'], 'id': f['fileId'], 'name': unq(f['name']),
                              'fmt': fmt, 'listed_bytes': f.get('fileSize'), 'file_type': f.get('fileType'),
                              'units': units})
            elif fmt != 'PNG':
                not_read.append({'entry': n, 'name': unq(f['name']), 'format': fmt, 'bytes': f.get('fileSize'),
                                 'reason': 'archive, DICOM or database file: listed only, not opened'})
    say('NIH entries that exist: %d of 40; absent: %s' % (sum(1 for e in entries if e['status'] == 200),
                                                         [e['entry'] for e in entries if e['status'] != 200]))
    say('surface files listed (STL): %d, listed bytes: %d' % (len(files), sum(f['listed_bytes'] or 0 for f in files)))
    per_file = []
    for f in files:
        url = NIH_FILE % (f['sub'], f['id'])

        def use(path, size, sha, f=f):
            with open(path, 'rb') as fh:
                data = fh.read()
            r = measure(f['fmt'], f['name'], data)
            r['sha256'] = sha          # the digest _stream computed over the downloaded bytes
            return r
        try:
            m = T.run('read ' + f['name'][:30], with_download, url, work, READ_CAP, use)
        except ProbeError as e:
            per_file.append({'entry': f['entry'], 'file': f['name'], 'error': str(e)})
            say('file not read:', f['entry'], f['name'], '-', str(e)[:160])
            continue
        if m.get('bytes') != f['listed_bytes']:
            say('size differs from the listing:', f['name'], m.get('bytes'), f['listed_bytes'])
        hint = entry_hint(f['entry'])
        kind, ids, note = name_and_pieces(f['name'], hint, m['piece_sides'])
        rec = {'entry': f['entry'], 'file': f['name'], 'file_type': f['file_type'], 'format': m['format'],
               'bytes': m['bytes'], 'sha256': m['sha256'], 'x_halves': m['x_halves'], 'piece_sides': m['piece_sides'], 'points': m['points'], 'faces': m['faces'],
               'degenerate_faces': m['degenerate_faces'], 'extent_mm': m['extent_mm'],
               'median_edge_mm': m['median_edge_mm'], 'closed': m['closed'],
               'boundary_edges': m['boundary_edges'], 'nonmanifold_edges': m['nonmanifold_edges'],
               'pieces': m['pieces'], 'print_units': f['units'], 'kind': kind, 'bone_ids': ids, 'note': note,
               'seconds': m['seconds']}
        per_file.append(rec)
        say('read', f['entry'], f['name'][:40], m['format'], m['bytes'], 'pts', m['points'], 'faces', m['faces'],
            'closed', m['closed'], 'pieces', m['pieces'], 'kind', kind)
    read_ok = [r for r in per_file if 'error' not in r]
    # the table over the 206 ids
    table = []
    for bid in ALL_IDS:
        single = [r['file'] + ' (entry %d)' % r['entry'] for r in read_ok if r['kind'] == 'bone' and bid in r['bone_ids']]
        comb = [r['file'] + ' (entry %d)' % r['entry'] for r in read_ok if r['kind'] == 'combined' and bid in r['bone_ids']]
        via = 'single' if single else ('combined only' if comb else 'none')
        table.append({'id': bid, 'via': via, 'single_files': single, 'combined_files': comb})
    none_ids = [t['id'] for t in table if t['via'] == 'none']
    combined_list = [{'file': r['file'], 'entry': r['entry'], 'implies_bones': len(r['bone_ids'])}
                     for r in read_ok if r['kind'] == 'combined']
    # one bone in several pieces: every bone-kind file with more than one piece, found per file (a bone
    # that no other file shares is still listed); the ids shared by two or more files come separately
    # one bone in several pieces: a file that gives one id only (one side, or a midline bone) with more than one piece
    pieces_list = [{'file': r['file'], 'entry': r['entry'], 'pieces': r['pieces'], 'bone_ids': r['bone_ids']}
                   for r in read_ok if r['kind'] == 'bone' and len(r['bone_ids']) == 1 and (r['pieces'] or 0) > 1]
    # two paired bones in one file, each side as its own pieces: listed apart, never as one bone
    two_list = [{'file': r['file'], 'entry': r['entry'], 'pieces': r['pieces'], 'bone_ids': r['bone_ids'],
                 'piece_sides': r['piece_sides']}
                for r in read_ok if r['kind'] == 'bone' and len(r['bone_ids']) == 2]
    cnt = {}
    for r in read_ok:
        if r['kind'] == 'bone':
            for i in r['bone_ids']:
                cnt.setdefault(i, []).append(r['file'])
    shared_ids = [{'id': i, 'files': fl} for i, fl in sorted(cnt.items()) if len(fl) > 1]
    side_unknown = [{'file': r['file'], 'entry': r['entry'], 'note': r['note']} for r in read_ok
                    if 'side unknown' in (r['note'] or '')]
    unmatched = [{'file': r['file'], 'entry': r['entry']} for r in read_ok if r['kind'] == 'unmatched']
    ent_one = [r for r in read_ok if r['entry'] == 16838]
    sep_ids = set(i for r in ent_one if r['kind'] == 'bone' for i in r['bone_ids'])
    one_subject = {'entry': 16838, 'files': [r['file'] for r in ent_one],
                   'pieces': [r['pieces'] for r in ent_one],
                   'ids_given_as_separate_bone': len(sep_ids),
                   'not_given_separately': len(ALL_IDS) - len(sep_ids)}
    # the table and the lists must agree: every id a list gives is in that file's single-bone list of the table
    single_map = {t['id']: t['single_files'] for t in table}
    agree = all(any(s.startswith(r['file'] + ' (entry ') for s in single_map.get(i, []))
                for r in pieces_list + two_list for i in r['bone_ids'])
    agree = agree and not any(len(r['bone_ids']) != 1 for r in pieces_list)
    units_seen = sorted(set(str(r['print_units']) for r in read_ok))
    res = {'source': 'NIH 3D 3DPX-016799..016838 (CC BY 4.0, per entry)', 'rule': RULE_TEXT,
           'entries': entries, 'files': per_file, 'not_read': not_read, 'table': table,
           'ids_with_no_file': none_ids, 'combined_surfaces': combined_list, 'one_bone_in_several_pieces': pieces_list,
           'two_bones_by_pieces': two_list, 'table_and_pieces_agree': agree,
           'ids_in_two_or_more_files': shared_ids,
           'side_unknown': side_unknown, 'unmatched': unmatched, 'one_subject_entry_16838': one_subject,
           'units_seen': units_seen, 'http': http_summary(), 'steps': T.steps}
    write_json(out, 'nih.json', res)
    lines.append('NIH: entries that exist %d of 40; surface files listed %d; read %d; errors %d'
                 % (sum(1 for e in entries if e['status'] == 200), len(files), len(read_ok), len(per_file) - len(read_ok)))
    lines.append('NIH: closed %d, open %d; units seen: %s' % (sum(r['closed'] for r in read_ok),
                                                             sum(not r['closed'] for r in read_ok), units_seen))
    lines.append('NIH: bone ids with a single-bone file %d; combined only %d; none %d of 206'
                 % (sum(1 for t in table if t['via'] == 'single'), sum(1 for t in table if t['via'] == 'combined only'),
                    len(none_ids)))
    lines.append('NIH: combined surfaces %d; one bone in several pieces %d; side unknown %d; unmatched %d'
                 % (len(combined_list), len(pieces_list), len(side_unknown), len(unmatched)))
    sk = [r for r in ent_one if 'SKELETON' in norm_name(r['file'])]
    lines.append('NIH one-subject answer (entry 16838): %d of %d not given separately by %s, which has %s pieces; '
                 'its surfaces: %s'
                 % (one_subject['not_given_separately'], len(ALL_IDS), sk[0]['file'] if sk else 'no SKELETON surface',
                    sk[0]['pieces'] if sk else 'none', ', '.join(one_subject['files'])))
    lines.append('NIH: none %d of %d; a zero here rests on the SKELETON name rule (one combined surface credits every id), '
                 'not on a surface of each bone' % (len(none_ids), len(ALL_IDS)))
    lines.append('NIH: two paired bones in one file (each side as its own pieces): %d; table and one-bone-in-several-pieces '
                 'agree: %s' % (len(two_list), 'PASS' if agree else 'FAIL'))
    lines.append('NIH: an unsided paired bone gets both ids only with two or more pieces, one wholly on each side of the '
                 'middle and none across it (piece_sides); one ellipsoid stays side unknown (selftest)')
    return lines


# ---------------------------------------------------------------- job: archive

BONE_LABEL_RE = re.compile(
    r'^(vertebrae_[CTLS]\d{1,2}|sacrum|rib_(left|right)_\d{1,2}|sternum|costal_cartilages|clavicula_(left|right)|'
    r'scapula_(left|right)|humerus_(left|right)|femur_(left|right)|hip_(left|right)|skull)$')


def subjects_of(members):
    subj = {}
    for m in members:
        parts = m['name'].split('/')
        if len(parts) >= 3 and parts[-2] == 'segmentations' and parts[-1].endswith('.nii.gz'):
            subj.setdefault('/'.join(parts[:-2]), []).append(m)
    return subj


def label_name(m):
    return m['name'].rsplit('/', 1)[1][:-len('.nii.gz')]


def _isnum(v):
    try:
        float(v)
        return True
    except ValueError:
        return False


COUNTS_CAP = 60   # a column with more distinct values than this is an identifier, not a category: no counts


def meta_summary(text):
    # The file starts with a byte-order mark, and its fields are split by ';' (not ','), so both are
    # handled here; the delimiter is taken from the header line, which names the columns.
    text = text.lstrip('﻿')
    first = text.split('\n', 1)[0]
    delim = ';' if first.count(';') > first.count(',') else ','
    rows = list(csv.reader(io.StringIO(text), delimiter=delim))
    head = [h.strip().lstrip('﻿') for h in rows[0]]
    body = [r for r in rows[1:] if any(c.strip() for c in r)]
    cols = {}
    for j, col in enumerate(head):
        vals = [(r[j].strip() if j < len(r) else '') for r in body]
        distinct = {}
        for v in vals:
            distinct[v] = distinct.get(v, 0) + 1
        info = {'distinct': len(distinct), 'empty': sum(1 for v in vals if v == '')}
        nonempty = [v for v in vals if v != '']
        if nonempty and all(_isnum(v) for v in nonempty) and re.search(r'(?i)^age', col):
            dec = {}
            for v in nonempty:
                k = int(float(v) // 10 * 10)
                dec[str(k)] = dec.get(str(k), 0) + 1
            info['counts_by_decade'] = dict(sorted(dec.items(), key=lambda kv: int(kv[0])))
            info['under_18'] = sum(1 for v in nonempty if float(v) < 18)
        # counts of each value for every category column, numeric codes included (a pathology flag is often 0/1)
        if len(distinct) <= COUNTS_CAP:
            info['counts'] = {(k[:40] if k else '(empty)'): c for k, c in
                              sorted(distinct.items(), key=lambda kv: (-kv[1], kv[0]))}
        cols[col] = info
    return {'columns': head, 'delimiter': delim, 'rows': len(body), 'by_column': cols}


def job_archive(work, out):
    T = Timer()
    lines = []
    src = T.run('range support', HttpRange, 'https://zenodo.org/api/records/%s/files/Totalsegmentator_dataset_v201.zip/content' % ARCHIVE_RECORD)
    members = T.run('central directory', zip_directory, src)
    subj = subjects_of(members)
    names_sorted = sorted(subj)
    folders = [s.split('/')[-1] for s in names_sorted]
    per = []
    for s in names_sorted:
        ms = subj[s]
        per.append({'folder': s.split('/')[-1], 'labels': len(ms),
                    'usize': sum(m['usize'] for m in ms), 'csize': sum(m['csize'] for m in ms)})
    ct_members = [m for m in members if m['name'].endswith('/ct.nii.gz')]
    usz = sorted(p['usize'] for p in per)
    csz = sorted(p['csize'] for p in per)

    def stat(v):
        return {'least': v[0], 'median': v[len(v) // 2], 'largest': v[-1]} if v else {}
    labels_per = sorted(p['labels'] for p in per)
    first = names_sorted[0] if names_sorted else None
    first_labels = sorted(label_name(m) for m in subj[first]) if first else []
    # the subject table: read by range, counts only
    meta = [m for m in members if m['name'].rsplit('/', 1)[-1].lower() == 'meta.csv']
    meta_out = None
    if meta:
        raw = T.run('meta.csv', zip_read, src, meta[0])
        meta_out = meta_summary(raw.decode('utf-8', 'replace'))
        meta_out['member'] = meta[0]['name'].rsplit('/', 1)[-1]
    res = {'zip': {'name': 'Totalsegmentator_dataset_v201.zip', 'bytes': src.size, 'members': len(members),
                   'subject_folders': len(names_sorted), 'ct_members_seen_in_directory': len(ct_members),
                   'subject_folder_names_first_last': folders[:2] + folders[-2:]},
           'subject_label_files': {'labels_per_subject': stat(labels_per)},
           'label_bytes_per_subject': {'stored_bytes_usize': stat(usz), 'on_wire_bytes_csize': stat(csz),
                                       'sum_of_all_labels_per_subject_stored': stat(usz)},
           'one_subject_label_names': first_labels, 'one_subject_folder': folders[0] if folders else None,
           'subject_table': meta_out, 'fetched_members': [m['name'].rsplit('/', 1)[-1] for m in
                                                         ([meta[0]] if meta else [])],
           'ct_fetched': False, 'http': http_summary(), 'steps': T.steps}
    write_json(out, 'archive.json', res)
    lines.append('ARCHIVE: zip %d bytes; members %d; subject folders %d; ct members in directory %d'
                 % (src.size, len(members), len(names_sorted), len(ct_members)))
    lines.append('ARCHIVE: labels per subject least %s median %s largest %s'
                 % (labels_per[0] if labels_per else 0, labels_per[len(labels_per) // 2] if labels_per else 0,
                    labels_per[-1] if labels_per else 0))
    if usz:
        lines.append('ARCHIVE: label bytes per subject (stored) least %d median %d largest %d; on the wire least %d median %d largest %d'
                     % (usz[0], usz[len(usz) // 2], usz[-1], csz[0], csz[len(csz) // 2], csz[-1]))
    if meta_out:
        lines.append('ARCHIVE: subject table columns %d, rows %d (counts only; see archive.json)'
                     % (len(meta_out['columns']), meta_out['rows']))
    lines.append('ARCHIVE: no CT file was fetched; members fetched: %s' % res['fetched_members'])
    say('\n'.join(lines))
    return lines


# ---------------------------------------------------------------- job: masks

def is_ct_name(name):
    """True for a CT image member: its name holds the word ct as its own token (ct.nii.gz, ct_1.nii.gz)."""
    base = name.rsplit('/', 1)[-1].lower()
    return re.search(r'(^|[^a-z])ct($|[^a-z])', base) is not None


def job_masks(work, out):
    T = Timer()
    lines = []
    src = T.run('range support', HttpRange, 'https://zenodo.org/api/records/%s/files/Totalsegmentator_dataset_v201.zip/content' % ARCHIVE_RECORD)
    members = T.run('central directory', zip_directory, src)
    subj = subjects_of(members)
    names_sorted = sorted(subj)
    pick_i = sorted(set(int(round(x)) for x in np.linspace(0, len(names_sorted) - 1, 20)))
    chosen = [names_sorted[i] for i in pick_i]
    out_subj, fetched = [], []
    tot_bytes, tot_sec = [], []
    for s in chosen:
        t0 = time.time()
        b0 = STATS['bytes']
        ms = sorted([m for m in subj[s] if BONE_LABEL_RE.match(label_name(m))], key=label_name)
        recs = {}
        dims0, pix0 = None, None
        mismatch = []
        for m in ms:
            fetched.append(m['name'].rsplit('/', 1)[-1])
            if m['name'].rsplit('/', 1)[-1] == 'ct.nii.gz':
                raise ProbeError('a CT file was about to be read: refused')
            gz = zip_read(src, m)
            st = label_stats(gz)
            if dims0 is None:
                dims0, pix0 = st['dims'], st['voxel_mm']
            elif st['dims'] != dims0:
                mismatch.append(label_name(m))
            recs[label_name(m)] = {'voxels': st['voxels'], 'touches_edge': st['touches_edge'],
                                   'axes_touching': st['axes_touching']}
        dt = time.time() - t0
        db = STATS['bytes'] - b0
        tot_bytes.append(db)
        tot_sec.append(dt)
        out_subj.append({'folder': s.split('/')[-1], 'grid_dims': dims0, 'voxel_mm': pix0,
                         'bone_labels_found': len(ms), 'labels': recs, 'grid_mismatch': mismatch,
                         'bytes_transferred': db, 'seconds': round(dt, 1)})
        say('subject', s.split('/')[-1], 'labels', len(ms), 'grid', dims0, 'voxel mm', pix0,
            'bytes', db, 'seconds', round(dt, 1), 'mismatch', len(mismatch))
    n_all = len(names_sorted)
    mean_s = sum(tot_sec) / max(1, len(tot_sec))
    mean_b = sum(tot_bytes) / max(1, len(tot_bytes))
    est = {'subjects_in_archive': n_all, 'mean_seconds_per_subject_serial': round(mean_s, 1),
           'pass_hours_serial': round(mean_s * n_all / 3600, 2),
           'pass_hours_at_4_in_flight': round(mean_s * n_all / 4 / 3600, 2),
           'mean_bytes_per_subject': int(mean_b), 'pass_gigabytes': round(mean_b * n_all / 1e9, 2)}
    ct_seen = [x for x in fetched if x == 'ct.nii.gz']
    res = {'zip_bytes': src.size, 'subjects_sampled': len(chosen), 'subjects': out_subj,
           'label_files_fetched': len(fetched), 'fetched_names_distinct': sorted(set(fetched)),
           'ct_files_fetched': len(ct_seen), 'pass_estimate': est, 'http': http_summary(), 'steps': T.steps}
    write_json(out, 'masks.json', res)
    lines.append('MASKS: %d subjects sampled of %d; label files fetched %d; CT files fetched %d'
                 % (len(chosen), n_all, len(fetched), len(ct_seen)))
    lines.append('MASKS: per subject seconds (mean %.1f), bytes (mean %d); pass over all subjects: %.2f h serial, %.2f h at 4 in flight'
                 % (mean_s, mean_b, est['pass_hours_serial'], est['pass_hours_at_4_in_flight']))
    names = sorted(set(fetched))
    for nm in names:
        say('fetched member:', nm)
    ct_hits = [x for x in fetched if is_ct_name(x)]
    say('MASKS CT check: %d member reads, %d distinct names, %d a CT file: %s'
        % (len(fetched), len(names), len(ct_hits), 'PASS' if not ct_hits else 'FAIL'))
    lines.append('MASKS: fetched member names (%d distinct) are listed in run.log; CT check %s'
                 % (len(names), 'PASS' if not ct_hits else 'FAIL'))
    return lines


# ---------------------------------------------------------------- job: others

def zenodo_record(rid):
    st, obj = get_json(ZENODO % rid)
    if st != 200 or obj is None:
        return {'id': rid, 'status': st}
    md = obj.get('metadata') or {}
    files = []
    for f in obj.get('files') or []:
        url = ((f.get('links') or {}).get('self')) or ((f.get('links') or {}).get('download'))
        files.append({'key': f.get('key'), 'bytes': f.get('size'), 'url': url})
    desc = re.sub(r'<[^>]+>', ' ', md.get('description') or '')
    units = sorted(set(m.group(0).lower() for m in re.finditer(r'\b(mm|millimet\w*|micromet\w*|µm|cm)\b', desc, re.I)))
    return {'id': rid, 'status': st, 'title': md.get('title'), 'license': (md.get('license') or {}).get('id'),
            'files': files, 'units_words_in_description': units}


def job_others(work, out):
    T = Timer()
    lines = []
    fetched = []
    bd = T.run('bonedat main record', zenodo_record, BONEDAT_RECORD)
    parts = [T.run('part ' + r, zenodo_record, r) for r in BONEDAT_PARTS]
    part_out = []
    best = None
    for rec in [bd] + parts:
        info = {'id': rec['id'], 'status': rec.get('status'), 'title': rec.get('title'),
                'license': rec.get('license'), 'units_words': rec.get('units_words_in_description', []),
                'files': [{'key': f['key'], 'bytes': f['bytes']} for f in rec.get('files', [])],
                'total_bytes': sum(f['bytes'] or 0 for f in rec.get('files', [])), 'zip_members_surface': {}}
        surf = [f for f in rec.get('files', []) if (f['key'] or '').lower().endswith(SURF_EXT)]
        for f in rec.get('files', []):
            if (f['key'] or '').lower().endswith('.zip') and f['url'] and (f['bytes'] or 0) > 0:
                try:
                    zs = zip_directory(HttpRange(f['url']))
                    sm = [m['name'] for m in zs if m['name'].lower().endswith(SURF_EXT)]
                    info['zip_members_surface'][f['key']] = {'members': len(zs), 'surface_members': len(sm),
                                                             'surface_kinds': sorted(set(os.path.splitext(x)[1].lower() for x in sm))}
                    if sm:
                        surf.append({'key': f['key'], 'url': f['url'], 'bytes': f['bytes'], 'zip_members': sm})
                except ProbeError as e:
                    info['zip_members_surface'][f['key']] = {'error': str(e)[:160]}
        # archives this job does not open (RAR and the like) are listed with the reason, never called empty
        info['not_opened'] = [{'key': f['key'], 'bytes': f['bytes'],
                               'reason': 'archive of a kind this job does not open (no reader here); listed, not read'}
                              for f in rec.get('files', [])
                              if (f['key'] or '').lower().endswith(('.rar', '.7z', '.tar', '.gz'))]
        info['holds_surfaces'] = True if surf else ('not opened' if info['not_opened'] else False)
        part_out.append(info)
        # the smallest record holding surfaces, the main record (15189761) included
        if surf and (best is None or info['total_bytes'] < best[0]['total_bytes']):
            best = (info, rec, surf)
    res = {'bonedat': {'record': BONEDAT_RECORD, 'parts': part_out}}
    chosen = None
    if best is not None:
        info, rec, surf = best
        chosen = {'record': info['id'], 'title': info.get('title'), 'units_words': info['units_words'],
                  'units': ', '.join(info['units_words']) or 'not stated', 'surfaces': []}
        for f in surf:
            if f.get('zip_members'):
                src = HttpRange(f['url'])
                zs = zip_directory(src)
                for m in zs:
                    if not m['name'].lower().endswith(SURF_EXT):
                        continue
                    if m['usize'] > READ_CAP:
                        chosen['surfaces'].append({'file': m['name'], 'error': 'over the 600 MB read limit'})
                        continue
                    try:
                        data = zip_read(src, m)
                        fetched.append(m['name'])
                        fmt = os.path.splitext(m['name'])[1].lower()
                        ms = measure(fmt[1:].upper(), m['name'], data)
                        kind, ids, note = classify(m['name'].rsplit('/', 1)[-1])
                        chosen['surfaces'].append(dict(file=m['name'].rsplit('/', 1)[-1], kind=kind, bone_ids=ids,
                                                       note=note, **{k: v for k, v in ms.items() if k != 'seconds'}))
                    except ProbeError as e:
                        chosen['surfaces'].append({'file': m['name'], 'error': str(e)[:160]})
            else:
                if f['bytes'] and f['bytes'] > READ_CAP:
                    chosen['surfaces'].append({'file': f['key'], 'error': 'over the 600 MB read limit'})
                    continue
                def use(path, size, sha, f=f):
                    with open(path, 'rb') as fh:
                        data = fh.read()
                    return measure(os.path.splitext(f['key'])[1][1:].upper(), f['key'], data)
                try:
                    fetched.append(f['key'])
                    ms = with_download(f['url'], work, READ_CAP, use)
                    kind, ids, note = classify(f['key'])
                    chosen['surfaces'].append(dict(file=f['key'], kind=kind, bone_ids=ids, note=note,
                                                   **{k: v for k, v in ms.items() if k != 'seconds'}))
                except ProbeError as e:
                    chosen['surfaces'].append({'file': f['key'], 'error': str(e)[:160]})
    res['smallest_part_with_surfaces'] = chosen if chosen else 'none of the parts holds surfaces'
    say('BONEDAT: parts listed %d; smallest part with surfaces: %s'
        % (len(part_out), chosen['record'] if chosen else 'none'))
    # figshare: the dry vertebral column ('KA 25')
    st, art = get_json(FIGSHARE_KA25)
    fs = {'article': 11879133, 'status': st}
    if art:
        files = art.get('files') or []
        fs['files'] = [{'name': f.get('name'), 'bytes': f.get('size')} for f in files]
        fs['total_bytes'] = sum(f.get('size') or 0 for f in files)
        fs['by_extension'] = {}
        for f in files:
            e = os.path.splitext(f.get('name') or '')[1].lower()
            fs['by_extension'][e] = fs['by_extension'].get(e, 0) + 1
        fs['units_words'] = sorted(set(m.group(0).lower() for m in re.finditer(
            r'\b(mm|millimet\w*|micromet\w*)\b', re.sub(r'<[^>]+>', ' ', art.get('description') or ''), re.I)))
        fs['license'] = (art.get('license') or {}).get('name')
        objs = [f for f in files if (f.get('name') or '').lower().endswith('.obj')]
        fs['surfaces'] = []
        for f in objs:
            if (f.get('size') or 0) > READ_CAP:
                fs['surfaces'].append({'file': f['name'], 'error': 'over the 600 MB read limit'})
                continue

            def use(path, size, sha, f=f):
                with open(path, 'rb') as fh:
                    data = fh.read()
                return measure('OBJ', f['name'], data)
            try:
                fetched.append(f['name'])
                ms = T.run('figshare ' + f['name'][:20], with_download, f['download_url'], work, READ_CAP, use)
                kind, ids, note = classify(f['name'], 'foot')
                fs['surfaces'].append(dict(file=f['name'], kind=kind, bone_ids=ids, note=note,
                                           **{k: v for k, v in ms.items() if k != 'seconds'}))
            except ProbeError as e:
                fs['surfaces'].append({'file': f['name'], 'error': str(e)[:160]})
    res['figshare_ka25'] = fs
    say('FIGSHARE KA25: files %s; OBJ read %d; total bytes %s' % (len(fs.get('files', [])), len(fs.get('surfaces', [])),
                                                                fs.get('total_bytes')))
    names = sorted(set(fetched))
    for nm in names:
        say('fetched member:', nm)
    ct_hits = [x for x in fetched if is_ct_name(x)]
    say('OTHERS CT check: %d member reads, %d distinct names, %d a CT file: %s'
        % (len(fetched), len(names), len(ct_hits), 'PASS' if not ct_hits else 'FAIL'))
    lines.append('OTHERS: fetched member names (%d distinct) are listed in run.log; CT check %s'
                 % (len(names), 'PASS' if not ct_hits else 'FAIL'))
    res['http'] = http_summary()
    res['steps'] = T.steps
    write_json(out, 'others.json', res)
    lines.append('OTHERS: BoneDat records listed %d; surface-holding %d; archives not opened %d; smallest with surfaces: %s'
                 % (len(part_out), sum(1 for p in part_out if p['holds_surfaces'] is True),
                    sum(len(p['not_opened']) for p in part_out),
                    chosen['record'] if chosen else 'none'))
    lines.append('OTHERS: figshare KA25 files %d, total bytes %s, surfaces read %d'
                 % (len(fs.get('files', [])), fs.get('total_bytes'), len(fs.get('surfaces', []))))
    return lines


# ---------------------------------------------------------------- job: selftest (made-up files, no network)

def _write_label_gz(path, dims):
    """A gzipped NIfTI-1 label of zeros with these dimensions, written in pieces (the test never holds it whole)."""
    hdr = bytearray(348)
    struct.pack_into('<i', hdr, 0, 348)
    struct.pack_into('<h', hdr, 40, 3)
    struct.pack_into('<7h', hdr, 42, dims[0], dims[1], dims[2], 1, 1, 1, 1)
    struct.pack_into('<h', hdr, 70, 2)
    struct.pack_into('<f', hdr, 108, 352.0)
    zero = bytes(16 << 20)
    left = dims[0] * dims[1] * dims[2]
    with gzip.open(path, 'wb', compresslevel=1) as f:
        f.write(bytes(hdr) + b'\x00' * 4)
        while left > 0:
            n = min(len(zero), left)
            f.write(zero[:n])
            left -= n


def _ellipsoid_tris(cx, a=10.0, b=8.0, c=8.0, n=24, m=48):
    """A closed ellipsoid as triangles, for the planted checks only."""
    th = np.linspace(0, np.pi, n)
    ph = np.linspace(0, 2 * np.pi, m, endpoint=False)
    T, Pp = np.meshgrid(th, ph, indexing='ij')
    V = np.stack([cx + a * np.cos(T), b * np.sin(T) * np.cos(Pp), c * np.sin(T) * np.sin(Pp)], axis=-1)
    V1 = np.roll(V, -1, axis=1)
    p00, p01, p10, p11 = V[:-1], V1[:-1], V[1:], V1[1:]
    t1 = np.stack([p00, p10, p11], axis=2)
    t2 = np.stack([p00, p11, p01], axis=2)
    return np.concatenate([t1.reshape(-1, 3, 3), t2.reshape(-1, 3, 3)]).astype(np.float32)


def selftest(work, out):
    results = []

    def case(label, fn, expect):
        tracemalloc.start()
        msg, ok = None, False
        try:
            fn()
        except ProbeError as e:
            msg = str(e)
            ok = expect == 'error'
        except Exception as e:  # anything else is a bug in a guard
            msg = 'UNEXPECTED %s: %s' % (type(e).__name__, str(e)[:120])
        else:
            msg = 'no error raised'
            ok = expect == 'pass'
        peak = tracemalloc.get_traced_memory()[1]
        tracemalloc.stop()
        ok = ok and peak < BUDGET
        results.append({'case': label, 'verdict': 'PASS' if ok else 'FAIL', 'message': msg[:200],
                        'peak_bytes': peak})
        say('SAFE %s %s peak %d bytes: %s' % ('PASS' if ok else 'FAIL', label, peak, msg[:200]))

    # 1. binary STL header that claims 2^31 triangles, with no triangles behind it
    head = b'\x00' * 80 + struct.pack('<I', 2 ** 31)
    case('stl header claims 2^31 faces', lambda: read_stl_bytes(head), 'error')
    # 2. binary STL cut short
    cut = b'\x00' * 80 + struct.pack('<I', 10) + b'\x00' * 150
    case('stl truncated (10 claimed, 3 present)', lambda: read_stl_bytes(cut), 'error')
    # 3. ASCII STL with a facet missing its endfacet
    asc = b'solid t\n facet normal 0 0 1\n outer loop\n vertex 0 0 0\n vertex 1 0 0\n vertex 0 1 0\n endloop\n'
    case('ascii stl with no endfacet', lambda: read_stl_bytes(asc), 'error')
    # 4. NIfTI label with absurd dimensions (made-up 30000 x 30000 x 30000, uint8)
    hdr = bytearray(348)
    struct.pack_into('<i', hdr, 0, 348)
    struct.pack_into('<h', hdr, 40, 3)
    struct.pack_into('<7h', hdr, 42, 30000, 30000, 30000, 1, 1, 1, 1)
    struct.pack_into('<h', hdr, 70, 2)
    struct.pack_into('<f', hdr, 108, 352.0)
    case('label with absurd dimensions', lambda: nifti_header(bytes(hdr)), 'error')
    # 5. NIfTI label with dimensions inside the rule, but a volume over 1 GB
    hdr2 = bytearray(hdr)
    struct.pack_into('<7h', hdr2, 42, 4096, 4096, 4096, 1, 1, 1, 1)
    case('label volume over 1 GB', lambda: nifti_header(bytes(hdr2)), 'error')
    # 6. label that is not NIfTI-1
    hdr3 = bytearray(hdr)
    struct.pack_into('<i', hdr3, 0, 999)
    case('label that is not NIfTI-1', lambda: nifti_header(bytes(hdr3)), 'error')
    # 7. a raw-deflate bomb: 64 MB of zeros that compress to a few KB, limit 1 MB
    co = zlib.compressobj(9, zlib.DEFLATED, -15)
    bomb = co.compress(b'\x00' * (64 << 20)) + co.flush()
    case('deflate bomb past its limit', lambda: inflate_limited(bomb, -15, 1 << 20), 'error')
    # 8. a file with no end-of-central-directory record
    os.makedirs(work, exist_ok=True)
    p = os.path.join(work, 'selftest_nozip.bin')
    with open(p, 'wb') as f:
        f.write(b'\x01' * 4096)
    case('zip with no end-of-central-directory', lambda: zip_directory(LocalRange(p)), 'error')
    # 9. a small real zip, read by range: the directory and one member, bytes equal
    import gzip
    payload = gzip.compress(b'\x01' * 100)
    zp = os.path.join(work, 'selftest.zip')
    with zipfile.ZipFile(zp, 'w', compression=zipfile.ZIP_DEFLATED) as z:
        z.writestr('s0001/segmentations/liver.nii.gz', payload)

    def zip_ok():
        src = LocalRange(zp)
        ms = zip_directory(src)
        if len(ms) != 1:
            raise ProbeError('directory holds %d entries' % len(ms))
        if zip_read(src, ms[0]) != payload:
            raise ProbeError('member bytes differ from the original')
    case('zip directory and one member by range', zip_ok, 'pass')
    # 9b. a zip member whose directory claims 1.2 GB compressed for 10 bytes of output: refused before any read
    #     (the file is sparse, so no disk is used)
    big = os.path.join(work, 'selftest_big.bin')
    with open(big, 'wb') as f:
        f.truncate(1258291200 + 4096)
    claimed = {'name': 's0002/segmentations/claimed.nii.gz', 'method': 8, 'csize': 1258291200, 'usize': 10, 'lho': 0}
    case('zip member claims 1.2 GB compressed', lambda: zip_read(LocalRange(big), claimed), 'error')
    os.remove(big)
    # 9c. a label gzip cut inside its eight-byte trailer: the volume is whole, the stream is not
    hdr4 = bytearray(348)
    struct.pack_into('<i', hdr4, 0, 348)
    struct.pack_into('<h', hdr4, 40, 3)
    struct.pack_into('<7h', hdr4, 42, 4, 4, 4, 1, 1, 1, 1)
    struct.pack_into('<h', hdr4, 70, 2)
    struct.pack_into('<f', hdr4, 108, 352.0)
    label_body = bytes(hdr4) + b'\x00' * 4 + bytes(1 if i % 3 == 0 else 0 for i in range(64))
    label_gz = gzip.compress(label_body)
    case('label gzip cut inside its trailer', lambda: label_stats(label_gz[:-5]), 'error')

    # the intact label passes the new check: it must read as 22 voxels (every third of 64) with no error
    def label_pass():
        st = label_stats(label_gz)
        if st['voxels'] != 22:
            raise ProbeError('intact label read as %d voxels, expected 22' % st['voxels'])
    case('label gzip whole (control)', label_pass, 'pass')
    # 10. redirect to plain http is refused
    req = urllib.request.Request('https://example.invalid/a')
    case('redirect to http refused',
         lambda: _HttpsOnly().redirect_request(req, None, 302, 'Found', {}, 'http://example.invalid/b'), 'error')
    # 11. a download folder is new and empty each time
    d1, d2 = new_raw_dir(work), new_raw_dir(work)
    ok_dirs = d1 != d2 and os.path.isdir(d1) and not os.listdir(d1) and d1.startswith(os.path.join(work, 'raw'))
    results.append({'case': 'download folders new, empty, under raw', 'verdict': 'PASS' if ok_dirs else 'FAIL'})
    say('SAFE %s download folders new, empty, under raw' % ('PASS' if ok_dirs else 'FAIL'))
    shutil.rmtree(os.path.join(work, 'raw'), ignore_errors=True)
    # 12. a non-https address is refused before any request
    case('non-https address refused', lambda: _need_https('http://example.invalid/x'), 'error')
    # 13. (a) a label claiming 900 MB, cut inside its gzip trailer: refused, and the volume is never held whole
    lab900 = os.path.join(work, 'selftest_label_900.nii.gz')
    _write_label_gz(lab900, (1000, 900, 1000))
    with open(lab900, 'rb') as f:
        cut900 = f.read()[:-5]
    os.remove(lab900)
    case('label claiming 900 MB, cut inside its trailer', lambda: label_stats(cut900), 'error')
    # 14. (b) a whole label claiming 384 MB of zeros: read in pieces, peak under 1 GB, no error
    lab384 = os.path.join(work, 'selftest_label_384.nii.gz')
    _write_label_gz(lab384, (800, 800, 600))
    with open(lab384, 'rb') as f:
        whole384 = f.read()
    os.remove(lab384)

    def label384():
        st = label_stats(whole384)
        if st['voxels'] != 0:
            raise ProbeError('zero label read as %d voxels' % st['voxels'])
    case('label claiming 384 MB of zeros, whole', label384, 'pass')
    # 15. (c) ASCII VTK with 10,000,000 POLYGONS tokens (20 MB of text): read in pieces, peak under 1 GB
    ncell = 2500000
    vtk_ok = (b'# vtk DataFile Version 3.0\nt\nASCII\nDATASET POLYDATA\nPOINTS 3 float\n0 0 0 1 0 0 0 1 0\n'
              + b'POLYGONS %d %d\n' % (ncell, 4 * ncell) + b'3 0 1 2 ' * ncell + b'\n')
    case('ascii vtk, 10,000,000 polygon tokens', lambda: read_vtk(vtk_ok), 'pass')
    vtk_count = vtk_ok.replace(b'POLYGONS %d' % ncell, b'POLYGONS 1', 1)
    case('ascii vtk, header cell count wrong', lambda: read_vtk(vtk_count), 'error')
    vtk_cut = vtk_ok[:len(vtk_ok) // 2]
    case('ascii vtk, cut in half', lambda: read_vtk(vtk_cut), 'error')
    # 16. (d) text where a number is read: a ProbeError with its reason, never a ValueError
    bad_stl = (b'solid t\n facet normal 0 0 1\n outer loop\n vertex a b c\n vertex 1 0 0\n'
               b' vertex 0 1 0\n endloop\n endfacet\nendsolid t\n')
    case('ascii stl, vertex that is not a number', lambda: read_stl_bytes(bad_stl), 'error')
    case('obj, vertex that is not a number', lambda: read_obj_bytes(b'v a b c\nv 1 0 0\nv 0 1 0\nf 1 2 3\n'), 'error')
    case('obj, face index that is not a number', lambda: read_obj_bytes(b'v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 x 3\n'), 'error')
    bad_ply = (b'ply\nformat ascii 1.0\nelement vertex 3\nproperty float x\nproperty float y\nproperty float z\n'
               b'element face 1\nproperty list uchar int vertex_indices\nend_header\na b c\n1 0 0\n0 1 0\n3 0 1 2\n')
    case('ply ascii, vertex that is not a number', lambda: read_ply_bytes(bad_ply), 'error')
    # 17. (e) a binary STL with no triangles, measured end to end: a ProbeError, not a crash in x_halves
    zero_stl = b'\x00' * 80 + struct.pack('<I', 0)
    case('binary stl with zero triangles, measured', lambda: measure('STL', 'zero.stl', zero_stl), 'error')

    # 18. planted: one unsided ellipsoid gives side unknown; two pieces, one on each side, give both ids
    def planted_one():
        kind, ids, note = name_and_pieces('HUMERUS.stl', None, piece_sides(_ellipsoid_tris(0.0, a=40.0)))
        if ids or note != 'side unknown':
            raise ProbeError('planted single ellipsoid gave %s (%s)' % (ids, note))
    case('planted: one unsided ellipsoid is side unknown', planted_one, 'pass')

    def planted_two():
        tr = np.concatenate([_ellipsoid_tris(-30.0), _ellipsoid_tris(30.0)])
        kind, ids, note = name_and_pieces('MAXILLA.stl', None, piece_sides(tr))
        if sorted(ids) != ['maxilla_l', 'maxilla_r']:
            raise ProbeError('two pieces, one each side, gave %s (%s)' % (ids, note))
    case('planted: two pieces, one each side, give both ids', planted_two, 'pass')
    write_json(out, 'selftest.json', results)
    return ['SAFE: %d cases, %d PASS' % (len(results), sum(1 for r in results if r['verdict'] == 'PASS'))]


# ---------------------------------------------------------------- main

def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('job', choices=['nih', 'archive', 'masks', 'others', 'selftest'])
    ap.add_argument('--work', default=os.environ.get('SCRATCH_OUT') or os.path.join(os.getcwd(), 'work'))
    ap.add_argument('--out', default=os.environ.get('OUT') or os.path.join(os.getcwd(), 'out'))
    a = ap.parse_args(argv)
    os.makedirs(a.work, exist_ok=True)
    os.makedirs(a.out, exist_ok=True)
    t0 = time.time()
    fn = {'nih': job_nih, 'archive': job_archive, 'masks': job_masks, 'others': job_others,
          'selftest': selftest}[a.job]
    say('job', a.job, 'started; numpy', np.__version__)
    lines = fn(a.work, a.out)
    timing = {'job': a.job, 'seconds': round(time.time() - t0, 1), 'http': http_summary()}
    try:
        import resource
        timing['peak_rss_mb'] = round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024, 1)
    except ImportError:
        pass
    finish(a.work, a.out, lines or [a.job + ': no summary'], timing)
    return 0


if __name__ == '__main__':
    sys.exit(main())
