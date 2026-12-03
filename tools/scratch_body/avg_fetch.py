#!/usr/bin/env python3
"""avg_fetch.py: fetch the admitted sources of the average, and read their files (CONSENSUS.md 2.3, 13.1).

  fetch(id, work, rows=None, names=None) -> [local path, ...]   files land in <work>/raw/<id>/, a fresh folder
  read_surface(path, kind=None) -> [(name, points, faces), ...]
      points float32 (n, 3) in the file's own units; faces int32 (m, 3) or None

Fetching. A row comes from `rows` (a dict of id -> row, as avg_ledger.json holds them) or, when `rows`
is None, from avg_ledger.row(id). Only status "admitted" is fetched; "probe" is fetched only with
allow_probe=True (a probe job). "held", "refused" and unknown ids are refused. Every address must be
https. An http address is allowed only to a loopback host and only with allow_loopback=True (the local
tests use it). Redirects are followed one hop at a time and every hop is checked the same way, so a
redirect to a non-https address is refused before anything is requested from it.

Each row has a byte limit (row "max_bytes", else 1 GB): everything it transfers, the archive's
directory included, counts against it. A sha256 in the row is checked and printed as "sha ok <id>";
a member's CRC is always checked. A zip member is read by its exact name from the central
directory, over HTTP range requests: the end of the archive (plus the zip64 record when present),
the directory, then the member's own bytes. Nothing is extracted. A member name that would leave
the folder (a "..", an absolute path, a backslash, a drive letter or an empty part) is refused.

A row measured as many files (a record, or an archive read member by member) carries their list in
fetch.files: name, address, bytes, sha256 and, for an archive's file, its member. Such a row is fetched
by that list, all of it or the files named in `names`, and only when it is admitted. The list must give
the row's own sha256 (the sha256 of its manifest), each file is checked against its own sha256 and bytes, and
all the files share the row's byte limit. An archive's size is asked past its end, so no byte of a member that
is not asked for is requested outside the directory reads at the archive's end. A refusal or a read error
says how many bytes had been transferred (its `transferred`).

Reading. read_surface() reads: STL (ascii and binary), OBJ, PLY (ascii and binary), Open Inventor
ascii (.iv), MATLAB .mat (v5 through scipy, v7.3 through h5py) and the spherical-harmonic coefficient
table (.xls through xlrd, one surface per row). Each reader compares the counts a file claims with the
bytes the file holds before it allocates, and refuses an output above 1 GB. Units and positions are
not changed. Nothing here prints a coordinate or a header.

Libraries: numpy and scipy (requirements.txt). xlrd and h5py are imported only inside the reader that
needs them (requirements-fetch.txt).

  python3 avg_fetch.py fetch --rows rows.json --work <dir> --ids id1,id2 [--allow-probe]
  python3 avg_fetch.py read <file> [--kind stl|obj|ply|iv|mat|sh]
"""
import argparse, hashlib, json, math, os, re, shutil, struct, sys, zlib, urllib.error, urllib.parse, urllib.request

import numpy as np
from scipy.special import lpmv

HERE = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.realpath(os.path.join(HERE, "..", ".."))

BUDGET = 1 << 30            # a reader's file bytes plus its arrays: at most 1 GB
ROW_LIMIT = 1 << 30         # a row's transfers when the row names no max_bytes
MAX_DIRECTORY = 64 << 20    # a zip directory larger than this is refused
MAX_MEMBER = 512 << 20      # a member is held in memory, so it is limited
TIMEOUT = 120               # seconds per request
MAX_HOPS = 5
UA = "avg-fetch/1.0"
ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,80}$")
OUT_RE = re.compile(r"[^A-Za-z0-9._+-]")
LOOPBACK = ("127.0.0.1", "localhost")
REDIRECTS = (301, 302, 303, 307, 308)


class FetchRefused(RuntimeError):
    """A fetch that the rules do not allow, or that the server did not answer as asked."""
    transferred = 0     # bytes moved before the refusal; fetch() sets it once a transfer has begun


class ReadError(ValueError):
    """A file that cannot be read: truncated, malformed, or larger than the reader allows."""
    transferred = 0     # as FetchRefused: a failed fetch still spent these bytes of the site's and the runner's


# ---------------------------------------------------------------- rows and folders

def _ledger_row(id):
    if HERE not in sys.path:
        sys.path.insert(0, HERE)
    try:
        import avg_ledger
    except ImportError:
        raise FetchRefused("no rows were given and avg_ledger is absent")
    try:
        return avg_ledger.row(id)
    except Exception:
        raise FetchRefused("unknown id")


def _lookup(id, rows, allow_probe):
    """The row of an id that may be fetched; anything else is refused."""
    if not isinstance(id, str) or not ID_RE.match(id):
        raise FetchRefused("bad id")
    row = _ledger_row(id) if rows is None else rows.get(id)
    if not isinstance(row, dict):
        raise FetchRefused("unknown id")
    status = row.get("status")
    if status == "admitted" or (status == "probe" and allow_probe):
        return row
    if status in ("held", "refused"):
        raise FetchRefused("row is %s; never fetched" % status)
    raise FetchRefused("row status is not fetchable")


def _protected_roots():
    roots = [REPO_ROOT]
    src = os.environ.get("SRC")
    if src:
        roots.append(os.path.realpath(src))
    return roots


def _fresh_dest(work, id):
    """<work>/raw/<id>, created now; refused if it is inside the repository or $SRC, or already exists.

    <work>/raw may already be a symlink (or hold one), so it is resolved with realpath before the
    protected-root comparison, not after. Nothing is created until both paths have passed."""
    raw = os.path.realpath(os.path.join(os.path.realpath(work), "raw"))
    dest = os.path.join(raw, id)
    for root in _protected_roots():
        for p in (raw, dest):
            if p == root or p.startswith(root + os.sep):
                raise FetchRefused("destination is inside the repository or $SRC; refused")
    os.makedirs(raw, exist_ok=True)
    try:
        os.mkdir(dest)
    except FileExistsError:
        raise FetchRefused("destination is not a fresh folder")
    return dest


def _out_name(name):
    base = name.split("/")[-1]
    out = OUT_RE.sub("_", base)[:120] or "file"
    return "_" + out if out.startswith(".") else out


def _write_new(dest, name, data):
    path = os.path.join(dest, name)
    with open(path, "xb") as f:
        f.write(data)
    return path


def _check_sha(id, row, digest):
    expected = row.get("sha256")
    if expected:
        if str(expected).lower() != digest:
            raise FetchRefused("sha256 does not match the row")
        print("sha ok " + id)
    else:
        print("sha256 %s %s (the row names none)" % (digest, id))


# ---------------------------------------------------------------- HTTP, https only

class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None   # redirects are followed by _request, one checked hop at a time

    def http_error_302(self, req, fp, code, msg, headers):
        # The base handler parses the Location before it asks redirect_request, so a Location such as 'https://['
        # escaped as a ValueError; the answer goes on as an HTTPError and _request reads the Location itself.
        return None

    http_error_301 = http_error_303 = http_error_307 = http_error_308 = http_error_302


_OPENER = urllib.request.build_opener(_NoRedirect)


def _check_address(url, allow_loopback):
    # An address the parser cannot read (an unclosed '[', a bad port, bytes that are not ASCII, a value that is
    # not text), or whose host cannot be read, is a refusal like any other, so a caller that catches refusals
    # never meets a bare ValueError from a ledger row's text.
    try:
        p = urllib.parse.urlsplit(url)
        host = p.hostname or ""
        p.port
    except Exception:
        raise FetchRefused("address does not parse")
    if p.username or p.password:
        raise FetchRefused("an address that carries credentials is refused")
    if p.scheme == "https" and host:
        return
    if p.scheme == "http" and allow_loopback and host in LOOPBACK:
        return
    raise FetchRefused("address is not https")


def _request(url, headers, allow_loopback, keep=()):
    """GET url (with optional headers); returns (response, final url). Redirects only to https. An error answer
    whose status is in `keep` is returned as the response (its status, headers and close() work alike)."""
    cur = url
    for hop in range(MAX_HOPS + 1):
        try:
            _check_address(cur, allow_loopback)
        except FetchRefused:
            if hop:
                raise FetchRefused("redirect to a non-https address refused")
            raise
        h = {"User-Agent": UA}
        h.update(headers or {})
        try:
            return _OPENER.open(urllib.request.Request(cur, headers=h), timeout=TIMEOUT), cur
        except urllib.error.HTTPError as e:
            if e.code in keep:
                return e, cur
            if e.code in REDIRECTS:
                loc = e.headers.get("Location")
                e.close()
                if not loc:
                    raise FetchRefused("redirect without a location")
                try:
                    cur = urllib.parse.urljoin(cur, loc)
                except ValueError:      # a Location such as 'https://[' is the server's text: a refusal, not a crash
                    raise FetchRefused("redirect to an address that does not parse")
                continue
            code = e.code
            e.close()
            raise FetchRefused("HTTP %d" % code)
    raise FetchRefused("too many redirects")


class _Budget:
    """Bytes transferred for one row; a take beyond the limit is refused."""

    def __init__(self, limit):
        self.limit = int(limit)
        self.used = 0

    def take(self, n):
        if n < 0 or self.used + n > self.limit:
            raise FetchRefused("byte limit of this row reached (%d bytes)" % self.limit)
        self.used += n


PAST_END = 1 << 46     # a byte offset past the end of any archive read here (64 TiB)


class _RangeFile:
    """A read-only file over HTTP byte ranges (the signed address is resolved once).

    The size is asked with byte 0, or, with past_end=True (a row fetched by its list), with a range past the end,
    because byte 0 is the first member's local header and that member may be one the list does not ask for."""

    def __init__(self, url, budget, allow_loopback, past_end=False):
        self.budget = budget
        self.allow = allow_loopback
        if past_end:
            self.size, self.url = self._size_past_end(url)
            self.pos = 0
            return
        resp, final = _request(url, {"Range": "bytes=0-0"}, allow_loopback)
        try:
            if resp.status != 206:
                raise FetchRefused("server does not answer byte ranges")
            m = re.match(r"bytes 0-0/(\d+)$", resp.headers.get("Content-Range", ""))
            if not m:
                raise FetchRefused("no total size in the range answer")
            self.size = int(m.group(1))
            resp.read(1)
        finally:
            resp.close()
        budget.take(1)
        self.url = final
        self.pos = 0

    def _size_past_end(self, url):
        """(size, final url) without asking for a byte of the archive: a range past its end is answered 416 with
        'bytes */<size>' (RFC 9110 15.5.17), or by a server that clamps it with an empty 206 that still names the
        size. A 416 that names no size is followed by the archive's last byte (bytes=-1), which lies in the end
        record the directory reads read anyway. A 200 is a server that ignores ranges, refused as with byte 0."""
        resp, final = _request(url, {"Range": "bytes=%d-%d" % (PAST_END, PAST_END)}, self.allow, keep=(416,))
        try:
            if resp.status not in (206, 416):
                raise FetchRefused("server does not answer byte ranges")
            m = re.match(r"bytes (?:\*|\d+-\d+)/(\d+)$", resp.headers.get("Content-Range", ""))
            data = resp.read(1) if resp.status == 206 else b""
        finally:
            resp.close()
        self.budget.take(len(data))
        if m:
            if data or int(m.group(1)) > PAST_END:
                raise FetchRefused("a range past the archive's end was answered with its bytes")
            return int(m.group(1)), final
        resp, final = _request(final, {"Range": "bytes=-1"}, self.allow)
        try:
            if resp.status != 206:
                raise FetchRefused("server does not answer byte ranges")
            m = re.match(r"bytes (\d+)-(\d+)/(\d+)$", resp.headers.get("Content-Range", ""))
            if not m or not int(m.group(1)) == int(m.group(2)) == int(m.group(3)) - 1:
                raise FetchRefused("no total size in the range answer")
            data = resp.read(2)
        finally:
            resp.close()
        self.budget.take(len(data))
        if len(data) != 1:
            raise FetchRefused("short range answer")
        return int(m.group(3)), final

    def seek(self, pos, whence=0):
        self.pos = pos if whence == 0 else (self.pos + pos if whence == 1 else self.size + pos)

    def read(self, n):
        n = min(n, self.size - self.pos)
        if n <= 0:
            return b""
        self.budget.take(n)
        resp, _ = _request(self.url, {"Range": "bytes=%d-%d" % (self.pos, self.pos + n - 1)}, self.allow)
        try:
            if resp.status != 206:
                raise FetchRefused("server did not answer the range (HTTP %d)" % resp.status)
            m = re.match(r"bytes (\d+)-(\d+)/", resp.headers.get("Content-Range", ""))
            if not m or int(m.group(1)) != self.pos or int(m.group(2)) != self.pos + n - 1:
                raise FetchRefused("range answer does not match the request")
            data = resp.read(n + 1)
        finally:
            resp.close()
        if len(data) != n:
            raise FetchRefused("short range answer")
        self.pos += n
        return data


# ---------------------------------------------------------------- zip directory and members

def _zip64_extra(extra, usz, csz, lho):
    p = 0
    while p + 4 <= len(extra):
        hid, dsz = struct.unpack_from("<HH", extra, p)
        if hid == 1:
            body, q = extra[p + 4:p + 4 + dsz], 0
            if usz == 0xFFFFFFFF:
                usz = struct.unpack_from("<Q", body, q)[0]
                q += 8
            if csz == 0xFFFFFFFF:
                csz = struct.unpack_from("<Q", body, q)[0]
                q += 8
            if lho == 0xFFFFFFFF:
                lho = struct.unpack_from("<Q", body, q)[0]
            return usz, csz, lho
        p += 4 + dsz
    raise ReadError("zip64 field missing")


def _zip_directory(rf):
    """{member name: {method, csize, usize, crc, lho}} from the central directory of an archive."""
    size = rf.size
    tail_len = min(size, 65536 + 22 + 20 + 56)
    rf.seek(size - tail_len)
    tail = rf.read(tail_len)
    i = tail.rfind(b"PK\x05\x06")
    if i < 0 or i + 22 > len(tail):
        raise ReadError("no end-of-directory record")
    _, _, _, _, n_total, cd_size, cd_off, _ = struct.unpack("<4sHHHHIIH", tail[i:i + 22])
    if cd_size == 0xFFFFFFFF or cd_off == 0xFFFFFFFF or n_total == 0xFFFF:
        loc = i - 20
        if loc < 0 or tail[loc:loc + 4] != b"PK\x06\x07":
            raise ReadError("zip64 locator missing")
        (z_off,) = struct.unpack("<Q", tail[loc + 8:loc + 16])
        rf.seek(z_off)
        rec = rf.read(56)
        if len(rec) < 56 or rec[:4] != b"PK\x06\x06":
            raise ReadError("zip64 record missing")
        n_total, cd_size, cd_off = struct.unpack("<QQQ", rec[32:56])
    if cd_size > MAX_DIRECTORY or cd_off + cd_size > size:
        raise ReadError("central directory is outside the file or too large")
    rf.seek(cd_off)
    cd = rf.read(cd_size)
    if len(cd) != cd_size:
        raise ReadError("central directory is truncated")
    entries, p = {}, 0
    try:
        while p + 46 <= len(cd) and cd[p:p + 4] == b"PK\x01\x02":
            method = struct.unpack_from("<H", cd, p + 10)[0]
            flags = struct.unpack_from("<H", cd, p + 8)[0]
            crc, csz, usz = struct.unpack_from("<III", cd, p + 16)
            nl, el, cl = struct.unpack_from("<HHH", cd, p + 28)
            lho = struct.unpack_from("<I", cd, p + 42)[0]
            name_b = cd[p + 46:p + 46 + nl]
            if usz == 0xFFFFFFFF or csz == 0xFFFFFFFF or lho == 0xFFFFFFFF:
                usz, csz, lho = _zip64_extra(cd[p + 46 + nl:p + 46 + nl + el], usz, csz, lho)
            try:
                name = name_b.decode("utf-8" if flags & 0x800 else "cp437")
            except UnicodeDecodeError:
                raise ReadError("member name is not decodable")
            if name in entries:
                raise ReadError("two members share a name")
            entries[name] = {"method": method, "csize": csz, "usize": usz, "crc": crc, "lho": lho}
            p += 46 + nl + el + cl
    except struct.error:
        raise ReadError("central directory is malformed")
    if not entries:
        raise ReadError("archive has no members")
    return entries


def _member_ok(name):
    """A member name that stays inside the folder: no '..', '.', empty part, absolute path or backslash."""
    if not isinstance(name, str) or not (0 < len(name) <= 1024):
        return False
    if any(c in name for c in "\\:\x00") or name.startswith("/"):
        return False
    return all(part not in ("", ".", "..") for part in name.split("/"))


def _read_member(rf, ent):
    if ent["usize"] > MAX_MEMBER or ent["csize"] > MAX_MEMBER:
        raise FetchRefused("member is larger than 512 MB; it is not held in memory")
    rf.seek(ent["lho"])
    lh = rf.read(30)
    if len(lh) < 30 or lh[:4] != b"PK\x03\x04":
        raise ReadError("local header is missing")
    nl, el = struct.unpack("<HH", lh[26:30])
    rf.seek(ent["lho"] + 30 + nl + el)
    raw = rf.read(ent["csize"])
    if len(raw) != ent["csize"]:
        raise ReadError("member data is truncated")
    if ent["method"] == 0:
        data = raw
    elif ent["method"] == 8:
        try:
            data = zlib.decompressobj(-15).decompress(raw, ent["usize"] + 1)
        except zlib.error:
            raise ReadError("member data does not inflate")
    else:
        raise FetchRefused("member compression method %d is not read" % ent["method"])
    if len(data) != ent["usize"]:
        raise ReadError("member size does not match its directory entry")
    if zlib.crc32(data) & 0xFFFFFFFF != ent["crc"]:
        raise ReadError("member CRC does not match")
    return data


# ---------------------------------------------------------------- fetch kinds

def _fetch_file(id, row, f, dest, budget, allow_loopback):
    addr = f.get("url")
    if not addr:
        raise FetchRefused("row names no file address")
    name = _out_name(f.get("filename") or urllib.parse.urlsplit(addr).path.split("/")[-1] or id)
    resp, _ = _request(addr, None, allow_loopback)
    try:
        if resp.status != 200:
            raise FetchRefused("HTTP %d" % resp.status)
        clen = resp.headers.get("Content-Length")
        if clen is not None and int(clen) > budget.limit:
            raise FetchRefused("file is larger than the row's byte limit")
        h = hashlib.sha256()
        part = os.path.join(dest, name + ".part")
        n = 0
        with open(part, "xb") as out:
            while True:
                chunk = resp.read(1 << 20)
                if not chunk:
                    break
                budget.take(len(chunk))
                h.update(chunk)
                out.write(chunk)
                n += len(chunk)
        if clen is not None and int(clen) != n:
            raise ReadError("file ended early")
    finally:
        resp.close()
    _check_sha(id, row, h.hexdigest())
    final = os.path.join(dest, name)
    os.replace(part, final)
    print("fetched %s bytes=%d transferred=%d" % (id, n, budget.used))
    return [final]


def _fetch_byte_range(id, row, f, dest, budget, allow_loopback):
    addr = f.get("url")
    start, end = int(f.get("start", -1)), int(f.get("end", -1))
    if not addr or start < 0 or end < start:
        raise FetchRefused("byte range needs a url and start <= end")
    n = end - start + 1
    budget.take(n)
    resp, _ = _request(addr, {"Range": "bytes=%d-%d" % (start, end)}, allow_loopback)
    try:
        if resp.status != 206:
            raise FetchRefused("server did not answer the range (HTTP %d)" % resp.status)
        m = re.match(r"bytes (\d+)-(\d+)/", resp.headers.get("Content-Range", ""))
        if not m or int(m.group(1)) != start or int(m.group(2)) != end:
            raise FetchRefused("range answer does not match the request")
        data = resp.read(n + 1)
    finally:
        resp.close()
    if len(data) != n:
        raise ReadError("byte range is short")
    _check_sha(id, row, hashlib.sha256(data).hexdigest())
    name = _out_name(f.get("filename") or "bytes_%d_%d.bin" % (start, end))
    path = _write_new(dest, name, data)
    print("fetched %s bytes=%d transferred=%d" % (id, n, budget.used))
    return [path]


RECORD_MAX = 1 << 20   # a Dataverse record (its file list) is read whole; larger is refused


def _archive_address(f, budget, allow_loopback):
    """The archive's address: fetch.archive, or for a Dataverse record (fetch.record and fetch.file, the
    file's name in the record) the record's own address for that file's id. The record is read once."""
    if f.get("archive"):
        return f["archive"]
    if not (f.get("record") and f.get("file")):
        return None
    resp, _ = _request(f["record"], None, allow_loopback)
    try:
        if resp.status != 200:
            raise FetchRefused("the record answers HTTP %d" % resp.status)
        data = resp.read(RECORD_MAX + 1)
    finally:
        resp.close()
    budget.take(len(data))
    if len(data) > RECORD_MAX:
        raise ReadError("the record is larger than 1 MB")
    try:
        rec = json.loads(data.decode("utf-8"))
        files = rec["data"]["latestVersion"]["files"]
    except (ValueError, KeyError, TypeError):
        raise ReadError("the record is not a Dataverse dataset")
    hits = [x["dataFile"] for x in files if (x.get("dataFile") or {}).get("filename") == f["file"]]
    if len(hits) != 1:
        raise FetchRefused("the record does not name this file exactly once")
    parts = urllib.parse.urlsplit(f["record"])
    return "%s://%s/api/access/datafile/%d" % (parts.scheme, parts.netloc, int(hits[0]["id"]))


def _fetch_member(id, row, f, dest, budget, rows, allow_probe, allow_loopback, past_end=False):
    member = f.get("member")
    if not member:
        raise FetchRefused("row names no member")
    if not _member_ok(member):
        raise FetchRefused("member name would leave the folder; refused")
    addr = _archive_address(f, budget, allow_loopback)
    parent = row.get("member_of")
    if parent:
        prow = _lookup(parent, rows, allow_probe)
        pf = prow.get("fetch") or {}
        if pf.get("kind") != "zip":
            raise FetchRefused("parent row is not a zip archive")
        addr = addr or _archive_address(pf, budget, allow_loopback)
    if not addr:
        raise FetchRefused("no archive address for this member")
    rf = _RangeFile(addr, budget, allow_loopback, past_end)
    entries = _zip_directory(rf)
    ent = entries.get(member)
    if ent is None:
        raise FetchRefused("member is not in the archive")
    data = _read_member(rf, ent)
    _check_sha(id, row, hashlib.sha256(data).hexdigest())
    path = _write_new(dest, _out_name(member), data)
    print("fetched %s member_bytes=%d transferred=%d archive_bytes=%d"
          % (id, len(data), budget.used, rf.size))
    return [path]


# ---------------------------------------------------------------- a row with a list of files

SHA_RE = re.compile(r"[0-9a-f]{64}")


def _utf8_ok(s):
    """A str UTF-8 can write: a lone surrogate (JSON's \\ud800 reads into one) is refused, never encoded."""
    if not isinstance(s, str):
        return False
    try:
        s.encode("utf-8")
    except UnicodeEncodeError:
        return False
    return True


def _manifest_sha256(files):
    """The sha256 standing for a list of files, as the probe and the ledger compute it: one line
    'member or name<TAB>bytes<TAB>sha256' per file, sorted by (name, member or ''), as UTF-8."""
    lines = ["%s\t%d\t%s\n" % (e.get("member") or e["name"], e["bytes"], e["sha256"])
             for e in sorted(files, key=lambda e: (e["name"], e.get("member") or ""))]
    return hashlib.sha256("".join(lines).encode("utf-8")).hexdigest()


def _listed(row, files, names, limit, allow_loopback):
    """The entries of a row's file list to fetch, in list order. Every test is made here, before a folder
    exists and before any request, so a list that is wrong in any place costs the site nothing."""
    if row.get("status") != "admitted":
        raise FetchRefused("a row with a file list is fetched only when it is admitted")
    if not isinstance(files, list) or not files:
        raise FetchRefused("the row's file list is not a non-empty list")
    for n, e in enumerate(files):
        at = "listed file %d: " % n
        if not isinstance(e, dict):
            raise FetchRefused(at + "not a mapping")
        name, addr, b, sha = e.get("name"), e.get("address"), e.get("bytes"), e.get("sha256")
        if not isinstance(name, str) or not name or not _utf8_ok(name):
            raise FetchRefused(at + "name is not a non-empty string UTF-8 can write")
        if not _utf8_ok(addr):
            raise FetchRefused(at + "address is not a string UTF-8 can write")
        _check_address(addr, allow_loopback)    # every listed address, chosen or not: the list is refused whole
        if not isinstance(b, int) or isinstance(b, bool) or b < 0:
            raise FetchRefused(at + "bytes is not a non-negative integer")
        if not isinstance(sha, str) or SHA_RE.fullmatch(sha) is None:
            raise FetchRefused(at + "sha256 is not 64 lowercase hex characters")
        if "member" in e and not (_member_ok(e["member"]) and _utf8_ok(e["member"])):
            raise FetchRefused(at + "member name would leave the folder; refused")
    # the list is trusted only as far as the row's sha256 reaches: a file added, dropped or edited changes it
    if _manifest_sha256(files) != str(row.get("sha256") or "").lower():
        raise FetchRefused("the file list does not give the row's sha256")
    if names is None:
        chosen = list(files)
    else:
        # a str is a sequence of its letters and a set has no order, so only a list or a tuple is read as names
        if not isinstance(names, (list, tuple)) or not names or not all(isinstance(x, str) for x in names):
            raise FetchRefused("names is not a non-empty list of file names")
        have = {e["name"] for e in files}
        for x in names:
            if x not in have:
                raise FetchRefused("a named file is not in the row's list")
        want = set(names)
        chosen = [e for e in files if e["name"] in want]
    local = [_out_name(e["member"] if "member" in e else e["name"]) for e in chosen]
    if len(set(local)) != len(local):
        raise FetchRefused("two listed files would be written under one local name")
    if any(x.endswith(".part") for x in local):
        raise FetchRefused("a listed file's local name ends in .part, the name of an unfinished download")
    if sum(e["bytes"] for e in chosen) > limit:
        raise FetchRefused("the listed files are larger than the row's byte limit")
    return chosen


def _fetch_listed(id, chosen, dest, budget, rows, allow_probe, allow_loopback):
    """Fetch the chosen entries with the paths single-file rows use, each entry's own sha256 standing where the
    row's would: an archive's file by its member over byte ranges, any other whole from its address."""
    paths = []
    for e in chosen:
        own = {"sha256": e["sha256"]}
        if "member" in e:
            # the size is asked past the archive's end: its byte 0 belongs to a member the list may not ask for
            got = _fetch_member(id, own, {"archive": e["address"], "member": e["member"]}, dest, budget,
                                rows, allow_probe, allow_loopback, past_end=True)
        else:
            got = _fetch_file(id, own, {"url": e["address"], "filename": e["name"]}, dest, budget,
                              allow_loopback)
        # the sha256 has matched, so a count that differs is a list the probe did not measure: refused, not returned
        if os.path.getsize(got[0]) != e["bytes"]:
            raise FetchRefused("a fetched file does not hold its listed number of bytes")
        paths += got
    return paths


def fetch(id, work=None, rows=None, allow_probe=False, allow_loopback=False, names=None):
    """Fetch one row into <work>/raw/<id>/ and return the local paths. Refusals raise FetchRefused.

    A row whose fetch holds a list of files is fetched by that list (all of it, or the files in `names`, in
    list order); `names` is refused for any other row."""
    work = work or os.environ.get("SCRATCH_OUT")
    if not work:
        raise FetchRefused("no work folder (pass work or set SCRATCH_OUT)")
    row = _lookup(id, rows, allow_probe)
    f = row.get("fetch") or {}
    by_list = isinstance(f, dict) and "files" in f
    if names is not None and not by_list:
        raise FetchRefused("names were given for a row that has no file list")
    kind = f.get("kind", "file")
    limit = int(row.get("max_bytes", ROW_LIMIT))
    if limit <= 0:
        raise FetchRefused("row byte limit is not positive")
    if by_list:
        chosen = _listed(row, f["files"], names, limit, allow_loopback)
    elif kind not in ("file", "byte_range", "zip_member"):
        raise FetchRefused("fetch kind is not supported")
    dest = _fresh_dest(work, id)
    budget = _Budget(limit)
    try:
        if by_list:
            return _fetch_listed(id, chosen, dest, budget, rows, allow_probe, allow_loopback)
        if kind == "file":
            return _fetch_file(id, row, f, dest, budget, allow_loopback)
        if kind == "byte_range":
            return _fetch_byte_range(id, row, f, dest, budget, allow_loopback)
        return _fetch_member(id, row, f, dest, budget, rows, allow_probe, allow_loopback)
    except BaseException as e:
        shutil.rmtree(dest, ignore_errors=True)
        if isinstance(e, (FetchRefused, ReadError)):
            e.transferred = budget.used     # what the failed fetch moved, for whoever accounts for the runner's bytes
        raise


# ---------------------------------------------------------------- readers

def _budget_check(file_size, out_bytes):
    if file_size + out_bytes > BUDGET:
        raise ReadError("the file and its arrays would need %d MB; the limit is 1024 MB"
                        % ((file_size + out_bytes) >> 20))


# Text readers build Python objects per number, so their peak grows with the file. The factors are the
# peak allocation over the file size, measured with tracemalloc on synthetic files of 19 MB to 157 MB
# (ascii STL 5.5, OBJ 10.4 to 11.1, Inventor 13.2 to 13.9, ascii PLY 16.5 at 14 MB), with a margin. A text file whose estimated
# peak is above the budget is refused before it is read, so no text reader can pass the 1 GB limit.
TEXT_PEAK_FACTOR = {"stl": 6.0, "obj": 12.0, "iv": 15.0, "ply": 20.0}


def _text_check(file_size, kind):
    est = file_size * TEXT_PEAK_FACTOR[kind]
    if est > BUDGET:
        raise ReadError("the %s text file is %d MB; its estimated peak is %d MB and the limit is 1024 MB"
                        % (kind, file_size >> 20, int(est) >> 20))


def _unique_mesh(tri):
    """(n,3,3) triangle corners -> (points float32, faces int32) with shared corners merged."""
    pts, inv = np.unique(tri.reshape(-1, 3).astype(np.float32), axis=0, return_inverse=True)
    return pts.astype(np.float32), inv.reshape(-1, 3).astype(np.int32)


_STL_DT = np.dtype([("normal", "<f4", (3,)), ("v", "<f4", (3, 3)), ("attr", "<u2")])


def _read_stl_ascii(path, size):
    _text_check(size, "stl")
    with open(path, "rb") as f:
        data = f.read()
    vs = re.findall(rb"vertex[ \t]+(\S+)[ \t]+(\S+)[ \t]+(\S+)", data)
    if not vs or len(vs) % 3:
        raise ReadError("ascii STL vertex lines are missing or not in threes")
    if data.count(b"endfacet") != len(vs) // 3:
        raise ReadError("ascii STL facets and vertices disagree")
    _budget_check(size, 96 * (len(vs) // 3))
    try:
        tri = np.array(vs, dtype=np.bytes_).astype(np.float64).reshape(-1, 3, 3)
    except ValueError:
        raise ReadError("ascii STL has a value that is not a number")
    return [("stl",) + _unique_mesh(tri)]


def _read_stl(path, size):
    with open(path, "rb") as f:
        head = f.read(84)
    if len(head) < 84:
        if head[:5] == b"solid":
            return _read_stl_ascii(path, size)
        raise ReadError("STL is too short to hold a header")
    n = struct.unpack("<I", head[80:84])[0]
    need = 84 + 50 * n
    if size == need or (head[:5] != b"solid" and size > need):
        _budget_check(size, 96 * n)
        with open(path, "rb") as f:
            f.seek(0)
            data = f.read(need)
        arr = np.frombuffer(data, dtype=_STL_DT, count=n, offset=84)
        return [("stl",) + _unique_mesh(arr["v"].astype(np.float64))]
    binary_note = ("binary STL is truncated: the header claims %d triangles, the file holds %d"
                   % (n, max(0, (size - 84) // 50)))
    if head[:5] == b"solid":
        try:
            return _read_stl_ascii(path, size)
        except ReadError as e:
            raise ReadError("%s; read as ascii it fails too (%s)" % (binary_note, e))
    raise ReadError(binary_note)


def _read_obj(path, size):
    _text_check(size, "obj")
    with open(path, "rb") as f:
        text = f.read().decode("latin-1")
    verts, groups = [], []
    name, faces = "obj", []
    for line in text.splitlines():
        parts = line.split()
        if not parts or parts[0].startswith("#"):
            continue
        tag = parts[0]
        if tag == "v":
            if len(parts) < 4:
                raise ReadError("OBJ vertex line has fewer than three numbers")
            try:
                verts.append((float(parts[1]), float(parts[2]), float(parts[3])))
            except ValueError:
                raise ReadError("OBJ vertex is not a number")
        elif tag in ("o", "g"):
            if faces:
                groups.append((name, faces))
            faces = []
            name = " ".join(parts[1:]) or "obj"
        elif tag == "f":
            idx = []
            for tok in parts[1:]:
                try:
                    k = int(tok.split("/")[0])
                except ValueError:
                    raise ReadError("OBJ face index is not an integer")
                if k < 0:
                    k = len(verts) + k + 1
                if not 1 <= k <= len(verts):
                    raise ReadError("OBJ face refers to a vertex that does not exist")
                idx.append(k - 1)
            if len(idx) < 3:
                raise ReadError("OBJ face has fewer than three vertices")
            for j in range(1, len(idx) - 1):
                faces.append((idx[0], idx[j], idx[j + 1]))
    if faces:
        groups.append((name, faces))
    V = np.array(verts, dtype=np.float32).reshape(-1, 3)
    # A 'v' line that no face uses is dropped by the picking below without a word, so it is refused here,
    # by its record number. A referenced vertex is not refused here: it goes to the shared finite check
    # (_check_points) with the points, which names the item.
    used = np.zeros(len(V), dtype=bool)
    for _, f in groups:
        if f:
            used[np.asarray(f, dtype=np.int64).reshape(-1)] = True
    unused_bad = np.flatnonzero(~np.isfinite(V).all(axis=1) & ~used)
    if unused_bad.size:
        raise ReadError("NaN or infinite coordinate in vertex record %d (counted among the v lines; "
                        "no face uses it)" % (int(unused_bad[0]) + 1))
    groups = [(g, f) for g, f in groups if f]
    if not groups:
        return [("obj", V, None)]
    total = sum(len(f) for _, f in groups)
    _budget_check(size, 12 * len(verts) + 48 * total)
    items = []
    for g, f in groups:
        F = np.array(f, dtype=np.int64)
        uniq, inv = np.unique(F.reshape(-1), return_inverse=True)
        items.append((g, V[uniq], inv.reshape(-1, 3).astype(np.int32)))
    return items


_PLY_TYPES = {"char": "i1", "int8": "i1", "uchar": "u1", "uint8": "u1", "short": "i2", "int16": "i2",
              "ushort": "u2", "uint16": "u2", "int": "i4", "int32": "i4", "uint": "u4", "uint32": "u4",
              "float": "f4", "float32": "f4", "double": "f8", "float64": "f8"}


def _read_ply(path, size):
    # The header is read first; the file itself is read only after its counts have passed the budget.
    with open(path, "rb") as f:
        head = f.read(65536)
    end = head.find(b"end_header")
    if end < 0 or head.find(b"\n", end) < 0:
        raise ReadError("PLY header is missing or cut")
    body_at = head.find(b"\n", end) + 1
    lines = head[:end].decode("latin-1").splitlines()
    if not lines or lines[0].strip() != "ply":
        raise ReadError("not a PLY file")
    fmt, elements = None, []
    try:
        for ln in lines[1:]:
            w = ln.split()
            if not w:
                continue
            if w[0] == "format":
                fmt = w[1]
            elif w[0] == "element":
                elements.append({"name": w[1], "count": int(w[2]), "props": []})
            elif w[0] == "property" and elements:
                if w[1] == "list":
                    elements[-1]["props"].append(("list", _PLY_TYPES[w[2]], _PLY_TYPES[w[3]], w[4]))
                else:
                    elements[-1]["props"].append(("scalar", _PLY_TYPES[w[1]], w[2]))
    except (KeyError, IndexError, ValueError):
        raise ReadError("PLY header is malformed")
    if fmt not in ("ascii", "binary_little_endian", "binary_big_endian"):
        raise ReadError("PLY format is not ascii or binary")
    vel = [e for e in elements if e["name"] == "vertex"]
    fel = [e for e in elements if e["name"] == "face"]
    if len(vel) != 1:
        raise ReadError("PLY needs one vertex element")
    V = vel[0]
    if any(p[0] == "list" for p in V["props"]):
        raise ReadError("PLY vertex lists are not read")
    vnames = [p[2] for p in V["props"]]
    if not all(a in vnames for a in ("x", "y", "z")):
        raise ReadError("PLY vertex element has no x, y, z")
    nv = V["count"]
    F = fel[0] if fel else None
    nf = F["count"] if F else 0
    if F is not None and (len(F["props"]) != 1 or F["props"][0][0] != "list"
                          or F["props"][0][3] not in ("vertex_indices", "vertex_index")):
        raise ReadError("PLY face layout is not a single vertex_indices list")
    # Before the file is read: an ascii file is estimated from its size; a binary one from its counts,
    # at the smallest face the header allows (three indices), and again once its face size is known.
    if fmt == "ascii":
        _text_check(size, "ply")
    else:
        _budget_check(size, 36 * nv + nf * (8 * 3 + 60))
    with open(path, "rb") as f:
        data = f.read()
    if fmt == "ascii":
        rest = data[body_at:].split(b"\n")
        if len(rest) < nv + nf:
            raise ReadError("PLY ascii is truncated: the header claims more lines than the file holds")
        ncol = len(V["props"])
        rows = [r.split() for r in rest[:nv]]
        if any(len(r) != ncol for r in rows):
            raise ReadError("PLY vertex line has the wrong number of values")
        cols = [vnames.index(a) for a in ("x", "y", "z")]
        try:
            pts = np.array([[r[c] for c in cols] for r in rows], dtype=np.bytes_).astype(np.float64)
        except ValueError:
            raise ReadError("PLY vertex value is not a number")
        polys = []
        for r in rest[nv:nv + nf]:
            t = r.split()
            if not t or len(t) != int(t[0]) + 1:
                raise ReadError("PLY face line does not match its count")
            polys.append([int(x) for x in t[1:]])
    else:
        en = "<" if fmt == "binary_little_endian" else ">"
        vdt = np.dtype([(p[2], en + p[1]) for p in V["props"]])
        if nv * vdt.itemsize > len(data) - body_at:
            raise ReadError("PLY binary is truncated: the vertex element")
        _budget_check(size, 12 * nv)
        vr = np.frombuffer(data, dtype=vdt, count=nv, offset=body_at)
        pts = np.stack([vr[a].astype(np.float64) for a in ("x", "y", "z")], axis=1)
        polys = []
        off = body_at + nv * vdt.itemsize
        if nf:
            _, ct, it, _ = F["props"][0]
            cdt, idt = np.dtype(en + ct), np.dtype(en + it)
            if off + cdt.itemsize > len(data):
                raise ReadError("PLY binary is truncated: the face element")
            k = int(np.frombuffer(data, dtype=cdt, count=1, offset=off)[0])
            if k < 3:
                raise ReadError("PLY face has fewer than three vertices")
            rec = np.dtype([("k", cdt), ("v", idt, (k,))])
            if nf * rec.itemsize > len(data) - off:
                raise ReadError("PLY binary is truncated: the face element")
            # Peak of the uniform path: the file, the float64 vertex copy and float32 output, the int64 copy
            # of the face indices, the fan parts (k-2 of them, int64) and their concatenation, the int32 output.
            _budget_check(size, 36 * nv + nf * (8 * k + 60 * max(k - 2, 1)))
            fr = np.frombuffer(data, dtype=rec, count=nf, offset=off)
            if (fr["k"] == k).all():
                tris = _fan(fr["v"].astype(np.int64))
                polys = None
            else:
                # Python lists and tuples per polygon, so each polygon is counted at a fixed cost.
                _budget_check(size, 36 * nv + 200 * nf)
                polys = []
                for _ in range(nf):
                    kk = int(np.frombuffer(data, dtype=cdt, count=1, offset=off)[0])
                    if kk < 3 or off + cdt.itemsize + kk * idt.itemsize > len(data):
                        raise ReadError("PLY binary is truncated: the face element")
                    polys.append(np.frombuffer(data, dtype=idt, count=kk,
                                               offset=off + cdt.itemsize).astype(np.int64).tolist())
                    off += cdt.itemsize + kk * idt.itemsize
    if polys is not None:
        tris_l = []
        for p in polys:
            if len(p) < 3:
                raise ReadError("PLY face has fewer than three vertices")
            for j in range(1, len(p) - 1):
                tris_l.append((p[0], p[j], p[j + 1]))
        tris = np.array(tris_l, dtype=np.int64).reshape(-1, 3) if nf else None
    if tris is not None and tris.size and (tris.min() < 0 or tris.max() >= nv):
        raise ReadError("PLY face refers to a vertex that does not exist")
    return [("ply", pts.astype(np.float32), None if tris is None else tris.astype(np.int32))]


def _fan(idx):
    """(n, k) polygon indices -> (n*(k-2), 3) triangles, fanned from each polygon's first vertex."""
    k = idx.shape[1]
    parts = [np.stack([idx[:, 0], idx[:, j], idx[:, j + 1]], axis=1) for j in range(1, k - 1)]
    return np.concatenate(parts, axis=0)


# A number in an Inventor point list. nan and inf are matched too, so that a non-finite coordinate reaches the
# shared check in read_surface instead of being skipped (which would shift the triples).
_IV_NUM = re.compile(r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?|[-+]?(?:nan|inf(?:inity)?)", re.I)
_IV_INT = re.compile(r"-?\d+")
_IV_NODE = re.compile(r"\bCoordinate3\s*\{(.*?)\}|\bIndexedFaceSet\s*\{(.*?)\}", re.S)


def _read_iv(path, size):
    _text_check(size, "iv")
    with open(path, "rb") as f:
        raw = f.read()
    text = raw.decode("latin-1")
    first = text.split("\n", 1)[0]
    if "ascii" not in first:
        raise ReadError("Open Inventor binary is not read; only the ascii form is")
    text = re.sub(r"#[^\n]*", "", text)
    if re.search(r"\b(Matrix)?Transform\b", text):
        raise ReadError("transform nodes are not applied; the file is refused")
    items, coords, k, nc = [], None, 0, 0
    for m in _IV_NODE.finditer(text):
        if m.group(1) is not None:
            nc += 1
            body = m.group(1)
            pm = re.search(r"\bpoint\b(.*)", body, re.S)
            nums = _IV_NUM.findall(pm.group(1) if pm else "")
            if not nums or len(nums) % 3:
                raise ReadError("Coordinate3 holds no triples")
            # Checked before it replaces the last list: a later Coordinate3 would otherwise hide a NaN here
            # from the shared check, which sees only the finished arrays.
            new = np.array(nums, dtype=np.float64).reshape(-1, 3)
            if not np.isfinite(new).all():
                raise ReadError("Coordinate3 node %d (counted in file order) has a NaN or infinite coordinate" % nc)
            coords = new
        else:
            if coords is None:
                raise ReadError("IndexedFaceSet has no Coordinate3 before it")
            body = m.group(2)
            cm = re.search(r"\bcoordIndex\s*\[(.*?)\]", body, re.S)
            if not cm:
                raise ReadError("IndexedFaceSet has no coordIndex list")
            polys, cur = [], []
            for tok in _IV_INT.findall(cm.group(1)):
                v = int(tok)
                if v == -1:
                    polys.append(cur)
                    cur = []
                else:
                    if not 0 <= v < len(coords):
                        raise ReadError("coordIndex refers to a point that does not exist")
                    cur.append(v)
            if cur:
                raise ReadError("coordIndex list does not end with -1")
            tris = [(p[0], p[j], p[j + 1]) for p in polys if len(p) >= 3 for j in range(1, len(p) - 1)]
            if not tris:
                raise ReadError("IndexedFaceSet holds no polygon")
            k += 1
            items.append(("iv%d" % k, coords.astype(np.float32), np.array(tris, dtype=np.int32)))
    if not items:
        if coords is None:
            raise ReadError("no Coordinate3 found (truncated or not Open Inventor)")
        items.append(("iv", coords.astype(np.float32), None))
    _budget_check(size, sum(p.nbytes + (f.nbytes if f is not None else 0) for _, p, f in items))
    return items


def _mat_walk(v, name, out):
    if isinstance(v, np.ndarray):
        if v.dtype.names:
            for fld in v.dtype.names:
                _mat_walk(v[fld], name + "." + fld, out)
        elif v.dtype == object:
            for i, x in enumerate(v.ravel()):
                _mat_walk(x, "%s[%d]" % (name, i), out)
        elif v.dtype.kind in "fiu":
            out.append((name, v))
    elif isinstance(v, np.void) and v.dtype.names:
        for fld in v.dtype.names:
            _mat_walk(v[fld], name + "." + fld, out)
    elif isinstance(v, (list, tuple)):
        for i, x in enumerate(v):
            _mat_walk(x, "%s[%d]" % (name, i), out)


def _mat_pairs(arrays):
    """Points are real (n,3) arrays; faces are whole-number (m,3) arrays that index them, 1-based or 0-based."""
    pts, ints = [], []
    for name, a in arrays:
        a = np.asarray(a)
        if a.ndim != 2:
            continue
        if a.shape[1] != 3 and a.shape[0] == 3:
            a = a.T
        if a.shape[1] != 3 or a.shape[0] < 3:
            continue
        # An (n,3) array whose every value is NaN is an unrelated variable, not a surface: it is skipped, so an
        # all-NaN variable beside real points and faces does not refuse the file. An array holding any inf or
        # finite value stays a points candidate, so the shared check refuses it (inf is never skipped here).
        if a.dtype.kind == "f" and np.isnan(a).all():
            continue
        # A float array is face indices only when every value is a finite whole number. inf is whole
        # (inf == round(inf)), so without the isfinite test a points array holding inf would be taken for
        # faces; with it, inf goes to points and the shared finite check refuses it.
        if a.dtype.kind == "f" and not (np.isfinite(a).all() and np.all(a == np.round(a))):
            pts.append((name, a))
        elif a.dtype.kind in "fiu":
            ints.append((name, a))
    if not pts:
        raise ReadError("MATLAB data holds no (n,3) real array of points")
    items = []
    for name, p in pts:
        n, face = p.shape[0], None
        for _, t in ints:
            t64 = t.astype(np.int64)
            if t64.min() >= 1 and t64.max() <= n:
                face = t64 - 1
                break
            if t64.min() >= 0 and t64.max() <= n - 1:
                face = t64
                break
        items.append((name, p.astype(np.float32), None if face is None else face.astype(np.int32)))
    return items


# MATLAB v5 element types and classes (the header of an array holds its class and its dimensions).
_MAT5_MATRIX, _MAT5_COMPRESSED = 14, 15
_MAT5_FLAGS, _MAT5_DIMS = 6, 5
_MAT5_CLASS_BYTES = {1: 8, 2: 8, 3: 8, 4: 2, 5: 8, 6: 8, 7: 4, 8: 1, 9: 1, 10: 2, 11: 2,
                     12: 4, 13: 4, 14: 8, 15: 8}      # cell, struct, object, char, sparse, double, single, ints
_MAT5_CONTAINERS = (1, 2, 3)                           # cell, struct, object: their children are matrices too
_MAT5_COMPLEX = 0x0800                                 # bit of the array flags word
MAT5_INFLATE_CAP = 64 << 20   # a compressed element is inflated whole only up to this many bytes


class _Bytes:
    """A byte source with the same read(pos, n) as a file, for the inflated elements of a v5 file."""
    def __init__(self, data):
        self.data = data

    def read(self, pos, n):
        return self.data[pos:pos + n]


class _File:
    def __init__(self, f):
        self.f = f

    def read(self, pos, n):
        self.f.seek(pos)
        return self.f.read(n)


def _mat5_tag(src, pos, en, end):
    """(type, nbytes, data offset, next offset) of the element at pos. Refuses one that runs past end."""
    h = src.read(pos, 8)
    if len(h) < 8:
        raise ReadError("MATLAB file is malformed or truncated")
    w0, w1 = struct.unpack(en + "II", h)
    if w0 >> 16:                                       # small element: up to four data bytes in the tag
        t, n, d, nxt = w0 & 0xFFFF, w0 >> 16, pos + 4, pos + 8
    else:
        t, n, d = w0, w1, pos + 8
        # Compressed elements are not padded to eight bytes; every other element is.
        nxt = d + n + (0 if t == _MAT5_COMPRESSED else (-n) % 8)
    if n > end - d:
        raise ReadError("MATLAB file is malformed or truncated")
    return t, n, d, nxt


def _mat5_matrix(src, d, end, en, depth, total):
    """Add to total[0] the bytes one matrix claims from its class and dimensions; walk the children of a cell or struct."""
    if depth > 16:
        raise ReadError("MATLAB file nests too deeply")
    t, n, dd, nxt = _mat5_tag(src, d, en, end)
    if t != _MAT5_FLAGS or n < 4:
        raise ReadError("MATLAB matrix has no array flags")
    fw = struct.unpack(en + "I", src.read(dd, 4))[0]
    cls = fw & 0xFF
    t, n, dd, nxt2 = _mat5_tag(src, nxt, en, end)
    if t != _MAT5_DIMS or n % 4:
        raise ReadError("MATLAB matrix has no dimensions")
    dims = struct.unpack(en + "%di" % (n // 4), src.read(dd, n))
    if any(x < 0 for x in dims):
        raise ReadError("MATLAB matrix has a negative dimension")
    numel = 1
    for x in dims:
        numel *= x
    per = 8 if cls in _MAT5_CONTAINERS else _MAT5_CLASS_BYTES.get(cls, 8)
    if fw & _MAT5_COMPLEX:
        per *= 2
    total[0] += numel * per
    if total[0] > BUDGET:
        raise ReadError("MATLAB arrays claim %d MB; the limit is 1024 MB" % (total[0] >> 20))
    if cls in _MAT5_CONTAINERS:
        _mat5_walk(src, nxt2, end, en, depth + 1, total)


def _mat5_walk(src, pos, end, en, depth, total):
    while pos < end:
        t, n, d, nxt = _mat5_tag(src, pos, en, end)
        if t == _MAT5_MATRIX:
            # The subelements of a matrix start at its data offset.
            _mat5_matrix(src, d, d + n, en, depth, total)
        elif t == _MAT5_COMPRESSED:
            if n > MAT5_INFLATE_CAP:
                raise ReadError("MATLAB compressed element is over %d MB; refused" % (MAT5_INFLATE_CAP >> 20))
            try:
                inner = zlib.decompressobj().decompress(src.read(d, n), MAT5_INFLATE_CAP + 1)
            except zlib.error:
                raise ReadError("MATLAB compressed element is malformed")
            if len(inner) > MAT5_INFLATE_CAP:
                raise ReadError("MATLAB compressed element inflates past %d MB; refused" % (MAT5_INFLATE_CAP >> 20))
            _mat5_walk(_Bytes(inner), 0, len(inner), en, depth + 1, total)
        pos = nxt


def _mat5_claimed(path, size):
    """Bytes the arrays of a MATLAB v5 file claim, read from the element headers only (nothing is allocated)."""
    with open(path, "rb") as f:
        head = f.read(128)
        if len(head) < 128 or not head.startswith(b"MATLAB"):
            raise ReadError("MATLAB file is not v5 or v7.3")
        en = {b"IM": "<", b"MI": ">"}.get(head[126:128])
        if en is None:
            raise ReadError("MATLAB file has no endian mark")
        total = [0]
        _mat5_walk(_File(f), 128, size, en, 0, total)
    return total[0]


def _read_mat(path, size):
    """MATLAB .mat: v7.3 files are HDF5 (found by their signature, after an optional 512-byte user block)
    and are read with h5py; older files are read with scipy."""
    arrays = []
    with open(path, "rb") as f:
        head = f.read(1024)
    try:
        if b"\x89HDF\r\n\x1a\n" in head:
            import h5py
            with h5py.File(path, "r") as hf:
                # The sizes come from the dataset's shape and item size, before any element is read:
                # a header that claims 2^30 rows must not allocate them.
                picked = []
                def visit(name, obj):
                    # Whole-number 2-D datasets (faces) and every float dataset (checked for NaN in any shape).
                    if isinstance(obj, h5py.Dataset) and obj.dtype.kind in "fiu" and (obj.ndim == 2 or obj.dtype.kind == "f"):
                        picked.append((name, obj))
                hf.visititems(visit)
                claimed = sum(int(np.prod(d.shape, dtype=np.int64)) * int(d.dtype.itemsize) for _, d in picked)
                _budget_check(size, claimed)
                for name, d in picked:
                    arrays.append((name, d[()]))
        else:
            # The dimensions in the headers are checked before scipy allocates anything.
            _budget_check(size, _mat5_claimed(path, size))
            import scipy.io
            m = scipy.io.loadmat(path, squeeze_me=True, chars_as_strings=True)
            for key, v in m.items():
                if not key.startswith("__"):
                    _mat_walk(v, key, arrays)
    except ReadError:
        raise
    except MemoryError:
        raise ReadError("MATLAB file needs more memory than the reader allows")
    except ImportError:
        raise ReadError("scipy or h5py is not installed")
    except (OSError, ValueError, TypeError, KeyError, EOFError, RuntimeError, NotImplementedError):
        raise ReadError("MATLAB file is malformed or truncated")
    _budget_check(size, sum(np.asarray(a).nbytes for _, a in arrays))
    return _mat_pairs(arrays)


def _sh_sphere(L):
    """Directions (G,3), basis (G,K), faces (F,3) of a sphere of 2 + 101*100 = 10102 points."""
    N, M = 103, 100
    rings = np.arange(1, N - 1)
    th = np.concatenate([[0.0], np.repeat(np.pi * rings / (N - 1), M), [np.pi]])
    ph = np.concatenate([[0.0], np.tile(2 * np.pi * np.arange(M) / M, N - 2), [0.0]])
    G = th.size
    dirs = np.stack([np.sin(th) * np.cos(ph), np.sin(th) * np.sin(ph), np.cos(th)], axis=1)
    basis = _real_sh(th, ph, L)

    def idx(i, j):
        return 1 + (i - 1) * M + (j % M)
    tris = []
    jj = np.arange(M)
    tris.append(np.stack([np.zeros(M, int), idx(1, jj), idx(1, jj + 1)], axis=1))
    for i in range(1, N - 2):
        a, b, c, d = idx(i, jj), idx(i + 1, jj), idx(i + 1, jj + 1), idx(i, jj + 1)
        tris.append(np.stack([a, b, c], axis=1))
        tris.append(np.stack([a, c, d], axis=1))
    tris.append(np.stack([idx(N - 2, jj + 1), idx(N - 2, jj), np.full(M, G - 1)], axis=1))
    return dirs, basis, np.concatenate(tris, axis=0).astype(np.int32)


def _real_sh(th, ph, L):
    """Real orthonormal spherical harmonics up to degree L, no Condon-Shortley phase.
    Column k = l*l + (m + l) for l in 0..L and m in -l..l."""
    x = np.cos(th)
    cols = []
    for l in range(L + 1):
        for m in range(-l, l + 1):
            am = abs(m)
            norm = math.sqrt((2 * l + 1) / (4 * math.pi) * math.factorial(l - am) / math.factorial(l + am))
            P = (-1) ** am * lpmv(am, l, x)
            if m == 0:
                cols.append(norm * P)
            elif m > 0:
                cols.append(math.sqrt(2) * norm * P * np.cos(am * ph))
            else:
                cols.append(math.sqrt(2) * norm * P * np.sin(am * ph))
    return np.stack(cols, axis=1)


def _read_sh(path, size):
    """A coefficient table: one row per surface, columns: name, side (l or r), then (L+1)^2 coefficients.
    Each surface is the radial function r(theta, phi) = sum_k c_k Y_k, with the real harmonics of
    _real_sh. The table does not state this convention or its units; the probe checks them."""
    try:
        import xlrd
    except ImportError:
        raise ReadError("xlrd is not installed (requirements-fetch.txt)")
    # Known residual: xlrd parses the whole workbook here, before the count checks below look at its size, so
    # a large workbook is parsed before it is judged; only the 1 GB file limit in read_surface bounds that step.
    try:
        sheet = xlrd.open_workbook(path).sheet_by_index(0)
    except Exception:
        raise ReadError("not a readable .xls workbook")
    if sheet.nrows < 2 or sheet.ncols < 4:
        raise ReadError("coefficient table is too small")
    K = sheet.ncols - 2
    L = math.isqrt(K) - 1
    if (L + 1) ** 2 != K:
        raise ReadError("coefficient columns are not (L+1)^2")
    dirs, basis, faces = _sh_sphere(L)
    per = 12 * dirs.shape[0] + 12 * faces.shape[0]
    _budget_check(size, (sheet.nrows - 1) * per + basis.nbytes)
    items = []
    for r in range(1, sheet.nrows):
        name = str(sheet.cell_value(r, 0)).strip()
        side = str(sheet.cell_value(r, 1)).strip().lower()
        if not name:
            raise ReadError("coefficient row has no bone name")
        vals = []
        for c in range(2, sheet.ncols):
            if sheet.cell_type(r, c) != xlrd.XL_CELL_NUMBER:
                raise ReadError("coefficient cell is not a number")
            vals.append(sheet.cell_value(r, c))
        radius = basis @ np.array(vals, dtype=np.float64)
        pts = dirs * radius[:, None]
        items.append((name + ("_" + side if side in ("l", "r") else ""), pts.astype(np.float32), faces))
    return items


_READERS = {"stl": _read_stl, "obj": _read_obj, "ply": _read_ply, "iv": _read_iv,
            "mat": _read_mat, "sh": _read_sh}
_EXT = {".stl": "stl", ".obj": "obj", ".ply": "ply", ".iv": "iv", ".mat": "mat", ".xls": "sh"}


def _check_points(kind, items):
    """The one check every reader's result passes through: a surface must hold points, and every point
    must be a finite number. A NaN or infinite coordinate would otherwise reach the averages silently."""
    if not items:
        raise ReadError("%s file holds no surface" % kind)
    for name, pts, _ in items:
        if len(pts) == 0:
            raise ReadError("%s file holds no vertex records (item %s)" % (kind, name))
        if not np.isfinite(pts).all():
            raise ReadError("%s file has a NaN or infinite coordinate (item %s)" % (kind, name))


def read_surface(path, kind=None):
    """Read a surface file. Returns [(name, points float32 (n,3), faces int32 (m,3) or None), ...].
    Raises ReadError, naming the kind, for an empty file, a body with no vertex records, a
    non-finite coordinate, or anything the reader refuses. No call returns a surface with zero points."""
    path = os.fspath(path)
    if not os.path.isfile(path):
        raise ReadError("no such file")
    if kind is None:
        kind = _EXT.get(os.path.splitext(path)[1].lower())
        if kind is None:
            raise ReadError("kind is not given and the extension is not known")
    reader = _READERS.get(kind)
    if reader is None:
        raise ReadError("no reader for this kind")
    size = os.path.getsize(path)
    if size == 0:
        raise ReadError("%s file is empty (0 bytes)" % kind)
    if size > BUDGET:
        raise ReadError("%s file is larger than 1 GB" % kind)
    try:
        items = reader(path, size)
    except ReadError as e:
        raise ReadError("%s file: %s" % (kind, e))
    _check_points(kind, items)
    return items


# ---------------------------------------------------------------- command line

def _main(argv=None):
    ap = argparse.ArgumentParser(description="fetch admitted rows, or read a surface file's structure")
    sub = ap.add_subparsers(dest="cmd", required=True)
    fp = sub.add_parser("fetch")
    fp.add_argument("--rows", required=True, help="json: a dict of id -> row")
    fp.add_argument("--work", required=True)
    fp.add_argument("--ids", required=True, help="comma-separated ids")
    fp.add_argument("--allow-probe", action="store_true")
    fp.add_argument("--loopback", action="store_true")
    rp = sub.add_parser("read")
    rp.add_argument("path")
    rp.add_argument("--kind")
    args = ap.parse_args(argv)
    if args.cmd == "fetch":
        with open(args.rows, "r", encoding="utf-8") as f:
            rows = json.load(f)
        status = 0
        for id in [s for s in args.ids.split(",") if s]:
            try:
                fetch(id, args.work, rows=rows, allow_probe=args.allow_probe, allow_loopback=args.loopback)
            except FetchRefused as e:
                print("refused %s: %s" % (id, e))
                status = 1
            except ReadError as e:
                print("error %s: %s" % (id, e))
                status = 1
        return status
    try:
        items = read_surface(args.path, args.kind)
    except ReadError as e:
        print("error: %s" % e)
        return 1
    for i, (name, pts, faces) in enumerate(items):
        ext = pts.min(axis=0) if len(pts) else np.zeros(3)
        span = (pts.max(axis=0) - ext) if len(pts) else np.zeros(3)
        print("item %d points %d faces %d extent %s" % (
            i, len(pts), 0 if faces is None else len(faces),
            " ".join("%.1f" % v for v in span)))
    return 0


if __name__ == "__main__":
    sys.exit(_main())
