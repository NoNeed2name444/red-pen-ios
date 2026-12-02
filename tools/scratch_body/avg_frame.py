"""avg_frame.py: the frame of each group for the all-sources average (CONSENSUS.md sections 1, 7.2 and 13.1).

GROUPS[code] is one row per group: the template entry, its grid step h, its bones, its articulating pairs, its near
pairs (computed from the template, never typed), the joints whose posture follows load, the frame's anchor landmarks,
the template's provenance manifest (every helper source a number was taken from), and the bone-to-shape map of
skeleton/bones.json. Only the foot's tarsus (`tar`) is built here. The skull (`sku`) and the lower jaw (`man`) are
named stubs that raise a clear error when built. Any other group arrives through register_group(code, provider), so
that a file of its own can add a group without editing this one.

template(code) builds the template's per-bone fields (for the foot, tarsus.bones: about 217 s and 3 GB) and keeps them
under $SCRATCH_OUT/avg (never in the repository), keyed by the group and by the sha256 of the files it is built from.
fingerprint(code, fields) is the tolerant fingerprint of section 1: a float32 field built on two machines can differ
in its last bits, so the template is compared by its values at 2,000 fixed band points per bone, not by a hash.
sample_points() are the template's surface points p_v: farthest-point sampling of the fine mesh, finer inside the
named features' masks. surface_metrics() and surface_baseline() are the A7 measures of how rough, faceted and stepped
a mesh is.

The lattice geometry (origin, dimensions, active control points) belongs to avg_bspline; this file offers only the
group's box and the template's surface band. Nothing here assumes the foot's grid step, size or bone names: the
spacing of the sample points scales with the group's step unless the group states its own.
"""
import base64
import hashlib
import json
import os
import subprocess
import sys
import time
import zlib

import numpy as np
from scipy import ndimage as ndi
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import sdf  # noqa: E402

BAND_MM = 3.0          # the template's surface band: |D| < 3 mm (6 mm wide, section 1)
BOX_PAD = 12.0         # mm: the group's box padded by this (section 1, lattices)
FP_N = 2000            # fingerprint samples per bone
FP_TOL = 0.01          # mm: a template within this of the reference is the same template
FP_SEED = 0
SPACING_PER_STEP = 3.75   # sample spacing = this x the grid step, unless the group states its own (foot: 1.5 mm at 0.4)
FEATURE_SPACING = 0.5     # inside a feature mask the spacing is this share of the group's spacing (0.75 of 1.5 mm)
FEATURE_NEAR_STEPS = 2.0  # a finished vertex is in a feature mask when it lies within this many grid steps of one
FINISH_TRI_PER_MM2 = 2.0  # a finished mesh's density (triangles per mm2 of surface): the A7 bar is measured at this
SHAPES_FILE = os.path.join(HERE, "skeleton", "bones.json")


def _missing(code):
    def build(*a, **k):
        raise NotImplementedError("group %r is named but not built yet: only the foot's tarsus ('tar') is built here "
                                  "(CONSENSUS.md 15 waits for the foot pilot)" % code)
    return build


def _tar_row():
    import tarsus
    import foot_frame
    return {
        "code": "tar", "name": "foot tarsus", "frame": "foot_frame",
        "frame_words": "right foot, x medial, y up, z forward, mm, origin at the navicular's middle",
        "entry": "tarsus.bones", "h": 0.4,
        "bones": tuple(tarsus.BONES),
        "artic": [tuple(p) for p in tarsus.ARTIC],
        "near": None,                   # computed from the template by near_pairs()
        "posture_joints": [("calcaneus", "talus"), ("talus", "navicular"), ("calcaneus", "cuboid")],
        "anchors": {k: tuple(v[1]) for k, v in foot_frame.LANDMARKS.items()},
        "manifest": [],                 # no helper source: manifest_search() shows why
        "manifest_files": ["tarsus.py", "foot.py", "foot_frame.py", "foot_whole.py", "talus.py", "midfoot.py",
                           "cuneiforms.py"],
        "joint_reach": float(tarsus.JOINT_REACH),
        "spacing": 1.5,                 # mm: the foot's sample spacing, as the packet sets it
        # the group's own bone names to the shape ids of skeleton/bones.json (first, second, third are the cuneiforms)
        "shape_ids": {"calcaneus": "calcaneus", "talus": "talus", "navicular": "navicular", "cuboid": "cuboid",
                      "first": "cuneiform_medial", "second": "cuneiform_intermediate", "third": "cuneiform_lateral"},
        "build": lambda h, log: tarsus.bones(h=h, log=log)[0],
        "inputs": list(TPL_INPUTS),     # files the template is built from: their hash keys the cache
    }


class _Rows(dict):
    """GROUPS: the foot's row is made on first use (it imports the tarsus code); the stubs are made here."""
    def __missing__(self, code):
        if code == "tar":
            self[code] = _tar_row()
            return self[code]
        raise KeyError("no group %r (groups: tar, sku, man; others by register_group)" % code)


GROUPS = _Rows()
GROUPS["sku"] = {"code": "sku", "name": "skull", "entry": "dev/save_field.py 0.5", "h": 0.5, "built": False,
                 "bones": (), "artic": [], "build": _missing("sku")}
GROUPS["man"] = {"code": "man", "name": "lower jaw", "entry": "dev/save_field.py 0.5 --jaw", "h": 0.5, "built": False,
                 "bones": (), "artic": [], "build": _missing("man")}


def group(code="tar"):
    """The group's row (a stub's row is returned too; building it raises)."""
    return GROUPS[code]


# ------------------------------------------------------------------------------------------ the group hook (HOOK)
_PROVIDER_KEYS = ("name", "frame", "frame_words", "entry", "bones", "h", "step", "template", "artic", "posture_joints",
                  "anchors", "manifest", "manifest_files", "joint_reach", "spacing", "shape_ids", "inputs")


def register_group(code, provider):
    """Add a group without editing this file. provider is an object or a dict giving:
      bones        the bone names (any strings, unique);
      h or step    the field step in mm (every field of the group is on this grid step);
      template     a callable (h, log) -> {bone: field} that builds the template, or the fields themselves (each a
                   field with D, lo and h, D in mm and negative inside);
      artic        the articulating pairs (pairs of bone names);
    and optionally name, frame, frame_words, entry, posture_joints, anchors, manifest, manifest_files, joint_reach
    (mm; without it no near pairs are found), spacing (mm; default 3.75 x the step), shape_ids ({bone: shape id of
    skeleton/bones.json}; default the bone's own name), inputs (files the template is built from; without them the
    template is not cached). Returns the row."""
    if code in ("tar", "sku", "man") or code in GROUPS:     # "tar" is not in GROUPS until its row is first read
        raise ValueError("group %r is already registered" % code)
    get = (lambda k, d=None: provider.get(k, d)) if isinstance(provider, dict) \
        else (lambda k, d=None: getattr(provider, k, d))
    for k in ("bones", "artic"):
        if get(k) is None:
            raise ValueError("register_group(%r): the provider must give %r" % (code, k))
    h = get("h", get("step"))
    if h is None or not float(h) > 0:
        raise ValueError("register_group(%r): the provider must give its field step h (mm) > 0" % code)
    bones = tuple(str(b) for b in get("bones"))
    if len(set(bones)) != len(bones) or not bones:
        raise ValueError("register_group(%r): bone names must be unique and not empty" % code)
    artic = [tuple(p) for p in get("artic")]
    for p in artic:
        if len(p) != 2 or p[0] not in bones or p[1] not in bones:
            raise ValueError("register_group(%r): articulating pair %r names no bone of the group" % (code, p))
    tpl = get("template")
    if tpl is None:
        raise ValueError("register_group(%r): the provider must give its template (a builder or its fields)" % code)
    if callable(tpl):
        build = tpl
    else:
        fields = dict(tpl)
        build = (lambda fd: (lambda h_, log_: fd))(fields)
    row = {"code": code, "name": get("name", code), "frame": get("frame", "unstated"),
           "frame_words": get("frame_words", ""), "entry": get("entry", "provider"),
           "h": float(h), "bones": bones, "artic": artic, "near": None,
           "posture_joints": [tuple(p) for p in (get("posture_joints") or [])],
           "anchors": dict(get("anchors") or {}), "manifest": list(get("manifest") or []),
           "manifest_files": list(get("manifest_files") or []),
           "joint_reach": (None if get("joint_reach") is None else float(get("joint_reach"))),
           "spacing": (None if get("spacing") is None else float(get("spacing"))),
           "shape_ids": dict(get("shape_ids") or {}), "build": build,
           "inputs": list(get("inputs") or [])}
    GROUPS[code] = row
    return row


# ------------------------------------------------------------------------------------------------- shape ids
_SHAPES = None


def shapes():
    """The shape ids of skeleton/bones.json (120 for the adult skeleton)."""
    global _SHAPES
    if _SHAPES is None:
        d = json.load(open(SHAPES_FILE, encoding="utf-8"))
        _SHAPES = {s["shape"] for s in d["shapes"]}
    return _SHAPES


def shape_id(code, name):
    """The shape id (skeleton/bones.json) of a group's bone: the tarsus's first, second and third are the cuneiforms.
    Raises KeyError for a name the group does not have, or a shape id the table does not hold."""
    row = group(code)
    if name not in row["bones"]:
        raise KeyError("%r is not a bone of group %r" % (name, code))
    sid = row.get("shape_ids", {}).get(name, name)
    if sid not in shapes():
        raise KeyError("%r (of %r) is not a shape id of skeleton/bones.json" % (sid, name))
    return sid


# ----------------------------------------------------------------------------------------- grids and the template
class Grid:
    """A field on a box: D (mm, negative inside) on a grid of step h, its voxel 0 at lo (mm). The same duck type as
    tarsus.Grid (D, lo, h, n) and as what sdf.sample_field reads."""
    def __init__(self, D, lo, h):
        self.D = D
        self.lo = np.asarray(lo, float)
        self.h = float(h)
        self.n = np.array(D.shape)


def out_dir():
    d = os.path.join(os.environ.get("SCRATCH_OUT", "/tmp/scratch_body_out"), "avg")
    os.makedirs(d, exist_ok=True)
    return d


def code_commit():
    """The commit the code was checked out at (on the runner: the base commit, the patch on top)."""
    try:
        r = subprocess.run(["git", "rev-parse", "HEAD"], cwd=HERE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        s = r.stdout.decode().strip()
        return s if len(s) == 40 else "unknown"
    except OSError:
        return "unknown"


TPL_INPUTS = ("tarsus.py", "foot_frame.py", "foot_whole.py", "traces/tarsus_lines.json", "traces/tarsus_outlines.npz",
              "traces/tarsus_sections.npz", "traces/foot_frame.npz")


def inputs_sha(code="tar"):
    """sha256 over the files the template is built from (the group's `inputs`): a cache is reused only for the same
    inputs. '' when the group names no inputs (then it is not cached)."""
    files = group(code).get("inputs") or []
    if not files:
        return ""
    hsh = hashlib.sha256()
    for f in files:
        p = f if os.path.isabs(f) else os.path.join(HERE, f)
        hsh.update(f.encode())
        if os.path.exists(p):
            hsh.update(open(p, "rb").read())
    return hsh.hexdigest()


def template(code="tar", h=None, log=print, cache=True):
    """{bone: Grid} of the group's template: each bone's field (mm, negative inside), on one shared box for the group.
    The build (for the foot tarsus.bones, 217 s and 3 GB) is cached under out_dir() when the group names its inputs.
    The seconds of the last build are in template.seconds."""
    row = group(code)
    h = float(h or row["h"])
    sha = inputs_sha(code)
    path = os.path.join(out_dir(), "tpl_%s_h%03d_%s.npz" % (code, int(round(h * 100)), sha[:12])) if sha else None
    if cache and path and os.path.exists(path):
        d = np.load(path)
        lo = d["lo"]; hh = float(d["h"])
        return {b: Grid(d[b], lo, hh) for b in row["bones"]}
    t0 = time.time()
    bn = row["build"](h, log)
    template.seconds = time.time() - t0
    out = {b: Grid(bn[b].D, bn[b].lo, bn[b].h) for b in row["bones"]}
    if cache and path:
        g = out[row["bones"][0]]
        np.savez(path + ".tmp.npz", lo=g.lo, h=g.h, **{b: out[b].D for b in row["bones"]})
        os.replace(path + ".tmp.npz", path)
    return out


template.seconds = None


def sample(G, P, cval=30.0):
    """A field's value at points P (..., 3) mm, linear; cval outside its box."""
    P = np.asarray(P, float); sh = P.shape[:-1]; Q = P.reshape(-1, 3)
    v = ndi.map_coordinates(G.D, [(Q[:, k] - G.lo[k]) / G.h for k in range(3)], order=1, mode="constant", cval=cval)
    return v.reshape(sh)


def gradient(G, P):
    """The field's gradient at P (central differences of the linear field, half a cell apart): its unit normals."""
    P = np.asarray(P, float); e = 0.5 * G.h; g = np.zeros_like(P)
    for k in range(3):
        d = np.zeros(3); d[k] = e
        g[:, k] = (sample(G, P + d) - sample(G, P - d)) / (2 * e)
    return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)


def bone_box(G, pad=0.0, level=0.0):
    """(lo, hi) mm of the voxels inside a bone's field (D < level), padded."""
    idx = np.argwhere(G.D < level)
    if not len(idx):
        return None
    return G.lo + idx.min(0) * G.h - pad, G.lo + idx.max(0) * G.h + pad


def box(code, fields):
    """The group's box: every bone's inside, padded by 12 mm (the lattices' extent, section 1)."""
    los, his = zip(*[bone_box(fields[b]) for b in group(code)["bones"]])
    return np.min(los, 0) - BOX_PAD, np.max(his, 0) + BOX_PAD


def band(code, fields, width=2 * BAND_MM):
    """The template's surface band: (mask on the shared grid where some bone's |D| < width / 2, lo, h)."""
    G = next(iter(fields.values()))
    m = np.zeros(G.D.shape, bool)
    for b in group(code)["bones"]:
        m |= np.abs(fields[b].D) < 0.5 * width
    return m, G.lo, G.h


def in_band(code, fields, P, width=2 * BAND_MM):
    """Whether points P lie in the template's surface band."""
    return np.min(np.stack([np.abs(sample(fields[b], P)) for b in group(code)["bones"]]), 0) < 0.5 * width


def crop(G, pad=3.0, level=0.0):
    """A bone's field cut to its own box (pad mm round its inside): (D, lo)."""
    lo, hi = bone_box(G, pad, level)
    i0 = np.maximum(np.floor((lo - G.lo) / G.h).astype(int), 0)
    i1 = np.minimum(np.ceil((hi - G.lo) / G.h).astype(int) + 1, G.D.shape)
    return G.D[i0[0]:i1[0], i0[1]:i1[1], i0[2]:i1[2]], G.lo + i0 * G.h


def fine_mesh(G, rounds=8):
    """The bone's fine mesh (sdf.finish's fine output: marching cubes, the largest piece, Taubin smoothing), with
    faces wound outward."""
    D, lo = crop(G)
    v, f = sdf.mesh(D, lo, G.h)
    v, f = sdf.components(v, f)[0]
    v = sdf.taubin(v, f, rounds)
    return orient(v, f, G)


def finished_mesh(G, rounds=8, fine=None):
    """The bone's finished mesh (sdf.finish's final output) at FINISH_TRI_PER_MM2, and its fine mesh (both returned)."""
    D, lo = crop(G)
    fv, ff = fine if fine is not None else fine_mesh(G, rounds)
    target = int(FINISH_TRI_PER_MM2 * mesh_area(fv, ff))
    _, (v2, f2), _ = sdf.finish(D, lo, G.h, target, rounds)
    return orient(np.asarray(v2, float), np.asarray(f2, np.int64), G), (fv, ff)


def mesh_area(v, f):
    return float(0.5 * np.linalg.norm(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), axis=1).sum())


def vertex_normals(v, f):
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    vn = np.zeros_like(v)
    for k in range(3):
        np.add.at(vn, f[:, k], n)
    return vn / np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-15)


def orient(v, f, G=None):
    """Faces wound so that their normals point out of the solid (by the field's gradient when there is one, else by
    the signed volume)."""
    if G is not None:
        k = np.linspace(0, len(v) - 1, min(len(v), 2000)).astype(int)
        s = np.sum(vertex_normals(v, f)[k] * gradient(G, v[k]), 1)
        flip = np.median(s) < 0
    else:
        a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
        flip = np.sum(a * np.cross(b, c)) < 0
    return (v, f[:, ::-1].copy()) if flip else (v, f)


# ------------------------------------------------------------------------------------------- near pairs and manifest
def least_gap(fields, a, b, meshes=None):
    """The least gap (mm) between bones a and b: each one's fine-mesh vertices in the other's field, the smaller."""
    out = []
    for s, o in ((a, b), (b, a)):
        v = meshes[s][0] if meshes else fine_mesh(fields[s])[0]
        lo, hi = bone_box(fields[o], pad=6.0)
        near = np.all((v > lo) & (v < hi), 1)
        out.append(float(sample(fields[o], v[near]).min()) if near.any() else float("inf"))
    return min(out)


def near_pairs(code, fields, meshes=None, log=print):
    """Every pair outside the articulating pairs whose fields come within the group's joint reach of each other (7.2),
    with its least gap and its clearance c_ab = min(0.5 mm, least gap). Written into GROUPS[code]['near']. A group
    that states no joint reach has no near pairs, and the log says so."""
    row = group(code); reach = row.get("joint_reach")
    if reach is None:
        row["near"] = []
        log("  near pairs: the group %s states no joint reach, so none are searched" % code)
        return []
    art = {tuple(sorted(p)) for p in row["artic"]}
    bones = row["bones"]; out = []
    for i, a in enumerate(bones):
        for b in bones[i + 1:]:
            if tuple(sorted((a, b))) in art:
                continue
            la, ha = bone_box(fields[a]); lb, hb = bone_box(fields[b])
            if np.any(la - reach > hb) or np.any(lb - reach > ha):
                continue                                  # their boxes are farther apart than the reach
            g = least_gap(fields, a, b, meshes)
            if g < reach:
                out.append({"a": a, "b": b, "gap_mm": round(g, 3), "c_ab": round(min(0.5, g), 3)})
    row["near"] = [(p["a"], p["b"]) for p in out]
    return out


MANIFEST_PATTERNS = (r"\bCT\b", r"tomograph", r"Visible Human", r"DICOM", r"NIfTI", r"TotalSegmentator", r"MRI\b",
                     r"radiograph", r"segmentation", r"CT helper", r"jawlib")


def manifest_search(code="tar"):
    """Search the template's code for any helper source (a CT, an MRI, a segmentation): [(file, line no, pattern,
    line)] of every hit. For the tarsus none is expected: its manifest is empty."""
    import re
    row = group(code); hits = []
    for f in row.get("manifest_files") or []:
        p = os.path.join(HERE, f)
        if not os.path.exists(p):
            continue
        for i, line in enumerate(open(p, encoding="utf-8", errors="replace"), 1):
            for pat in MANIFEST_PATTERNS:
                if re.search(pat, line):
                    hits.append((f, i, pat, line.strip()[:120]))
    return hits


# ---------------------------------------------------------------------------------------------------- fingerprint
def _b64z(a):
    return base64.b64encode(zlib.compress(np.ascontiguousarray(a).tobytes(), 9)).decode()


def _unb64z(s, dtype):
    return np.frombuffer(zlib.decompress(base64.b64decode(s)), dtype)


def _fp_points(box_lo, box_hi, seed, n):
    """The fixed draw of n points in a bone's (rounded) box: the same on every machine (PCG64 and its uniform
    doubles are exact)."""
    rng = np.random.default_rng(seed)
    return rng.uniform(np.asarray(box_lo, float), np.asarray(box_hi, float), (n, 3))


def fingerprint(code, fields, commit=None):
    """h, the code commit and FP_N fixed band samples per bone: points drawn with a fixed seed in each bone's box
    (rounded to 0.1 mm) and kept where |D| < 3 mm on this build; their values in float32. The kept draws are stored by
    index, so the points are regenerated and not stored. Also, for information only, a sha256 of the band quantised
    to int16 at 0.01 mm (it changes with last-bit differences; the samples do not)."""
    row = group(code); G0 = next(iter(fields.values()))
    out = {"v": 1, "group": code, "entry": row["entry"], "h": float(G0.h), "code_commit": commit or code_commit(),
           "tol_mm": FP_TOL, "n_per_bone": FP_N, "seed": FP_SEED, "bones": {}}
    shaq = hashlib.sha256()
    for k, b in enumerate(row["bones"]):
        G = fields[b]
        lo, hi = bone_box(G, pad=BAND_MM + 1.0)
        lo = np.round(lo, 1); hi = np.round(hi, 1)
        keep = []; vals = []; drawn = 0; chunk = 20000; seed = FP_SEED * 1000 + k
        while len(keep) < FP_N:
            drawn += chunk
            P = _fp_points(lo, hi, seed, drawn)                   # the same sequence, longer (a prefix is kept)
            d = sample(G, P[drawn - chunk:]).astype(np.float32)
            j = np.where(np.abs(d) < BAND_MM)[0]
            keep.extend((j + drawn - chunk).tolist()); vals.extend(d[j].tolist())
            if drawn > 5_000_000:
                raise RuntimeError("fingerprint: bone %s has too little band in its box" % b)
        keep = np.asarray(keep[:FP_N], np.uint32); vals = np.asarray(vals[:FP_N], np.float32)
        out["bones"][b] = {"box": [lo.tolist(), hi.tolist()], "seed": seed, "drawn": int(drawn),
                           "idx_b64": _b64z(np.diff(keep, prepend=np.uint32(0)).astype(np.uint32)),
                           "val_b64": _b64z(vals)}
        q = np.clip(np.round(G.D[np.abs(G.D) < BAND_MM] / 0.01), -32768, 32767).astype(np.int16)
        shaq.update(q.tobytes())
    out["sha_info"] = shaq.hexdigest()
    return out


def fp_points(ref, b):
    """The fingerprint's points and reference values for bone b."""
    r = ref["bones"][b]
    idx = np.cumsum(_unb64z(r["idx_b64"], np.uint32).astype(np.int64))
    P = _fp_points(r["box"][0], r["box"][1], r["seed"], int(idx.max()) + 1)[idx]
    return P, _unb64z(r["val_b64"], np.float32)


def fingerprint_diff(ref, fields, per_bone=False):
    """The largest difference (mm) between the reference fingerprint's values and these fields at its points; inf if
    the grid step differs or a bone is missing. per_bone=True also returns {bone: difference}."""
    out = {}
    for b in ref["bones"]:
        if b not in fields or abs(float(fields[b].h) - float(ref["h"])) > 1e-6:
            out[b] = float("inf"); continue
        P, v = fp_points(ref, b)
        out[b] = float(np.max(np.abs(sample(fields[b], P).astype(np.float32) - v)))
    m = max(out.values()) if out else float("inf")
    return (m, out) if per_bone else m


# ---------------------------------------------------------------------------------------------- the sample points
def spacing_mm(code="tar"):
    """The sample spacing of a group (mm): the group's own, else SPACING_PER_STEP x its grid step."""
    row = group(code)
    return float(row["spacing"]) if row.get("spacing") else SPACING_PER_STEP * float(row["h"])


def fps(V, spacing, seed=0):
    """Farthest-point sampling of the points V with a spacing per point (mm): points are taken until every point of V
    lies within its own spacing of a taken one. Returns the taken indices, in order."""
    n = len(V)
    rng = np.random.default_rng(seed)
    first = int(rng.integers(n))
    taken = [first]
    tree = cKDTree(V); smax = float(np.max(spacing))
    d = np.linalg.norm(V - V[first], axis=1) / spacing
    while True:
        i = int(np.argmax(d))
        if d[i] <= 1.0:
            break
        taken.append(i)
        # only points within a few spacings can get nearer: update those
        j = np.asarray(tree.query_ball_point(V[i], 4.0 * smax), int)
        d[j] = np.minimum(d[j], np.linalg.norm(V[j] - V[i], axis=1) / spacing[j])
    return np.asarray(taken)


def sample_points(code, fields, masks=None, meshes=None, log=print):
    """The template's sample points p_v: farthest-point sampling (seed 0) of each bone's fine mesh at the group's
    spacing, FEATURE_SPACING times that inside the named features' masks. masks: {feature name: (bone, boolean mask
    over that bone's fine-mesh vertices)}. When None it is made by avg_features.feature_masks(code, fields, meshes)
    if that module is in the tree; otherwise there are no masks and no tags, and the log says so.
    Returns {"p" (n,3) mm, "n" (n,3) unit normals (the field's gradient), "bone" (n,) index into "bones", "bones",
    "tags" {feature: indices of its points}}."""
    row = group(code)
    if meshes is None:
        meshes = {b: fine_mesh(fields[b]) for b in row["bones"]}
    if masks is None:
        try:
            import avg_features
            masks = avg_features.feature_masks(code, fields, meshes)
        except ImportError:
            masks = {}
            log("  sample points: no feature masks (avg_features.py is not in the tree): no tags, no finer spacing")
    sp0 = spacing_mm(code)
    P, N, L = [], [], []; tags = {}; off = 0
    for k, b in enumerate(row["bones"]):
        v, _ = meshes[b]
        sp = np.full(len(v), sp0)
        mine = {nm: m for nm, (bb, m) in masks.items() if bb == b}
        for m in mine.values():
            sp[m] = FEATURE_SPACING * sp0
        idx = fps(v, sp, seed=0)
        p = v[idx]
        P.append(p); N.append(gradient(fields[b], p)); L.append(np.full(len(p), k, np.uint8))
        for nm, m in mine.items():
            tags[nm] = (np.where(m[idx])[0] + off).astype(np.int64)
        off += len(p)
        log("  points %-22s %6d  (spacing %.2f mm)" % (b, len(p), sp0))
    return {"p": np.concatenate(P), "n": np.concatenate(N), "bone": np.concatenate(L), "bones": list(row["bones"]),
            "tags": tags}


def points_json(pts):
    """points.json: positions int16 at 0.01 mm, normals int8 x 3 (x 127), labels uint8, each feature's point indices
    (uint16 or uint32), all zlib and base64. The role writes it; this function only encodes."""
    p = np.round(np.asarray(pts["p"]) / 0.01)
    if np.abs(p).max() > 32767:
        raise ValueError("a point lies beyond 327 mm of the origin")
    n = np.clip(np.round(np.asarray(pts["n"]) * 127), -127, 127).astype(np.int8)
    it = np.uint16 if len(p) < 65536 else np.uint32
    return {"v": 1, "q_mm": 0.01, "n_points": int(len(p)), "bones": list(pts["bones"]),
            "p_b64": _b64z(p.astype(np.int16)), "n_b64": _b64z(n), "bone_b64": _b64z(np.asarray(pts["bone"], np.uint8)),
            "index_dtype": np.dtype(it).name,
            "tags": {k: _b64z(np.asarray(v, it)) for k, v in pts["tags"].items()}}


def read_points(js):
    """points.json back to arrays (as sample_points returns them)."""
    n = js["n_points"]; it = np.dtype(js["index_dtype"])
    p = _unb64z(js["p_b64"], np.int16).reshape(n, 3).astype(float) * js["q_mm"]
    nn = _unb64z(js["n_b64"], np.int8).reshape(n, 3).astype(float) / 127.0
    nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
    return {"p": p, "n": nn, "bone": _unb64z(js["bone_b64"], np.uint8).copy(), "bones": js["bones"],
            "tags": {k: _unb64z(v, it).astype(np.int64) for k, v in js["tags"].items()}}


# ----------------------------------------------------------------------------------------- surface quality (A7)
def edges_faces(f):
    """Each interior edge (i, j) with its two faces: (edges (m,2), face a (m,), face b (m,))."""
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    fi = np.tile(np.arange(len(f)), 3)
    key = np.sort(e, 1)
    order = np.lexsort((key[:, 1], key[:, 0]))
    key, fi = key[order], fi[order]
    same = np.all(key[1:] == key[:-1], 1)
    j = np.where(same)[0]
    return key[j], fi[j], fi[j + 1]


def dihedral_deg(v, f):
    """The angle (degrees) between the two faces' normals at each interior edge: (edges, angles)."""
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-15)
    e, a, b = edges_faces(f)
    return e, np.degrees(np.arccos(np.clip(np.sum(n[a] * n[b], 1), -1, 1)))


def sections(v, f, axis, step):
    """The mesh cut by planes across `axis` every `step` mm: a list of closed or open polylines (k, 3)."""
    out = []
    x = v[:, axis]
    for c in np.arange(np.floor(x.min() / step) * step + 0.5 * step, x.max(), step):
        s = x[f] - c                                     # (m, 3)
        cross = (np.sign(s) != np.sign(np.roll(s, -1, 1)))
        hit = np.where(cross.sum(1) == 2)[0]
        if not len(hit):
            continue
        seg_keys = []; seg_pts = []
        for t in hit:
            ks, ps = [], []
            for k in range(3):
                if cross[t, k]:
                    i, j = f[t, k], f[t, (k + 1) % 3]
                    a, b = x[i] - c, x[j] - c
                    w = a / (a - b)
                    ks.append((min(i, j), max(i, j))); ps.append(v[i] + w * (v[j] - v[i]))
            seg_keys.append(ks); seg_pts.append(ps)
        # chain segments through their shared edge keys
        nb = {}
        for si, ks in enumerate(seg_keys):
            for kk in ks:
                nb.setdefault(kk, []).append(si)
        pt_of = {}
        for si, ks in enumerate(seg_keys):
            for kk, pp in zip(ks, seg_pts[si]):
                pt_of[kk] = pp
        used = np.zeros(len(seg_keys), bool)
        for s0 in range(len(seg_keys)):
            if used[s0]:
                continue
            used[s0] = True
            chain = [seg_keys[s0][0], seg_keys[s0][1]]
            for end in (1, 0):
                while True:
                    kk = chain[-1] if end else chain[0]
                    nxt = [si for si in nb.get(kk, []) if not used[si]]
                    if not nxt:
                        break
                    si = nxt[0]; used[si] = True
                    other = seg_keys[si][1] if seg_keys[si][0] == kk else seg_keys[si][0]
                    if end:
                        chain.append(other)
                    else:
                        chain.insert(0, other)
            if len(chain) >= 8:
                out.append(np.array([pt_of[kk] for kk in chain]))
    return out


def stair_energy(v, f, h=0.4, step=3.0):
    """Curvature power at the grid's period along sections: the mesh cut every `step` mm across x, y and z, each cut's
    curvature (turning per mm, resampled every h/4) taken to its spectrum, and the power at wavelengths from h to 4h
    (a stair-step of a grid of step h on a slanting surface repeats every h / sin(slant), so from h up), per mm of
    section (in mm^-2 units of the spectrum; surface_metrics reports it times 1000)."""
    ds = h / 4.0; tot_p = 0.0; tot_l = 0.0
    for axis in range(3):
        for C in sections(v, f, axis, step):
            seg = np.linalg.norm(np.diff(C, axis=0), axis=1)
            L = seg.sum()
            if L < 8 * h:
                continue
            s = np.r_[0, np.cumsum(seg)]
            t = np.arange(0, L, ds)
            Q = np.stack([np.interp(t, s, C[:, k]) for k in range(3)], 1)
            T = np.diff(Q, axis=0); T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-12)
            kap = np.arccos(np.clip(np.sum(T[1:] * T[:-1], 1), -1, 1)) / ds
            kap = kap - kap.mean()
            F = np.fft.rfft(kap); fr = np.fft.rfftfreq(len(kap), ds)
            sel = (fr >= 1.0 / (4 * h)) & (fr <= 1.0 / h)
            tot_p += float(np.sum(np.abs(F[sel]) ** 2)) * ds / len(kap) * 2 * ds      # power (Parseval), per length
            tot_l += len(kap) * ds
    return tot_p / max(tot_l, 1e-9)


def surface_metrics(verts, faces, mask=None, h=0.4, rounds=8):
    """A7's measures of a mesh. mask: vertices inside the named features' masks (left out of roughness and of the
    dihedral share); h: the grid step whose period the stair energy looks at.
    roughness_p99: the 99th percentile of each vertex's offset from its Taubin-smoothed self (mm);
    roughness_p50: the median of the same offsets (printed beside p99: it shows noise that p99 hides);
    dihedral30_share: the share of edges whose two faces meet at more than 30 degrees (both ends outside the masks);
    stair_energy: stair_energy() times 1000, so the printed numbers are of a convenient size.
    A mask that leaves no vertex outside it (a small bone whose whole surface is named features) has no roughness to
    measure: roughness_p99 and roughness_p50 are None. When no edge has both ends outside the masks, dihedral30_share
    is None. Either case adds a 'note' saying why, instead of numpy raising on an empty selection."""
    v = np.asarray(verts, float); f = np.asarray(faces, np.int64)
    keep = np.ones(len(v), bool) if mask is None else ~np.asarray(mask, bool)
    vs = sdf.taubin(v, f, rounds)
    off = np.linalg.norm(v - vs, axis=1)
    e, ang = dihedral_deg(v, f)
    ek = keep[e[:, 0]] & keep[e[:, 1]]
    notes = []
    if keep.any():
        p99 = float(np.percentile(off[keep], 99))
        p50 = float(np.percentile(off[keep], 50))   # the median: p99 is set by a few tail vertices
    else:
        p99 = p50 = None
        notes.append("no vertex lies outside the masks")
    if ek.any():
        dih = float(np.mean(ang[ek] > 30.0))
    else:
        dih = None
        notes.append("no edge has both ends outside the masks")
    out = {"roughness_p99": p99, "roughness_p50": p50, "dihedral30_share": dih,
           "stair_energy": float(1e3 * stair_energy(v, f, h)),
           "n_vertices": int(len(v)), "n_faces": int(len(f))}
    if notes:
        out["note"] = "; ".join(notes)
    return out


def near_mask(v, fine_v, fine_mask, h):
    """Which vertices v of a finished mesh lie within FEATURE_NEAR_STEPS grid steps of a fine-mesh vertex in the
    feature mask (the finished mesh is simplified, so its vertices are not the fine mesh's)."""
    if not fine_mask.any():
        return np.zeros(len(v), bool)
    d, _ = cKDTree(fine_v[fine_mask]).query(v)
    return d < FEATURE_NEAR_STEPS * h


def surface_baseline(code, fields, masks=None, log=print):
    """A7's baseline: surface_metrics on each bone's finished mesh (outside the feature masks when given). The role
    writes the result into template.json as the bar that later results are judged against. Returns {bone: metrics}
    plus the group's step and the finishing density."""
    row = group(code); out = {"h": float(row["h"]), "tri_per_mm2": FINISH_TRI_PER_MM2, "bones": {}}
    for b in row["bones"]:
        G = fields[b]
        fin, (fv, ff) = finished_mesh(G)
        v, f = fin
        mask = None
        if masks:
            mine = [m for nm, (bb, m) in masks.items() if bb == b]
            if mine:
                mask = near_mask(v, fv, np.logical_or.reduce(mine), G.h)
        m = surface_metrics(v, f, mask=mask, h=G.h)
        out["bones"][b] = m
        if m["roughness_p99"] is None:
            # nothing outside the features: the note stands in for the numbers, and the next bone follows
            log("  A7 %-22s no measure: %s  (%d vertices, %d faces)"
                % (b, m["note"], m["n_vertices"], m["n_faces"]))
            continue
        dih = "n/a" if m["dihedral30_share"] is None else "%.4f" % m["dihedral30_share"]
        log("  A7 %-22s roughness p99 %.4f mm  dihedral30 %s  stair %.3f  (%d vertices, %d faces)%s"
            % (b, m["roughness_p99"], dih, m["stair_energy"], m["n_vertices"], m["n_faces"],
               "  note: " + m["note"] if "note" in m else ""))
    return out


# --------------------------------------------------------------------------------------------------------- printing
def print_frame(code="tar", fields=None, log=print):
    row = group(code)
    log("group %s (%s): entry %s, h %.2f, frame %s" % (code, row["name"], row["entry"], row["h"], row["frame"]))
    log("  bones %s" % ", ".join(row["bones"]))
    log("  articulating pairs %s" % ", ".join("-".join(p) for p in row["artic"]))
    log("  posture joints %s" % ", ".join("-".join(p) for p in row.get("posture_joints") or []))
    log("  anchors %d (%s)" % (len(row.get("anchors") or {}), ", ".join((row.get("anchors") or {}).keys())))
    log("  provenance manifest %s (%d entries)" % (json.dumps(row.get("manifest") or []), len(row.get("manifest") or [])))
    hits = manifest_search(code)
    log("  manifest search over %s for %s: %d hits" % (", ".join(row.get("manifest_files") or ["(none)"]),
                                                       "|".join(MANIFEST_PATTERNS), len(hits)))
    for f, i, pat, line in hits:
        log("    %s:%d [%s] %s" % (f, i, pat, line))
    if fields is not None:
        for p in near_pairs(code, fields, log=log):
            log("  near pair %-22s least gap %.2f mm  c_ab %.2f mm" % (p["a"] + "-" + p["b"], p["gap_mm"], p["c_ab"]))


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--group", default="tar")
    ap.add_argument("--near", action="store_true", help="build or load the template and print the near pairs")
    a = ap.parse_args()
    print_frame(a.group, template(a.group) if a.near else None)
