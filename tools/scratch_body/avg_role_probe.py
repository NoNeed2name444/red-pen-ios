#!/usr/bin/env python3
"""avg_role_probe.py: the probe role of a runner job (CONSENSUS-PILOT.md section 6, T5).

  probe(ids, work, out, rows=None, allow_loopback=False, log=print, max_files=400) -> document
  main(spec, work, out) -> 0          the role as avg_job calls it; spec["ids"], optional spec["max_files"]

For each ledger row of status "probe" it resolves the row's address (one file, a Zenodo or Figshare
record, or a zip archive read over byte ranges), fetches every surface file, checks it against the
record's md5, hashes it, reads it, measures it and deletes it. The result, <out>/probe.json, is what
`avg_ledger.py merge-probe` reads: per row the address that answered, bytes, sha256, and per file the
point and face counts, the extent (0.1 precision), the median edge, whether the surface is closed, and
the bone and side its name states. Numbers only: no coordinate, header or picture leaves this role.

Every transfer is avg_fetch's: fetch() for each file (so its https rule, its redirect rule, its byte
limit and its member CRC all hold here), and avg_fetch's own range reader for an archive's directory.
A file that is not a surface (a scan, a table, a picture) is counted by its extension and never asked
for, because a scan's header can identify a donor.

A row never stops the probe: whatever fails is written as that row's (or that file's) reason and the
next one is taken.
"""
import contextlib, hashlib, io, json, os, re, shutil, time, urllib.parse

import numpy as np

import avg_fetch
import avg_ledger

SURFACE_EXT = ("stl", "obj", "ply", "iv")                  # read inside a record or an archive
READ_EXT = ("stl", "obj", "ply", "iv", "mat", "xls")       # what a single file may be
RECORD_MAX = 1 << 20                                       # a record's file list is read whole, at most 1 MB
LISTING_MAX = 80 << 20                                     # an archive's end and central directory
PROBE_KINDS = ("url", "record_files", "zip", "zip_member")
ALIAS = {"calc": "calcaneus", "calcaneum": "calcaneus", "astragalus": "talus"}
ZENODO_PATH = re.compile(r"/(?:api/)?records/([0-9]+)\Z")
FIGSHARE_PATH = re.compile(r"/v2/articles/([0-9]+)/?\Z")
TOKEN_SPLIT = re.compile(r"[^a-z0-9]+")                    # one character class: linear on any text
TRANSFERRED = re.compile(r"\btransferred=([0-9]+)")
ITEM_UNSAFE = re.compile(r"[^A-Za-z0-9_.+-]")
FETCH_ERRORS = (avg_fetch.FetchRefused, avg_fetch.ReadError, OSError)


class _RowFails(Exception):
    """The row cannot be probed; the message is its reason."""


def _cut(text):
    return text[:200]


def _message(e):
    # a reason is 1 to 200 characters, so an error without words is named by its class
    return str(e) or type(e).__name__


# ---------------------------------------------------------------- addresses

def _record_address(address, allow_loopback):
    """(form, address to read) when the address is a Zenodo or Figshare record, else None. A loopback
    host stands for either repository only when the caller allows it (the local tests)."""
    p = urllib.parse.urlsplit(address)
    host = p.hostname or ""
    local = bool(allow_loopback) and p.scheme == "http" and host in avg_fetch.LOOPBACK
    if local or (p.scheme == "https" and host == "zenodo.org"):
        m = ZENODO_PATH.match(p.path)
        if m and not p.query:
            return "zenodo", "%s://%s/api/records/%s" % (p.scheme, p.netloc, m.group(1))
    if local or (p.scheme == "https" and host == "api.figshare.com"):
        m = FIGSHARE_PATH.match(p.path)
        if m:
            return "figshare", "%s://%s/v2/articles/%s%s" % (p.scheme, p.netloc, m.group(1),
                                                              "?" + p.query if p.query else "")
    return None


def _extension(name):
    last = name.split("/")[-1]
    return last.rsplit(".", 1)[1].lower() if "." in last else ""


# ---------------------------------------------------------------- transfers (all of them avg_fetch's)

def _spent(error, limit):
    """Bytes a failed fetch had taken from its budget when it raised. avg_fetch.fetch keeps the count in
    its local budget and says it only on success, so it is read off the error's traceback; a fetch that
    raised before it made a budget made no request. A count that cannot be read costs the whole grant,
    so the row's limit holds whatever the failure was."""
    tb, seen = error.__traceback__, False
    while tb is not None:
        frame = tb.tb_frame
        if frame.f_code is avg_fetch.fetch.__code__:
            seen = True
            budget = frame.f_locals.get("budget")
            if isinstance(budget, avg_fetch._Budget):
                used = budget.used
                if isinstance(used, int) and not isinstance(used, bool):
                    return min(max(used, 0), limit)
                return limit
        tb = tb.tb_next
    return 0 if seen else limit


def _fetch_one(state, rid, block, work, allow_loopback, cap=None):
    """Fetch one file of the row under a synthetic id; returns its path, in a folder of its own.
    The row's budget is shared: each fetch may use only what the earlier ones left."""
    state["k"] += 1
    sid = "%s.%d" % (rid[:70], state["k"])
    limit = max(state["left"], 0)
    if cap is not None:
        limit = min(limit, cap)
    row = {"status": "probe", "fetch": block, "max_bytes": limit}
    said = io.StringIO()
    # avg_fetch prints a line per fetch; here it is read for the bytes transferred and goes no further,
    # because this role's log carries exactly one line per row
    with contextlib.redirect_stdout(said):
        try:
            paths = avg_fetch.fetch(sid, work, rows={sid: row}, allow_probe=True, allow_loopback=allow_loopback)
        except BaseException as e:
            # a fetch that fails after taking bytes (corrupt member data, a refusal part-way) prints no
            # line, yet those bytes are the row's: without this charge every failing file would get the
            # whole remaining budget again and the row could pass its max_bytes many times over
            state["left"] -= _spent(e, limit)
            raise
    path = paths[0]
    m = TRANSFERRED.search(said.getvalue())
    state["left"] -= int(m.group(1)) if m else os.path.getsize(path)
    return path


def _drop(path):
    shutil.rmtree(os.path.dirname(path), ignore_errors=True)


def _listing(state, rid, form, address, work, allow_loopback):
    """The record's files as [(name, address, md5 or None)], and how many entries lacked a name or an address."""
    path = _fetch_one(state, rid, {"kind": "file", "url": address}, work, allow_loopback, cap=RECORD_MAX)
    try:
        with open(path, "rb") as f:
            data = f.read()
    finally:
        _drop(path)
    try:
        rec = json.loads(data.decode("utf-8"))
    except (ValueError, RecursionError):
        raise _RowFails("the record is not JSON")
    listed = rec.get("files") if isinstance(rec, dict) else None
    files, odd = [], 0
    for ent in listed if isinstance(listed, list) else []:
        name = addr = md5 = None
        if isinstance(ent, dict):
            if form == "zenodo":
                name, links, md5 = ent.get("key"), ent.get("links"), ent.get("checksum")
                if isinstance(links, dict):
                    addr = links.get("content") or links.get("self")
                md5 = md5[4:] if isinstance(md5, str) and md5.startswith("md5:") else None
            else:
                name, addr, md5 = ent.get("name"), ent.get("download_url"), ent.get("computed_md5")
        if isinstance(name, str) and isinstance(addr, str):
            files.append((name, addr, md5 if isinstance(md5, str) and md5 else None))
        else:
            odd += 1
    if not files:
        raise _RowFails("the record lists no file with a name and an address")
    return files, odd


# ---------------------------------------------------------------- one file

def _sniff(path, size):
    """The kind of a file with no telling name, from its first bytes."""
    with open(path, "rb") as f:
        head = f.read(84)
    if head.startswith(b"ply\n") or head.startswith(b"ply\r"):
        return "ply"
    if head.startswith(b"#Inventor"):
        return "iv"
    if len(head) == 84 and 84 + 50 * int.from_bytes(head[80:84], "little") == size:
        return "stl"
    if head[:5].lower() == b"solid":
        return "stl"
    return None


def _name_kind(name):
    ext = _extension(name)
    return ext if ext in READ_EXT else None


def _measure(item, points, faces, label, shapes):
    """One surface's numbers. Nothing of the geometry is kept but counts, three extents and one length."""
    p = np.asarray(points, np.float64).reshape(-1, 3)
    n = len(p)
    n_faces = 0 if faces is None else len(faces)
    median_edge = closed = None
    if n_faces:
        f = np.asarray(faces, np.int64).reshape(n_faces, -1)
        if f.shape[1] < 3 or f.min() < 0 or f.max() >= n:
            raise avg_fetch.ReadError("a face names a point the file does not hold")
        a = np.concatenate([f[:, 0], f[:, 1], f[:, 2]])
        b = np.concatenate([f[:, 1], f[:, 2], f[:, 0]])
        keep = a != b                         # an edge from a point to itself has no length
        a, b = a[keep], b[keep]
        # each undirected edge as one integer, so the unique pass is one sort of a flat array
        key, count = np.unique(np.minimum(a, b) * n + np.maximum(a, b), return_counts=True)
        closed = False
        if len(key):
            length = np.linalg.norm(p[key // n] - p[key % n], axis=1)
            median_edge = round(float(np.median(length)), 3)
            closed = bool((count == 2).all())
    tokens = [t for t in TOKEN_SPLIT.split(label.lower()) if t]
    bone = None
    for t in tokens:
        if t in shapes:
            bone = t
            break
        if ALIAS.get(t) in shapes:
            bone = ALIAS[t]
            break
    sides = {"L" if t in ("l", "left") else "R" for t in tokens if t in ("l", "left", "r", "right")}
    # the item is a reader's own word or a name inside the file: only name characters of it are written
    return {"item": ITEM_UNSAFE.sub("_", str(item))[:80], "n_points": n, "n_faces": n_faces,
            "extent": [round(float(v), 1) for v in p.max(axis=0) - p.min(axis=0)],
            "median_edge": median_edge, "closed": closed, "bone": bone,
            "side": sides.pop() if len(sides) == 1 else None}


def _probe_file(state, rid, entry, block, md5, kind, shapes, work, allow_loopback, sniff=False):
    """Fetch, hash, read, measure and delete one file; what it found, or why not, goes into entry."""
    try:
        path = _fetch_one(state, rid, block, work, allow_loopback)
    except FETCH_ERRORS as e:
        entry["reason"] = _cut("fetch: " + _message(e))
        return
    except Exception as e:
        # a library's own error (zlib on corrupt member data): only its class is written, never its text
        entry["reason"] = "fetch: unexpected " + type(e).__name__
        return
    try:
        sha, md, size = hashlib.sha256(), hashlib.md5(), 0
        with open(path, "rb") as f:
            for chunk in iter(lambda: f.read(1 << 20), b""):
                sha.update(chunk)
                md.update(chunk)
                size += len(chunk)
        entry["bytes"], entry["sha256"] = size, sha.hexdigest()
        entry["md5_ok"] = None if md5 is None else md.hexdigest() == md5.lower()
        if entry["md5_ok"] is False:
            entry["reason"] = "md5 differs from the record"
            return
        if kind is None and sniff:
            kind = _sniff(path, size)
        if kind is None:
            entry["reason"] = "file kind not known"
            return
        try:
            items = avg_fetch.read_surface(path, "sh" if kind == "xls" else kind)
            surfaces = [_measure(item, pts, faces, str(item) if len(items) > 1 else entry["name"], shapes)
                        for item, pts, faces in items]
        except (avg_fetch.ReadError, OSError) as e:
            entry["reason"] = _cut("read: " + _message(e))
        except Exception as e:
            entry["reason"] = "read: unexpected " + type(e).__name__
        else:
            entry["surfaces"] = surfaces
    finally:
        _drop(path)


# ---------------------------------------------------------------- one row

def _resolve(state, res, rid, f, work, allow_loopback, max_files):
    """What the row holds: a list of (file entry, fetch block, stated md5, read kind, sniff allowed).
    Sets the result's kind, address and skipped counts. Only a listing is requested here."""
    kind = f.get("kind")
    skipped = res["skipped"]

    def count(name):
        ext = _extension(name)
        skipped[ext] = skipped.get(ext, 0) + 1

    def record_of(value):
        hit = _record_address(value, allow_loopback) if isinstance(value, str) else None
        if hit is None:
            raise _RowFails("the row's record is not a Zenodo or Figshare record address")
        return hit

    todo, archive, record = [], None, None
    if kind == "url":
        address = f.get("address")
        if not isinstance(address, str):
            raise _RowFails("the row names no address")
        record = _record_address(address, allow_loopback)
        if record is None and urllib.parse.urlsplit(address).path.endswith(".zip"):
            archive = address
        elif record is None:
            res["kind"], res["address"] = "file", address
            last = urllib.parse.unquote(urllib.parse.urlsplit(address).path.split("/")[-1])
            name = avg_fetch._out_name(last or rid)
            fmt = f.get("format")
            read_kind = fmt if isinstance(fmt, str) and fmt in READ_EXT else _name_kind(name)
            return [({"name": name, "address": address}, {"kind": "file", "url": address}, None, read_kind, True)]
    elif kind == "record_files":
        record = record_of(f.get("record"))
    else:
        archive = f.get("archive") if isinstance(f.get("archive"), str) and f.get("archive") else None
        if archive is None:
            if not isinstance(f.get("file"), str):
                raise _RowFails("the row names no archive and no file of a record")
            form, address = record_of(f.get("record"))
            files, _ = _listing(state, rid, form, address, work, allow_loopback)
            hits = [a for n, a, _ in files if n == f["file"]]
            if len(hits) != 1:
                raise _RowFails("the record does not name this file exactly once")
            archive = hits[0]
    if archive is not None:
        res["kind"], res["address"] = "archive", archive
        budget = avg_fetch._Budget(LISTING_MAX)
        try:
            entries = avg_fetch._zip_directory(avg_fetch._RangeFile(archive, budget, allow_loopback))
        finally:
            state["left"] -= budget.used          # the listing's bytes are the row's too
        for member in sorted(n for n in entries if isinstance(n, str) and not n.endswith("/")):
            if _extension(member) in SURFACE_EXT and avg_fetch._member_ok(member):
                todo.append(({"name": member.split("/")[-1], "address": archive, "member": member},
                             {"kind": "zip_member", "archive": archive, "member": member}, None,
                             _name_kind(member), False))
            else:
                count(member)
    else:
        form, address = record
        res["kind"], res["address"] = "record", address
        files, odd = _listing(state, rid, form, address, work, allow_loopback)
        if odd:
            skipped["?"] = odd
        for name, addr, md5 in files:
            if _extension(name) in SURFACE_EXT:
                todo.append(({"name": name, "address": addr}, {"kind": "file", "url": addr}, md5,
                             _name_kind(name), False))
            else:
                count(name)
    if len(todo) > max_files:
        raise _RowFails("%d surface files, over the limit %d" % (len(todo), max_files))
    if not todo:
        raise _RowFails("no surface file")
    return todo


def _probe_row(rid, row, work, allow_loopback, max_files):
    res = {"id": rid, "ok": False, "kind": None, "address": None, "sha256": None, "bytes": None, "files": [],
           "skipped": {}, "n_files": 0, "n_surfaces": 0, "bones": {}, "donors": row.get("donors"),
           "sex": row.get("sex")}
    try:
        f = row.get("fetch") if isinstance(row.get("fetch"), dict) else {}
        state = {"left": avg_fetch.ROW_LIMIT, "k": 0}
        if "max_bytes" in row:
            limit = row["max_bytes"]
            if not isinstance(limit, int) or isinstance(limit, bool) or limit <= 0:
                raise _RowFails("max_bytes is not a positive integer")
            state["left"] = limit
        for key in ("address", "record", "archive"):
            if isinstance(f.get(key), str):
                try:
                    avg_fetch._check_address(f[key], allow_loopback)
                except ValueError:
                    raise _RowFails("address is not readable")
        if f.get("kind") not in PROBE_KINDS:
            raise _RowFails("fetch kind %s is not probed here" % (f.get("kind"),))
        shapes = [s for s in row.get("shapes") or [] if isinstance(s, str)] \
            if isinstance(row.get("shapes"), (list, tuple)) else []
        todo = _resolve(state, res, rid, f, work, allow_loopback, max_files)
        for entry, block, md5, read_kind, sniff in todo:
            res["files"].append(entry)
            _probe_file(state, rid, entry, block, md5, read_kind, shapes, work, allow_loopback, sniff)
        files = res["files"]
        res["n_files"] = len(files)
        for entry in files:
            for s in entry.get("surfaces", ()):
                res["n_surfaces"] += 1
                if s["bone"] is not None:
                    sides = res["bones"].setdefault(s["bone"], {"L": 0, "R": 0, "?": 0})
                    sides[s["side"] or "?"] += 1
        failed = sum(1 for entry in files if "reason" in entry)
        if failed:
            raise _RowFails("%d of %d files failed" % (failed, len(files)))
        if not res["n_surfaces"]:
            raise _RowFails("no surface read")
        if res["kind"] == "file":
            res["sha256"], res["bytes"] = files[0]["sha256"], files[0]["bytes"]
        else:
            # one line per file, in a fixed order, so the same files always give the same sha256
            ordered = sorted(files, key=lambda e: (e["name"], e.get("member") or ""))
            manifest = "".join("%s\t%d\t%s\n" % (e.get("member") or e["name"], e["bytes"], e["sha256"])
                               for e in ordered)
            res["sha256"] = hashlib.sha256(manifest.encode("utf-8")).hexdigest()
            res["bytes"] = sum(e["bytes"] for e in files)
        res["ok"] = True
    except (_RowFails,) + FETCH_ERRORS as e:
        res["reason"] = _cut(_message(e))
    except Exception as e:
        res["reason"] = "unexpected " + type(e).__name__
    return res


def _row_of(rid, rows):
    if not isinstance(rid, str):
        return None
    if rows is None:
        try:
            row = avg_ledger.row(rid)
        except KeyError:
            return None
    else:
        row = rows.get(rid)
    return row if isinstance(row, dict) else None


def _log_id(rid):
    """The id as one log value: cut to 40, then every character a log value may not hold (a space would end the
    pair and leave free text) and every 24th of an unbroken letter-and-digit run (which reads as encoded data)
    becomes '_'. An id that is already a plain value comes out unchanged; probe.json keeps the id as given."""
    text = re.sub(r"[^A-Za-z0-9_.,:/+-]", "_", str(rid)[:40])
    # an empty id still leaves a value, so the line keeps its one form
    return re.sub(r"([A-Za-z0-9+/]{23})[A-Za-z0-9+/]", r"\1_", text) or "_"


def probe(ids, work, out, rows=None, allow_loopback=False, log=print, max_files=400):
    """Probe the rows of ids, in order; write <out>/probe.json and return the same document."""
    results = []
    for rid in ids:
        t0 = time.time()
        row = _row_of(rid, rows)
        if row is None:
            res = {"id": rid, "ok": False, "reason": "unknown id"}
        elif row.get("status") != "probe":
            res = {"id": rid, "ok": False, "reason": _cut("row is %s; not probed" % (row.get("status"),))}
        else:
            res = _probe_row(rid, row, work, allow_loopback, max_files)
        results.append(res)
        # the one line a row leaves in the job's log: key=value pairs only, the id cut to a value's length
        log("probe id=%s ok=%d n_files=%d n_surfaces=%d seconds=%.1f"
            % (_log_id(rid), 1 if res["ok"] else 0, res.get("n_files", 0), res.get("n_surfaces", 0),
               time.time() - t0))
    doc = {"v": 1, "results": results}
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, "probe.json"), "w", encoding="utf-8") as f:
        json.dump(doc, f, indent=1)
    return doc


def main(spec, work, out):
    ids = spec.get("ids") if isinstance(spec, dict) else None
    if not isinstance(ids, list) or not ids or not all(isinstance(i, str) for i in ids):
        raise ValueError("spec ids must be a non-empty list of strings")
    limit = spec.get("max_files")
    if not isinstance(limit, int) or isinstance(limit, bool) or limit <= 0:
        limit = 400
    probe(ids, work, out, max_files=limit)
    return 0
