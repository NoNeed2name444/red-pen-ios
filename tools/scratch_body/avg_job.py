#!/usr/bin/env python3
"""avg_job.py: the entry of every runner job of the all-sources average.

  python3 avg_job.py --spec <spec.json> --work <dir> --out <dir>
  python3 avg_job.py selftest A2|A16|A17|LOG

In order: read and validate spec.json; start the memory sampler and the logger
(everything printed from here on, by this process or its children, passes the
logger's filter on its way to the public run.log); run the stale checks before
any role code (A17); call avg_role_<role>.main(spec, work, out) (or the
built-in role "dummy"); write timing.json; scan the results (A2) and, on a
fault, delete them and exit 1. Exit codes: 0 done, 1 role failed or results
refused, 3 job refused before it started. A role's error is printed as its type
and a withheld message; a role's line passes only as whitelisted key=value pairs.

Owns check_A2, check_A16 and check_A17. Standard library only.
"""
import argparse, base64, collections, contextlib, importlib, importlib.util, io, json, math, os, re, shutil
import subprocess, sys, tarfile, tempfile, threading, time, traceback

HERE = os.path.dirname(os.path.abspath(__file__))
NAME_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,39}$")     # as in tools/scratch_ci.py
BUILD_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
SHA_RE = re.compile(r"^[0-9a-f]{40}$")
BRANCH_RE = re.compile(r"^shots/scratch-[a-z0-9][a-z0-9-]{0,39}$")
RESULT_NAME = re.compile(r"^[A-Za-z0-9._-]+$")
RESULT_EXT = {".py", ".json", ".md", ".txt", ".tsv", ".jpg", ".log"}
MAX_FILE = 2 * 1024 * 1024
BUDGET_S, BUDGET_MB = 2700, 12 * 1024
TPL_TOL_MM = 0.01
# Roles that cannot run without the ledger, or without the build's template.
NEEDS_LEDGER = {"template", "probe", "census", "shard", "phantom", "combine", "compare"}
NEEDS_TEMPLATE = {"shard", "phantom", "combine"}

def word_re(terms):
    """The terms as whole words, in any case. A term ending in '_' (srow_, quatern_) is a prefix: the field
    name goes on with x, y, b, ... whatever the next letter is, so no lookahead may cut it off. Any other
    term must not run on into a letter ('descrip' is not 'description')."""
    alts = [re.escape(t) if t.endswith("_") else re.escape(t) + "(?![A-Za-z])" for t in terms]
    return re.compile(r"(?<![A-Za-z0-9])(?:" + "|".join(alts) + ")", re.I)


# A2's words: NIfTI header fields (CONSENSUS.md 9.3, A2).
A2_TERMS = ("pixdim", "srow_", "descrip", "qoffset", "quatern_", "sform", "qform", "aux_file")
A2_WORDS = word_re(A2_TERMS)
# The logger is stricter: other header and patient fields too.
LOG_WORDS = word_re(A2_TERMS + ("affine", "dim_info", "intent_", "cal_max", "cal_min", "scl_", "xyzt_units",
                                "ImagePosition", "ImageOrientation", "PixelSpacing", "SliceThickness", "Patient",
                                "StudyDate", "Institution", "space directions", "space origin"))
# 'description' in any position, in any case: a key such as 't_description=' or 'n_description=', or free text such
# as 'description: scanner text'. Such a line is withheld (CONSENSUS.md 13.4 never prints a description string).
DESCRIPTION = re.compile(r"description", re.I)
KV = re.compile(r"\b[A-Za-z_]\w*=\S*")
# A number may carry a unit suffix ('12.3mm', '2.5s', '40MB', '7%'): it is a number for A2 and the logger too.
NUM = re.compile(r"(?<![A-Za-z0-9_.])[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?(?:[A-Za-z]{1,4}|%)?(?![A-Za-z0-9_.])")
# The same, with the value and the unit in their own groups, so that rounding keeps the unit.
FLOAT = re.compile(r"(?<![A-Za-z0-9_.])(-?\d+\.\d+(?:[eE][-+]?\d+)?)([A-Za-z]{1,4}|%)?(?![A-Za-z0-9_.])")
# A coordinate label (x, y or z) before a number: 'x: 1.2', 'y 3.4'. Three of them make a coordinate line.
COORD = re.compile(r"(?<![A-Za-z0-9_])[xyzXYZ][ \t]*[:=]?[ \t]*[-+]?(?:\d|\.\d)")
# The keys a role's line may use. 'name', 'file', 'error' and 'message' are not among them: a role's value under
# such a key is free text in practice ('name=SMITH^JOHN', 'file=/path', 'error=<subject id>'), and the harness
# prints its own error lines through say(), never through this filter.
KEY_OK = re.compile(r"^(v|id|ids|\w+_id|role|group|build|round|step|stage|level|levels|class|stratum|bone|kind"
                    r"|n|n_\w+|\w+_n|count|\w+_count|verdict|\w+_verdict|gate|g\d|pass|fail|ok|status|reason|check"
                    r"|seconds|total_s|\w+_seconds|t_\w+|peak_mb|rise_mb|base_mb|\w+_mb|\w+_kb|bytes|exit_code|rc"
                    r"|type|line|func|withheld|\w+_withheld|procs|attempt|sha256|cases|failed"
                    r"|budget_\w+|max_\w+)$")
# A whitelisted pair's value (CONSENSUS.md 13.4): at most 40 characters, only [A-Za-z0-9_.,:/+-], and no run of
# 24 or more base64 characters, so that a header, a key or a blob printed as text is withheld (no raw bytes).
VALUE_MAX = 40
VALUE_CHARS = re.compile(r"[A-Za-z0-9_.,:/+-]*\Z")
BASE64_RUN = re.compile(r"[A-Za-z0-9+/]{24,}")
LOG_MAX_NUMBERS = 16          # the logger withholds a line with more numbers (A2 refuses over 32)

TIMING = collections.OrderedDict()
TEMPLATE = {}                 # the template fields built by the stale check, for the role to reuse
LOGGER = None


class Refuse(Exception):
    pass


# ----------------------------------------------------------------- logger

def bare_numeric(line):
    """A data line: most of its words are numbers once its key=value pairs are taken out
    ('vertex 1.2 2.3 3.4', '0.1 0.2'). A line with a few numbers among words ('A2 PASS 2 files') is text."""
    rest = KV.sub(" ", line)
    nums = len(NUM.findall(rest))
    words = len([t for t in rest.split() if not NUM.search(t)])
    return nums >= 2 and nums > words


EVENT = re.compile(r"[a-z][a-z_]*$")       # a bare event word that may lead a role's line: 'counts n=3'
KV_PAIR = re.compile(r"([A-Za-z_]\w*)=\S*$")  # one key=value token


def whitelisted(line):
    """True when the line is made of whitelisted key=value pairs, after one optional event word. Free text
    ('note: the scan had 7 slices') is not, and is withheld with the reason 'free text'."""
    if not line.strip():
        return True
    toks = line.split()
    if EVENT.match(toks[0]):
        toks = toks[1:]
    if not toks:
        return False
    for t in toks:
        m = KV_PAIR.match(t)
        if not m or not KEY_OK.match(m.group(1)):
            return False
    return True


def value_reason(line):
    """Why a whitelisted pair's value is withheld ('long value', 'base64 value', 'value characters'), or None.
    The key being whitelisted says nothing about its value, so every value is checked here."""
    for tok in line.split():
        if "=" not in tok:
            continue
        value = tok.split("=", 1)[1]
        if len(value) > VALUE_MAX:
            return "long value"
        if BASE64_RUN.search(value):
            return "base64 value"
        if not VALUE_CHARS.match(value):
            return "value characters"
    return None


def rounded(text):
    """Numbers rounded to four significant figures, the unit kept ('12.3456789s' -> '12.35s')."""
    return FLOAT.sub(lambda m: "%.4g" % float(m.group(1)) + (m.group(2) or ""), text)


def judge(line):
    """(None, text to print) for a line that may be printed, or (reason, None) for one withheld."""
    if LOG_WORDS.search(line):
        return "header", None
    # A list or tuple of three or more numbers is a coordinate or a data row, never a count.
    if "array(" in line or re.search(r"[\[(]\s*[\[(]", line) or any(
            len(NUM.findall(m)) >= 3 for m in re.findall(r"[\[(][^\])]*[\])]?", line)):
        return "array", None
    if DESCRIPTION.search(line):
        return "description", None
    if len(NUM.findall(line)) > LOG_MAX_NUMBERS:
        return "numeric", None
    # Three or more coordinates (labelled x, y, z) or three numbers with units are a data row, withheld
    # whatever their words: 'pt 12.3mm 45.6mm 78.9mm' and 'x 1.2 y 3.4 z 5.6' are not text.
    if len(COORD.findall(line)) >= 3:
        return "coordinate", None
    if len([m for m in NUM.findall(line) if m[-1] == "%" or m[-1].isalpha()]) >= 3:
        return "numeric", None
    if "{" in line and any(not KEY_OK.match(k) for k in re.findall(r"['\"]?([A-Za-z_][\w]*)['\"]?\s*:", line)):
        return "mapping", None
    # A value is judged before the keys: base64 padding ('P0=') reads as a key, and the reason must be the value's.
    why = value_reason(line)
    if why:
        return why, None
    if any(not KEY_OK.match(k) for k in re.findall(r"(?<![\w.])([A-Za-z_]\w*)=", line)):
        return "key", None
    if bare_numeric(line):
        return "numeric", None
    # A role's line passes only as whitelisted key=value pairs (CONSENSUS.md 13.4); free text is withheld.
    if not whitelisted(line):
        return "free text", None
    return None, rounded(line)[:400]


class Logger:
    """Puts a filter between file descriptors 1 and 2 and the real output, so that print, tracebacks and child
    processes all pass it. A role's line is judged (judge). A line of the harness itself (say) goes through the
    same pipe behind a random tag, so it keeps its place in the order and is never judged. The logger keeps what
    it passed (A2 reads it) and counts what it withheld. Its counts and passed lines are final only once stop()
    has read the pipe to its end."""

    def __init__(self):
        self.passed, self.withheld = [], collections.Counter()
        self.a2_withheld = 0        # withheld lines that hold an A2 header word: a fault, not only a hidden line
        self.tag = "@harness-%s@ " % os.urandom(12).hex()     # a role cannot know it, so it cannot forge a line
        self.running, self.drained_ok = False, None
        self.drained = threading.Event()

    def start(self):
        sys.stdout.flush(); sys.stderr.flush()
        self.real1, self.real2 = os.dup(1), os.dup(2)
        self.r, self.w = os.pipe()
        os.dup2(self.w, 1); os.dup2(self.w, 2)
        sys.stdout.reconfigure(line_buffering=True); sys.stderr.reconfigure(line_buffering=True)
        self.running = True
        self.thread = threading.Thread(target=self.pump, daemon=True)
        self.thread.start()

    def write_harness(self, text):
        os.write(self.w, (self.tag + text + "\n").encode())

    def withhold(self, why, line=""):
        self.withheld[why] += 1
        if A2_WORDS.search(line):
            self.a2_withheld += 1

    def role_line(self, line):
        why, text = judge(line)
        if why:
            self.withhold(why, line)
            os.write(self.real1, ("[withheld: %s]\n" % why).encode())
        else:
            self.passed.append(text)
            os.write(self.real1, (text + "\n").encode())

    def feed(self, line):
        """One line read from the pipe. True at the end marker."""
        if self.tag not in line:
            self.role_line(line)
            return False
        before, _, rest = line.partition(self.tag)
        if before:                          # a role's partial line, ended by a harness line
            self.role_line(before)
        if rest == "END":
            return True
        self.passed.append(rest)
        os.write(self.real1, (rest + "\n").encode())
        return False

    def pump(self):
        buf = b""
        while True:
            chunk = os.read(self.r, 65536)
            if not chunk:                   # EOF: every writer has closed
                break
            buf += chunk
            *lines, buf = buf.split(b"\n")
            for raw in lines:
                if self.feed(raw.decode("utf-8", "replace").rstrip("\r")):
                    self.drained.set()
                    return
        if buf:
            self.feed(buf.decode("utf-8", "replace"))
        self.drained.set()

    def stop(self):
        """Reads the pipe to its end (the end marker comes after everything written so far), then restores the
        real descriptors. Returns True when the pipe was drained."""
        if not self.running:
            return bool(self.drained_ok)
        sys.stdout.flush(); sys.stderr.flush()
        self.write_harness("END")
        self.thread.join(timeout=300)
        ok = self.drained.is_set()
        os.dup2(self.real1, 1); os.dup2(self.real2, 2)
        os.close(self.w)
        if ok:
            os.close(self.r)
        self.running, self.drained_ok = False, ok
        return ok

    def counts(self):
        kinds = " ".join("%s_withheld=%d" % (k.replace(" ", "_"), v) for k, v in sorted(self.withheld.items()))
        return ("logger withheld=%d %s" % (sum(self.withheld.values()), kinds)).rstrip()


def say(text):
    """A line of the harness itself: one of its fixed messages, printed whole with its numbers rounded. It never
    goes through the role's filter, so a refusal's reason and the logger's counts always print (A17)."""
    text = rounded(str(text).replace("\n", " | "))
    if LOGGER is not None and LOGGER.running:
        LOGGER.write_harness(text)
    else:
        print(text, flush=True)


def log(event, **kv):
    """The way a role reports: an event word and whitelisted key=value pairs (the filter passes them)."""
    print(" ".join([event] + ["%s=%s" % (k, v) for k, v in kv.items()]))


def hlog(event, **kv):
    """The harness's own version of log(): the same words, printed as a harness line."""
    say(" ".join([event] + ["%s=%s" % (k, v) for k, v in kv.items()]))


def reason_of(e):
    """The reason of a refusal or an error, as one line. A Refuse's text is the harness's own; any other
    exception's message is text from a role or a library, so it passes the same filter as a role's line."""
    if isinstance(e, Refuse):
        return str(e)
    first = (str(e).splitlines() or [""])[0][:300]
    why, text = judge(first)
    return "%s: %s" % (type(e).__name__, ("[withheld: %s]" % why) if why else text)


def print_error(e):
    """A role's error: its frames (file, line and function; no locals, no source text), its type, and its message.
    The message is the role's text, so it passes the filter like any role line: free text, or a line with a header
    word, is withheld with its reason and counted."""
    for fs in traceback.extract_tb(e.__traceback__):
        say("  at %s:%d in %s" % (os.path.basename(fs.filename), fs.lineno, fs.name))
    say("error type=%s" % type(e).__name__)
    for line in (str(e).splitlines() or [""])[:5]:
        why, text = judge(line[:300])
        if why:
            if LOGGER is not None:
                LOGGER.withhold(why, line)
            say("[withheld: %s] error message" % why)
        else:
            say("error message: %s" % text)


# ----------------------------------------------------------------- memory and time

class Sampler(threading.Thread):
    """Peak of MemTotal - MemAvailable, read every 2 s: it counts every child process."""

    def __init__(self, period=2.0):
        super().__init__(daemon=True)
        self.period, self.done = period, threading.Event()
        self.base = self.peak = self.used_mb()
        self.n = 1

    @staticmethod
    def used_mb():
        info = {}
        with open("/proc/meminfo") as f:
            for line in f:
                k, v = line.split(":", 1)
                info[k] = int(v.split()[0])
        return (info["MemTotal"] - info["MemAvailable"]) / 1024.0

    def run(self):
        while not self.done.wait(self.period):
            self.peak = max(self.peak, self.used_mb()); self.n += 1

    def stop(self):
        self.done.set(); self.join()
        self.peak = max(self.peak, self.used_mb()); self.n += 1


@contextlib.contextmanager
def step(name):
    t = time.time()
    try:
        yield
    finally:
        TIMING[name] = round(TIMING.get(name, 0) + time.time() - t, 2)


# ----------------------------------------------------------------- stale checks (A17)

def git(args, cwd=None):
    """git without any credential: result branches are read anonymously."""
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_ASKPASS="/bin/true")
    r = subprocess.run(["git", "-c", "credential.helper=", "-c", "core.askPass=/bin/true"] + args, cwd=cwd,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env, timeout=300)
    if r.returncode:
        raise Refuse("git %s failed with exit code %d" % (args[0], r.returncode))
    return r.stdout.decode().strip()


def results_remote():
    return os.environ.get("AVG_RESULTS_REMOTE") or \
        "https://github.com/%s.git" % os.environ.get("GITHUB_REPOSITORY", "NoNeed2name444/red-pen-ios")


def check_head(ref):
    """The branch's head is the commit named. Only a listing of the remote: nothing is downloaded."""
    br, commit = ref["branch"], ref["commit"]
    head = git(["ls-remote", results_remote(), "refs/heads/" + br]).split()
    if not head or head[0] != commit:
        raise Refuse("prev %s head is %s, not %s" % (br, head[0][:12] if head else "missing", commit[:12]))


def partial_fetch(gd, ref, names):
    """The commit of a result branch and only the files named (meta.json first). Every other file's
    contents are left on the remote: a refused job fetches no more than meta.json (CONSENSUS.md 13.4).
    gd is a partial clone (blob filter); a name the result lacks maps to None."""
    br, commit = ref["branch"], ref["commit"]
    if not os.path.isdir(gd):
        git(["init", "-q", "--bare", gd])
        git(["config", "remote.origin.url", results_remote()], cwd=gd)
        git(["config", "remote.origin.promisor", "true"], cwd=gd)
        git(["config", "remote.origin.partialclonefilter", "blob:none"], cwd=gd)
    git(["fetch", "-q", "--depth=1", "--filter=blob:none", "origin", "refs/heads/" + br], cwd=gd)
    if git(["rev-parse", "FETCH_HEAD"], cwd=gd) != commit:
        raise Refuse("prev %s moved while fetched" % br)
    got = {}
    for n in names:
        try:
            got[n] = git(["show", commit + ":" + n], cwd=gd)     # fetches this one file only
            FETCHED.append(n)
        except Refuse:
            got[n] = None
    return got


FETCHED = []   # the names partial_fetch has downloaded, for the log of a refusal


def small_files(work, ref, kind, names=()):
    """Checks a result (kind 'prev' or 'template') before any other file of it is fetched: the commit's
    meta.json must say exit_code 0. Returns (its partial clone, {name: text}); nothing is unpacked yet.
    A refusal leaves no partial clone behind, and logs the names it had fetched (for A17's evidence)."""
    gd = os.path.join(work, kind + ".git")
    del FETCHED[:]
    try:
        got = partial_fetch(gd, ref, ["meta.json"] + list(names))
        try:
            meta = json.loads(got["meta.json"] or "")
        except ValueError:
            raise Refuse("%s %s has no readable meta.json" % (kind, ref["branch"]))
        if not isinstance(meta, dict):
            raise Refuse("%s %s has no readable meta.json" % (kind, ref["branch"]))
        if meta.get("exit_code") != 0:
            raise Refuse("%s %s meta.json exit_code=%s" % (kind, ref["branch"], meta.get("exit_code")))
    except Exception:
        for n in FETCHED:                        # every download is logged, refused or not (A17 counts them)
            hlog("fetched", kind=kind, file=n)
        shutil.rmtree(gd, ignore_errors=True)
        raise
    for n in FETCHED:
        hlog("fetched", kind=kind, file=n)
    return gd, got


def unpack(gd, ref, root):
    """The whole result, unpacked into root/<name>. Called only after the checks have passed."""
    br, commit = ref["branch"], ref["commit"]
    git(["fetch", "-q", "--depth=1", "--refetch", "--no-filter", "origin", "refs/heads/" + br], cwd=gd)
    if git(["rev-parse", "FETCH_HEAD"], cwd=gd) != commit:
        raise Refuse("%s moved while fetched" % br)
    dest = os.path.join(root, br.split("/", 1)[1])
    shutil.rmtree(dest, ignore_errors=True); os.makedirs(dest)
    raw = subprocess.run(["git", "archive", "--format=tar", commit], cwd=gd, stdout=subprocess.PIPE, check=True).stdout
    with tarfile.open(fileobj=io.BytesIO(raw)) as t:
        t.extractall(dest, filter="data")
    return dest


def lazy(name):
    """Import another task's module, or None when it is not there."""
    try:
        return importlib.import_module(name)
    except ModuleNotFoundError as e:
        if e.name == name:
            return None
        raise


def validate(spec):
    if not isinstance(spec, dict):
        raise Refuse("spec is not a mapping")
    for k in ("role", "group", "build", "code_commit"):
        if not isinstance(spec.get(k), str):
            raise Refuse("spec has no %s" % k)
    if not re.match(r"^[a-z0-9_]+$", spec["role"]):
        raise Refuse("bad role name")
    if not BUILD_RE.match(spec["build"]):
        raise Refuse("bad build id")
    if not SHA_RE.match(spec["code_commit"]):
        raise Refuse("code_commit is not 40 hex characters")
    refs = list(spec.get("prev") or []) + ([spec["template_ref"]] if spec.get("template_ref") else [])
    for ref in refs:
        if not (isinstance(ref, dict) and BRANCH_RE.match(str(ref.get("branch"))) and SHA_RE.match(str(ref.get("commit")))):
            raise Refuse("a prev or template_ref entry is not {branch: shots/scratch-<name>, commit: <40 hex>}")
    if spec.get("template_ref"):
        fp = spec["template_ref"].get("fingerprint")
        if not (isinstance(fp, dict) and 0 < len(fp) <= 64 and all(
                isinstance(k, str) and isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)
                for k, v in fp.items())):
            raise Refuse("template_ref has no fingerprint (a mapping of numbers, in mm, from the template result)")
    if spec["role"] != "dummy" and importlib.util.find_spec("avg_role_" + spec["role"]) is None:
        raise Refuse("role module avg_role_%s is absent" % spec["role"])


def stale_checks(spec, work, out):
    """A17: refuse before any role code or download if anything the job pins is not as named."""
    role = spec["role"]
    name = os.environ.get("NAME") or spec.get("name")
    if not name:
        raise Refuse("the job has no name")
    if spec.get("name") and spec["name"] != name:
        raise Refuse("spec name %s is not the job's name %s" % (spec["name"], name))
    if not NAME_RE.match(name) or ("-%s-" % spec["build"]) not in ("-%s-" % name):
        raise Refuse("job name %s does not carry build id %s" % (name, spec["build"]))
    src = os.path.realpath(os.environ.get("SRC") or os.path.join(HERE, "..", ".."))
    for d in (work, out):
        if os.path.realpath(d).startswith(src + os.sep):
            raise Refuse("work and out must be outside SRC")
    head = git(["rev-parse", "HEAD"], cwd=src)
    if head != spec["code_commit"]:
        raise Refuse("code_commit %s is not SRC's HEAD %s" % (spec["code_commit"][:12], head[:12]))
    if spec.get("ledger_sha256") or role in NEEDS_LEDGER:
        ledger = lazy("avg_ledger")
        if ledger is None:
            raise Refuse("avg_ledger is absent")
        have = ledger.ledger_sha256()
        if have != spec.get("ledger_sha256"):
            raise Refuse("ledger sha256 %s is not the spec's %s" % (have[:12], str(spec.get("ledger_sha256"))[:12]))
    for ref in list(spec.get("prev") or []) + ([spec["template_ref"]] if spec.get("template_ref") else []):
        check_head(ref)                          # heads are listed, nothing is downloaded
    if role in NEEDS_TEMPLATE and not spec.get("template_ref"):
        raise Refuse("role %s needs template_ref" % role)
    # The template comes first, and its fingerprint is judged before any download: the spec carries the
    # fingerprint the template result was pinned with, so a template that moved is refused with nothing fetched.
    if spec.get("template_ref"):
        ref = spec["template_ref"]
        frame = lazy("avg_frame")
        if frame is None:
            raise Refuse("avg_frame is absent")
        with step("template"):
            fields = frame.template(spec["group"], log=log)
        gate = float(frame.fingerprint_diff(ref["fingerprint"], fields))
        if not gate <= TPL_TOL_MM:
            raise Refuse("template fingerprint differs from template_ref's by %.4f mm (limit %.2f)" % (gate, TPL_TOL_MM))
        gd, got = small_files(work, ref, "template", ["template.json"])
        try:
            tpl = json.loads(got["template.json"] or "")
        except ValueError:
            raise Refuse("template_ref has no readable template.json")
        if not isinstance(tpl, dict):
            raise Refuse("template_ref has no readable template.json")
        diff = float(frame.fingerprint_diff(tpl.get("fingerprint", tpl), fields))
        if not diff <= TPL_TOL_MM:
            shutil.rmtree(gd, ignore_errors=True)     # a refused template keeps no partial clone either
            raise Refuse("template.json fingerprint differs from its own result's by %.4f mm (limit %.2f)" % (diff, TPL_TOL_MM))
        unpack(gd, ref, os.path.join(work, "template"))
        TEMPLATE.update(fields=fields, diff_mm=diff)
        hlog("template", ok=1, diff_mm=round(diff, 4))
    for ref in spec.get("prev") or []:
        gd, _ = small_files(work, ref, "prev")
        unpack(gd, ref, os.path.join(work, "prev"))
        hlog("prev", ok=1, name=ref["branch"].split("-", 1)[1])


# ----------------------------------------------------------------- result scan (A2)

# An ASCII STL is a facet: 'facet normal', then 'outer loop' and a 'vertex' line (CONSENSUS.md 9.3, A2). The bare
# words are not enough: a sentence of a report ('Solid agreement ... the talar facet was read') is no mesh.
STL_ASCII = re.compile(rb"facet[ \t]+normal\b[^\n]*\n\s*outer[ \t]+loop\s*\n\s*vertex\b", re.I)


def signature(path, size):
    # The whole file is read (results are under 2 MB): a text signature may sit after the first 4 KB.
    with open(path, "rb") as f:
        body = f.read(4 * 1024 * 1024)
    head = body[:4096]
    if head[:2] == b"\x1f\x8b":
        return "gzip"
    if head[:4] == b"glTF" or (b'"asset"' in body and (b'"accessors"' in body or b'"bufferViews"' in body)):
        return "gltf"
    if head[128:132] == b"DICM":
        return "dicom"
    if head[:4] == b"NRRD":
        return "nrrd"
    if len(head) >= 4 and (int.from_bytes(head[:4], "little") in (348, 540) or int.from_bytes(head[:4], "big") in (348, 540)) \
            or head[344:348] in (b"n+1\0", b"ni1\0") or head[4:8] in (b"n+2\0", b"ni2\0"):
        return "nifti"
    if STL_ASCII.search(body):
        return "stl-ascii"
    if size >= 134 and size == 84 + 50 * int.from_bytes(head[80:84], "little"):
        return "stl-binary"
    if head[:3] == b"ply" and head[3:4] in (b"\n", b"\r"):
        return "ply"
    # OBJ vertex lines, with or without unit suffixes ('v 1.0mm 2.0mm 3.0mm').
    num = rb"[-+.\deE]+[A-Za-z]{0,4}"
    if len(re.findall(rb"(?m)^v[ \t]+" + num + rb"[ \t]+" + num + rb"[ \t]+" + num, body)) >= 3:
        return "obj-vertices"
    return None


def scan_text(lines, label, numbers=True):
    faults = []
    for i, line in enumerate(lines):
        m = A2_WORDS.search(line)
        if m:
            # the word itself is not repeated: this line is printed and kept
            faults.append("header word in %s line %d" % (label, i + 1))
        if numbers and len(NUM.findall(line)) > 32:
            faults.append("line of %d numbers in %s line %d" % (len(NUM.findall(line)), label, i + 1))
    return faults


def scan(out, log_lines=(), a2_withheld=0):
    """A2 on a results directory (and on the lines the logger printed): the list of faults, each named.
    A line that held a header word was withheld by the logger and is still a fault."""
    faults = scan_text(log_lines, "run.log")
    if a2_withheld:
        faults.append("header word in run.log, %d line(s) withheld" % a2_withheld)
    for e in sorted(os.scandir(out), key=lambda e: e.name):
        if e.is_dir(follow_symlinks=False):
            faults.append("subdirectory %s" % e.name); continue
        if e.is_symlink() or not e.is_file():
            faults.append("not a regular file %s" % e.name); continue
        ext, size = os.path.splitext(e.name)[1].lower(), e.stat().st_size
        if not RESULT_NAME.match(e.name) or e.name.startswith(".") or e.name == "DROPPED.txt":
            faults.append("name not allowed %s" % e.name)
        if ext not in RESULT_EXT:
            faults.append("extension not allowed %s" % e.name)
        if size >= MAX_FILE:
            faults.append("file of 2 MB or more %s (%d KB)" % (e.name, size // 1024))
        sig = signature(e.path, size)
        if sig:
            faults.append("%s signature in %s" % (sig, e.name))
        if ext == ".jpg":
            with open(e.path, "rb") as f:
                if f.read(3) != b"\xff\xd8\xff":
                    faults.append("not a jpeg %s" % e.name)
        elif not sig:
            with open(e.path, "rb") as f:
                lines = f.read(4 * 1024 * 1024).decode("utf-8", "replace").splitlines()
            faults += scan_text(lines, e.name, numbers=ext in (".txt", ".log", ".tsv", ".md"))
    return faults


def wipe(out):
    """Deletes the results; run.log stays, since the workflow is still writing it and it is the evidence."""
    for e in os.scandir(out):
        if e.name == "run.log" and e.is_file(follow_symlinks=False):
            continue
        if e.is_dir(follow_symlinks=False):
            shutil.rmtree(e.path)
        else:
            os.unlink(e.path)


# ----------------------------------------------------------------- the built-in dummy role

PLANTS = {
    "stl": ("mesh.txt", b"solid x\n facet normal 0 0 1\n  outer loop\n   vertex 0 0 0\n"),
    "ply": ("cloud.txt", b"ply\nformat ascii 1.0\nelement vertex 3\n"),
    "obj": ("shape.txt", b"v 1.0 2.0 3.0\nv 1.5 2.5 3.5\nv 0.1 0.2 0.3\nf 1 2 3\n"),
    "nifti": ("vol.json", (348).to_bytes(4, "little") + b"\0" * 340 + b"n+1\0"),
    "dicom": ("slice.json", b"\0" * 128 + b"DICM" + b"\0" * 16),
    "nrrd": ("vol.txt", b"NRRD0004\ntype: short\n"),
    "gltf": ("model.json", b'{"asset": {"version": "2.0"}, "accessors": []}'),
    "gzip": ("pack.json", b"\x1f\x8b\x08\0\0\0\0\0\0\x03"),
    "ext": ("arrays.npy", b"x"),
    "big": ("big.txt", b"x" * MAX_FILE),
    "subdir": ("sub/a.txt", b"ok\n"),
    "stl_late": ("late.txt", b"solid part\n" + b" " * 5000 + b"facet normal 0 0 1\n  outer loop\n   vertex 0 0 0\n"),
    "stl_upper": ("upper.txt", b"SOLID X\n FACET NORMAL 0 0 1\n  OUTER LOOP\n   VERTEX 0 0 0\n"),
    "gltf_late": ("late.json", b'{"asset": {"version": "2.0"},' + b" " * 5000 + b'"accessors": []}'),
    "obj_units": ("units.txt", b"v 1.0mm 2.0mm 3.0mm\nv 1.5mm 2.5mm 3.5mm\nv 0.1mm 0.2mm 0.3mm\n"),
    "logword": ("role.log", b"reading volume\npixdim 1 0.8 0.8 1.5\n"),
    "srow": ("srow.txt", b"srow_x 0.8 0 0 -120.5\n"),
    "quatern": ("quat.txt", b"QUATERN_B 0.5\n"),
    "numbers": ("row.txt", (" ".join(str(i) for i in range(40)) + "\n").encode()),
}


def dummy_prints():
    """What a careless role might print: five lines that must be withheld and two that may pass."""
    print("counts n_points=11800 verdict=PASS seconds=12.3456789")
    print("affine of the scan:", [[0.8, 0, 0, -120.5], [0, 0.8, 0, -98.25], [0, 0, 1.5, 40.0]])
    print({"pixdim": [1, 0.8, 0.8, 1.5], "descrip": "scanner text", "dim": [3, 512, 512, 300]})
    print(" ".join("%.3f" % (i * 0.37) for i in range(40)))
    print("spacing=0.79999 origin=-120.5")
    print("first points", [0.11, 7.25, -3.5, 12.0, 4.75])
    print("gate g3=pass bone=talus t_register=1.98765")
    print("vertex 1.23456 2.34567 3.45678")                       # a bare numeric data line
    print("point [1.23456, 2.34567, 3.45678]")                    # a bracketed list of three numbers
    print("description: scanner text for s1767")                  # a free-text field
    print("srow_x 0.8 0 0 -120.5")                                # header words, any case
    print("QUATERN_B 0.5")


def role_dummy(spec, work, out):
    """The harness's own role: a stand-in for a download, memory held by a child, prints, planted faults."""
    o = spec.get("dummy") or {}
    os.makedirs(os.path.join(work, "raw"), exist_ok=True)
    with open(os.path.join(work, "raw", "fetched.txt"), "w") as f:
        f.write("a stand-in for a download\n")
    log("fetched", n=1)
    if o.get("hold_mb"):
        with step("hold"):
            code = ("import time; b = b'\\x01' * (%d * 1024 * 1024); time.sleep(%f); print('child_mb=%d')"
                    % (o["hold_mb"], o.get("hold_s", 6), o["hold_mb"]))
            subprocess.run([sys.executable, "-c", code], check=True)
    if o.get("prints"):
        dummy_prints()
    for kind in o.get("plant") or []:
        rel, data = PLANTS[kind]
        p = os.path.join(out, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(data)
    with open(os.path.join(out, "dummy.json"), "w") as f:
        json.dump({"n": 1, "role": "dummy"}, f)
    if o.get("raise"):
        hdr = {"pixdim": [1, 0.8, 0.8, 1.5], "srow_x": [0.8, 0, 0, -120.5]}   # a local the traceback must not show
        raise ValueError("could not read the volume after %.8f s (%d keys)" % (3.14159265, len(hdr)))
    return 0


# ----------------------------------------------------------------- the job

def run_role(spec, work, out):
    """Calls the role. Any way out of it (an exception, SystemExit with a message, KeyboardInterrupt, any other
    BaseException) is an error of the job: printed as its type and a withheld message, exit code 1. A SystemExit
    with a number, or none, is the role's own result (any nonzero number is a failed role)."""
    try:
        if spec["role"] == "dummy":
            main_fn = role_dummy
        else:
            main_fn = importlib.import_module("avg_role_" + spec["role"]).main
        return int(main_fn(spec, work, out) or 0)
    except SystemExit as e:
        if e.code is None or isinstance(e.code, int):
            return 0 if not e.code else 1         # the role's own number: any nonzero is a failed role
        print_error(e)
        return 1
    except BaseException as e:
        print_error(e)
        return 1


def a16_line(out, sampler, total_s):
    big = max([e.stat().st_size for e in os.scandir(out) if e.is_file(follow_symlinks=False)] or [0])
    ok = total_s <= BUDGET_S and sampler.peak <= BUDGET_MB and big < MAX_FILE
    return "A16 %s total_s=%d peak_mb=%d rise_mb=%d largest_kb=%d budget_s=%d budget_mb=%d max_kb=2048" % (
        "PASS" if ok else "FAIL", total_s, sampler.peak, sampler.peak - sampler.base, big // 1024, BUDGET_S, BUDGET_MB)


def close_log():
    """Ends the logger, once: the pipe is read to its end, then the counts are printed. Returns whether the pipe
    was drained. A2 reads the log only after this (CONSENSUS.md 13.4)."""
    if LOGGER.running:
        LOGGER.stop()
        say(LOGGER.counts())
    return bool(LOGGER.drained_ok)


def job(spec_path, work, out):
    global LOGGER
    t0 = time.time()
    os.makedirs(work, exist_ok=True); os.makedirs(out, exist_ok=True)
    sampler = Sampler(); sampler.start()
    LOGGER = Logger(); LOGGER.start()
    try:
        return _job(spec_path, work, out, sampler, t0)
    except BaseException as e:              # nothing else may end the job untold: printed as an error, exit 1
        print_error(e)
        return 1
    finally:
        sampler.done.set()
        close_log()


def _job(spec_path, work, out, sampler, t0):
    try:
        with step("checks"):
            with open(spec_path) as f:
                spec = json.load(f)
            validate(spec)
            stale_checks(spec, work, out)
    except BaseException as e:              # any failure before the role starts is a refusal (A17)
        reason = reason_of(e)
        say("refused: %s" % reason)
        wipe(out)
        with open(os.path.join(out, "checks.txt"), "w") as f:
            f.write("A17 FAIL refused: %s\n" % reason[:300])
        return 3
    hlog("start", role=spec["role"], build=spec["build"], group=spec["group"])
    with step("role"):
        rc = run_role(spec, work, out)
    hlog("role", exit_code=rc)
    sampler.stop()
    total = time.time() - t0
    with open(os.path.join(out, "timing.json"), "w") as f:
        json.dump({"steps_s": TIMING, "total_s": round(total, 1), "peak_mb": round(sampler.peak),
                   "base_mb": round(sampler.base), "rise_mb": round(sampler.peak - sampler.base),
                   "samples": sampler.n, "period_s": sampler.period}, f, indent=1)
    drained = close_log()                   # the log is read only now, once the pipe has been drained (A2)
    with step("scan"):
        faults = scan(out, LOGGER.passed, LOGGER.a2_withheld)
    if not drained:
        faults.insert(0, "the log did not drain to its end")
    if faults:
        for x in faults:
            say("A2 fault: %s" % x)
        wipe(out)
        with open(os.path.join(out, "checks.txt"), "w") as f:
            f.write("A2 FAIL %d faults: %s\n" % (len(faults), "; ".join(faults)))
        return 1
    lines = ["A2 PASS %d files, 0 faults, %d log lines scanned" % (len(os.listdir(out)), len(LOGGER.passed)),
             a16_line(out, sampler, total)]
    with open(os.path.join(out, "checks.txt"), "a") as f:
        f.write("\n".join(lines) + "\n")
    for l in lines:
        say(l)
    return rc


# ----------------------------------------------------------------- self-tests and checks

STANDIN_LEDGER = '''import hashlib, os
P = os.environ["STANDIN_LEDGER"]
def ledger_sha256(path=None):
    return hashlib.sha256(open(path or P, "rb").read()).hexdigest()
'''
STANDIN_FRAME = '''import os
def template(code, h=None, log=print):
    return {"talus": float(os.environ.get("STANDIN_TPL_OFFSET", "0"))}
def fingerprint_diff(ref, fields):
    return abs(fields["talus"] - ref["talus"])
'''


def run(cmd, **kw):
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, **kw)


def sandbox(tmp):
    """A copy of this file beside stand-in modules (so real ones of other tasks do not shadow them),
    a git repository standing in for SRC, and a local bare repository standing in for the remote."""
    code = os.path.join(tmp, "code"); os.makedirs(code)
    shutil.copy(os.path.abspath(__file__), code)
    for n, s in (("avg_ledger.py", STANDIN_LEDGER), ("avg_frame.py", STANDIN_FRAME)):
        with open(os.path.join(code, n), "w") as f:
            f.write(s)
    src, remote = os.path.join(tmp, "src"), os.path.join(tmp, "remote.git")
    g = ["git", "-c", "user.name=t", "-c", "user.email=t@t", "-c", "init.defaultBranch=main"]
    os.makedirs(src)
    with open(os.path.join(src, "ledger.json"), "w") as f:
        f.write('{"rows": []}\n')
    run(g + ["init", "-q"], cwd=src); run(g + ["add", "-A"], cwd=src); run(g + ["commit", "-qm", "s"], cwd=src)
    run(g + ["init", "-q", "--bare", remote])
    run(["git", "-C", remote, "config", "uploadpack.allowFilter", "true"])     # as GitHub serves partial clones
    heads = {}
    # Every result has a payload file besides its small ones, so that a fetch of more than meta.json shows.
    for br, files in (("ok", {"meta.json": '{"exit_code": 0}'}), ("bad", {"meta.json": '{"exit_code": 2}'}),
                      ("tpl", {"meta.json": '{"exit_code": 0}', "template.json": '{"fingerprint": {"talus": 0.0}}'})):
        d = os.path.join(tmp, "res-" + br); os.makedirs(d)
        files = dict(files, **{"payload.txt": "p" * 5000 + "\n"})
        for n, s in files.items():
            with open(os.path.join(d, n), "w") as f:
                f.write(s)
        run(g + ["init", "-q"], cwd=d); run(g + ["add", "-A"], cwd=d); run(g + ["commit", "-qm", br], cwd=d)
        run(g + ["push", "-q", remote, "HEAD:refs/heads/shots/scratch-t-%s" % br], cwd=d)
        heads[br] = run(["git", "rev-parse", "HEAD"], cwd=d).stdout.strip()
    env = dict(os.environ, SRC=src, AVG_RESULTS_REMOTE=remote, STANDIN_LEDGER=os.path.join(src, "ledger.json"),
               PYTHONPATH="", NAME="avg-t-b9-dummy")
    env.pop("PYTHONPATH")
    head = run(["git", "rev-parse", "HEAD"], cwd=src).stdout.strip()
    import hashlib
    lsha = hashlib.sha256(open(os.path.join(src, "ledger.json"), "rb").read()).hexdigest()
    spec = {"role": "dummy", "group": "tar", "build": "b9", "round": 1, "name": "avg-t-b9-dummy",
            "code_commit": head, "ledger_sha256": lsha,
            "template_ref": {"branch": "shots/scratch-t-tpl", "commit": heads["tpl"],
                             "fingerprint": {"talus": 0.0}},     # the pinned value, as the stand-in template says
            "prev": [{"branch": "shots/scratch-t-ok", "commit": heads["ok"]}]}
    return os.path.join(code, "avg_job.py"), env, spec, heads


def run_job(tmp, jobpy, env, spec, tag):
    d = os.path.join(tmp, tag)
    os.makedirs(d)
    sp = os.path.join(d, "spec.json")
    with open(sp, "w") as f:
        json.dump(spec, f)
    r = run([sys.executable, jobpy, "--spec", sp, "--work", os.path.join(d, "work"), "--out", os.path.join(d, "out")],
            env=env, timeout=240)
    return r, os.path.join(d, "work"), os.path.join(d, "out")


def selftest_a17(tmp):
    jobpy, env, spec, heads = sandbox(tmp)
    # Each case: label, spec change, env change, exit code, a phrase of the refusal, and the files that
    # must be downloaded for the template and for the prev results (what the job logged as fetched).
    TPL_ALL, NONE = ["meta.json", "template.json"], []
    cases = [
        ("clean case runs the role", {}, {}, 0, None, TPL_ALL, ["meta.json"]),
        ("code_commit is not SRC's HEAD", {"code_commit": "0" * 40}, {}, 3, "is not SRC's HEAD", NONE, NONE),
        ("ledger_sha256 differs", {"ledger_sha256": "f" * 64}, {}, 3, "ledger sha256", NONE, NONE),
        ("template fingerprint off by 0.02 mm", {}, {"STANDIN_TPL_OFFSET": "0.02"}, 3, "fingerprint differs", NONE, NONE),
        ("template fingerprint off by 0.005 mm (within)", {}, {"STANDIN_TPL_OFFSET": "0.005"}, 0, None, TPL_ALL, ["meta.json"]),
        ("prev branch head is not the commit named", {"prev": [{"branch": "shots/scratch-t-ok", "commit": heads["bad"]}]},
         {}, 3, "head is", NONE, NONE),
        ("prev meta.json exit_code 2", {"prev": [{"branch": "shots/scratch-t-bad", "commit": heads["bad"]}]},
         {}, 3, "exit_code=2", TPL_ALL, ["meta.json"]),
        ("name does not carry the build id", {"name": "avg-t-b8-dummy"}, {"NAME": "avg-t-b8-dummy"}, 3, "does not carry", NONE, NONE),
        ("ledger module absent", {}, {"_drop": "avg_ledger.py"}, 3, "avg_ledger is absent", NONE, NONE),
    ]
    bad = 0
    for i, (label, sp_over, env_over, want_rc, want, want_tpl, want_prev) in enumerate(cases):
        e = dict(env, **{k: v for k, v in env_over.items() if k != "_drop"})
        if "_drop" in env_over:
            os.rename(os.path.join(os.path.dirname(jobpy), env_over["_drop"]), os.path.join(tmp, "dropped.py"))
        r, work, out = run_job(tmp, jobpy, e, dict(spec, **sp_over), "a17-%d" % i)
        if "_drop" in env_over:
            os.rename(os.path.join(tmp, "dropped.py"), os.path.join(os.path.dirname(jobpy), env_over["_drop"]))
        reason = ([l for l in r.stdout.splitlines() if l.startswith("refused:")] or ["(ran)"])[0]
        prev_dir = os.path.join(work, "prev"); prev_git = os.path.join(work, "prev.git")
        tpl_dir = os.path.join(work, "template"); tpl_git = os.path.join(work, "template.git")
        # The downloads the job logged (fetched kind=<prev|template> file=<name>), counted per kind.
        got = re.findall(r"^fetched kind=(prev|template) file=(\S+)$", r.stdout, re.M)
        tpl_names = [f for k, f in got if k == "template"]
        prev_names = [f for k, f in got if k == "prev"]
        counts_ok = tpl_names == want_tpl and prev_names == want_prev
        fetched = "template: %s; prev: %s" % (",".join(tpl_names) or "nothing", ",".join(prev_names) or "nothing")
        if want_rc == 0:
            ok = r.returncode == 0 and os.path.isdir(prev_dir) and os.path.isdir(tpl_dir) and counts_ok
        else:
            # A refused job unpacks nothing; a refused prev keeps no partial clone; a template clone is kept
            # exactly when the template was downloaded (the gate refuses before any template download).
            ok = r.returncode == want_rc and not os.path.exists(prev_dir) and not os.path.exists(prev_git) \
                and os.path.exists(tpl_git) == bool(want_tpl) and counts_ok and (want is None or want in reason)
        bad += not ok
        print("%s  %-48s exit=%d %s  %s" % ("PASS" if ok else "FAIL", label, r.returncode, fetched, reason))
    return len(cases), bad


def selftest_a2(tmp):
    jobpy, env, spec, _ = sandbox(tmp)
    spec = dict(spec, ledger_sha256=None, template_ref=None, prev=[])
    bad = 0
    # 'printed': the role prints header words, which the logger withholds and A2 must still fail on.
    kinds = ["clean"] + list(PLANTS) + ["printed"]
    for kind in kinds:
        if kind == "printed":
            s = dict(spec, dummy={"plant": [], "prints": True})
        else:
            s = dict(spec, dummy={"plant": [] if kind == "clean" else [kind]})
        r, work, out = run_job(tmp, jobpy, env, s, "a2-" + kind)
        left = sorted(os.listdir(out))
        named = [l[len("A2 fault: "):] for l in r.stdout.splitlines() if l.startswith("A2 fault: ")]
        if kind == "clean":
            ok = r.returncode == 0 and not named and "dummy.json" in left
        else:
            ok = r.returncode == 1 and left == ["checks.txt"] and len(named) >= 1
        bad += not ok
        print("%s  %-8s exit=%d left=%s  %s" % ("PASS" if ok else "FAIL", kind, r.returncode,
                                                ",".join(left), "; ".join(named)[:120] or "no fault"))
    return len(kinds), bad


# A16's self-test: three holds of 600 MB, each rise compared with its own allocation; the median must be
# within 20% of 600 MB. Other processes on a shared host move MemAvailable too, so before each hold the
# host is watched for 6 s with no child: when it moves more than IDLE_BUSY_MB the test says it is too
# busy to judge and does not print a FAIL.
HOLD_MB, TOL_MB, IDLE_BUSY_MB = 600, 120, 150
BUSY = {"flag": False}


def idle_drift(seconds=6.0, period=0.5):
    """How far host memory moves over a window in which this job runs no child: the host's own noise."""
    vals, end = [], time.time() + seconds
    while time.time() < end:
        vals.append(Sampler.used_mb())
        time.sleep(period)
    return max(vals) - min(vals)


def selftest_a16(tmp):
    import statistics
    jobpy, env, spec, _ = sandbox(tmp)
    spec = dict(spec, ledger_sha256=None, template_ref=None, prev=[], dummy={"hold_mb": HOLD_MB, "hold_s": 6})
    BUSY["flag"] = False
    quiet, seen, bad = [], [], 0
    # Holds are taken only in quiet windows: a hold counts when the host moved at most IDLE_BUSY_MB in
    # the 6 s before it. Up to six holds are tried; three quiet ones are needed to judge.
    for i in range(6):
        if len(quiet) == 3:
            break
        drift = idle_drift()
        r, work, out = run_job(tmp, jobpy, env, spec, "a16-%d" % i)
        with open(os.path.join(out, "timing.json")) as f:
            t = json.load(f)
        seen.append("%d/%d" % (drift, t["rise_mb"]))
        if drift <= IDLE_BUSY_MB:
            quiet.append(t["rise_mb"])
            bad += r.returncode != 0 or "hold" not in t["steps_s"]
    if len(quiet) < 3:
        BUSY["flag"] = True
        print("BUSY  only %d of %d holds in a quiet window (drift/rise MB: %s): too busy to judge A16 here; "
              "rerun in a quiet window" % (len(quiet), len(seen), " ".join(seen)))
        return 1, 0
    med = statistics.median(quiet)
    ok = bad == 0 and abs(med - HOLD_MB) <= TOL_MB
    print("%s  child holding %d MB for 6 s, median of 3 quiet holds rise_mb=%d (rises %s; drift/rise %s), limit %d to %d" % (
        "PASS" if ok else "FAIL", HOLD_MB, med, "/".join(str(x) for x in quiet), " ".join(seen),
        HOLD_MB - TOL_MB, HOLD_MB + TOL_MB))
    return 1, 0 if ok else 1


def selftest_log(tmp):
    jobpy, env, spec, _ = sandbox(tmp)
    spec = dict(spec, ledger_sha256=None, template_ref=None, prev=[], dummy={"prints": True, "raise": True})
    before = run([sys.executable, "-c", "import sys; sys.path.insert(0, %r); import avg_job; avg_job.dummy_prints()"
                  % os.path.dirname(jobpy)], env=env)
    print("--- before (printed by the role with no harness):")
    print(before.stdout.rstrip())
    r, work, out = run_job(tmp, jobpy, env, spec, "log")
    print("--- after (the same role through the harness, plus a raised error holding a header):")
    print(r.stdout.rstrip())
    w = [l for l in r.stdout.splitlines() if l.startswith("[withheld")]
    reasons = {m.group(1) for m in (re.match(r"\[withheld: ([a-z ]+)\]", l) for l in w) if m}
    # dummy_prints: 10 lines withheld, one reason for each kind of rule; the raised error's message is free text.
    want_reasons = {"numeric", "array", "description", "header", "key", "free text"}
    ok = r.returncode == 1 and len(w) == 11 and want_reasons <= reasons \
        and "pixdim" not in r.stdout and "120.5" not in r.stdout and "1.23456" not in r.stdout \
        and "scanner text" not in r.stdout and "srow_x" not in r.stdout.lower() and "QUATERN" not in r.stdout.upper() \
        and "could not read" not in r.stdout and "3.14159" not in r.stdout \
        and "error type=ValueError" in r.stdout and "seconds=12.35" in r.stdout \
        and re.search(r"^logger withheld=11 ", r.stdout, re.M) is not None and "A2 fault: header word" in r.stdout
    # Lines a role may print that the logger must withhold: coordinates with labels or units, a long unit-suffixed
    # line, and free text. Each one must come back withheld from the same filter the logger uses.
    data_lines = ["pt 12.345678mm 45.678912mm 78.912345mm", "[1.2345mm, 2.3456mm, 3.4567mm]",
                  "point at x 1.23 y 2.34 z 3.45 mm", "x: 12.345 y: 45.678 z: 78.912",
                  " ".join("%.3fmm" % (i * 0.37) for i in range(40)),
                  "note: the scan had 7 slices", "centre 12.345678 45.678912 mm",
                  "t_description=SCANNER_TEXT_OF_S1767", "n_description=scanner",
                  # The 276 bytes of a header, base64 in an id: 368 characters, 371 with 'id='. Withheld by length.
                  "id=" + base64.b64encode(bytes((i * 37) % 256 for i in range(276))).decode(),
                  "name=SMITH^JOHN"]
    unit_ok = True
    for line in data_lines:
        why, _ = judge(line)
        print("%s  %s -> %s" % ("PASS" if why else "FAIL", line[:60], "withheld: " + why if why else "PRINTED"))
        unit_ok = unit_ok and why is not None
    free_ok = judge("note: the scan had 7 slices")[0] == "free text"
    # Whitelisted lines pass, with their numbers rounded to four significant figures.
    pass_lines = {"counts n_points=11800 verdict=PASS seconds=12.3456789": "counts n_points=11800 verdict=PASS seconds=12.35",
                  "gate g3=pass bone=talus t_register=1.98765": "gate g3=pass bone=talus t_register=1.988",
                  "seconds=12.345678mm": "seconds=12.35mm",
                  "counts n_points=11800 verdict=PASS": "counts n_points=11800 verdict=PASS"}
    pass_ok = True
    for line, want in pass_lines.items():
        why, text = judge(line)
        good = why is None and text == want
        print("%s  %s -> %s" % ("PASS" if good else "FAIL", line, text if why is None else "withheld: " + why))
        pass_ok = pass_ok and good
    ok = ok and unit_ok and free_ok and pass_ok
    print("%s  withheld %d lines (%s), no header word, affine, coordinate, description or free text in the output" % (
        "PASS" if ok else "FAIL", len(w), ",".join(sorted(reasons))))
    return 1 + len(data_lines) + len(pass_lines) + 1, 0 if ok else 1


def selftest(which):
    tmp = tempfile.mkdtemp(prefix="avg_job_test_", dir=os.environ.get("SCRATCH_OUT") or None)
    try:
        return {"A2": selftest_a2, "A16": selftest_a16, "A17": selftest_a17, "LOG": selftest_log}[which](tmp)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def captured(fn, *args):
    """Runs a self-test with its printing held back: a check prints one line per ID (avg_checks.py)."""
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        res = fn(*args)
    return res, buf.getvalue()


def _verdict(res, printed, what):
    n, bad = res
    text = "%d of %d %s cases as expected" % (n - bad, n, what)
    if bad:   # the failing cases, so that the line says what failed
        text += "; FAILED: " + " | ".join(l[6:] for l in printed.splitlines() if l.startswith("FAIL "))[:400]
    return ("PASS" if not bad else "FAIL"), text


def check_A2(ctx):
    """On ctx['out'] (a result directory) when given; else the planted-fault self-test. A given directory
    that is missing is a FAIL: it is never replaced by the self-test, which would pass with nothing scanned."""
    out = (ctx or {}).get("out")
    if out is not None:
        if not os.path.isdir(out):
            return "FAIL", "result directory %s is missing or not a directory: nothing scanned" % out
        faults = scan(out)
        return ("FAIL", "%d faults: %s" % (len(faults), "; ".join(faults)[:300])) if faults else \
            ("PASS", "0 faults in %d files" % len(os.listdir(out)))
    return _verdict(*captured(selftest, "A2"), what="result-scan")


def check_A16(ctx):
    """On each result directory given (ctx['outs'], or ctx['out']): its timing.json, its meta.json's seconds, and
    the 2 MB rule on every file in it. A directory that is missing, or holds no timing.json, is a FAIL with its
    reason. With no directory given, the 600 MB child self-test runs."""
    ctx = ctx or {}
    outs = ctx.get("outs") or ([ctx["out"]] if ctx.get("out") else [])
    if not outs:
        res, printed = captured(selftest, "A16")
        if BUSY["flag"]:
            # The check's verdicts are PASS or FAIL only: a busy host is not a pass, and it says why.
            return "FAIL", "host too busy to judge (host memory moved over %d MB with no child); rerun in a quiet window" % IDLE_BUSY_MB
        return _verdict(res, printed, what="memory-sampler")
    bad, texts = [], []
    for out in outs:
        if not os.path.isdir(out):
            bad.append("%s is missing or not a directory" % out)
            continue
        if not os.path.isfile(os.path.join(out, "timing.json")):
            bad.append("%s holds no timing.json" % out)
            continue
        with open(os.path.join(out, "timing.json")) as f:
            t = json.load(f)
        secs = t["total_s"]
        if os.path.isfile(os.path.join(out, "meta.json")):
            with open(os.path.join(out, "meta.json")) as f:
                secs = json.load(f).get("seconds", secs)
        big = max([e.stat().st_size for e in os.scandir(out) if e.is_file(follow_symlinks=False)] or [0])
        texts.append("%s seconds=%d peak_mb=%d largest_kb=%d" % (out, secs, t["peak_mb"], big // 1024))
        if not (secs <= BUDGET_S and t["peak_mb"] <= BUDGET_MB and big < MAX_FILE):
            bad.append("%s is over budget or holds a file of 2 MB or more" % out)
    if bad:
        return "FAIL", "; ".join(bad)
    return "PASS", "; ".join(texts)


def check_A17(ctx):
    """Every refusal case and logger case is printed, each with its printed reason and its download list; the
    verdict says how many passed."""
    (n, bad), out1 = captured(selftest, "A17")
    (n2, bad2), out2 = captured(selftest, "LOG")
    # The logger self-test's own raw 'before' block holds the fixture's header words: only its verdict lines print.
    cases = out1 + "\n".join(l for l in out2.splitlines() if l.startswith(("PASS ", "FAIL "))) + "\n"
    sys.stdout.write(cases)
    sys.stdout.flush()
    return _verdict((n + n2, bad + bad2), cases, what="stale-check and logger")


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if argv[:1] == ["selftest"]:
        n, bad = selftest(argv[1] if len(argv) > 1 else "A17")
        print("%d cases, %d failed" % (n, bad))
        return 1 if bad else 0
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--spec", required=True); ap.add_argument("--work", required=True); ap.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    sys.path.insert(0, HERE)
    return job(os.path.abspath(a.spec), os.path.abspath(a.work), os.path.abspath(a.out))


if __name__ == "__main__":
    sys.exit(main())
