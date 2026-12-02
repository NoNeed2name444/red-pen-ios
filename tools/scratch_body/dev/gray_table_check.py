#!/usr/bin/env python3
"""Check a skeleton/gray_<unit>.json table against the text of Gray's 1918 scan.

Every entry that carries a page and words must really be on that page: the words are looked for on the printed page
and its two neighbours, exactly first and then allowing for the scan's reading errors (a few wrong letters).  The
shapes the table names must exist in skeleton/bones.json.  Nothing here judges completeness: that needs a reader.

    python3 dev/gray_table_check.py skeleton/gray_arm.json --pages <dir of p0001.txt ...>
    python3 dev/gray_table_check.py skeleton/gray_arm.json --pdf <the scan>        (slower: runs pdftotext per page)

In the 1918 scan the PDF page index is the printed page number.  Exit 0 when every quote is found.
"""
import argparse
import difflib
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BONES = os.path.join(HERE, "..", "skeleton", "bones.json")
KINDS = {"point", "curve", "ring", "region", "sheet"}
WHY = {"variant", "deformity", "soft tissue", "relation", "inner structure"}
FUZZY = 0.88          # share of matching characters that still counts as the same sentence


def norm(s):
    s = s.replace("­", "").replace("-\n", "")
    s = re.sub(r"[^a-z0-9]+", " ", s.lower())
    return " ".join(s.split())


class Pages:
    def __init__(self, pages_dir=None, pdf=None):
        self.dir, self.pdf, self.cache = pages_dir, pdf, {}

    def text(self, n):
        if n not in self.cache:
            raw = ""
            if n >= 1:
                if self.dir:
                    path = os.path.join(self.dir, "p%04d.txt" % n)
                    if os.path.exists(path):
                        raw = open(path, encoding="utf-8", errors="replace").read()
                elif self.pdf:
                    raw = subprocess.run(["pdftotext", "-f", str(n), "-l", str(n), self.pdf, "-"],
                                         capture_output=True, text=True).stdout
            self.cache[n] = norm(raw)
        return self.cache[n]

    def find(self, page, words):
        """(found, page it was found on, score)."""
        want = norm(words)
        if not want:
            return False, None, 0.0
        best = (0.0, None)
        for n in (page, page - 1, page + 1):
            have = self.text(n)
            if want in have:
                return True, n, 1.0
            toks, wt = have.split(), want.split()
            k = len(wt)
            first = set(wt[:3])
            for i in range(0, max(1, len(toks) - k + 1)):
                if not first.intersection(toks[i:i + 4]):
                    continue                      # cheap filter: a window must share one of the first words
                r = difflib.SequenceMatcher(None, want, " ".join(toks[i:i + k]), autojunk=False).ratio()
                if r > best[0]:
                    best = (r, n)
        return best[0] >= FUZZY, best[1], best[0]


def walk(node, path, out):
    """Collect every dict that carries both a page and words (or a caption)."""
    if isinstance(node, dict):
        if "page" in node and ("words" in node or "caption" in node):
            out.append((path, node))
        for k, v in node.items():
            walk(v, path + [str(k)], out)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            label = v.get("name") or v.get("id") or v.get("fig") or i if isinstance(v, dict) else i
            walk(v, path + [str(label)], out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("table")
    ap.add_argument("--pages")
    ap.add_argument("--pdf")
    ap.add_argument("--expect", help="comma-separated shape ids the table must cover")
    a = ap.parse_args()
    if not (a.pages or a.pdf):
        ap.error("give --pages or --pdf")
    doc = json.load(open(a.table))
    pages = Pages(a.pages, a.pdf)
    shapes = {s["shape"] for s in json.load(open(BONES))["shapes"]}
    bad = []

    entries = doc.get("entries", [])
    covered = set()
    for e in entries:
        for sid in ([e["id"]] if e.get("id") in shapes else []) + list(e.get("applies_to", [])):
            if sid not in shapes:
                bad.append("unknown shape id %r in entry %r" % (sid, e.get("id")))
            covered.add(sid)
        for p in e.get("parts", []):
            if p.get("kind") not in KINDS:
                bad.append("%s / %s: kind %r is not one of %s" % (e.get("id"), p.get("name"), p.get("kind"), sorted(KINDS)))
            if not p.get("page") or not p.get("words"):
                bad.append("%s / %s: a part needs a page and words" % (e.get("id"), p.get("name")))
        for o in e.get("other", []):       # named by Gray, but not a part of the adult bone (CONSENSUS-SKELETON.md 5)
            if o.get("why") not in WHY:
                bad.append("%s / other / %s: why %r is not one of %s" % (e.get("id"), o.get("name"), o.get("why"), sorted(WHY)))
            if not o.get("name") or not o.get("page") or not o.get("words"):
                bad.append("%s / other / %s: needs a name, a page and words" % (e.get("id"), o.get("name")))
    if a.expect:
        for sid in a.expect.split(","):
            if sid and sid not in covered:
                bad.append("shape %s has no entry and no typical entry that applies to it" % sid)

    quoted = []
    walk(doc, [], quoted)
    n_ok = n_fuzzy = 0
    for path, node in quoted:
        text = node.get("words") or node.get("caption")
        n = len(norm(text).split())
        if "words" in node and not (6 <= n <= 25):
            bad.append("%s: %d words quoted, 6 to 25 wanted" % ("/".join(path), n))
        try:
            page = int(node["page"])
        except (TypeError, ValueError):
            bad.append("%s: page %r is not a number" % ("/".join(path), node["page"]))
            continue
        ok, where, score = pages.find(page, text)
        if not ok:
            bad.append("%s: not found on p. %d or its neighbours (best %.2f): %r" % ("/".join(path), page, score, text[:90]))
        elif score < 1.0:
            n_fuzzy += 1
        else:
            n_ok += 1

    n_parts = sum(len(e.get("parts", [])) for e in entries)
    n_figs = sum(len(e.get("figures", [])) for e in entries)
    n_other = sum(len(e.get("other", [])) for e in entries)
    print("entries %d  shapes covered %d  parts %d  other %d  figures %d  quotes found exactly %d, allowing for scan errors %d, failed %d"
          % (len(entries), len(covered), n_parts, n_other, n_figs, n_ok, n_fuzzy,
             sum(1 for b in bad if "not found" in b)))
    for b in bad:
        print("FAIL", b)
    print("GRAY-TABLE", "PASS" if not bad else "FAIL (%d)" % len(bad))
    return 0 if not bad else 1


if __name__ == "__main__":
    sys.exit(main())
