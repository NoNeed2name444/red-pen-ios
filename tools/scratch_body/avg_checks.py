#!/usr/bin/env python3
"""avg_checks.py: the registry of the average's acceptance checks (CONSENSUS.md 9.3).

  python3 avg_checks.py --check A1,A6 [--group tar] [--work <dir>] [--out <dir>]... [--spec <spec.json>]
  python3 avg_checks.py --list

Each ID's code is check_A<n>(ctx) -> (verdict, text) in the module that owns it, imported only
when asked for. One line per ID: "A<n> PASS|FAIL|NOT-BUILT <text>". Exit 0 only when every
requested ID is PASS; an unknown ID is an error (exit 2). Standard library only.
"""
import argparse, importlib, importlib.util, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))

# ID -> owner modules, the first being the one that must exist (CONSENSUS.md 9.3 and 13.1; A20 from
# CONSENSUS-SKELETON.md 2). A later owner adds its part when it is there and defines the same check.
TABLE = {
    "A0": ("phantom population", ["avg_phantom"]),
    "A1": ("licences and credits", ["avg_ledger"]),
    "A2": ("nothing raw", ["avg_job"]),
    "A3": ("registration gates", ["avg_register"]),
    "A4": ("it is the average", ["avg_combine"]),
    "A5": ("abstention honoured", ["avg_combine"]),
    "A6": ("named features survive", ["avg_features"]),
    "A7": ("not jagged, faceted or stepped", ["avg_warp"]),
    "A8": ("the group fits", ["avg_warp"]),
    "A9": ("report complete", ["avg_report"]),
    "A10": ("rebuildable and pinned", ["avg_encode", "avg_role_compare"]),
    "A11": ("stable", ["avg_combine"]),
    "A12": ("posture", ["avg_combine"]),
    "A13a": ("side", ["avg_register", "avg_project"]),
    "A13b": ("sex and size", ["avg_combine"]),
    "A14": ("picture votes", ["avg_project"]),
    "A15": ("resolution", ["avg_register"]),
    "A16": ("budget", ["avg_job"]),
    "A17": ("job harness", ["avg_job", "dev/avg_dispatch"]),
    "A18": ("census merge", ["avg_ledger"]),
    "A19": ("B-spline", ["avg_bspline"]),
    "A20": ("start bias", ["avg_skeleton"]),
}


def load(mod):
    """The module, or None when its file is absent. dev/ modules are loaded from their path."""
    if "/" in mod:
        path = os.path.join(HERE, mod + ".py")
        if not os.path.isfile(path):
            return None
        spec = importlib.util.spec_from_file_location(mod.replace("/", "_"), path)
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        return m
    try:
        return importlib.import_module(mod)
    except ModuleNotFoundError as e:
        if e.name == mod:
            return None
        raise


def run_one(cid, ctx):
    fn = "check_" + cid
    mods = TABLE[cid][1]
    verdicts, texts = [], []
    for i, mod in enumerate(mods):
        try:
            m = load(mod)
        except Exception as e:                 # an owner that does not import is a failure, not "not built"
            return "FAIL", "%s does not import: %s: %s" % (mod, type(e).__name__, str(e)[:120])
        if m is None or not hasattr(m, fn):
            if i == 0:
                return "NOT-BUILT", "%s %s" % (mod, "has no " + fn if m else "is absent")
            continue
        try:
            v, t = getattr(m, fn)(dict(ctx))
        except Exception as e:
            v, t = "FAIL", "%s raised %s: %s" % (fn, type(e).__name__, str(e)[:120])
        verdicts.append(v if v in ("PASS", "FAIL") else "FAIL")
        texts.append(str(t) if len(mods) == 1 else "%s: %s" % (mod, t))
    return ("PASS" if all(v == "PASS" for v in verdicts) else "FAIL"), "; ".join(texts)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--check", help="comma-separated IDs, e.g. A1,A6,A13a")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--group", default="tar")
    ap.add_argument("--work", default=os.environ.get("SCRATCH_OUT"))
    ap.add_argument("--out", action="append", help="a result directory; repeat it for several (A16 judges each)")
    ap.add_argument("--spec")
    a = ap.parse_args(argv)
    if a.list:
        for cid, (what, mods) in TABLE.items():
            print("%-5s %-32s %s" % (cid, what, ", ".join(mods)))
        return 0
    if not a.check:
        ap.error("--check or --list")
    ids = [x.strip() for x in a.check.split(",") if x.strip()]
    unknown = [x for x in ids if x not in TABLE]
    if unknown or not ids:
        sys.stderr.write("error: unknown ID %s (known: %s)\n" % (", ".join(unknown) or "(none)", " ".join(TABLE)))
        return 2
    ctx = {"group": a.group, "work": a.work}
    if a.out:
        ctx["outs"] = a.out
        ctx["out"] = a.out[0]
    if a.spec:
        with open(a.spec) as f:
            ctx["spec"] = json.load(f)
    if HERE not in sys.path:
        sys.path.insert(0, HERE)
    bad = 0
    for cid in ids:
        v, t = run_one(cid, ctx)
        print("%s %s %s" % (cid, v, t))
        sys.stdout.flush()
        bad += v != "PASS"
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
