"""The source ledger of the all-sources average (CONSENSUS.md 13.2).

Every source the average may use is one row of avg_ledger.json. A row says how its anatomy was observed (its class),
which shapes of skeleton/bones.json it holds, who it came from (its donor key), its licence and where its evidence is,
and whether it may vote now (status admitted), waits for a probe on a runner (probe), is held for a reason, or is
refused. Commands:

  python3 avg_ledger.py selftest              the bad-row tests of 13.2, the real ledger, the donor check, A1 cases
  python3 avg_ledger.py counts [--silent]     rows by class and status, per bone region and per shape
  python3 avg_ledger.py add-verdicts DIR      take in further verdict files (*.verify.json, optional decisions.json)
  python3 avg_ledger.py merge-probe FILE      move probed rows to admitted, writing sha256, bytes and the address
                                              (and, for a record or an archive, the list of files measured)
  python3 avg_ledger.py credits GROUP USED    write AVG_CREDITS.md for the ids in USED (a JSON list)
  python3 avg_ledger.py sha                   print the sha256 of avg_ledger.json
  python3 avg_ledger.py check                 acceptance check A1 on the ids of a spec file given as --spec

Standard library only. The ledger is data; this module loads and checks it.
"""
import glob
import hashlib
import json
import os
import re
import sys
import tempfile
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
LEDGER = os.path.join(HERE, "avg_ledger.json")
CREDITS = os.path.join(HERE, "AVG_CREDITS.md")
BONES = os.path.join(HERE, "skeleton", "bones.json")

ALLOW = {"PD", "CC0-1.0", "CC-BY-3.0", "CC-BY-4.0", "US-Gov-PD", "Apache-2.0", "MIT", "BSD-2-Clause", "BSD-3-Clause"}
STATUSES = ("admitted", "probe", "held", "refused")
CLASSES = ("gray", "images", "radiology", "ct", "mesh")
KINDS = ("source", "reference")
REQUIRED = ("id", "kind", "class", "shapes", "donor", "status", "status_reason", "licence", "licence_read",
            "licence_evidence", "upstream", "fetch", "region")
LICENCE_URL = {
    "PD": "https://creativecommons.org/publicdomain/mark/1.0/",
    "CC0-1.0": "https://creativecommons.org/publicdomain/zero/1.0/",
    "CC-BY-3.0": "https://creativecommons.org/licenses/by/3.0/",
    "CC-BY-4.0": "https://creativecommons.org/licenses/by/4.0/",
    "US-Gov-PD": "https://www.usa.gov/government-copyright",
    "MIT": "https://opensource.org/license/mit",
}


def shape_ids(path=None):
    """The 120 shape ids of skeleton/bones.json, with their bone region."""
    with open(path or BONES, "r", encoding="utf-8") as f:
        bones = json.load(f)
    return [(s["shape"], s["region"]) for s in bones["shapes"]]


# ---------------------------------------------------------------------------------------------------------- load
def load(path=None):
    """The ledger as a dict: {"v": 1, "about": ..., "rows": [...]}."""
    with open(path or LEDGER, "rb") as f:
        return json.loads(f.read().decode("utf-8"))


def ledger_sha256(path=None):
    """sha256 of the ledger file's bytes (the job's pin, A17)."""
    h = hashlib.sha256()
    with open(path or LEDGER, "rb") as f:
        h.update(f.read())
    return h.hexdigest()


def _index(doc):
    return {r["id"]: r for r in doc["rows"]}


def row(id, path=None):
    """One row by id; KeyError when the id is not in the ledger."""
    return _index(load(path))[id]


def may_fetch(id, path=None):
    """A probe job may fetch a row once; an admitted row may be fetched by a build. Trace and reference rows are never
    fetched."""
    r = row(id, path)
    kind = (r.get("fetch") or {}).get("kind")
    return r["status"] in ("admitted", "probe") and r["kind"] == "source" and kind not in ("trace", "reference", None)


def may_vote(id, path=None):
    """An admitted row with a known list of shapes may vote on those shapes now."""
    r = row(id, path)
    return r["status"] == "admitted" and r["kind"] == "source" and r.get("shapes") is not None and len(r["shapes"]) > 0


# ---------------------------------------------------------------------------------------------------------- validation
def _donor_keys(donor):
    return [d for d in (donor or "").split("+") if d]


def validate(rows, bones_path=None):
    """Return a list of (id, reason) for every rule of 13.2 that a row breaks. Rows may be partial (self-test)."""
    shapes = {s for s, _ in shape_ids(bones_path)}
    byid = {r.get("id"): r for r in rows}
    errs = []
    for r in rows:
        rid = r.get("id", "?")
        for k in REQUIRED:
            if k not in r:
                errs.append((rid, "missing field %s" % k))
        if r.get("class") not in CLASSES:
            errs.append((rid, "class %r is not one of %s" % (r.get("class"), ", ".join(CLASSES))))
        if r.get("status") not in STATUSES:
            errs.append((rid, "status %r is not one of %s" % (r.get("status"), ", ".join(STATUSES))))
        if r.get("kind") not in KINDS:
            errs.append((rid, "kind %r is not source or reference" % r.get("kind")))
        sh = r.get("shapes", None)
        if sh is not None:
            for s in sh:
                if s not in shapes:
                    errs.append((rid, "shape %r is not in skeleton/bones.json" % s))
        if sh == [] and not r.get("concerns"):
            errs.append((rid, "no shapes but no concerns line"))
        up = r.get("upstream") or {}
        if up.get("status") not in ("stated", "none", "unclear"):
            errs.append((rid, "upstream status %r is not stated, none or unclear" % up.get("status")))
        if up.get("status") == "stated" and not up.get("ids"):
            errs.append((rid, "upstream stated but no ids"))
        lic = r.get("licence")
        live = r.get("status") in ("admitted", "probe")
        if live and lic is not None and lic not in ALLOW:
            errs.append((rid, "licence %s is not in the allow-set (SA, NC, ND, custom or research terms are refused)" % lic))
        if live and lic is None:
            errs.append((rid, "no licence"))
        if live and not r.get("licence_read"):
            errs.append((rid, "no licence read date"))
        if live and up.get("status") == "unclear":
            errs.append((rid, "upstream unclear cannot be admitted (13.2)"))
        if r.get("status") == "admitted" and up.get("status") not in ("stated", "none"):
            errs.append((rid, "admitted row without a stated or none upstream"))
        d = r.get("derived_from")
        if d and live:
            p = byid.get(d)
            if p is None:
                errs.append((rid, "derived_from %s is not in the ledger" % d))
            elif p.get("status") in ("refused", "held"):
                errs.append((rid, "derived row of a %s parent %s (licence taint)" % (p.get("status"), d)))
        m = r.get("member_of")
        if m and live:
            a = byid.get(m)
            if a is None:
                errs.append((rid, "member_of %s is not in the ledger" % m))
            elif a.get("status") != "admitted":
                errs.append((rid, "member of a %s archive %s" % (a.get("status"), m)))
    # the same donor in two classes for one shape (8.3), among rows that may vote or wait for a probe
    seen = {}
    for r in rows:
        if r.get("status") not in ("admitted", "probe") or not r.get("shapes"):
            continue
        for dk in _donor_keys(r.get("donor")):
            for s in r["shapes"]:
                seen.setdefault((dk, s), {}).setdefault(r["class"], []).append(r["id"])
    for (dk, s), by_class in sorted(seen.items()):
        if len(by_class) > 1:
            ids = sorted(i for v in by_class.values() for i in v)
            for i in ids:
                errs.append((i, "donor %s in classes %s for shape %s (rows %s)" % (
                    dk, ",".join(sorted(by_class)), s, ",".join(ids))))
    # the same donor twice in one class for one shape: a donor votes once per class per shape, so two rows
    # that carry one donor in one class (two searches' copies of one radiograph or plate) are one row
    for (dk, s), by_class in sorted(seen.items()):
        for c, ids in sorted(by_class.items()):
            if len(ids) > 1:
                for i in sorted(ids):
                    errs.append((i, "donor %s twice in class %s for shape %s (rows %s)" % (
                        dk, c, s, ",".join(sorted(ids)))))
    return errs


def _synthetic(base):
    """Bad rows of 13.2, each made from a copy of a good row."""
    def mk(id, **kw):
        r = dict(base)
        r.update({"id": id, "kind": "source", "class": "ct", "shapes": ["calcaneus"], "status": "admitted",
                  "status_reason": "", "donor": "synthetic:" + id, "derived_from": None, "member_of": None,
                  "licence": "CC-BY-4.0", "licence_read": "2026-12-02", "licence_evidence": "https://example.invalid/x",
                  "upstream": {"status": "none", "ids": []}, "fetch": {"kind": "url", "address": "https://example.invalid/x"},
                  "region": ["foot"]})
        r.update(kw)
        return r
    return [
        mk("bad-sa", licence="CC-BY-SA-4.0"),
        mk("bad-nc", licence="CC-BY-NC-4.0"),
        mk("bad-nd", licence="CC-BY-ND-4.0"),
        mk("bad-no-read-date", licence_read=None),
        mk("bad-upstream-unclear", upstream={"status": "unclear", "ids": []}),
        mk("bad-parent-refused", derived_from="synthetic-refused-parent"),
        mk("bad-member-of-held", member_of="synthetic-held-archive"),
        mk("bad-donor-twice-a", donor="synthetic:twice", shapes=["talus"], **{"class": "ct"}),
        mk("bad-donor-twice-b", donor="synthetic:twice", shapes=["talus"], **{"class": "mesh"}),
        mk("bad-donor-twice-same-class-a", donor="synthetic:same", shapes=["navicular"], **{"class": "radiology"}),
        mk("bad-donor-twice-same-class-b", donor="synthetic:same", shapes=["navicular"], **{"class": "radiology"}),
        mk("bad-shape-unknown", shapes=["not_a_bone"]),
    ]


def _parents(extra_rows):
    return [
        {"id": "synthetic-refused-parent", "kind": "source", "class": "ct", "shapes": ["calcaneus"], "donor": "p:1",
         "status": "refused", "status_reason": "synthetic", "licence": "CC-BY-4.0", "licence_read": "2026-12-02",
         "licence_evidence": "x", "upstream": {"status": "none", "ids": []}, "fetch": None, "region": ["foot"]},
        {"id": "synthetic-held-archive", "kind": "source", "class": "ct", "shapes": [], "donor": "p:2",
         "status": "held", "status_reason": "synthetic", "licence": "CC-BY-4.0", "licence_read": "2026-12-02",
         "licence_evidence": "x", "upstream": {"status": "none", "ids": []}, "fetch": None, "region": ["foot"],
         "concerns": "synthetic"},
    ] + extra_rows


def selftest(path=None):
    doc = load(path)
    rows = doc["rows"]
    good = next(r for r in rows if r["status"] == "probe" and r.get("shapes") and r["licence"] in ALLOW)
    bad_rows = _synthetic(good)
    all_errs = validate(_parents(bad_rows))
    print("self-test: the bad rows of 13.2 (each must be rejected with its printed reason)")
    ok = True
    for b in bad_rows:
        reasons = [m for (i, m) in all_errs if i == b["id"]]
        if not reasons:
            ok = False
            print("  NOT REJECTED", b["id"])
        else:
            print("  rejected %-22s %s" % (b["id"], "; ".join(reasons)))
    # the real ledger: accepted, with the donor check printed for the Visible Human (found by four searches)
    real = validate(rows)
    print("real ledger: %d rows, %d rule breaks" % (len(rows), len(real)))
    for (i, m) in real:
        print("  BREAK", i, m)
    vhp = [r for r in rows if "vhp:" in (r.get("donor") or "")]
    print("Visible Human rows (one donor, its most direct class votes):")
    for r in vhp:
        print("  %-40s class=%-9s status=%-8s shapes=%s donor=%s" % (
            r["id"], r["class"], r["status"],
            "null" if r.get("shapes") is None else len(r["shapes"]), r["donor"]))
    # acceptance A1, three cases and an empty build
    held_id = next(r["id"] for r in rows if r["status"] == "held")
    refused_id = next(r["id"] for r in rows if r["status"] == "refused")
    print("A1 cases (the spec of a job names ids; a held, a refused and an unknown id each fail):")
    for case in (None, ["gray1918-scan"], [held_id], [refused_id], ["no-such-id"]):
        ctx = {"spec": {"sources": case} if case is not None else {}, "ledger": path}
        verdict, text = check_A1(ctx)
        label = "empty" if case is None else ",".join(case)
        print("  A1 %-30s %s %s" % (label, verdict, text))
    ok = ok and not real
    print("self-test", "PASS" if ok else "FAIL")
    return 0 if ok else 1


def donor_collisions(path=None):
    return validate(load(path)["rows"])


# ---------------------------------------------------------------------------------------------------------- counts
def counts(silent=False, path=None):
    doc = load(path)
    rows = doc["rows"]
    shapes = shape_ids()
    if silent:
        missing = []
        for s, _ in shapes:
            lacking = []
            for c in CLASSES:
                ok = any(r["class"] == c and r.get("shapes") and s in r["shapes"] and r["status"] in ("admitted", "probe")
                         for r in rows)
                if not ok:
                    lacking.append(c)
            if lacking:
                missing.append((s, lacking))
        for s, lacking in missing:
            print("%-24s no row that may vote or waits for a probe in: %s" % (s, ", ".join(lacking)))
        print("shapes with a class missing: %d of %d" % (len(missing), len(shapes)))
        return 0
    print("rows by class and status (%d rows)" % len(rows))
    print("%-10s %s" % ("class", "  ".join("%8s" % s for s in STATUSES)))
    for c in CLASSES:
        n = {s: sum(1 for r in rows if r["class"] == c and r["status"] == s) for s in STATUSES}
        print("%-10s %s" % (c, "  ".join("%8d" % n[s] for s in STATUSES)))
    # a row with shapes null lists no bone yet: its status says why (a probe must count its bones, or it is held
    # or refused); the lines below add up to the total
    nulls = [r for r in rows if r.get("shapes") is None]
    print("rows with shapes null (no bone listed yet): %d" % len(nulls))
    for st, label in (("admitted", "admitted"), ("probe", "waiting for a probe to count their bones"),
                      ("held", "held"), ("refused", "refused")):
        print("  %-60s %d" % (label + " (status %s)" % st, sum(1 for r in nulls if r["status"] == st)))
    regions = []
    for s, reg in shapes:
        if reg not in regions:
            regions.append(reg)
    print("per bone region (distinct rows listing a shape of the region):")
    for reg in regions:
        names = [s for s, g in shapes if g == reg]
        cnt = {}
        for st in STATUSES:
            cnt[st] = sum(1 for r in rows if r["status"] == st and r.get("shapes") and any(s in r["shapes"] for s in names))
        cnt["vote"] = cnt["admitted"]
        cnt["wait"] = cnt["probe"]
        print("  %-8s shapes=%-3d may-vote=%-3d waiting=%-3d held=%-3d refused=%d" % (
            reg, len(names), cnt["vote"], cnt["wait"], cnt["held"], cnt["refused"]))
    print("per shape (may vote / waiting / held / refused):")
    for s, reg in shapes:
        c = {st: sum(1 for r in rows if r["status"] == st and r.get("shapes") and s in r["shapes"]) for st in STATUSES}
        print("  %-24s %-8s %3d / %3d / %3d / %3d" % (s, reg, c["admitted"], c["probe"], c["held"], c["refused"]))
    return 0


# ---------------------------------------------------------------------------------------------------------- licence reading
def read_licence(text):
    """The allow-set name a verdict's licence sentence gives, or None when it is not stated."""
    if not text:
        return None
    m = re.search(r"CC[ -]BY(-NC-SA|-NC-ND|-NC|-SA|-ND)\b", text)
    bare = re.search(r"CC[ -]BY[ -](\d\.\d)", text)
    named = re.search(r"Creative Commons Attribution (\d\.\d)", text)
    if m and (bare is None or m.start() < bare.start()):
        return "CC-BY-" + m.group(1)[1:] + "-" + (bare.group(1) if bare else "4.0")
    if bare and bare.group(1) in ("3.0", "4.0"):
        return "CC-BY-" + bare.group(1)
    if named:
        return "CC-BY-" + named.group(1)
    if re.search(r"\bCC0|cc-zero|CC0 1\.0", text):
        return "CC0-1.0"
    if re.search(r"Public Domain Mark|publicdomain/mark|NOT_IN_COPYRIGHT|PD-scan|PD-old|PD-US|[Pp]ublic [Dd]omain|\bPD\b", text):
        return "US-Gov-PD" if ("U.S. government" in text or "NLM" in text) else "PD"
    if re.search(r"\bMIT\b|mit-license", text):
        return "MIT"
    return None


# ---------------------------------------------------------------------------------------------------------- add-verdicts
def _verdicts_in(dirpath):
    out = []
    for f in sorted(glob.glob(os.path.join(dirpath, "*.verify.json"))):
        with open(f, "r", encoding="utf-8") as fh:
            d = json.load(fh)
        vs = d["verdicts"] if isinstance(d, dict) else d
        for v in vs:
            out.append((os.path.basename(f), v))
    return out


def _write(doc, path=None):
    """Write the ledger whole or not at all. The document is encoded first, so a value JSON or UTF-8 cannot write
    raises before any file is touched; the bytes then go to a new file beside the ledger and are moved over it in one
    step. A failed write or move leaves the ledger as it was and removes the new file. A ledger reached through a
    symlink is written where the link points, as an open() for writing wrote it, so the link stays a link."""
    path = os.path.realpath(path or LEDGER)
    data = (json.dumps(doc, indent=1, ensure_ascii=False) + "\n").encode("utf-8")
    folder = os.path.dirname(path)
    try:
        mode = os.stat(path).st_mode & 0o777      # the new file takes the ledger's own permissions
    except OSError:
        mode = 0o644
    fd, tmp = tempfile.mkstemp(prefix=".ledger-", suffix=".new", dir=folder)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def _append_reason(old, new):
    """Add a clause to a status_reason without losing what it says already (a repeat is not added twice)."""
    old = (old or "").strip()
    if not old:
        return new
    if new in old:
        return old
    return old + "; " + new


def _refusal_end(sha_before, path=None):
    """End a refused add-verdicts run. Nothing has been written (the rows are built on a copy), and the printed
    sha256 before and after shows it: they are equal."""
    sha_after = ledger_sha256(path)
    print("add-verdicts: nothing written; ledger sha256 before %s, after %s (%s)" % (
        sha_before, sha_after, "equal" if sha_before == sha_after else "CHANGED"))
    return 1


def add_verdicts(dirpath, path=None):
    """Take in a directory of *.verify.json verdicts by the rules of 13.2. decisions.json in the directory gives
    class, shapes, donor, donors, derived_from, region and merge_into for each new id; without a decision a new id is
    held. The rows are built on a copy and validate() runs on the whole result: when any rule breaks, nothing is
    written, each reason is printed and the exit code is 1 (a hostile shape or a donor collision is refused here)."""
    sha_before = ledger_sha256(path)
    doc = load(path)
    before = json.dumps(doc, sort_keys=True)
    work = json.loads(before)
    rows = work["rows"]
    idx = {}
    for r in rows:
        idx[r["id"]] = r
        for m in r.get("merged", []):
            idx[m] = r
    dec_path = os.path.join(dirpath, "decisions.json")
    dec = json.load(open(dec_path, encoding="utf-8")) if os.path.exists(dec_path) else {}
    added, merged, refused, kept, same_id = [], [], [], [], []
    for fname, v in _verdicts_in(dirpath):
        vid = v["id"]
        # the licence as the verdict itself reads it (its licence_read sentence), not a constant
        lic = read_licence(v.get("licence_read") or "")
        target = (dec.get(vid) or {}).get("merge_into")
        if target and vid not in idx:
            # the same source found by another search: one row, the merge named in it (13.2). A verdict given
            # merge_into meets the same gates as a new row (checker admission, licence in the allow-set); a refusal
            # stops the run with its reason printed and nothing written, so no refused copy ever joins a row.
            if target not in idx:
                print("  REFUSED %s: merge_into %s is not in the ledger" % (vid, target))
                return _refusal_end(sha_before, path)
            if not v.get("admitted"):
                print("  REFUSED %s (merge_into %s): the checker did not admit it (%s)" % (
                    vid, target, (v.get("problems") or "refused")[:120]))
                return _refusal_end(sha_before, path)
            if lic not in ALLOW:
                print("  REFUSED %s (merge_into %s): licence not read as an allowed licence (%s)" % (vid, target, lic))
                return _refusal_end(sha_before, path)
            r = idx[target]
            r.setdefault("merged", []).append(vid)
            idx[vid] = r
            merged.append((vid, r["id"]))
            print("  merged  %s into %s" % (vid, r["id"]))
            continue
        if vid in idx:
            r = idx[vid]
            if vid == r["id"]:
                same_id.append(vid)
                print("  same id %s is already a row (counted, no change)" % vid)
            else:
                print("  already merged %s into %s (no change)" % (vid, r["id"]))
            if not v.get("admitted") and r["status"] in ("admitted", "probe"):
                kept.append(r["id"])
                print("  KEPT status %s of %s: the new verdict refuses it (%s)" % (
                    r["status"], r["id"], (v.get("problems") or "")[:120]))
            continue
        if not v.get("admitted"):
            status, reason = "refused", "checker: " + (v.get("problems") or "refused")[:300]
        elif lic not in ALLOW:
            status, reason = "refused", "licence not read as an allowed licence (%s)" % lic
        elif vid not in dec:
            status, reason = "held", "awaiting class and shapes: no decisions.json entry for this id"
        else:
            status, reason = "probe", "checker-admitted; file not yet fetched and hashed on a runner"
        d = dec.get(vid, {})
        new = {
            "kind": "source", "id": vid, "class": d.get("class", "images"), "shapes": d.get("shapes"),
            "donor": d.get("donor", "%s:%s" % (vid, "single")), "donors": d.get("donors"),
            "derived_from": d.get("derived_from"), "member_of": None, "status": status, "status_reason": reason,
            "title": v.get("credit") or vid, "creators": None, "url": v.get("evidence_url"),
            "fetch": {"kind": "url", "address": v.get("evidence_url")} if v.get("evidence_url") else None,
            "sha256": None, "bytes": None, "licence": lic, "licence_url": LICENCE_URL.get(lic),
            "licence_evidence": v.get("evidence_url"), "licence_read": v.get("licence_read"),
            "upstream": {"status": "none", "ids": []}, "sex": None, "age": None, "sides_in_view": None,
            "posture": None, "modality": None, "resolution_mm": None, "units_stated": None, "view": None,
            "calibrated_mm_per_px": None, "trace": None, "erase": [], "credit": v.get("credit"),
            "region": [d.get("region", "unknown")], "merged": [], "gives": (v.get("useful_for_shape") or "")[:400],
        }
        if new["shapes"] == []:
            new["concerns"] = new["gives"] or "concerns no bone"
        rows.append(new)
        idx[vid] = new
        if status == "refused":
            refused.append(vid)
        added.append((vid, status))
        print("  added   %s as %s (%s)" % (vid, status, reason[:90]))
    # every rule of 13.2 on the rows as they would be written (shape ids, donors, licences, derived and member rules)
    errs = validate(rows)
    if errs:
        for rid, why in errs:
            print("  REFUSED %s: %s" % (rid, why))
        print("add-verdicts: %d rule(s) broken" % len(errs))
        return _refusal_end(sha_before, path)
    after = json.dumps(work, sort_keys=True)
    if before != after:
        _write(work, path)
    print("rows added %d, merged %d, refused %d, same-id duplicates %d, kept at a stronger status %d" % (
        len(added), len(merged), len(refused), len(same_id), len(kept)))
    print("ledger sha256 %s%s" % (ledger_sha256(path), "" if before != after else " (unchanged)"))
    return 0


# ---------------------------------------------------------------------------------------------------------- merge-probe
# fullmatch, not match with $: '$' also matches before a trailing newline, which let a 65-character value through
SHA_RE = re.compile(r"[0-9a-f]{64}")


def _utf8_ok(s):
    """A str UTF-8 can write. JSON's \\ud800 reads into a lone surrogate, which no encoder accepts."""
    if not isinstance(s, str):
        return False
    try:
        s.encode("utf-8")
    except UnicodeEncodeError:
        return False
    return True


def _https_ok(a):
    """An address the fetcher can request: text UTF-8 can write, starting https://, that urllib.parse.urlsplit reads
    with a host. 'https://[' makes urlsplit raise ValueError and 'https:///x' has no host; both are refusals here, so
    a row is never admitted with an address its fetch would refuse. The port is read too, as the fetch reads it, and
    an address carrying a user or password is refused as the fetch refuses it: the ledger is public."""
    if not _utf8_ok(a) or not a.startswith("https://"):
        return False
    try:
        p = urllib.parse.urlsplit(a)
        p.port          # a port that is not a number from 0 to 65535 raises ValueError here
        return bool(p.hostname) and not (p.username or p.password)
    except ValueError:
        return False


def probe_entry_faults(res):
    """Why a successful probe entry may not be written into the ledger (empty list when it may)."""
    faults = []
    if not isinstance(res.get("sha256"), str) or SHA_RE.fullmatch(res["sha256"]) is None:
        faults.append("sha256 is not 64 lowercase hex characters")
    b = res.get("bytes")
    if not isinstance(b, int) or isinstance(b, bool) or b < 0:
        faults.append("bytes is not a non-negative integer")
    if not _https_ok(res.get("address")):
        faults.append("address is not an https address with a host")
    return faults


def _member_ok(name):
    """A member name that stays inside a folder (the rule of avg_fetch._member_ok, copied: the ledger does not
    import the fetcher): 1 to 1024 characters, no backslash, colon or NUL, not absolute, no part '', '.' or '..'."""
    if not isinstance(name, str) or not (0 < len(name) <= 1024):
        return False
    if any(c in name for c in "\\:\x00") or name.startswith("/"):
        return False
    return all(part not in ("", ".", "..") for part in name.split("/"))


def manifest_sha256(files):
    """The sha256 that stands for a list of files: one line 'member or name<TAB>bytes<TAB>sha256' per file, the
    files sorted by (name, member or ''), as UTF-8. The probe computes the same digest over what it measured, so a
    list that was cut, extended or edited on the way no longer gives the entry's sha256."""
    lines = ["%s\t%d\t%s\n" % (f.get("member") or f["name"], f["bytes"], f["sha256"])
             for f in sorted(files, key=lambda f: (f["name"], f.get("member") or ""))]
    return hashlib.sha256("".join(lines).encode("utf-8")).hexdigest()


def probe_files(res):
    """The file list of a record's or an archive's probe entry, as the ledger keeps it: (files, None), or
    (None, reason) when the list is malformed. Each file keeps name, address, bytes, sha256, its member when it has
    one, and the bones and sides its surfaces were read as; counts, extents and surfaces are not copied. The reasons
    name a position and a field, never the value, so a value that cannot be printed is never printed."""
    try:
        src = res.get("files")
        if not isinstance(src, list):
            return None, "files is not a list"
        if not src:
            return None, "the file list is empty"
        out = []
        for n, e in enumerate(src):
            at = "file %d: " % n
            if not isinstance(e, dict):
                return None, at + "not a mapping"
            name, addr, b, sha = e.get("name"), e.get("address"), e.get("bytes"), e.get("sha256")
            if not isinstance(name, str) or not name or not _utf8_ok(name):
                return None, at + "name is not a non-empty string UTF-8 can write"
            if not _https_ok(addr):
                return None, at + "address is not an https address with a host, as text UTF-8 can write"
            if not isinstance(b, int) or isinstance(b, bool) or b < 0:
                return None, at + "bytes is not a non-negative integer"
            if not isinstance(sha, str) or SHA_RE.fullmatch(sha) is None:
                return None, at + "sha256 is not 64 lowercase hex characters"
            f = {"name": name, "address": addr, "bytes": b, "sha256": sha}
            if "member" in e:
                if not _member_ok(e["member"]) or not _utf8_ok(e["member"]):
                    return None, at + "member is not a name that stays inside the folder"
                f["member"] = e["member"]
            surfaces = e.get("surfaces")
            if surfaces is None:
                surfaces = []
            if not isinstance(surfaces, list):
                return None, at + "surfaces is not a list"
            bones, sides = set(), set()
            for s in surfaces:
                if not isinstance(s, dict):
                    continue
                bone, side = s.get("bone"), s.get("side")
                if bone is not None:
                    if not isinstance(bone, str) or not bone or not _utf8_ok(bone):
                        return None, at + "a bone is not a non-empty string UTF-8 can write"
                    bones.add(bone)
                if isinstance(side, str) and side in ("L", "R"):
                    sides.add(side)
            f["bones"], f["sides"] = sorted(bones), sorted(sides)
            out.append(f)
        if manifest_sha256(out) != res.get("sha256"):
            return None, "the file list does not give the entry's sha256 (its manifest differs)"
        total, whole = sum(f["bytes"] for f in out), res.get("bytes")
        if not isinstance(whole, int) or isinstance(whole, bool) or whole != total:
            return None, "the entry's bytes is not the sum of its files' bytes"
        return out, None
    except Exception as e:      # a list this odd is refused like any other; merge-probe must not stop on it
        return None, "the file list could not be read (%s)" % type(e).__name__


REASON_UNWRITABLE = "the probe's reason is not writable as UTF-8"
PROBE_PENDING = "checker-admitted; file not yet fetched and hashed on a runner"


def merge_probe(probe_path, path=None):
    """Move probed rows to admitted. A probe result is {"results": [{"id", "ok", "sha256", "bytes", "address"} ...]}
    (or a plain list). A held or refused row is never moved; a failed probe leaves the row as probe with its reason.
    The outcome is appended to status_reason, never written over it, so the doubts a ruling names (vhp-nlm-ct-male-female
    ruling 2; the share-alike wording of bodyparts3d-2025-cc-by) stay. A successful entry with a malformed sha256, bytes
    or address is refused and printed, and changes nothing. A row whose licence is not in ALLOW is never moved or
    changed (every path that writes a row passes the licence gate). An entry measured as a record or an archive also
    writes the list of files it measured into the row's fetch (probe_files), which is what avg_fetch fetches by; a
    malformed list refuses the entry and changes nothing."""
    doc = load(path)
    idx = _index(doc)
    for r in doc["rows"]:
        for m in r.get("merged", []):
            idx.setdefault(m, r)
    with open(probe_path, "r", encoding="utf-8") as f:
        pd = json.load(f)
    results = pd["results"] if isinstance(pd, dict) else pd
    merged = 0
    for res in results:
        # an entry that cannot name a row is passed over; its id is not printed, because it may not be printable
        if not isinstance(res, dict):
            print("  not moved: a probe entry is not a mapping")
            continue
        rid = res.get("id")
        if not _utf8_ok(rid):
            print("  not moved: a probe entry's id is not a string UTF-8 can write")
            continue
        r = idx.get(rid)
        if r is None:
            print("  not moved %s: not in the ledger" % rid)
            continue
        if r["id"] != rid:
            print("  not moved %s: it is merged into row %s; probe the row id" % (rid, r["id"]))
            continue
        if r["status"] in ("held", "refused"):
            print("  not moved %s: the row is %s (held or refused rows are never fetched or admitted)" % (rid, r["status"]))
            continue
        if r["status"] == "admitted":
            print("  already admitted %s" % rid)
            continue
        lic = r.get("licence")
        if not isinstance(lic, str) or lic not in ALLOW:
            # the licence gate of every path that writes a row: nothing of the row changes, not even its reason
            print("  not moved %s: licence %s is not in the allow-set" % (rid, lic if _utf8_ok(lic) else ascii(lic)))
            continue
        if res.get("ok") and res.get("sha256"):
            faults = probe_entry_faults(res)
            if faults:
                print("  refused probe entry %s: %s" % (rid, "; ".join(faults)))
                continue
            files = None
            if res.get("kind") in ("record", "archive"):
                # many files behind one sha256: the list is checked whole before anything of the row is written
                files, why = probe_files(res)
                if files is None:
                    print("  refused probe entry %s: %s" % (rid, why))
                    continue
            r["status"] = "admitted"
            r["sha256"] = res["sha256"]
            r["bytes"] = res.get("bytes")
            if res.get("address"):
                r["fetch"] = dict(r.get("fetch") or {}, address=res["address"])
            if files is not None:
                r["fetch"] = dict(r.get("fetch") or {}, address=res["address"], files=files)
            # the pending clause is now false; every other clause (the doubts) is kept
            old = (r.get("status_reason") or "").replace(PROBE_PENDING, "").strip("; ")
            r["status_reason"] = _append_reason(old, "probed on a runner: sha256 and bytes written by merge-probe")
            merged += 1
            print("  admitted %s sha256 %s bytes %s" % (rid, res["sha256"][:16], res.get("bytes")))
        else:
            why = res.get("reason") or "no sha256 returned"
            if not _utf8_ok(why):
                # a reason the ledger could not hold (a lone surrogate, or not text) would stop the write
                why = REASON_UNWRITABLE
            r["status_reason"] = _append_reason(r.get("status_reason"), "probe failed: " + why)
            print("  probe failed %s: %s (stays probe)" % (rid, why))
    changed = json.dumps(doc, sort_keys=True) != json.dumps(load(path), sort_keys=True)
    if changed:
        _write(doc, path)
    print("merged %d" % merged)
    print("ledger sha256 %s" % ledger_sha256(path))
    return 0


# ---------------------------------------------------------------------------------------------------------- credits
def credits(group, used_path, path=None):
    """Write AVG_CREDITS.md for the ids in used_path (a JSON list, or {"used": [...]})."""
    with open(used_path, "r", encoding="utf-8") as f:
        u = json.load(f)
    ids = sorted(set(u["used"] if isinstance(u, dict) else u))
    idx = _index(load(path))
    lines = ["# Credits: the all-sources average (group %s)" % group, ""]
    if not ids:
        lines.append("No source is used by a committed average yet: this is the output for an empty build.")
    else:
        lines.append("Every source below is averaged into the consensus shape. Each licence is in the allow-set of CONSENSUS.md 13.2.")
        lines.append("")
        for i in ids:
            r = idx.get(i)
            if r is None:
                raise SystemExit("credits: %s is not in the ledger" % i)
            if r["status"] != "admitted":
                raise SystemExit("credits: refused, %s is %s, not admitted (only an admitted row is credited)" % (i, r["status"]))
            lines.append("- %s (`%s`), licence %s. %s Change made: averaged into the consensus shape." % (
                r.get("title") or i, i, r.get("licence"), r.get("credit") or "Credit as in the licence record."))
    text = "\n".join(lines) + "\n"
    with open(CREDITS, "w", encoding="utf-8") as f:
        f.write(text)
    print("wrote %s (%d sources)" % (CREDITS, len(ids)))
    return 0


# ---------------------------------------------------------------------------------------------------------- A1
def check_A1(ctx):
    """A1 (licences and credits) for the ids of the job's spec: each is an admitted row, or a member of an admitted
    archive; its licence is in the allow-set; its evidence and read date are present; its upstream is stated or none;
    it has a sha256. An empty spec passes (an empty build)."""
    spec = ctx.get("spec") or {}
    ids = spec.get("sources") or spec.get("ids") or []
    path = ctx.get("ledger")
    if not ids:
        return "PASS", "empty build: no ids in the spec; ledger sha256 %s" % ledger_sha256(path)[:16]
    idx = _index(load(path))
    bad = []
    for i in ids:
        r = idx.get(i)
        if r is None:
            bad.append("%s unknown" % i)
            continue
        if r["status"] != "admitted":
            bad.append("%s is %s" % (i, r["status"]))
            continue
        if r.get("licence") not in ALLOW or not r.get("licence_evidence") or not r.get("licence_read"):
            bad.append("%s licence evidence incomplete" % i)
            continue
        kind = (r.get("fetch") or {}).get("kind")
        if not r.get("sha256") and kind != "trace" and r.get("kind") != "reference":
            bad.append("%s is admitted but has no sha256" % i)
            continue
        if (r.get("upstream") or {}).get("status") not in ("stated", "none"):
            bad.append("%s upstream not stated" % i)
            continue
    if bad:
        return "FAIL", "%d of %d ids fail: %s" % (len(bad), len(ids), "; ".join(bad))
    return "PASS", "%d ids admitted with allow-set licences" % len(ids)


# ---------------------------------------------------------------------------------------------------------- main
def main(argv):
    if not argv:
        print(__doc__)
        return 2
    cmd = argv[0]
    if cmd == "selftest":
        return selftest()
    if cmd == "counts":
        return counts(silent="--silent" in argv)
    if cmd == "add-verdicts":
        return add_verdicts(argv[1])
    if cmd == "merge-probe":
        return merge_probe(argv[1])
    if cmd == "credits":
        return credits(argv[1], argv[2])
    if cmd == "sha":
        print(ledger_sha256())
        return 0
    if cmd == "check":
        spec = json.load(open(argv[argv.index("--spec") + 1]))
        v, t = check_A1({"spec": spec})
        print("A1 %s %s" % (v, t))
        return 0 if v == "PASS" else 1
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
