#!/usr/bin/env python3
"""avg_dispatch.py: writes the job directories of the all-sources average, names them, packs them for the
Scratch build workflow and dispatches them (CONSENSUS.md 13.1 and 13.4). It runs here, never on the runner.

  python3 dev/avg_dispatch.py job --role dummy --group tar --build t0r --name avg-t0r-dummy-1 \
        [--dummy JSON] [--prev BRANCH@SHA ...] [--template-ref BRANCH@SHA] [--ledger-sha HEX] \
        [--file avg_x.py ...] [--send]
  python3 dev/avg_dispatch.py plan --build b1 --shards 8 --rounds 2 --group tar [--group spine ...]
  python3 dev/avg_dispatch.py selftest

`job` writes <scratch>/jobs/<name>/ (run.sh and spec.json), checks the name, packs the request with
tools/scratch_ci.py from a private snapshot of the base commit plus the named files, and prints the gh api
dispatch command. With --send it dispatches, waits for the run and fetches its results. `plan` prints the
jobs of a whole build in order, without touching the network. Standard library only.
"""
import argparse, base64, io, json, os, re, shutil, subprocess, sys, tarfile, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
BASE = "f6d67940a1d68bbcf94ed08a8011b86983b2460b"       # the pushed base commit of every job
BRANCH = "claude/stethoscore-medical-sciences-isw7di"   # the branch the workflow is dispatched on
SLUG = "NoNeed2name444/red-pen-ios"
MINUTES = 45
FILES = ["avg_job.py"]                                 # the runner's own files; --file adds others
NAME_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,39}$")     # as in scratch_ci.py: at most 40 characters
ROLES = {"template", "shard", "combine", "dummy"}

# The run.sh of CONSENSUS.md 13.4, unchanged.
RUN_SH = """#!/bin/bash
set -euo pipefail
SPEC="$(pwd)/job/spec.json"
cd "$SRC/tools/scratch_body"
python3 avg_job.py --spec "$SPEC" --work "$SCRATCH_OUT" --out "$OUT"
"""


def scratch_dir():
    d = os.environ.get("SCRATCH_OUT")
    if not d:
        raise SystemExit("SCRATCH_OUT is not set: export it to the task's scratch directory")
    return d


# ----------------------------------------------------------------- names

def name_problems(name, build, taken=()):
    """Why a job name may not be used (empty list: it may). A name is never reused, so 'taken' covers
    every branch on the remote and every name dispatched from here."""
    probs = []
    if not NAME_RE.match(name):
        probs.append("name %r is not lowercase letters, digits and dashes of at most 40 characters" % name)
    if build and ("-%s-" % build) not in ("-%s-" % name):
        probs.append("name %s does not carry build id %s" % (name, build))
    if name in taken:
        probs.append("name %s is taken (a result branch or an earlier dispatch)" % name)
    return probs


def remote_names():
    """The job names that already have a result branch on origin (shots/scratch-<name>)."""
    r = subprocess.run(["git", "-C", REPO, "ls-remote", "origin", "refs/heads/shots/scratch-*"],
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=120)
    if r.returncode:
        raise SystemExit("git ls-remote failed; the name cannot be checked: " + r.stderr.strip()[:200])
    return {line.split("refs/heads/shots/scratch-", 1)[1] for line in r.stdout.splitlines() if "refs/heads/shots/scratch-" in line}


def registry(scratch):
    """Names dispatched from this scratch directory (a name is reserved when its job is written)."""
    p = os.path.join(scratch, "dispatched.txt")
    if not os.path.isfile(p):
        return set()
    with open(p) as f:
        return {l.strip() for l in f if l.strip()}


def reserve(scratch, name):
    with open(os.path.join(scratch, "dispatched.txt"), "a") as f:
        f.write(name + "\n")


# ----------------------------------------------------------------- one job

def parse_ref(text):
    """'<name>@<sha>' -> {branch, commit} (the branch is shots/scratch-<name>)."""
    name, _, sha = text.partition("@")
    if not name or not re.match(r"^[0-9a-f]{40}$", sha):
        raise SystemExit("a result reference is <name>@<40 hex characters>, got %r" % text)
    return {"branch": "shots/scratch-" + name, "commit": sha}


def template_fingerprint(ref):
    """The fingerprint the template result carries (its template.json at the commit named), read here before
    the job is written and pinned in the spec, so the job can judge its own template before any download
    (A17). Only the branch's head is fetched into a scratch repository, never into this worktree's refs."""
    url = subprocess.run(["git", "-C", REPO, "remote", "get-url", "origin"], stdout=subprocess.PIPE,
                         stderr=subprocess.PIPE, text=True, timeout=120).stdout.strip()
    if not url:
        raise SystemExit("refused: no origin remote, so the template's fingerprint cannot be read")
    tmp = tempfile.mkdtemp(prefix="tplfp-", dir=scratch_dir())
    try:
        git = ["git", "-C", tmp]
        subprocess.run(["git", "init", "-q", "--bare", tmp], check=True)
        r = subprocess.run(git + ["fetch", "-q", "--depth=1", url, "refs/heads/" + ref["branch"]],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=600)
        if r.returncode or subprocess.run(git + ["rev-parse", "FETCH_HEAD"], stdout=subprocess.PIPE,
                                          text=True).stdout.strip() != ref["commit"]:
            raise SystemExit("refused: template %s is not at %s" % (ref["branch"], ref["commit"][:12]))
        r = subprocess.run(git + ["show", ref["commit"] + ":template.json"], stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE, text=True)
        if r.returncode:
            raise SystemExit("refused: template %s has no template.json" % ref["branch"])
        try:
            fp = json.loads(r.stdout).get("fingerprint")
        except (ValueError, AttributeError):
            fp = None
        if not isinstance(fp, dict) or not fp:
            raise SystemExit("refused: template.json of %s carries no fingerprint" % ref["branch"])
        return fp
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def make_spec(name, role, group, build, round_no=None, prev=(), template_ref=None, ledger_sha=None, dummy=None):
    spec = {"role": role, "group": group, "build": build, "name": name, "code_commit": BASE}
    if round_no is not None:
        spec["round"] = round_no
    if ledger_sha:
        spec["ledger_sha256"] = ledger_sha
    if template_ref:
        spec["template_ref"] = template_ref
    if prev:
        spec["prev"] = list(prev)
    if dummy is not None:
        spec["dummy"] = dummy
    return spec


def write_job(jobdir, spec):
    """jobdir/run.sh and jobdir/spec.json: the directory scratch_ci.py packs as job/."""
    os.makedirs(jobdir, exist_ok=True)
    with open(os.path.join(jobdir, "run.sh"), "w") as f:
        f.write(RUN_SH)
    os.chmod(os.path.join(jobdir, "run.sh"), 0o755)
    with open(os.path.join(jobdir, "spec.json"), "w") as f:
        json.dump(spec, f, indent=1)
        f.write("\n")


def snapshot(files, scratch):
    """A private tree: the base commit's tools/ (from git, not the worktree) plus the named files of this
    worktree, so that the request holds only what the job needs."""
    snap = tempfile.mkdtemp(prefix="snap-", dir=scratch)
    raw = subprocess.run(["git", "-C", REPO, "archive", "--format=tar", BASE, "tools"],
                         stdout=subprocess.PIPE, check=True).stdout
    with tarfile.open(fileobj=io.BytesIO(raw)) as t:
        t.extractall(snap, filter="data")
    for rel in files:
        src = os.path.join(REPO, "tools", "scratch_body", rel)
        if not os.path.isfile(src):
            raise SystemExit("--file %s is not in tools/scratch_body" % rel)
        dst = os.path.join(snap, "tools", "scratch_body", rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copyfile(src, dst)
    return snap


def pack(jobdir, files, scratch):
    """The request text (base64 of a gzip tar), built by tools/scratch_ci.py from the snapshot."""
    snap = snapshot(files, scratch)
    req = os.path.join(jobdir, "req.b64")
    r = subprocess.run([sys.executable, os.path.join(REPO, "tools", "scratch_ci.py"), "pack", "--sha", BASE,
                        "--src", snap, "--job", jobdir, "--out", req], stderr=subprocess.PIPE, text=True)
    shutil.rmtree(snap, ignore_errors=True)
    if r.returncode:
        raise SystemExit("scratch_ci.py pack refused the job: " + r.stderr.strip()[-400:])
    sys.stderr.write(r.stderr)
    with open(req) as f:
        return f.read(), req


def dispatch_line(name, req_path):
    """The gh api command, as the person would run it (the request read from its file)."""
    return ('gh api repos/%s/actions/workflows/scratch-build.yml/dispatches -X POST -f ref=%s '
            '-f "inputs[name]=%s" -f "inputs[sha]=%s" -f "inputs[request]=$(cat %s)" -f "inputs[minutes]=%d"'
            % (SLUG, BRANCH, name, BASE, req_path, MINUTES))


def send(name, req_text, scratch):
    """Dispatch, wait for the run, fetch the results. Arguments go to gh as a list: no shell."""
    args = ["gh", "api", "repos/%s/actions/workflows/scratch-build.yml/dispatches" % SLUG, "-X", "POST",
            "-f", "ref=" + BRANCH, "-f", "inputs[name]=" + name, "-f", "inputs[sha]=" + BASE,
            "-f", "inputs[request]=" + req_text, "-f", "inputs[minutes]=%d" % MINUTES]
    r = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if r.returncode:
        raise SystemExit("dispatch failed (gh exit %d): %s" % (r.returncode, r.stderr.strip()[-300:]))
    print("dispatched %s" % name)
    # ci_status --wait follows the branch's latest run, which can be an earlier job's, so it is not used here:
    # this waits for the job's own result branch (the workflow pushes it when the job ends), then fetches it.
    deadline = time.time() + (MINUTES + 10) * 60
    while not result_branch(name):
        if time.time() > deadline:
            raise SystemExit("no result branch shots/scratch-%s after %d minutes" % (name, MINUTES + 10))
        time.sleep(30)
    dest = os.path.join(scratch, "results", name)
    fetch = subprocess.run([sys.executable, os.path.join(REPO, "tools", "scratch_ci.py"), "fetch", name, "--to", dest])
    try:
        with open(os.path.join(dest, "meta.json")) as f:
            code = 0 if json.load(f).get("exit_code") == 0 else 1
    except (OSError, ValueError, AttributeError):
        code = 1                                   # no readable meta.json: the job did not finish cleanly
    return code, fetch.returncode, dest


def result_branch(name):
    """True when the job's result branch (shots/scratch-<name>) is on origin."""
    r = subprocess.run(["git", "-C", REPO, "ls-remote", "origin", "refs/heads/shots/scratch-" + name],
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=120)
    return r.returncode == 0 and ("refs/heads/shots/scratch-%s" % name) in r.stdout


def job(a):
    scratch = scratch_dir()
    if a.role not in ROLES:
        raise SystemExit("role must be one of %s" % " ".join(sorted(ROLES)))
    taken = remote_names() | registry(scratch)
    probs = name_problems(a.name, a.build, taken)
    if probs:
        raise SystemExit("refused: " + "; ".join(probs))
    ledger = a.ledger_sha
    if ledger is None and a.role != "dummy":
        sys.path.insert(0, os.path.join(REPO, "tools", "scratch_body"))
        try:
            import avg_ledger                      # another task's module; absent means no sha here
            ledger = avg_ledger.ledger_sha256()
        except ImportError:
            raise SystemExit("refused: --ledger-sha is needed for role %s (avg_ledger is not importable)" % a.role)
    prev = [parse_ref(x) for x in a.prev]
    tref = parse_ref(a.template_ref) if a.template_ref else None
    if tref:
        tref["fingerprint"] = template_fingerprint(tref)
    dummy = json.loads(a.dummy) if a.dummy else None
    spec = make_spec(a.name, a.role, a.group, a.build, a.round, prev, tref, ledger, dummy)
    jobdir = os.path.join(scratch, "jobs", a.name)
    if os.path.exists(jobdir):
        raise SystemExit("refused: %s already has a job directory" % jobdir)
    write_job(jobdir, spec)
    reserve(scratch, a.name)
    text, req = pack(jobdir, FILES + a.file, scratch)
    print("request: %d characters of base64 (limit 60000) at %s" % (len(text), req))
    print("spec: %s" % json.dumps(spec))
    print(dispatch_line(a.name, req))
    if a.send:
        code, fcode, dest = send(a.name, text, scratch)
        print("results in %s (fetch exit %d)" % (dest, fcode))
        return code if code else fcode
    return 0


# ----------------------------------------------------------------- the whole build (dry run)

def plan_jobs(build, groups, shards, rounds, ledger_sha=None):
    """The jobs of a build, in order, for each group: template, then per round its shards and their combine.
    Each job: name, role, group, round, template (a name or None), prev (names, pinned when the job starts)."""
    jobs = []
    for code in groups:
        tpl = "avg-%s-%s-tpl" % (code, build)
        jobs.append({"name": tpl, "role": "template", "group": code, "round": 0, "template": None, "prev": []})
        last_cmb = None
        for r in range(1, rounds + 1):
            names = []
            for k in range(1, shards + 1):
                name = "avg-%s-%s-r%d-ct%02d" % (code, build, r, k)
                names.append(name)
                jobs.append({"name": name, "role": "shard", "group": code, "round": r, "template": tpl,
                             "prev": [last_cmb] if last_cmb else []})
            cmb = "avg-%s-%s-r%d-cmb" % (code, build, r)
            jobs.append({"name": cmb, "role": "combine", "group": code, "round": r, "template": tpl,
                         "prev": names + ([last_cmb] if last_cmb else [])})
            last_cmb = cmb
    return jobs


def plan(a):
    groups = a.group or ["tar"]
    jobs = plan_jobs(a.build, groups, a.shards, a.rounds)
    seen, bad = set(), []
    for j in jobs:
        if j["name"] in seen:
            bad.append("name %s is shared" % j["name"])
        seen.add(j["name"])
        bad += name_problems(j["name"], a.build)
    print("%-3s %-26s %-9s %-5s %-30s %s" % ("#", "name", "role", "round", "template", "prev (pinned when the job starts)"))
    for i, j in enumerate(jobs, 1):
        print("%-3d %-26s %-9s %-5d %-30s %s" % (i, j["name"], j["role"], j["round"],
                                                  j["template"] or "-", ", ".join(j["prev"]) or "-"))
    print("%d jobs for %d group(s): %d names unique, longest %d characters, every name carries build %s and its group"
          % (len(jobs), len(groups), len(seen), max(len(j["name"]) for j in jobs), a.build))
    print("names checked against the remote only when a job is sent (dry run)")
    if bad:
        print("PROBLEMS: " + "; ".join(bad))
        return 1
    return 0


# ----------------------------------------------------------------- self-test (also A17's dispatch part)

def check_A17(ctx):
    """The name rules of the dispatch, on good and bad names (the harness's own refusals are in avg_job)."""
    cases = [
        ("avg-t0r-dummy-1", "t0r", set(), True),
        ("avg-t0r-dummy-1-long-tail-over-forty-characters", "t0r", set(), False),
        ("avg-t0r-dummy-1", "b1", set(), False),
        ("avg-t0r-dummy-1", "t0r", {"avg-t0r-dummy-1"}, False),
        ("Avg-t0r-dummy-1", "t0r", set(), False),
        ("avg-t0r-dummy_1", "t0r", set(), False),
    ]
    bad = [c for c in cases if bool(name_problems(c[0], c[1], c[2])) == c[3]]
    return ("PASS" if not bad else "FAIL"), "%d of %d name cases as expected" % (len(cases) - len(bad), len(cases))


def selftest():
    fails = 0
    v, t = check_A17({})
    print("%s name rules: %s" % (v, t)); fails += v != "PASS"
    jobs = plan_jobs("b1", ["tar", "spine", "thorax"], 8, 2)
    names = [j["name"] for j in jobs]
    ok = len(names) == len(set(names)) and max(map(len, names)) <= 40 and len(jobs) == 3 * (1 + 2 * 9)
    ok = ok and all(NAME_RE.match(n) and "-b1-" in "-%s-" % n for n in names)
    print("%s plan: %d jobs, %d unique names, longest %d" % ("PASS" if ok else "FAIL", len(jobs), len(set(names)),
                                                          max(map(len, names)))); fails += not ok
    tmp = tempfile.mkdtemp(prefix="dispatch-test-", dir=os.environ.get("SCRATCH_OUT") or None)
    try:
        jd = os.path.join(tmp, "avg-t0r-dummy-1")
        write_job(jd, make_spec("avg-t0r-dummy-1", "dummy", "tar", "t0r", dummy={"hold_mb": 600, "hold_s": 6}))
        text, req = pack(jd, FILES, tmp)
        blob = tarfile.open(fileobj=io.BytesIO(base64.b64decode(text)), mode="r:gz")
        members = sorted(m.name for m in blob if m.isfile())
        ok = len(text) <= 60000 and members == ["job/run.sh", "job/spec.json", "patch.diff"]
        print("%s pack: %d characters, members %s" % ("PASS" if ok else "FAIL", len(text), " ".join(members))); fails += not ok
        print("     " + dispatch_line("avg-t0r-dummy-1", req))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print("%d failed" % fails)
    return 1 if fails else 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("job", help="write, name, pack and (with --send) dispatch one job")
    p.add_argument("--role", required=True); p.add_argument("--group", required=True)
    p.add_argument("--build", required=True); p.add_argument("--name", required=True)
    p.add_argument("--round", type=int); p.add_argument("--prev", action="append", default=[])
    p.add_argument("--template-ref"); p.add_argument("--ledger-sha")
    p.add_argument("--dummy", help="JSON options of the dummy role")
    p.add_argument("--file", action="append", default=[], help="another task's file under tools/scratch_body")
    p.add_argument("--send", action="store_true")
    p = sub.add_parser("plan", help="print the jobs of a whole build, dry run")
    p.add_argument("--build", required=True); p.add_argument("--shards", type=int, required=True)
    p.add_argument("--rounds", type=int, required=True); p.add_argument("--group", action="append")
    sub.add_parser("selftest")
    a = ap.parse_args(argv)
    if a.cmd == "job":
        return job(a)
    if a.cmd == "plan":
        return plan(a)
    return selftest()


if __name__ == "__main__":
    sys.exit(main())
