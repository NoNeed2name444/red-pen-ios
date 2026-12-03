"""avg_features.py: the named features of the group's bones, held in correspondence (CONSENSUS.md 3.3, 4.3, 14 T2).

This file, first half: the feature table (FEATURES), each entry tied to the part of Gray's accepted table it rests on
(skeleton/gray_foot.json, page read from that table); tags(code, fields, meshes), which finds every feature's tag on the
template itself; feature_masks(), the masks avg_frame.sample_points takes; and the printouts --table, --tags, --masks
and --spacing.

Tags are measured, never typed: each one is taken from the build (the constants and the curves that talus.py and
foot.py name, such as the head's ellipsoid, the calcaneal facet outlines and the sulcus calcanei line) and from a
measurement on the template's surface (an extremum of a directional height, a curvature valley, the contact of two
bones). The numbers below are parameters of those measurements (a fraction of a bone's length, an angle between a
normal and an axis), not coordinates of anatomy.

Two different parts never share a vertex of their tags unless Gray allows it (the same part, or one lies on the other):
a tag that would share one gives that vertex up (_release), and the count is printed by --masks. Masks may overlap
along a shared border; those overlaps are printed and cost nothing (CONSENSUS.md 3.3).

The detectors on a source's surface, the joint assignment, the parameter measures, the residual edits and check_A6
are the next half of this file. Nothing here searches a source.
"""
import importlib
import json
import os
import sys

import numpy as np
from scipy import sparse
from scipy.sparse import csgraph
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import avg_frame  # noqa: E402  (the template, the fine meshes, the grid step; avg_frame imports this file only lazily)

GRAY_FILE = os.path.join(HERE, "skeleton", "gray_foot.json")

# Each bone's own build frame and its place in the group's frame: the build module names the function that gives
# (R, t) with group point = bone point @ R.T + t. A bone added later is one more row here.
BONE_FRAMES = {"talus": ("talus", "at"), "calcaneus": ("foot", "calc_at")}

# Surface parameters of the measurements (not anatomy): see the module docstring.
CONVEX_NORMAL = 0.5        # a surface faces up (or out) when the normal's component on the axis is above this
CURVE_BIN_MM = 1.5         # a groove or ridge is sampled once per this many mm along its length
GROOVE_PCTL = 85.0         # a valley is the top this many percent of concavity on its candidate surface
ANTERIOR_SHARE = 0.25      # the anterior band of a bone is this share of its length

# The feature table. One row per named feature of Gray's text. gray = (entry id, part name) in skeleton/gray_foot.json,
# or None with gray_missing (the reason). kind is one of point, curve, ring, region, sheet. rule names a measurement
# in RULES. param is the parameter section 4.3 measures for the kind (curves: ridge or groove, by what Gray says).
FEATURES = [
    # ---------------------------------------------------------------------------------------------------- talus
    dict(bone="talus", name="trochlea", kind="region", gray=("talus", "trochlea"), rule="talus_trochlea",
         param="area (checked only)"),
    dict(bone="talus", name="trochlea medial edge", kind="curve", gray=("talus", "trochlea"),
         rule="talus_trochlea_medial_edge", param="ridge height"),
    dict(bone="talus", name="trochlea lateral edge", kind="curve", gray=("talus", "trochlea"),
         rule="talus_trochlea_lateral_edge", param="ridge height"),
    dict(bone="talus", name="head", kind="region", gray=("talus", "head"), rule="talus_head",
         param="area (checked only)"),
    dict(bone="talus", name="lateral process", kind="point", gray=None, rule="talus_lateral_process",
         gray_missing="Gray's talus entry names no lateral process (his 'posterior process' is the lateral tubercle); "
                      "the build (talus.py) names one, so it is not tagged here"),
    dict(bone="talus", name="posterior process", kind="point", gray=("talus", "posterior process"),
         rule="talus_posterior_process", param="prominence"),
    dict(bone="talus", name="medial tubercle of the posterior process", kind="point",
         gray=("talus", "second smaller tubercle"), rule="talus_medial_tubercle", param="prominence"),
    dict(bone="talus", name="groove for the flexor hallucis longus", kind="curve",
         gray=("talus", "groove for the Flexor hallucis longus"), rule="talus_fhl_groove", param="groove depth"),
    dict(bone="talus", name="posterior calcaneal facet", kind="region",
         gray=("talus", "posterior calcaneal articular surface"), rule="talus_facet_posterior",
         param="area (checked only)"),
    dict(bone="talus", name="middle calcaneal facet", kind="region",
         gray=("talus", "middle calcaneal articular surface"), rule="talus_facet_middle", param="area (checked only)"),
    dict(bone="talus", name="sulcus tali", kind="curve", gray=("talus", "sulcus tali"), rule="talus_sulcus_tali",
         param="groove depth"),
    dict(bone="talus", name="anterior calcaneal facet", kind="region",
         gray=("talus", "anterior calcaneal articular surface"), rule="talus_facet_anterior",
         param="area (checked only)"),
    # the neck comes after the three calcaneal facets: the anterior facet lies under the neck, and the facet keeps
    # its whole outline (a claimed vertex is taken out of the later tag, see _release)
    dict(bone="talus", name="neck", kind="region", gray=("talus", "neck"), rule="talus_neck",
         param="area (checked only)"),
    dict(bone="talus", name="medial malleolar facet", kind="region",
         gray=("talus", "articular facet for the medial malleolus"), rule="talus_malleolar_medial",
         param="area (checked only)"),
    dict(bone="talus", name="lateral malleolar facet", kind="region",
         gray=("talus", "facet for the lateral malleolus"), rule="talus_malleolar_lateral",
         param="area (checked only)"),
    dict(bone="talus", name="navicular surface", kind="region", gray=("talus", "anterior articular (navicular) surface"),
         rule="talus_navicular_surface", param="area (checked only)"),
    # ------------------------------------------------------------------------------------------- calcaneus
    dict(bone="calcaneus", name="tuberosity", kind="region", gray=("calcaneus", "calcaneal tuberosity"),
         rule="calc_tuberosity", param="area (checked only)"),
    dict(bone="calcaneus", name="medial process", kind="point", gray=("calcaneus", "medial process"),
         rule="calc_medial_process", param="prominence"),
    dict(bone="calcaneus", name="lateral process", kind="point", gray=("calcaneus", "lateral process"),
         rule="calc_lateral_process", param="prominence"),
    dict(bone="calcaneus", name="sustentaculum tali", kind="point", gray=("calcaneus", "sustentaculum tali"),
         rule="calc_sustentaculum", param="prominence"),
    dict(bone="calcaneus", name="groove under the sustentaculum", kind="curve",
         gray=("calcaneus", "groove for the Flexor hallucis longus"), rule="calc_fhl_groove", param="groove depth"),
    dict(bone="calcaneus", name="peroneal trochlea", kind="point", gray=("calcaneus", "trochlear process"),
         rule="calc_peroneal_trochlea", param="prominence"),
    dict(bone="calcaneus", name="sulcus calcanei", kind="curve", gray=("calcaneus", "calcaneal sulcus"),
         rule="calc_sulcus", param="groove depth"),
    dict(bone="calcaneus", name="posterior talar facet", kind="region",
         gray=("calcaneus", "posterior articular surface"), rule="calc_facet_posterior", param="area (checked only)"),
    dict(bone="calcaneus", name="middle talar facet", kind="region", gray=("calcaneus", "middle articular surface"),
         rule="calc_facet_middle", param="area (checked only)"),
    dict(bone="calcaneus", name="anterior talar facet", kind="region", gray=("calcaneus", "anterior articular surface"),
         rule="calc_facet_anterior", param="area (checked only)"),
    dict(bone="calcaneus", name="cuboid surface", kind="region",
         gray=("calcaneus", "anterior or cuboid articular surface"), rule="calc_cuboid_surface",
         param="area (checked only)"),
    dict(bone="calcaneus", name="anterior tubercle", kind="point",
         gray=("calcaneus", "prominent tubercle of the plantar surface"), rule="calc_anterior_tubercle",
         param="prominence"),
    # ----------------------------------------------------- replacements (3.3): Gray parts that take the place of the
    # talus's sulcus tali, the calcaneus's sulcus calcanei and its anterior tubercle, which the template does not show
    # with confidence 0.5 (their confidences are printed by --detect). Each is one more part of Gray's own table.
    dict(bone="talus", name="upper and medial surfaces of the neck", kind="region",
         gray=("talus", "upper and medial surfaces of the neck"), rule="talus_neck_upper_medial",
         param="area (checked only)"),
    dict(bone="calcaneus", name="posterior surface", kind="region", gray=("calcaneus", "posterior surface"),
         rule="calc_posterior_surface", param="area (checked only)"),
    dict(bone="calcaneus", name="lateral surface", kind="region", gray=("calcaneus", "lateral surface"),
         rule="calc_lateral_surface", param="area (checked only)"),
    # ------------------------------------------------- replacements (3.3) for the talus's head, neck and the upper and
    # medial surfaces of the neck: the head's region is larger than its 6 mm search window can seed (its centroid lies
    # 8.3 mm from the bone's head surface), so the head is missing, and the neck and its upper face rest on it. Three
    # more parts of Gray's table take their places; each passes the detector tests on its own.
    dict(bone="talus", name="posterior surface", kind="region", gray=("talus", "posterior surface"),
         rule="talus_posterior_surface", param="area (checked only)"),
    dict(bone="talus", name="rough depression of the medial surface", kind="region",
         gray=("talus", "rough depression of the medial surface"), rule="talus_medial_depression",
         param="area (checked only)"),
    dict(bone="calcaneus", name="medial surface", kind="region", gray=("calcaneus", "medial surface"),
         rule="calc_medial_surface", param="area (checked only)"),
]


class Missing(Exception):
    """A feature whose tag the template does not show (the reason is printed, never dropped)."""


def _need(done, key):
    """The tag of a feature a rule builds on. A missing one makes this rule missing too, with the reason."""
    t = done.get(key)
    if t is None or "missing" in t:
        raise Missing("it rests on %r, which the template does not show" % key)
    return t


# ------------------------------------------------------------------------------------------------ the Gray table
_GRAY = None


def gray_table():
    """skeleton/gray_foot.json (accepted): {entry id: entry}."""
    global _GRAY
    if _GRAY is None:
        d = json.load(open(GRAY_FILE, encoding="utf-8"))
        _GRAY = {e["id"]: e for e in d["entries"]}
    return _GRAY


def gray_part(entry, part):
    """The part of the Gray table (its page, kind and 'on' read from the table). KeyError when it does not resolve."""
    ent = gray_table().get(entry)
    if ent is None:
        raise KeyError("Gray entry %r is not in skeleton/gray_foot.json" % entry)
    for p in ent.get("parts", []):
        if p["name"] == part:
            return p
    raise KeyError("Gray part %r is not a part of entry %r" % (part, entry))


def feature_key(feat):
    return "%s/%s" % (feat["bone"], feat["name"])


# ------------------------------------------------------------------------------------------- bone geometry
def _frame(bone):
    """(R, t): bone point @ R.T + t = group point (the build's own placement of the bone)."""
    if bone not in BONE_FRAMES:
        raise KeyError("no build frame for bone %r (BONE_FRAMES)" % bone)
    mod, fn = BONE_FRAMES[bone]
    m = importlib.import_module(mod)
    R, t = getattr(m, fn)()
    return np.asarray(R, float), np.asarray(t, float)


def _adjacency(f, nv):
    e = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), axis=1)
    e = np.unique(e, axis=0)
    rows = np.concatenate([e[:, 0], e[:, 1]])
    cols = np.concatenate([e[:, 1], e[:, 0]])
    return sparse.csr_matrix((np.ones(len(rows)), (rows, cols)), shape=(nv, nv))


class _Bone:
    """One bone's fine mesh with what the measurements need: group-frame and bone-frame points and normals, the
    vertex adjacency, and the concavity of the surface (positive where it is a valley)."""

    def __init__(self, bone, v, f, frame=None):
        self.bone = bone
        self.v = np.asarray(v, float)
        self.f = np.asarray(f)
        # the frame is the bone's own (R, t) of the build, or one given with the surface (a moved surface has a moved frame)
        self.R, self.t = _frame(bone) if frame is None else (np.asarray(frame[0], float), np.asarray(frame[1], float))
        self.n = avg_frame.vertex_normals(self.v, self.f)
        self.vb = (self.v - self.t) @ self.R
        self.nb = self.n @ self.R
        self.A = _adjacency(self.f, len(self.v))
        deg = np.asarray(self.A.sum(1)).ravel()
        mean_nb = (self.A @ self.v) / np.maximum(deg, 1)[:, None]
        self.c = np.einsum("ij,ij->i", mean_nb - self.v, self.n)     # > 0 where the surface curls in (a valley)
        self.zlo, self.zhi = self.vb[:, 2].min(), self.vb[:, 2].max()
        self.length = self.zhi - self.zlo
        self.ylo, self.yhi = self.vb[:, 1].min(), self.vb[:, 1].max()

    def comp(self, mask):
        """The largest connected piece of the surface where mask holds (vertex indices)."""
        idx = np.flatnonzero(mask)
        if not len(idx):
            return idx
        _, lab = csgraph.connected_components(self.A[idx][:, idx], directed=False)
        return idx[lab == np.argmax(np.bincount(lab))]

    def boundary(self, idx):
        m = np.zeros(len(self.v), bool)
        m[idx] = True
        outside = (~m).astype(float)
        return np.flatnonzero(m & ((self.A @ outside) > 0))


def _loop(idx, P):
    """Boundary vertices ordered round their own centre, in the plane of their two main directions."""
    if len(idx) < 3:
        return idx
    X = P[idx] - P[idx].mean(0)
    _, _, vt = np.linalg.svd(X, full_matrices=False)
    ang = np.arctan2(X @ vt[1], X @ vt[0])
    return idx[np.argsort(ang)]


def _along(idx, P, axis=None):
    """idx ordered by the position along the main direction of idx (or the axis given)."""
    if len(idx) < 3:
        return idx
    X = P[idx] - P[idx].mean(0)
    ax = np.asarray(axis, float) if axis is not None else np.linalg.svd(X, full_matrices=False)[2][0]
    return idx[np.argsort(X @ ax)]


def _bin_pick(idx, s, key, width):
    """One vertex per slice of width mm along s: the one with the largest key. Returned in order of s."""
    if not len(idx):
        return idx
    b = np.floor((s - s.min()) / width).astype(int)
    out = []
    for k in np.unique(b):
        sel = np.flatnonzero(b == k)
        out.append(idx[sel[np.argmax(key[sel])]])
    return np.asarray(out, int)


def _inside(x, y, poly):
    """Points (x, y) inside a closed polygon: ray casting."""
    poly = np.asarray(poly, float)
    x0, y0 = poly[:, 0], poly[:, 1]
    x1, y1 = np.roll(x0, -1), np.roll(y0, -1)
    inside = np.zeros(len(x), bool)
    for a, b, c, d in zip(x0, y0, x1, y1):
        cond = (b > y) != (d > y)
        with np.errstate(divide="ignore", invalid="ignore"):
            xi = a + (y - b) * (c - a) / (d - b)
        inside ^= cond & (x < xi)
    return inside


def _polyline_length(P):
    return float(np.linalg.norm(np.diff(P, axis=0), axis=1).sum()) if len(P) > 1 else 0.0


def _tri_area(g, idx):
    m = np.zeros(len(g.v), bool)
    m[idx] = True
    ok = m[g.f].all(1)
    t = g.f[ok]
    return float(0.5 * np.linalg.norm(np.cross(g.v[t[:, 1]] - g.v[t[:, 0]], g.v[t[:, 2]] - g.v[t[:, 0]]), axis=1).sum())


def _tag_region(g, idx):
    idx = np.unique(np.asarray(idx, int))
    if len(idx) < 3:
        raise Missing("the region holds %d vertices" % len(idx))
    loop = _loop(g.boundary(idx), g.vb)
    return dict(kind="region", bone=g.bone, vertices=idx, loop=loop, pos=g.v[idx].mean(0),
                pos_b=g.vb[idx].mean(0), dir=None, size=float(len(idx)), size_unit="vertices",
                area=_tri_area(g, idx))


def _tag_point(g, i):
    i = int(i)
    return dict(kind="point", bone=g.bone, vertices=np.array([i]), pos=g.v[i].copy(), pos_b=g.vb[i].copy(),
                dir=g.n[i].copy(), dir_b=g.nb[i].copy(), size=1.0, size_unit="vertex")


def _tag_curve(g, idx):
    idx = np.asarray(idx, int)
    if len(idx) < 3:
        raise Missing("the curve holds %d vertices" % len(idx))
    P = g.v[idx]
    return dict(kind="curve", bone=g.bone, vertices=idx, pos=P.mean(0), pos_b=g.vb[idx].mean(0), dir=None,
                size=_polyline_length(P), size_unit="mm (length)")


def _argmax(idx, key, what):
    if not len(idx):
        raise Missing("no surface vertex for %s" % what)
    return int(idx[np.argmax(key[idx])])


# ----------------------------------------------------------------------------------- the measurements (RULES)
def _talus_build():
    return importlib.import_module("talus")


def _head_q(g, talus):
    """Each vertex's ellipsoid radius of the talar head (talus.HEAD_*: the build's head surface), and its outwards
    test: 1 on the head's surface."""
    C = np.asarray(talus.HEAD_C, float)
    AX = np.asarray(talus.HEAD_AX, float)
    R = np.asarray(talus.HEAD_R, float)
    d = (g.vb - C) @ AX / R
    q = np.sqrt((d ** 2).sum(1))
    outward = np.einsum("ij,ij->i", g.vb - C, g.nb) > 0
    return q, outward, AX


TROCHLEA_NORMAL = 0.8      # the trochlea is the flat top: its normal within about 37 degrees of up (the walls turn away)


def rule_talus_trochlea(g, done):
    up = g.nb[:, 1] > TROCHLEA_NORMAL
    talus = _talus_build()
    cand = up & (g.vb[:, 2] < talus.HEAD_C[2])                 # the body's upper surface, behind the head's centre
    return _tag_region(g, g.comp(cand))


def _trochlea_edge_arcs(g, done):
    """The trochlea's outline ordered round it, split at its front and back ends into its two long sides: the arc on
    the medial side (larger x) and the arc on the lateral side. Each arc is a curve from end to end."""
    tro = _need(done, "talus/trochlea")["vertices"]
    # the outline is ordered by its angle about its own centre, not walked along its edges: the mesh boundary has
    # branch points where a walk along it stops early (137 of 312 vertices on the template), and an arc cut from a
    # partial walk jumps 33 mm where it closes. The angle order is one closed ring with steps under 1 mm.
    loop = _loop(g.boundary(tro), g.vb)
    if len(loop) < 8:
        raise Missing("the trochlea's outline has %d vertices" % len(loop))
    z = g.vb[loop, 2]
    i0, i1 = int(np.argmin(z)), int(np.argmax(z))           # the back end and the front end of the outline
    n = len(loop)
    arc_a = [loop[(i0 + k) % n] for k in range(((i1 - i0) % n) + 1)]
    arc_b = [loop[(i1 + k) % n] for k in range(((i0 - i1) % n) + 1)]
    xa = g.vb[np.asarray(arc_a), 0].mean()
    xb = g.vb[np.asarray(arc_b), 0].mean()
    medial, lateral = (arc_a, arc_b) if xa > xb else (arc_b, arc_a)
    return np.asarray(medial, int), np.asarray(lateral, int)


def rule_talus_trochlea_medial_edge(g, done):
    med, _ = _trochlea_edge_arcs(g, done)
    return _tag_curve(g, med)


def rule_talus_trochlea_lateral_edge(g, done):
    _, lat = _trochlea_edge_arcs(g, done)
    return _tag_curve(g, lat)


def rule_talus_head(g, done):
    # the head's surface where it faces forward (the build fits the ellipsoid to the front 9 mm only: its back part
    # lies inside the trochlea, so only the forward-facing part is the head)
    talus = _talus_build()
    q, outward, AX = _head_q(g, talus)
    fwd = g.nb @ AX[:, 2]
    cand = (np.abs(q - 1.0) < 0.12) & outward & (fwd > 0.3)
    return _tag_region(g, g.comp(cand))


NECK_BAND_MM = 4.0         # the neck is the surface within this many mm either side of the seam between trochlea and head


def _neck_start(g, done):
    """The back edge of the neck band: NECK_BAND_MM behind the front of the trochlea. The malleolar facets stop here,
    so that they do not run forward over the neck (their forward reach is the neck's back edge)."""
    tro = _need(done, "talus/trochlea")["vertices"]
    return g.vb[tro, 2].max() - NECK_BAND_MM


def rule_talus_neck(g, done):
    # the neck is short in this bone: the trochlea's top and the head's back meet at one seam, and the neck is the
    # surface in a band either side of that seam that is neither trochlea nor head (its sides and under-surface)
    tro = _need(done, "talus/trochlea")["vertices"]
    hd = _need(done, "talus/head")["vertices"]
    z_seam_lo = _neck_start(g, done)
    z_seam_hi = g.vb[hd, 2].min() + NECK_BAND_MM
    m = np.zeros(len(g.v), bool)
    m[tro] = True
    m[hd] = True
    cand = (g.vb[:, 2] > z_seam_lo) & (g.vb[:, 2] < z_seam_hi) & ~m
    return _tag_region(g, g.comp(cand))


def rule_talus_lateral_process(g, done):
    raise Missing("no lateral process is named by Gray for the talus (see the table)")


POST_BIN_MM = 2.0          # the posterior surface is read in slices of this width along x
TUBERCLE_PROM_MM = 0.5     # a bump of the posterior profile stands this far above the dips either side of it
TUBERCLE_SEP_MM = 4.0      # two tubercles lie at least this far apart along x


def _posterior_bumps(g):
    """The bumps of the talus's posterior surface, read as a profile along x: in each slice the most posterior
    vertex (its z is least), and the peaks of the protrusion -z that stand TUBERCLE_PROM_MM above their neighbours.
    Returns [(vertex index, x)] of the peaks, most protruding first."""
    from scipy.signal import find_peaks
    post = np.flatnonzero(g.nb[:, 2] < -0.3)
    if not len(post):
        return []
    x = g.vb[post, 0]
    edges = np.arange(np.floor(x.min()), x.max() + POST_BIN_MM, POST_BIN_MM)
    rows = []
    for lo in edges[:-1]:
        sel = post[(x >= lo) & (x < lo + POST_BIN_MM)]
        if len(sel):
            i = sel[np.argmin(g.vb[sel, 2])]
            rows.append((i, g.vb[i, 0], -g.vb[i, 2]))
    if len(rows) < 3:
        return []
    prot = np.asarray([r[2] for r in rows])
    peaks, _ = find_peaks(prot, prominence=TUBERCLE_PROM_MM)
    order = peaks[np.argsort(-prot[peaks])]
    return [(rows[k][0], rows[k][1]) for k in order]


def rule_talus_posterior_process(g, done):
    # the hindmost bump of the posterior surface (Gray's posterior process is the lateral tubercle; the plates draw it
    # as the hindmost point of the bone)
    bumps = _posterior_bumps(g)
    if not bumps:
        raise Missing("the template's posterior surface has no bump that stands out")
    return _tag_point(g, bumps[0][0])


def rule_talus_medial_tubercle(g, done):
    bumps = _posterior_bumps(g)
    first = bumps[0][1] if bumps else None
    rest = [b for b in bumps[1:] if first is not None and abs(b[1] - first) >= TUBERCLE_SEP_MM]
    if not rest:
        raise Missing("the template's posterior surface shows one bump (at x %.1f mm) and no second, smaller "
                      "tubercle: the tarsal solid does not make it" % (first if first is not None else np.nan))
    return _tag_point(g, rest[0][0])


def rule_talus_fhl_groove(g, done):
    lat = _need(done, "talus/posterior process")["vertices"][0]
    med = _need(done, "talus/medial tubercle of the posterior process")["vertices"][0]
    x_lo, x_hi = sorted([g.vb[lat, 0], g.vb[med, 0]])
    y_lo = min(g.vb[lat, 1], g.vb[med, 1]) - 4.0
    y_hi = max(g.vb[lat, 1], g.vb[med, 1]) + 4.0
    cand = (g.nb[:, 2] < -0.2) & (g.vb[:, 0] > x_lo) & (g.vb[:, 0] < x_hi) & \
           (g.vb[:, 1] > y_lo) & (g.vb[:, 1] < y_hi)
    idx = g.comp(cand)
    if len(idx) < 3:
        raise Missing("no groove between the two tubercles on the template's posterior surface")
    # the groove's floor is the most forward vertex in each slice of its length
    return _tag_curve(g, _bin_pick(idx, g.vb[idx, 1], -g.vb[idx, 2], CURVE_BIN_MM))


def rule_talus_sulcus_tali(g, done):
    # the sulcus runs between the posterior and the middle calcaneal facets, so it is searched for on the inferior
    # surface between their two extents along the bone
    post = _need(done, "talus/posterior calcaneal facet")["vertices"]
    mid = _need(done, "talus/middle calcaneal facet")["vertices"]
    z_lo = g.vb[post, 2].min()
    z_hi = g.vb[mid, 2].max()
    inf = (g.nb[:, 1] < -0.2) & (g.vb[:, 2] > z_lo) & (g.vb[:, 2] < z_hi)
    if not inf.any():
        raise Missing("no inferior surface between the two facets")
    thr = np.percentile(g.c[inf], GROOVE_PCTL)
    idx = g.comp(inf & (g.c > thr))
    if len(idx) < 3:
        raise Missing("no valley on the inferior surface")
    return _tag_curve(g, _bin_pick(idx, _proj(g.vb[idx]), g.c[idx], CURVE_BIN_MM))


def _proj(P):
    X = P - P.mean(0)
    return X @ np.linalg.svd(X, full_matrices=False)[2][0]


def _talus_contact(g, done, which):
    """The talus vertices that touch the calcaneus facet number `which` (0 posterior, 1 middle, 2 anterior): each talus
    vertex within the contact distance of the calcaneus's facet outlines is given to the facet of its nearest vertex;
    the largest piece of those given to this facet is the talar facet."""
    cal = done["__bones__"]["calcaneus"]
    facets = done["__calc_facets__"]
    pts = []
    owner = []
    for k, idx in enumerate(facets):
        pts.append(cal.v[idx])
        owner.append(np.full(len(idx), k))
    P = np.concatenate(pts)
    own = np.concatenate(owner)
    tree = cKDTree(P)
    d, j = tree.query(g.v, k=1)
    near = d < done["__contact_mm__"]
    mine = near & (own[j] == which)
    return g.comp(mine) if mine.any() else np.array([], int)


def rule_talus_facet_posterior(g, done):
    return _tag_region(g, _talus_contact(g, done, 0))


def rule_talus_facet_middle(g, done):
    return _tag_region(g, _talus_contact(g, done, 1))


def rule_talus_facet_anterior(g, done):
    return _tag_region(g, _talus_contact(g, done, 2))


def rule_talus_malleolar_medial(g, done):
    # the medial side of the body (normal pointing medially, upper half), behind the neck band: the facet does not
    # reach forward over the head and the neck
    cand = (g.nb[:, 0] > CONVEX_NORMAL) & (g.vb[:, 1] > np.median(g.vb[:, 1])) & (g.vb[:, 2] < _neck_start(g, done))
    return _tag_region(g, g.comp(cand))


def rule_talus_malleolar_lateral(g, done):
    cand = (g.nb[:, 0] < -CONVEX_NORMAL) & (g.vb[:, 1] > np.median(g.vb[:, 1])) & (g.vb[:, 2] < _neck_start(g, done))
    return _tag_region(g, g.comp(cand))


def rule_talus_navicular_surface(g, done):
    # the navicular surface is the part of the talus that touches the template's navicular (CONSENSUS 3.3: a joint
    # surface is tagged by contact with its partner bone, as the talar facets are)
    cand = _contact_mask(g.v, _partner(done, "navicular"), done["__pair_mm__"]["talus_nav"])
    return _tag_region(g, g.comp(cand))


# calcaneus ------------------------------------------------------------------------------------------
def rule_calc_tuberosity(g, done):
    cand = (g.nb[:, 1] < -0.4) & (g.vb[:, 2] < g.zlo + 0.35 * g.length)
    return _tag_region(g, g.comp(cand))


def rule_calc_medial_process(g, done):
    t = _need(done, "calcaneus/tuberosity")["vertices"]
    return _tag_point(g, _argmax(t, g.vb[:, 0], "the medial process"))


def rule_calc_lateral_process(g, done):
    t = _need(done, "calcaneus/tuberosity")["vertices"]
    return _tag_point(g, t[np.argmin(g.vb[t, 0])])


def rule_calc_sustentaculum(g, done):
    # the sustentaculum carries the middle talar facet (the build's second outline): its tip lies under that facet
    mid = _calc_facet(g, done, 1)["vertices"]
    z_lo, z_hi = g.vb[mid, 2].min(), g.vb[mid, 2].max()
    cand = np.flatnonzero((g.vb[:, 2] >= z_lo) & (g.vb[:, 2] <= z_hi))
    return _tag_point(g, _argmax(cand, g.vb[:, 0], "the sustentaculum"))


def rule_calc_fhl_groove(g, done):
    s = _need(done, "calcaneus/sustentaculum tali")
    p = s["vertices"][0]
    cand = (g.nb[:, 0] > 0.3) & (g.vb[:, 1] < g.vb[p, 1]) & (np.abs(g.vb[:, 2] - g.vb[p, 2]) < 10.0)
    idx = g.comp(cand & (g.c > np.percentile(g.c[cand], GROOVE_PCTL))) if cand.any() else np.array([], int)
    if len(idx) < 3:
        raise Missing("no groove under the sustentaculum on the template's medial surface")
    return _tag_curve(g, _bin_pick(idx, _proj(g.vb[idx]), g.c[idx], CURVE_BIN_MM))


def rule_calc_peroneal_trochlea(g, done):
    cand = np.flatnonzero((g.nb[:, 0] < -0.3) & (g.vb[:, 2] > g.zlo + 0.1 * g.length) &
                          (g.vb[:, 2] < g.zlo + 0.5 * g.length))
    return _tag_point(g, _argmax(cand, -g.vb[:, 0], "the peroneal trochlea"))


def rule_calc_sulcus(g, done):
    # the sulcus calcanei: the build's own line (foot.CALC_SULCUS, in this bone's frame); on the template the vertex
    # of the upper surface nearest each point of the line, the highest of those
    import foot
    up = np.flatnonzero(g.nb[:, 1] > 0.3)
    tree = cKDTree(g.vb[up][:, [0, 2]])
    out = []
    for x, z in foot.CALC_SULCUS:
        near = tree.query_ball_point([x, z], 2.0)
        if not near:
            raise Missing("no upper-surface vertex within 2 mm of the sulcus line at (%.1f, %.1f)" % (x, z))
        cand = up[near]
        out.append(int(cand[np.argmax(g.vb[cand, 1])]))
    out = np.asarray(out, int)
    return _tag_curve(g, out)


def _calc_facet(g, done, k):
    import foot
    up = g.nb[:, 1] > 0.3
    inside = _inside(g.vb[:, 0], g.vb[:, 2], foot.CALC_FACETS[k])
    # the talar facet is where the calcaneus touches the talus of the template (contact, as the talus's facets are)
    cand = up & inside & _contact_mask(g.v, _partner(done, "talus"), done["__pair_mm__"]["talus_calc"])
    if not cand.any():
        raise Missing("the build's facet outline %d lies on no upper-surface vertex" % k)
    return _tag_region(g, g.comp(cand))


def rule_calc_facet_posterior(g, done):
    return _calc_facet(g, done, 0)


def rule_calc_facet_middle(g, done):
    return _calc_facet(g, done, 1)


def rule_calc_facet_anterior(g, done):
    return _calc_facet(g, done, 2)


def rule_calc_cuboid_surface(g, done):
    # the cuboid surface is the part of the calcaneus that touches the template's cuboid (contact, not a forward normal)
    cand = _contact_mask(g.v, _partner(done, "cuboid"), done["__pair_mm__"]["calc_cub"])
    return _tag_region(g, g.comp(cand))


def rule_calc_anterior_tubercle(g, done):
    cand = np.flatnonzero((g.nb[:, 1] < -0.3) & (g.vb[:, 2] > g.zlo + (1 - ANTERIOR_SHARE) * g.length))
    return _tag_point(g, _argmax(cand, -g.vb[:, 1], "the anterior tubercle"))


def rule_talus_neck_upper_medial(g, done):
    # the neck's upper and medial faces: the neck surface whose normal turns up and towards the medial side (+x in the
    # talus's frame, where the medial trochlear edge lies). Gray puts this part on the neck, so it may share the neck's
    # vertices.
    neck = _need(done, "talus/neck")["vertices"]
    m = _mask_of(g, neck)
    return _tag_region(g, g.comp(m & (g.nb[:, 1] > 0.5) & (g.nb[:, 0] > 0.3)))


def rule_calc_posterior_surface(g, done):
    # the posterior surface: the calcaneus's surface facing back (-z in its frame, where the tuberosity lies), less the
    # vertices the tuberosity holds (earlier in the table; a claimed vertex goes to the earlier tag, see _release)
    tub = _need(done, "calcaneus/tuberosity")["vertices"]
    return _tag_region(g, g.comp((g.nb[:, 2] < -0.5) & ~_mask_of(g, tub)))


def _earlier_claims(key, n, found):
    """The vertices (of n) that earlier features of the same bone hold, where Gray allows no shared part with this one
    (_overlap_reason is None): the vertices tags() gives to the earlier feature (_release). found: {key: vertices}."""
    feat = _FEAT[key]
    m = np.zeros(n, bool)
    for other, vs in found.items():
        if other != key and other.split("/")[0] == key.split("/")[0] and other in _FEAT and \
                _overlap_reason(feat, _FEAT[other]) is None:
            m[np.asarray(vs, int)] = True
    return m


def rule_calc_lateral_surface(g, done):
    # the lateral surface: the calcaneus's surface facing out (-x in its frame). The earlier tags it may not share are
    # taken out, as _release does; the lateral surface keeps its largest piece.
    found = {k: t["vertices"] for k, t in done.items() if isinstance(t, dict) and "vertices" in t and "/" in k}
    return _tag_region(g, g.comp((g.nb[:, 0] < -0.5) & ~_earlier_claims("calcaneus/lateral surface", len(g.v), found)))


def rule_talus_posterior_surface(g, done):
    # the posterior surface of the body: facing back (-z in the talus's frame, where the neck is +z), low on the body,
    # less the vertices the earlier posterior tags hold (the FHL groove and the posterior process, _release)
    found = {k: t["vertices"] for k, t in done.items() if isinstance(t, dict) and "vertices" in t and "/" in k}
    back = (g.nb[:, 2] < -0.5) & (g.vb[:, 2] < g.zlo + 0.3 * g.length)
    return _tag_region(g, g.comp(back & ~_earlier_claims("talus/posterior surface", len(g.v), found)))


def rule_talus_medial_depression(g, done):
    # the rough depression of the medial surface: medial-facing, in the lower half of the body, behind the neck band
    # (the malleolar facet is the upper part of the same surface)
    cand = (g.nb[:, 0] > 0.3) & (g.vb[:, 1] < np.median(g.vb[:, 1])) & (g.vb[:, 2] < _neck_start(g, done))
    return _tag_region(g, g.comp(cand))


def rule_calc_medial_surface(g, done):
    # the medial surface: facing in (+x in the calcaneus's frame); the earlier tags it may not share are taken out
    found = {k: t["vertices"] for k, t in done.items() if isinstance(t, dict) and "vertices" in t and "/" in k}
    return _tag_region(g, g.comp((g.nb[:, 0] > 0.5) & ~_earlier_claims("calcaneus/medial surface", len(g.v), found)))


_FEAT = {feature_key(f): f for f in FEATURES}     # the table by key (the claims rules read it)
RULES = {name[len("rule_"):]: fn for name, fn in list(globals().items()) if name.startswith("rule_")}


def _calc_polygon_facets(bones):
    """The three talar facet outlines of the calcaneus as the build draws them (foot.CALC_FACETS), each as the
    calcaneus's upper-surface vertices inside it: the lists that the talar facets of the talus touch."""
    import foot
    g = bones["calcaneus"]
    up = g.nb[:, 1] > 0.3
    out = []
    for poly in foot.CALC_FACETS:
        out.append(g.comp(up & _inside(g.vb[:, 0], g.vb[:, 2], poly)))
    return out


def _contact_mm(bones):
    """The contact distance for the talar facets: the talus's vertices closer than this to the calcaneus's facet
    outline touch it. Set from the template: the median gap between the talus's nearest vertices and the calcaneus
    surface (the two bones are one solid cut in the tarsus build, so the gap is small)."""
    return _pair_mm(bones["talus"].v, bones["calcaneus"].v)


def _pair_mm(va, vb):
    """The contact distance of two touching bones (mm): 1.5 times the least gap between them, read as the 1st
    percentile of the gap from va's vertices to vb's, at least 1 mm. The 1st percentile, not the 5th: a bone touches its
    partner over a small part of its surface (the calcaneus meets the cuboid over about 700 of its vertices), so a
    percentile over all of the bone's vertices reads the far side of the bone as the gap. The template's touching
    pairs have a least gap of about 0.9 mm."""
    d, _ = cKDTree(vb).query(va, k=1)
    return float(max(1.0, np.percentile(d, 1) * 1.5))


def _contact_mask(v, partner, mm):
    """The vertices v (group frame) that lie within mm of the partner's vertices (group frame)."""
    d, _ = cKDTree(partner).query(v, k=1)
    return d < mm


def _pair_table(meshes):
    """The contact distance of each touching pair of the group's bones (empty for a pair a group does not have)."""
    pairs = {"talus_calc": ("talus", "calcaneus"), "talus_nav": ("talus", "navicular"),
             "calc_cub": ("calcaneus", "cuboid")}
    return {k: _pair_mm(meshes[a][0], meshes[b][0]) for k, (a, b) in pairs.items() if a in meshes and b in meshes}


def _partner(done, bone):
    """The fine-mesh vertices (group frame) of a partner bone of the template; Missing when the group has none."""
    m = done.get("__meshes__", {})
    if bone not in m:
        raise Missing("the template has no %r to touch" % bone)
    return m[bone][0]


# ------------------------------------------------------------------------------------------------- the tags
def _bones(code, meshes):
    out = {}
    for b in sorted({f["bone"] for f in FEATURES}):
        if b not in meshes:
            continue
        v, f = meshes[b]
        out[b] = _Bone(b, v, f)
    return out


def _release(g, tag, feat, claimed, feats):
    """Takes out of a tag the vertices an earlier tag of the same bone already holds, unless Gray's relations allow the
    two parts to share them (_overlap_reason: the same part, or one lies on the other). The later tag gives way: a
    region or curve is rebuilt without them (a region keeps its largest piece), a point cannot give way and is
    missing. tag['released'] counts what was given away, by the tag it went to."""
    V = np.asarray(tag["vertices"], int)
    hit = np.zeros(len(V), bool)
    released = {}
    for i, v in enumerate(V):
        for other in claimed.get(int(v), ()):
            if _overlap_reason(feat, feats[other]) is None:
                hit[i] = True
                released[other] = released.get(other, 0) + 1
                break
    if not hit.any():
        tag["released"] = {}
        return tag
    keep = V[~hit]
    if tag["kind"] == "point":
        raise Missing("its vertex is held by %s" % ", ".join(sorted(released)))
    if tag["kind"] == "region":
        m = np.zeros(len(g.v), bool)
        m[keep] = True
        keep = g.comp(m)
        if len(keep) < 3:
            raise Missing("after giving way to %s it holds %d vertices" % (", ".join(sorted(released)), len(keep)))
        new = _tag_region(g, keep)
    else:
        if len(keep) < 3:
            raise Missing("after giving way to %s it holds %d vertices" % (", ".join(sorted(released)), len(keep)))
        new = _tag_curve(g, keep)
    new["released"] = released
    return new


def tags(code, fields, meshes):
    """The tag of every feature on the template: {feature key: tag dict}. A feature the template does not show has
    a tag {'missing': reason}. meshes: {bone: (v, f)} the fine meshes (avg_frame.fine_mesh), in the group's frame.
    No source is read here. Tags are taken in FEATURES order; a tag gives up the vertices of earlier tags of its bone
    that its Gray relation does not allow it to share (_release), so that two different parts never share a vertex
    unless the exception allows it."""
    avg_frame.group(code)  # raises for an unknown group
    bones = _bones(code, meshes)
    out = {}
    done = {"__bones__": bones}   # the tags found so far, by key; the rules read the ones they build on
    done["__calc_facets__"] = _calc_polygon_facets(bones) if "calcaneus" in bones else []
    done["__contact_mm__"] = _contact_mm(bones) if {"talus", "calcaneus"} <= set(bones) else 1.0
    done["__meshes__"] = meshes
    done["__pair_mm__"] = _pair_table(meshes)
    feats = {feature_key(f): f for f in FEATURES}
    claimed = {b: {} for b in bones}   # bone -> {vertex: [keys of the tags that hold it]}
    for feat in FEATURES:
        key = feature_key(feat)
        if feat["gray"] is None:
            out[key] = {"missing": feat["gray_missing"], "bone": feat["bone"], "kind": feat["kind"]}
            continue
        g = bones.get(feat["bone"])
        if g is None:
            out[key] = {"missing": "bone %r is not in the template" % feat["bone"], "bone": feat["bone"],
                        "kind": feat["kind"]}
            continue
        try:
            tag = RULES[feat["rule"]](g, done) if feat["rule"] in RULES else None
            if tag is None:
                raise Missing("no measurement named %r" % feat["rule"])
            tag = _release(g, tag, feat, claimed[feat["bone"]], feats)
        except Missing as e:
            tag = {"missing": str(e), "bone": feat["bone"], "kind": feat["kind"]}
        if "missing" not in tag and tag["kind"] != feat["kind"]:
            raise AssertionError("%s: the measurement gives a %s, the table says %s" % (key, tag["kind"], feat["kind"]))
        out[key] = tag
        done[key] = tag
        if "missing" not in tag:
            for v in tag["vertices"]:
                claimed[feat["bone"]].setdefault(int(v), []).append(key)
    return out


def feature_masks(code, fields, meshes):
    """{feature key: (bone, boolean mask over that bone's fine-mesh vertices)}: the vertices within
    FEATURE_NEAR_STEPS grid steps of the feature's tag (a region's own vertices are inside its mask). Features the
    template does not show have no mask."""
    row = avg_frame.group(code)
    r = avg_frame.FEATURE_NEAR_STEPS * float(row["h"])
    tg = tags(code, fields, meshes)
    out = {}
    for key, tag in tg.items():
        if "missing" in tag:
            continue
        bone = tag["bone"]
        v = np.asarray(meshes[bone][0], float)
        tree = cKDTree(v[tag["vertices"]])
        d, _ = tree.query(v, k=1, distance_upper_bound=r)
        m = np.isfinite(d)
        out[key] = (bone, m)
    return out


# -------------------------------------------------------------------------------------------- the printouts
def _gray_fields(feat):
    if feat["gray"] is None:
        return None, None, None, None
    p = gray_part(*feat["gray"])
    return feat["gray"][0], p["name"], p["page"], p["kind"]


def _nearest_same_kind(tg):
    """For each feature key: the distance from its tag's centre to the nearest other feature of the same kind, on the
    same bone (what a search over that bone's surface meets) and over the whole template (group frame). A
    talus facet and the calcaneus facet it touches are close across the template, so the two are printed apart."""
    out = {}
    keys = [k for k, t in tg.items() if "missing" not in t]
    for k in keys:
        same_bone, any_bone = None, None
        for j in keys:
            if j == k or tg[j]["kind"] != tg[k]["kind"]:
                continue
            d = float(np.linalg.norm(tg[j]["pos"] - tg[k]["pos"]))
            any_bone = d if any_bone is None else min(any_bone, d)
            if tg[j]["bone"] == tg[k]["bone"]:
                same_bone = d if same_bone is None else min(same_bone, d)
        out[k] = (same_bone, any_bone)
    return out


def print_table(code="tar", fields=None, meshes=None, log=print):
    """--table: every feature, its Gray entry, part, page and kind, its tag rule, the section 4.3 parameter, the least
    resolvable scale and the search window beside the distance to its nearest neighbour of the same kind."""
    if fields is None:
        fields = avg_frame.template(code, log=lambda *a: None)
    if meshes is None:
        meshes = {b: avg_frame.fine_mesh(fields[b]) for b in avg_frame.group(code)["bones"]}
    tg = tags(code, fields, meshes)
    nn = _nearest_same_kind(tg)
    W = template_windows(code, fields, meshes, tg)      # the windows the detectors use, not a second computation
    least = 3.0 * avg_frame.FEATURE_SPACING * avg_frame.spacing_mm(code)
    log("# feature table, group %s: %d features; least resolvable scale %.2f mm (3 x the sampling inside a mask)"
        % (code, len(FEATURES), least))
    n_found = 0
    for feat in FEATURES:
        key = feature_key(feat)
        ent, part, page, gkind = _gray_fields(feat)
        head = "%-24s %-40s %-7s" % (feat["bone"], feat["name"], feat["kind"])
        if feat["gray"] is None:
            log("MISSING %s  reason: %s" % (head, feat["gray_missing"]))
            continue
        tag = tg[key]
        if "missing" in tag:
            log("MISSING %s  gray %s / %r page %d  reason: %s" % (head, ent, part, page, tag["missing"]))
            continue
        n_found += 1
        d_bone, d_any = nn[key]
        win = W[key]["r"]
        log("%s  gray %s / %r (page %d, Gray kind %s)" % (head, ent, part, page, gkind))
        log("      rule %-26s param %-24s least %.2f mm  window %.2f mm  nearest same kind: same bone %s, template %s"
            % (feat["rule"], feat["param"], least, win,
               ("%.2f mm" % d_bone) if d_bone is not None else "none",
               ("%.2f mm" % d_any) if d_any is not None else "none"))
    log("# found %d of %d features; MISSING %d" % (n_found, len(FEATURES), len(FEATURES) - n_found))
    return tg


def print_tags(code="tar", fields=None, meshes=None, outdir=None, log=print):
    """--tags: per feature, bone, kind, tag size and its position in the bone's own frame (0.1 mm), then six pictures."""
    if fields is None:
        fields = avg_frame.template(code, log=lambda *a: None)
    if meshes is None:
        meshes = {b: avg_frame.fine_mesh(fields[b]) for b in avg_frame.group(code)["bones"]}
    tg = tags(code, fields, meshes)
    for feat in FEATURES:
        key = feature_key(feat)
        tag = tg[key]
        if "missing" in tag:
            log("MISSING %-40s %-9s reason: %s" % (key, feat["kind"], tag["missing"]))
            continue
        p = tag["pos_b"]
        if tag["kind"] == "curve":
            size = "%.1f mm long" % tag["size"]
        elif tag["kind"] == "region":
            size = "%d vertices" % int(tag["size"])
        else:
            size = "1 vertex"
        log("%-40s %-9s size %s  at bone frame (%.1f, %.1f, %.1f) mm" % (key, tag["kind"], size, p[0], p[1], p[2]))
    outdir = outdir or os.path.join(avg_frame.out_dir(), "features")
    os.makedirs(outdir, exist_ok=True)
    paths = write_pictures(tg, meshes, outdir, log=log)
    for p in paths:
        log("picture %s" % p)
    return tg, paths


def _on_chain(part_name, entry):
    """The Gray parts a part lies on, by its 'on' field, followed up the table (a part lies on its own 'on' part)."""
    parts = {p["name"]: p for p in gray_table()[entry]["parts"]}
    out, cur = set(), part_name
    while cur in parts and parts[cur].get("on") and parts[cur]["on"] not in out and len(out) < 10:
        cur = parts[cur]["on"]
        out.add(cur)
    return out


def _overlap_reason(fa, fb):
    """Why two features' masks may share vertices: Gray's 'on' says one part lies on the other, or they are one part.
    None when neither holds (the overlap is then printed as unexplained)."""
    if fa["gray"] is None or fb["gray"] is None:
        return None
    ea, pa = fa["gray"]
    eb, pb = fb["gray"]
    if ea != eb:
        return None
    if pa == pb:
        return "the same Gray part (%r)" % pa
    if pb in _on_chain(pa, ea):
        return "Gray: %r lies on %r" % (pa, pb)
    if pa in _on_chain(pb, eb):
        return "Gray: %r lies on %r" % (pb, pa)
    return None


def print_masks(code="tar", fields=None, meshes=None, log=print):
    """--masks: the sample points with the feature masks (avg_frame.sample_points, called with no masks argument so
    that it imports this module's feature_masks itself), the count inside and outside the masks per bone, the median
    nearest-neighbour spacing inside and outside, and every overlap of two masks of one bone with its reason."""
    from scipy.spatial import cKDTree as _KD
    if fields is None:
        fields = avg_frame.template(code, log=lambda *a: None)
    if meshes is None:
        meshes = {b: avg_frame.fine_mesh(fields[b]) for b in avg_frame.group(code)["bones"]}
    pts = avg_frame.sample_points(code, fields, log=log)
    masks = feature_masks(code, fields, meshes)
    names = {k: i for i, k in enumerate(masks)}
    bone_of = pts["bone"]
    for k, b in enumerate(avg_frame.group(code)["bones"]):
        sel = np.flatnonzero(bone_of == k)
        P = pts["p"][sel]
        inside_mask = np.zeros(len(sel), bool)
        for key, idx in pts["tags"].items():
            if key in masks and masks[key][0] == b:
                pos = np.searchsorted(sel, idx)
                ok = (pos < len(sel))
                ok[ok] = sel[pos[ok]] == idx[ok]
                inside_mask[pos[ok]] = True
        n_in, n_out = int(inside_mask.sum()), int((~inside_mask).sum())
        if len(P) > 1:
            d, _ = _KD(P).query(P, k=2)
            nn = d[:, 1]
            med_in = float(np.median(nn[inside_mask])) if n_in else float("nan")
            med_out = float(np.median(nn[~inside_mask])) if n_out else float("nan")
        else:
            med_in = med_out = float("nan")
        log("mask sample %-22s inside %6d (median nearest spacing %.2f mm)  outside %6d (%.2f mm)"
            % (b, n_in, med_in, n_out, med_out))
    feats = {feature_key(f): f for f in FEATURES}
    # the tags first (DISJOINT): every pair of tags of one bone that share vertices, with the exception that allows it
    tg = tags(code, fields, meshes)
    tkeys = [k for k, t in tg.items() if "missing" not in t]
    for k in tkeys:
        if tg[k].get("released"):
            for other, n in sorted(tg[k]["released"].items()):
                log("released %s  gave %d vertices to %s (not allowed to share)" % (k, n, other))
    n_pairs, n_bad = 0, 0
    for i, a in enumerate(tkeys):
        for b in tkeys[i + 1:]:
            if tg[a]["bone"] != tg[b]["bone"]:
                continue
            both = int(len(np.intersect1d(tg[a]["vertices"], tg[b]["vertices"])))
            if not both:
                continue
            reason = _overlap_reason(feats[a], feats[b])
            if reason is None:
                n_bad += 1
                reason = "NOT ALLOWED"
            n_pairs += 1
            log("tag share %s  x  %s : %d vertices  (%s)" % (a, b, both, reason))
    if n_bad:
        log("tags of different parts: %d pairs share vertices without an exception (DISJOINT FAILS)" % n_bad)
    elif n_pairs:
        log("tags of different parts: 0 shared vertices without an exception (%d pairs shared, all allowed above)"
            % n_pairs)
    else:
        log("tags of different parts: 0 shared vertices")
    keys = list(masks)
    n_over = 0
    for i in range(len(keys)):
        for j in range(i + 1, len(keys)):
            a, b = keys[i], keys[j]
            if masks[a][0] != masks[b][0]:
                continue
            both = int((masks[a][1] & masks[b][1]).sum())
            if not both:
                continue
            n_over += 1
            reason = _overlap_reason(feats[a], feats[b]) or \
                "shared border: the two masks meet along a border (no Gray 'on' relation)"
            log("overlap %s  x  %s : %d vertices  (%s)" % (a, b, both, reason))
    log("masks: %d features with a mask; %d overlapping pairs" % (len(keys), n_over))
    return pts, masks


def check_spacing(code="tar", fields=None, meshes=None, log=print):
    """--spacing (CONSENSUS 'Sample points'): the sample points from avg_frame.sample_points with these masks. Inside
    the masks every fine-mesh vertex lies within FEATURE_SPACING x the spacing (x1.01) of a point, and no two inside
    points lie closer than that (x0.99); outside the masks the same with the group's spacing. The median nearest-point
    distance is printed and is not the test. Returns (ok, numbers)."""
    from scipy.spatial import cKDTree as _KD
    if fields is None:
        fields = avg_frame.template(code, log=lambda *a: None)
    if meshes is None:
        meshes = {b: avg_frame.fine_mesh(fields[b]) for b in avg_frame.group(code)["bones"]}
    masks = feature_masks(code, fields, meshes)
    pts = avg_frame.sample_points(code, fields, masks=masks, meshes=meshes, log=lambda *a: None)
    sp0 = avg_frame.spacing_mm(code)
    r_in, r_out = avg_frame.FEATURE_SPACING * sp0, sp0
    ok = True
    numbers = {}
    for k, b in enumerate(avg_frame.group(code)["bones"]):
        v = np.asarray(meshes[b][0], float)
        inside_v = np.zeros(len(v), bool)
        for key, (bb, m) in masks.items():
            if bb == b:
                inside_v |= m
        sel = np.flatnonzero(pts["bone"] == k)
        P = pts["p"][sel]
        if not len(P):
            continue
        # each sample point is a fine-mesh vertex: its index is the vertex at distance zero
        _, vi = _KD(v).query(P, k=1)
        inside_p = inside_v[vi]
        # every fine-mesh vertex within its own radius of some sample point
        d_v, _ = _KD(P).query(v, k=1)
        cov_in = float(d_v[inside_v].max()) if inside_v.any() else 0.0
        cov_out = float(d_v[~inside_v].max()) if (~inside_v).any() else 0.0
        # no two points of one zone closer than its radius
        def _min_sep(Q):
            if len(Q) < 2:
                return float("inf")
            dd, _ = _KD(Q).query(Q, k=2)
            return float(dd[:, 1].min())
        sep_in = _min_sep(P[inside_p])
        sep_out = _min_sep(P[~inside_p])
        dd, _ = _KD(P).query(P, k=2)
        med = float(np.median(dd[:, 1]))
        pass_in = cov_in <= r_in * 1.01 and sep_in >= r_in * 0.99
        pass_out = cov_out <= r_out * 1.01 and sep_out >= r_out * 0.99
        ok = ok and pass_in and pass_out
        numbers[b] = dict(inside_max_cover=cov_in, inside_min_sep=sep_in, outside_max_cover=cov_out,
                          outside_min_sep=sep_out, median_nn=med, n_points=int(len(P)),
                          n_inside=int(inside_p.sum()))
        log("SPACING %-10s inside: max cover %.3f mm (limit %.3f), min separation %.3f mm (limit %.3f), points %d "
            "(%d inside): %s" % (b, cov_in, r_in * 1.01, sep_in, r_in * 0.99, len(P), int(inside_p.sum()),
                                 "PASS" if pass_in else "FAIL"))
        log("SPACING %-10s outside: max cover %.3f mm (limit %.3f), min separation %.3f mm (limit %.3f): %s"
            % (b, cov_out, r_out * 1.01, sep_out, r_out * 0.99, "PASS" if pass_out else "FAIL"))
        log("SPACING %-10s median nearest-point distance %.3f mm (printed, not the test)" % (b, med))
    log("SPACING overall: %s" % ("PASS" if ok else "FAIL"))
    return ok, numbers


# the views: three sides of each bone that show its features (each is a view of the bone in its own frame)
PICTURE_VIEWS = {"talus": [("top", (0, 1, 0)), ("medial", (1, 0, 0)), ("back", (0, 0, -1))],
                 "calcaneus": [("medial", (1, 0, 0)), ("lateral", (-1, 0, 0)), ("below", (0, -1, 0))]}
def _distinct_colours(n):
    """n colours that differ from one another (golden-ratio steps round the hue wheel, two saturations, two values):
    each tag of one picture gets its own, so no two tags in a picture share a colour."""
    import colorsys
    out = []
    for i in range(n):
        h = (i * 0.6180339887498949) % 1.0
        s = 0.75 if i % 2 == 0 else 0.95
        v = 0.95 if i % 3 else 0.75
        r, g, b = colorsys.hsv_to_rgb(h, s, v)
        out.append((int(round(255 * r)), int(round(255 * g)), int(round(255 * b))))
    if len(set(out)) != n:
        raise AssertionError("the palette has repeated colours")
    return out


PALETTE = _distinct_colours(24)     # a picture shows at most 13 tags of one bone (talus: 13 found)


def _icosphere(radius, centre, colour):
    t = (1 + 5 ** 0.5) / 2
    V = np.array([(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
                  (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)], float)
    V /= np.linalg.norm(V, axis=1, keepdims=True)
    F = np.array([(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
                  (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5),
                  (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)])
    return V * radius + centre, F, colour


def write_pictures(tg, meshes, outdir, log=print):
    """Six pictures (each bone from three sides, its tags marked: points as spheres, curves as beads, region loops as
    beads), written to outdir through view.py; the colour legend is printed beside each picture."""
    import view
    from PIL import Image
    paths = []
    names = [feature_key(f) for f in FEATURES if "missing" not in tg[feature_key(f)]]
    for bone, views in PICTURE_VIEWS.items():
        # every tag shown in this picture gets its own colour (the tags of this bone, in table order)
        own = [k for k in names if tg[k]["bone"] == bone]
        if len(own) > len(PALETTE):
            raise ValueError("%s shows %d tags, more colours than the palette holds" % (bone, len(own)))
        colour = {k: PALETTE[i] for i, k in enumerate(own)}
        v, f = meshes[bone]
        g = _Bone(bone, v, f)
        bmeshes = [(g.vb, g.f, view.BONE)]
        marks = []
        for k in names:
            t = tg[k]
            if t["bone"] != bone:
                continue
            if t["kind"] == "point":
                pts = [t["pos_b"]]
            elif t["kind"] == "curve":
                pts = g.vb[t["vertices"]]
            else:
                pts = g.vb[t["loop"]] if len(t["loop"]) else g.vb[t["vertices"][:0]]
            step = max(1, len(pts) // 60) if t["kind"] != "point" else 1
            for p in pts[::step]:
                marks.append((p, colour[k], k))
        sph = [_icosphere(0.9, p, c) for p, c, _ in marks]
        mm = bmeshes + [(s[0], s[1], s[2]) for s in sph]
        legend = " ".join("%s=%s" % (k.split("/", 1)[1], "#%02x%02x%02x" % colour[k]) for k in names if tg[k]["bone"] == bone)
        for vname, eye in views:
            im = view.picture(mm, eye, size=520)
            path = os.path.join(outdir, "%s_%s.jpg" % (bone, vname))
            im.convert("RGB").save(path, quality=85)
            paths.append(path)
            log("  picture %s/%s: %s" % (bone, vname, legend))
    return paths


# =============================================================================== the second half (CONSENSUS 3.3, 4.3)
# Each found feature has one detector. A detector takes one bone's surface (its group-frame vertices and faces), the
# bone's frame (R, t), a window (centre and radius in the bone's frame, from the template's search window) and the
# surfaces of the partners it touches. It measures the feature on that surface and returns a hit. It never reads the
# template's stored tag: the template enters only through the window and, for a curve, through the curve's shape,
# which the dynamic programme follows (3.3). The kind decides the measure: a point is the extremum of a directional
# height; a curve is a ridge or valley line of the principal curvatures, matched along the template curve by dynamic
# programming; a region is the patch that a closed curvature edge bounds, seeded in its window.

DET_WIN_MAX = 6.0        # mm: the cap on a search radius (3.3)
CURVE_BAND_MM = 1.5      # a curve's candidates lie within this distance of the template curve
CURVE_STEP_MM = 1.5      # the template curve is sampled at this spacing for the dynamic programme
RIDGE_PCTL = 85.0        # a ridge or valley line is the most curved top share of its band
RING_MM = (2.5, 3.5)     # a point's prominence is measured against the ring of surface at this distance from its tip
SIDE_MM = 3.0            # a curve's height is measured to the surface this far to either side (a 6 mm strip)
SIDE_TOL_MM = 1.5        # a side is the surface vertex nearest the point sought, if within this distance
NMS_MM = 2.0             # two point candidates closer than this are one candidate
RATIO_MIN = 1.5          # the ratio test (3.3): the second-best costs at least this multiple of the best
PROM_FULL_MM = 1.0       # a point's prominence of this many mm gives confidence 1
RESIDUAL_RADIUS_MM = 3.0 # a residual edit falls off to nothing over this distance from its tag (4.3)
CURVE_FULL_MM = 0.5      # a crest or groove standing this far out of its strip gives a curve confidence of 1 (see CONF)
RIGID_DEG, RIGID_SHIFT = 5.0, (1.0, 2.0, 2.0)   # the known rigid motion of the detector test: 5 degrees, 3 mm


class Hit(dict):
    """A detector's result: found, the vertices (bone's own indices), the group and bone positions, a confidence in
    [0, 1], the measured parameter and its name. A feature not found has found False and a reason."""


def _missing_hit(key, kind, bone, reason):
    return Hit(found=False, key=key, kind=kind, bone=bone, reason=reason, conf=0.0, param=float("nan"),
               param_name="", vertices=np.array([], int), pos=np.full(3, np.nan), pos_b=np.full(3, np.nan))


def _need_hit(H, key):
    h = H.get(key)
    if h is None or not h.get("found"):
        raise Missing("it rests on %r, which this surface does not show" % key)
    return h


def _mask_of(S, idx):
    m = np.zeros(len(S.v), bool)
    m[np.asarray(idx, int)] = True
    return m


def _unit(x):
    x = np.asarray(x, float)
    return x / np.linalg.norm(x)


def _tree(S):
    """The bone's vertices in its own frame, in a k-d tree (made once per surface)."""
    if getattr(S, "_tree", None) is None:
        S._tree = cKDTree(S.vb)
    return S._tree


def principal(S):
    """Principal curvatures of a bone's surface, per vertex (k1 >= k2): a least-squares shape operator in each vertex's
    tangent plane, fitted to the normal's change across each mesh edge. Outward normals: a convex surface is positive."""
    if getattr(S, "k1", None) is not None:
        return S.k1, S.k2
    n = S.n
    helper = np.where(np.abs(n[:, :1]) < 0.9, np.array([[1.0, 0.0, 0.0]]), np.array([[0.0, 1.0, 0.0]]))
    e1 = np.cross(n, helper)
    e1 = e1 / (np.linalg.norm(e1, axis=1, keepdims=True) + 1e-12)
    e2 = np.cross(n, e1)
    C = S.A.tocoo()
    i, j = C.row, C.col
    d = S.v[j] - S.v[i]
    dn = n[j] - n[i]
    dt = np.stack([np.einsum("ij,ij->i", d, e1[i]), np.einsum("ij,ij->i", d, e2[i])], 1)
    nt = np.stack([np.einsum("ij,ij->i", dn, e1[i]), np.einsum("ij,ij->i", dn, e2[i])], 1)
    M = np.zeros((len(n), 2, 2))
    X = np.zeros((len(n), 2, 2))
    np.add.at(M, i, dt[:, :, None] * dt[:, None, :])
    np.add.at(X, i, nt[:, :, None] * dt[:, None, :])
    M += 1e-9 * np.eye(2)
    sop = X @ np.linalg.inv(M)              # the shape operator: normal change = sop . displacement
    sym = 0.5 * (sop + np.transpose(sop, (0, 2, 1)))
    ev = np.linalg.eigvalsh(sym)            # ascending
    S.k2, S.k1 = ev[:, 0], ev[:, 1]
    return S.k1, S.k2


def _resample(P, step):
    """A polyline P (k, 3) as points at this spacing along it, with their unit tangents."""
    P = np.asarray(P, float)
    s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    t = np.linspace(0.0, s[-1], max(2, int(np.floor(s[-1] / step)) + 1))
    Q = np.stack([np.interp(t, s, P[:, k]) for k in range(3)], 1)
    T = np.gradient(Q, axis=0)
    return Q, T / (np.linalg.norm(T, axis=1, keepdims=True) + 1e-12)


def _dp_path(VB, Q, T, cands, step, extra=None):
    """The dynamic programme of 3.3: one candidate per sample of the template curve, consecutive picks about `step`
    apart and moving along the curve. cands[j] are vertex indices near sample j (possibly none). extra (per vertex,
    optional) is a soft score added to each pick's cost (a curvature rank: small where the line is sharp). Returns
    (path, the share of samples with a pick), or (None, share) when fewer than two samples have candidates."""
    js = [j for j in range(len(Q)) if len(cands[j])]
    share = len(js) / float(len(Q))
    if len(js) < 2:
        return None, share
    unary = [(np.linalg.norm(VB[cands[j]] - Q[j], axis=1) / step) ** 2 +
             (extra[cands[j]] if extra is not None else 0.0) for j in js]
    acc = [unary[0]]
    back = [None]
    for a in range(1, len(js)):
        j0, j1 = js[a - 1], js[a]
        D = VB[cands[j1]][None, :, :] - VB[cands[j0]][:, None, :]     # (picks at j0, picks at j1, 3)
        dist = np.linalg.norm(D, axis=2)
        gap = (j1 - j0) * step
        forward = np.einsum("ijk,k->ij", D, T[j1]) >= 0.0          # the curve is not walked back on itself
        trans = ((dist - gap) / step) ** 2 + np.where(forward, 0.0, 1e3)
        tot = acc[a - 1][:, None] + trans
        back.append(np.argmin(tot, axis=0))
        acc.append(tot.min(axis=0) + unary[a])
    k = int(np.argmin(acc[-1]))
    pick = [k]
    for a in range(len(js) - 1, 0, -1):
        k = int(back[a][k])
        pick.append(k)
    pick.reverse()
    path = [int(cands[js[a]][pick[a]]) for a in range(len(js))]
    return path, share


def _curve_height(S, path, sign):
    """The curve's mean height (a ridge, sign +1) or depth (a groove, sign -1) across a 6 mm strip: at each vertex of the
    curve the surface is read 3 mm to either side, across the curve, and the vertex's offset from the middle of those two
    sides, along its normal, is the height. Vertices with no side on the surface are left out."""
    tree = _tree(S)
    vals = []
    for i, p in enumerate(path):
        a = path[max(i - 1, 0)]
        b = path[min(i + 1, len(path) - 1)]
        t = S.vb[b] - S.vb[a]
        if np.linalg.norm(t) < 1e-9:
            continue
        t = t / np.linalg.norm(t)
        n = _unit(S.nb[p])
        lat = np.cross(n, t)
        if np.linalg.norm(lat) < 1e-9:
            continue
        lat = lat / np.linalg.norm(lat)
        sides = []
        for s in (1.0, -1.0):
            d, j = tree.query(S.vb[p] + s * SIDE_MM * lat, k=1)
            if d <= SIDE_TOL_MM:
                sides.append(S.vb[j])
        if not sides:
            continue
        # both sides on the surface give the strip's middle; one side alone (the curve is at a surface's edge) is used
        # as it stands
        mid = 0.5 * (sides[0] + sides[1]) if len(sides) == 2 else sides[0]
        h = float((S.vb[p] - mid) @ n)
        vals.append(h if sign > 0 else -h)
    return float(np.mean(vals)) if vals else float("nan")


def _prominence_plane(S, tip, centre=None):
    """The plane fitted to the ring of surface at RING_MM from the template's base point, with its normal on the tip's
    outward side: (centre, normal), or None when the ring is too small (the base lies at the edge of the surface).
    The base point is the window centre (the template's own place for the feature, in the bone's frame), not the hit:
    a ring drawn about the hit moves when the hit is moved, so a small edit to a process moved its measure by about
    half its size. Distances are read in the bone's frame, so a rigid move leaves the ring as it is. The plane's offset
    is the median height of the ring, not its mean."""
    base = np.asarray(S.vb[tip] if centre is None else centre, float)
    d = np.linalg.norm(S.vb - base, axis=1)
    ring = np.flatnonzero((d >= RING_MM[0]) & (d <= RING_MM[1]))
    if len(ring) < 6:
        return None
    P = S.v[ring]
    c = P.mean(0)
    n = np.linalg.svd(P - c, full_matrices=False)[2][2]
    if n @ S.n[tip] < 0:
        n = -n
    c = c + n * float(np.median((P - c) @ n))
    return c, n


def _prominence(S, tip, centre=None):
    """A point's prominence (mm): the tip's height above the plane of its ring about the base point (see
    _prominence_plane). nan when there is no ring."""
    plane = _prominence_plane(S, tip, centre)
    if plane is None:
        return float("nan")
    c, n = plane
    return float((S.v[tip] - c) @ n)


def _seed_patch(S, mask, W, key):
    """The patch of the mask that holds the vertex nearest the window's centre, when that vertex lies in the window."""
    idx = np.flatnonzero(mask)
    if len(idx) < 3:
        raise Missing("the predicate holds on %d vertices of the bone" % len(idx))
    d = np.linalg.norm(S.vb[idx] - W["centre"], axis=1)
    k = int(np.argmin(d))
    if d[k] > W["r"]:
        raise Missing("no patch within %.1f mm of the window centre (nearest %.1f mm)" % (W["r"], d[k]))
    _, lab = csgraph.connected_components(S.A[idx][:, idx], directed=False)
    return idx[lab == lab[k]]


def _det_region(key, S, W, mask):
    """A region: the patch seeded in its window, bounded by one closed loop (the closing edge), with its area.
    confidence 1 when the boundary is one loop and the area is at least 1 mm2; else 0. The boundary's curvature against
    the bone's median is printed as `edge`: a contact-bounded facet's edge is where two bones meet, so it is not a
    curvature edge in general, and the number is reported rather than required."""
    comp = _seed_patch(S, mask, W, key)
    bnd = S.boundary(comp)
    loops = 0
    if len(bnd) >= 3:
        loops, _ = csgraph.connected_components(S.A[bnd][:, bnd], directed=False)
    k1, k2 = principal(S)
    absk = np.abs(k1) + np.abs(k2)
    edge = float(absk[bnd].mean()) if len(bnd) else 0.0
    area = _tri_area(S, comp)
    closed = loops == 1
    conf = 1.0 if (closed and area >= 1.0) else 0.0
    return Hit(found=True, key=key, kind="region", bone=S.bone, vertices=comp, pos=S.v[comp].mean(0),
               pos_b=S.vb[comp].mean(0), conf=conf, param=area, param_name="area (mm2)", loops=int(loops),
               edge=edge, edge_median=float(np.median(absk)), size=float(len(comp)))


RESP_WEIGHT = 1.0        # the curvature rank's weight against a pick's distance from its sample (both in the DP's cost)


def _det_curve(key, S, W, sign):
    """A curve: a ridge (sign +1, large positive k1) or valley (sign -1, large negative k2) inside a band about the
    template curve, matched along that curve by dynamic programming over every band vertex near each sample, with the
    curvature rank as a soft score. Its height or depth is measured across a 6 mm strip. confidence: the share of the
    matched path that lies on the most curved part of the band (the ridge or valley line itself) times the share of
    samples that found a pick."""
    k1, k2 = principal(S)
    resp = k1 if sign > 0 else -k2          # large where the surface is a ridge (sign +1) or a valley (sign -1)
    Q, T = _resample(W["prior"], CURVE_STEP_MM)
    d_band, _ = cKDTree(Q).query(S.vb, k=1)
    band = np.flatnonzero(d_band <= CURVE_BAND_MM)
    if len(band) < 3:
        raise Missing("the surface shows no vertices within %.1f mm of the template curve" % CURVE_BAND_MM)
    # the rank of each band vertex's curvature: 0 for the most curved, 1 for the least (outside the band: 1)
    rank = np.empty(len(band))
    rank[np.argsort(-resp[band])] = np.arange(len(band)) / max(1, len(band) - 1)
    score = np.ones(len(S.vb))
    score[band] = rank
    tree_b = cKDTree(S.vb[band])
    cands = [band[np.asarray(tree_b.query_ball_point(q, CURVE_BAND_MM), int)] for q in Q]
    path, share = _dp_path(S.vb, Q, T, cands, CURVE_STEP_MM, extra=RESP_WEIGHT * score)
    if path is None:
        raise Missing("no line matches the template curve (%.0f%% of its samples have a pick)" % (100 * share))
    on_line = float(np.mean(resp[path] >= np.percentile(resp[band], RIDGE_PCTL)))
    h = _curve_height(S, path, sign)
    # confidence (CONF, printed by --detect): the share of samples matched, times how far the crest or groove stands
    # out of its strip, as a share of CURVE_FULL_MM. A flat or reversed line has no confidence.
    height_conf = 0.0 if not np.isfinite(h) else float(min(1.0, max(0.0, h) / CURVE_FULL_MM))
    P = S.v[path]
    return Hit(found=True, key=key, kind="curve", bone=S.bone, vertices=np.asarray(path, int), pos=P.mean(0),
               pos_b=S.vb[path].mean(0), conf=float(share * height_conf), param=h, on_line_share=on_line,
               param_name="ridge height (mm)" if sign > 0 else "groove depth (mm)",
               size=_polyline_length(P), on_line=on_line, coverage=float(share))


def _point_candidates(S, W, axis, facing, face_min, extra):
    """A point's candidates: the three extrema of its directional height among the vertices in its window that face
    `facing` (cosine at least face_min) and satisfy `extra`, at least NMS_MM apart. Returns (vertices, axis)."""
    axis = _unit(axis)
    facing = _unit(facing)
    dist = np.linalg.norm(S.vb - W["centre"], axis=1)
    m = (dist <= W["r"]) & (S.nb @ facing >= face_min)
    if extra is not None:
        m &= extra
    idx = np.flatnonzero(m)
    if not len(idx):
        return np.array([], int), axis, float("nan")
    h = S.vb[idx] @ axis
    picks = []
    for v in idx[np.argsort(-h)]:
        if all(np.linalg.norm(S.vb[v] - S.vb[p]) >= NMS_MM for p in picks):
            picks.append(int(v))
            if len(picks) == 3:
                break
    return np.asarray(picks, int), axis, float(np.median(h))


def _point_hit(key, S, v, W, axis, base):
    """A point's hit. Its confidence is how far the extremum stands above the typical facing vertex of its window
    (the margin of its directional height, in mm, up to PROM_FULL_MM), and only when it lies inside the window. Its
    parameter is the prominence over the ring (4.3); a feature with no prominence keeps a low parameter and says so."""
    inside = float(np.linalg.norm(S.vb[v] - W["centre"])) <= 0.9 * W["r"]
    margin = float(S.vb[v] @ axis) - base
    conf = float(min(1.0, max(0.0, margin / PROM_FULL_MM))) if (inside and np.isfinite(margin)) else 0.0
    return Hit(found=True, key=key, kind="point", bone=S.bone, vertices=np.array([v], int), pos=S.v[v].copy(),
               pos_b=S.vb[v].copy(), conf=conf, param=_prominence(S, v, W["centre"]), param_name="prominence (mm)",
               interior=bool(inside), margin=margin)


def assign_points(cost):
    """The joint assignment of 3.3. Rows are features, columns candidates; cost[i, j] is candidate j's distance from
    feature i's window centre over its expected spread (inf where j is not one of i's own candidates). The solver
    (scipy's linear_sum_assignment) gives each feature one candidate. The ratio test then keeps the pairing only when
    the second-best assignment costs at least RATIO_MIN times the best: the best total cost with this pairing
    forbidden, against the best total cost overall. A pairing that the solver could swap with another at little
    extra cost is therefore abstained on. Returns {row: (column or -1, note)}."""
    from scipy.optimize import linear_sum_assignment
    cost = np.asarray(cost, float)
    nr, nc = cost.shape
    if nc < nr:
        cost = np.hstack([cost, np.full((nr, nr - nc), np.inf)])
    C = np.where(np.isfinite(cost), cost, 1e6)
    rows, cols = linear_sum_assignment(C)
    best_total = float(C[rows, cols].sum())
    out = {}
    for r, c in zip(rows, cols):
        if not np.isfinite(cost[r, c]):
            out[int(r)] = (-1, "no candidate of its own")
            continue
        alt = C.copy()
        alt[r, c] = 1e9
        ar, ac = linear_sum_assignment(alt)
        second = float(alt[ar, ac].sum())
        if second >= RATIO_MIN * best_total or best_total <= 0:
            out[int(r)] = (int(c) if c < nc else -1, "kept: second-best %.3f, best %.3f" % (second, best_total))
        else:
            out[int(r)] = (-1, "abstains: second-best %.3f < %.1f x best %.3f" % (second, RATIO_MIN, best_total))
    return out


def _points_pass(keys, S, H, M, mm, W):
    """Every point feature of one bone, assigned at once (the joint assignment of 3.3)."""
    feats = []
    for key in keys:
        try:
            axis, facing, face_min, extra = DET[key][1](S, H, M, mm)
            picks, axis, base = _point_candidates(S, W[key], axis, facing, face_min, extra)
            if not len(picks):
                raise Missing("no extremum of its height lies in its window")
            feats.append((key, picks, axis, base))
        except Missing as e:
            H[key] = _missing_hit(key, "point", S.bone, str(e))
    pool = sorted({int(v) for _, picks, _, _ in feats for v in picks})
    col = {v: j for j, v in enumerate(pool)}
    cost = np.full((len(feats), len(pool)), np.inf)
    for i, (key, picks, _, _) in enumerate(feats):
        for v in picks:
            cost[i, col[int(v)]] = np.linalg.norm(S.vb[v] - W[key]["centre"]) / W[key]["r"]
    res = assign_points(cost) if feats else {}
    for i, (key, _, axis, base) in enumerate(feats):
        j, note = res[i]
        if j < 0:
            H[key] = _missing_hit(key, "point", S.bone, "ratio test: " + note)
        else:
            H[key] = _point_hit(key, S, pool[j], W[key], axis, base)
            H[key]["assignment"] = note


def _p_trochlea(S, H, M, mm):
    talus = _talus_build()
    return (S.nb[:, 1] > TROCHLEA_NORMAL) & (S.vb[:, 2] < talus.HEAD_C[2])


def _p_head(S, H, M, mm):
    q, outward, AX = _head_q(S, _talus_build())
    fwd = S.nb @ AX[:, 2]
    return (np.abs(q - 1.0) < 0.12) & outward & (fwd > 0.3)


def _p_neck(S, H, M, mm):
    """The neck: the band between the trochlea and the head, less the vertices the three talar facets claim (they lie
    under the neck, and tags() gives them to the facets, see _release)."""
    tro = _need_hit(H, "talus/trochlea")
    hd = _need_hit(H, "talus/head")
    z_lo = S.vb[tro["vertices"], 2].max() - NECK_BAND_MM
    z_hi = S.vb[hd["vertices"], 2].min() + NECK_BAND_MM
    claimed = np.zeros(len(S.vb), bool)
    for k in range(3):
        h = H.get("talus/" + ("posterior", "middle", "anterior")[k] + " calcaneal facet")
        if h is not None and h.get("found"):
            claimed[h["vertices"]] = True
    return ((S.vb[:, 2] > z_lo) & (S.vb[:, 2] < z_hi) & ~_mask_of(S, tro["vertices"]) & ~_mask_of(S, hd["vertices"])
            & ~claimed)


def _p_malleolar(side):
    def pred(S, H, M, mm):
        tro = _need_hit(H, "talus/trochlea")
        neck_start = S.vb[tro["vertices"], 2].max() - NECK_BAND_MM
        across = S.nb[:, 0] > CONVEX_NORMAL if side > 0 else S.nb[:, 0] < -CONVEX_NORMAL
        return across & (S.vb[:, 1] > np.median(S.vb[:, 1])) & (S.vb[:, 2] < neck_start)
    return pred


def _p_contact(partner, pair):
    """A joint surface: the bone's vertices in contact with the partner bone of the template (3.3)."""
    def pred(S, H, M, mm):
        if partner not in M:
            raise Missing("the template has no %r to touch" % partner)
        return _contact_mask(S.v, M[partner][0], mm[pair])
    return pred


def _p_talus_facet(k):
    """A talar facet of the talus: the talus's vertices in contact with the calcaneal talar facet k that was detected."""
    calc_key = "calcaneus/" + ("posterior", "middle", "anterior")[k] + " talar facet"

    def pred(S, H, M, mm):
        part = _need_hit(H, calc_key)
        return _contact_mask(S.v, M["calcaneus"][0][part["vertices"]], mm["talus_calc"])
    return pred


def _p_calc_facet(k):
    """A calcaneal talar facet: the upper surface inside the build's facet outline (a frame window), in contact with
    the template's talus."""
    def pred(S, H, M, mm):
        import foot
        up = S.nb[:, 1] > 0.3
        inside = _inside(S.vb[:, 0], S.vb[:, 2], foot.CALC_FACETS[k])
        if "talus" not in M:
            raise Missing("the template has no talus to touch")
        return up & inside & _contact_mask(S.v, M["talus"][0], mm["talus_calc"])
    return pred


def _p_tuberosity(S, H, M, mm):
    return (S.nb[:, 1] < -0.4) & (S.vb[:, 2] < S.zlo + 0.35 * S.length)


def _s_post(S, H, M, mm):
    return (0, 0, -1), (0, 0, -1), 0.3, None


def _s_calc_medial(S, H, M, mm):
    return (1, 0, 0), (0, -1, 0), 0.4, None


def _s_calc_lateral(S, H, M, mm):
    return (-1, 0, 0), (0, -1, 0), 0.4, None


def _s_sustentaculum(S, H, M, mm):
    mid = _need_hit(H, "calcaneus/middle talar facet")
    z = S.vb[mid["vertices"], 2]
    return (1, 0, 0), (1, 0, 0), -1.0, (S.vb[:, 2] >= z.min()) & (S.vb[:, 2] <= z.max())


def _s_peroneal(S, H, M, mm):
    return (-1, 0, 0), (-1, 0, 0), 0.3, (S.vb[:, 2] > S.zlo + 0.1 * S.length) & (S.vb[:, 2] < S.zlo + 0.5 * S.length)


def _s_anterior_tubercle(S, H, M, mm):
    return (0, -1, 0), (0, -1, 0), 0.3, S.vb[:, 2] > S.zlo + (1 - ANTERIOR_SHARE) * S.length


def _p_neck_upper_medial(S, H, M, mm):
    """The neck's upper and medial faces, read on this surface: the neck's own hit, facing up and towards +x."""
    neck = _need_hit(H, "talus/neck")
    return _mask_of(S, neck["vertices"]) & (S.nb[:, 1] > 0.5) & (S.nb[:, 0] > 0.3)


def _p_calc_posterior(S, H, M, mm):
    """The calcaneus's posterior surface: facing back, less the tuberosity's hit (as the tag gives those to it)."""
    tub = _need_hit(H, "calcaneus/tuberosity")
    return (S.nb[:, 2] < -0.5) & ~_mask_of(S, tub["vertices"])


def _p_calc_lateral(S, H, M, mm):
    """The calcaneus's lateral surface, read on this surface: facing out, less what earlier regions of the bone hold
    where Gray allows no shared part (the same rule as the tag; points are not in H yet, and each holds one vertex)."""
    found = {k: h["vertices"] for k, h in H.items() if h.get("found") and "/" in k}
    return (S.nb[:, 0] < -0.5) & ~_earlier_claims("calcaneus/lateral surface", len(S.vb), found)


def _p_talus_posterior(S, H, M, mm):
    """The talus's posterior surface of the body, read on this surface (the same rule as the tag)."""
    found = {k: h["vertices"] for k, h in H.items() if h.get("found") and "/" in k}
    back = (S.nb[:, 2] < -0.5) & (S.vb[:, 2] < S.zlo + 0.3 * S.length)
    return back & ~_earlier_claims("talus/posterior surface", len(S.vb), found)


def _p_talus_medial_depression(S, H, M, mm):
    tro = _need_hit(H, "talus/trochlea")
    neck_start = S.vb[tro["vertices"], 2].max() - NECK_BAND_MM
    return (S.nb[:, 0] > 0.3) & (S.vb[:, 1] < np.median(S.vb[:, 1])) & (S.vb[:, 2] < neck_start)


def _p_calc_medial(S, H, M, mm):
    found = {k: h["vertices"] for k, h in H.items() if h.get("found") and "/" in k}
    return (S.nb[:, 0] > 0.5) & ~_earlier_claims("calcaneus/medial surface", len(S.vb), found)


# The detector of each found feature: ("region", predicate) | ("curve", sign: +1 ridge, -1 valley) | ("point", spec).
# A predicate reads the bone's surface, the hits already made on this surface (H), the other meshes (M, group frame)
# and the partner contact distances (mm). Frame constants (the head's ellipsoid, the facet outlines, the trochlea's
# normal) are the group's frame, which every source is registered to; nothing here reads a stored tag.
DET = {
    "talus/trochlea": ("region", _p_trochlea),
    "talus/trochlea medial edge": ("curve", +1),
    "talus/trochlea lateral edge": ("curve", +1),
    "talus/head": ("region", _p_head),
    "talus/posterior process": ("point", _s_post),
    "talus/posterior calcaneal facet": ("region", _p_talus_facet(0)),
    "talus/middle calcaneal facet": ("region", _p_talus_facet(1)),
    "talus/sulcus tali": ("curve", -1),
    "talus/anterior calcaneal facet": ("region", _p_talus_facet(2)),
    "talus/neck": ("region", _p_neck),
    "talus/medial malleolar facet": ("region", _p_malleolar(+1)),
    "talus/lateral malleolar facet": ("region", _p_malleolar(-1)),
    "talus/navicular surface": ("region", _p_contact("navicular", "talus_nav")),
    "calcaneus/tuberosity": ("region", _p_tuberosity),
    "calcaneus/medial process": ("point", _s_calc_medial),
    "calcaneus/lateral process": ("point", _s_calc_lateral),
    "calcaneus/sustentaculum tali": ("point", _s_sustentaculum),
    "calcaneus/groove under the sustentaculum": ("curve", -1),
    "calcaneus/peroneal trochlea": ("point", _s_peroneal),
    "calcaneus/sulcus calcanei": ("curve", -1),
    "calcaneus/posterior talar facet": ("region", _p_calc_facet(0)),
    "calcaneus/middle talar facet": ("region", _p_calc_facet(1)),
    "calcaneus/anterior talar facet": ("region", _p_calc_facet(2)),
    "calcaneus/cuboid surface": ("region", _p_contact("cuboid", "calc_cub")),
    "calcaneus/anterior tubercle": ("point", _s_anterior_tubercle),
    "talus/upper and medial surfaces of the neck": ("region", _p_neck_upper_medial),
    "calcaneus/posterior surface": ("region", _p_calc_posterior),
    "calcaneus/lateral surface": ("region", _p_calc_lateral),
    "talus/posterior surface": ("region", _p_talus_posterior),
    "talus/rough depression of the medial surface": ("region", _p_talus_medial_depression),
    "calcaneus/medial surface": ("region", _p_calc_medial),
}


def _run_one(key, kind, S, H, M, mm, W):
    if key not in W:
        return _missing_hit(key, kind, S.bone, "the template shows no window for it")
    try:
        if kind == "region":
            return _det_region(key, S, W[key], DET[key][1](S, H, M, mm))
        return _det_curve(key, S, W[key], DET[key][1])
    except Missing as e:
        return _missing_hit(key, kind, S.bone, str(e))


def detect_all(meshes, frames, W):
    """Every detector run on the group's surfaces. meshes: {bone: (v, f)} in the group frame; frames: {bone: (R, t)}
    of each bone with a build frame (bone point @ R.T + t = group point); W: {feature key: {"centre" (bone frame), "r"
    (mm), "prior" (a curve's template curve, bone frame)}}. Returns {feature key: Hit}. The calcaneus is measured first:
    the talus's calcaneal facets are the calcaneus's contact patches."""
    H = {}
    mm = _pair_table(meshes)
    for b in ("calcaneus", "talus"):
        if b not in meshes or b not in frames:
            continue
        S = _Bone(b, meshes[b][0], meshes[b][1], frame=frames[b])
        keys = [feature_key(f) for f in FEATURES if f["bone"] == b and feature_key(f) in DET]
        for key in keys:                                  # regions first: a point may rest on a region
            if DET[key][0] == "region":
                H[key] = _run_one(key, "region", S, H, meshes, mm, W)
        for key in keys:
            if DET[key][0] == "curve":
                H[key] = _run_one(key, "curve", S, H, meshes, mm, W)
        _points_pass([k for k in keys if DET[k][0] == "point"], S, H, meshes, mm, W)
    return H


def template_frames():
    """Each build frame of the group's bones with a frame (BONE_FRAMES)."""
    return {b: _frame(b) for b in BONE_FRAMES}


def template_windows(code, fields, meshes, tg=None):
    """The search windows of the template (3.3): centre (the tag's centre in the bone's frame), radius (the nearest
    same-kind neighbour's distance over two, capped at DET_WIN_MAX), and for a curve its template curve in the bone
    frame. Windows are made from the template's tags, once, and the detectors read only these numbers. No radius is
    widened to fit a large tag: a region that cannot be seeded inside its capped window is missing (3.3)."""
    tg = tg if tg is not None else tags(code, fields, meshes)
    nn = _nearest_same_kind(tg)
    surf = {b: _Bone(b, meshes[b][0], meshes[b][1]) for b in BONE_FRAMES if b in meshes}
    W = {}
    for key, tag in tg.items():
        if "missing" in tag:
            continue
        d_bone = nn[key][0]
        r = min(DET_WIN_MAX, 0.45 * d_bone) if d_bone is not None else DET_WIN_MAX
        assert r <= DET_WIN_MAX
        w = dict(centre=np.asarray(tag["pos_b"], float), r=float(r))
        if tag["kind"] == "curve":
            w["prior"] = surf[tag["bone"]].vb[np.asarray(tag["vertices"], int)].copy()
        W[key] = w
    return W


def rigid_motion():
    """The known rigid motion of the detector test: a rotation of RIGID_DEG about a fixed axis and a shift of 3 mm."""
    from scipy.spatial.transform import Rotation
    axis = _unit((0.3, 0.5, 0.81))
    Q = Rotation.from_rotvec(axis * np.deg2rad(RIGID_DEG)).as_matrix()
    s = np.asarray(RIGID_SHIFT, float)
    return Q, s


def rigid_apply(meshes, frames, Q, s):
    """The group moved by (Q, s): its surfaces and each bone's frame (group point' = Q group point + s)."""
    m2 = {b: (np.asarray(v, float) @ Q.T + s, f) for b, (v, f) in meshes.items()}
    f2 = {b: (Q @ np.asarray(R, float), Q @ np.asarray(t, float) + s) for b, (R, t) in frames.items()}
    return m2, f2


def _tag_of(tg, key):
    tag = tg.get(key)
    return None if tag is None or "missing" in tag else tag


CONF_TEXT = {
    "point": "margin of its directional extremum over the typical facing vertex of its window, in mm, over %.1f mm "
             "(PROM_FULL_MM); 0 when the extremum lies outside 0.9 of the window" % PROM_FULL_MM,
    "curve": "share of its samples matched by the dynamic programme, times min(1, height (ridge) or depth (groove) "
             "across its 6 mm strip / %.1f mm (CURVE_FULL_MM)); the on-line share is a diagnostic" % CURVE_FULL_MM,
    "region": "1 when its boundary is one closed loop and its area is at least 1 mm2, else 0",
    "ring": "(no ring detector yet)",
    "sheet": "(no sheet detector yet)",
}
CONF_MIN = 0.5           # a feature with confidence under this is listed missing (3.3)
# the Gray part that takes each missing feature's place in the list (3.3), with its page, printed with the miss
REPLACED_BY = {
    "talus/sulcus tali": "no one-for-one part: the count of 25 is met by the replacements named for the talus's head, "
                         "neck and upper surface and for the calcaneus's sulcus and tubercle",
    "calcaneus/sulcus calcanei": "calcaneus/posterior surface (Gray p. 266, 'posterior surface')",
    "calcaneus/anterior tubercle": "calcaneus/lateral surface (Gray p. 266, 'lateral surface')",
    # the three regions the 6 mm window cannot seed (3.3: not widened); replaced by three parts that pass the tests
    "talus/head": "talus/posterior surface (Gray p. 268, 'posterior surface')",
    "talus/neck": "calcaneus/medial surface (Gray p. 266, 'medial surface')",
    "talus/upper and medial surfaces of the neck": "talus/rough depression of the medial surface (Gray p. 268, "
                                                   "'rough depression of the medial surface')",
}
INVARIANT_MM = 0.1       # a moved template gives the moved hits to within this (3.3, A6)


def _agree(feat, tag, hit, meshes, least):
    """AGREE (3.3): on the template the detector finds its own tag within the least resolvable scale. A point: the hit
    lies within it. A curve: the tag's vertices lie within 1.0 mm of the hit on average and within least everywhere.
    A region: its centroid lies within least and its area within 25% of the tag's. Returns (ok, text)."""
    if feat["kind"] == "point":
        d = float(np.linalg.norm(hit["pos"] - tag["pos"]))
        return d <= least, "point %.2f mm" % d
    if feat["kind"] == "curve":
        P = np.asarray(meshes[tag["bone"]][0], float)
        tv, hv = P[tag["vertices"]], P[hit["vertices"]]
        d = cKDTree(hv).query(tv, k=1)[0]
        ok = d.mean() <= 1.0 and d.max() <= least
        return ok, "curve mean %.2f mm, worst %.2f mm" % (d.mean(), d.max())
    if feat["kind"] == "region":
        dc = float(np.linalg.norm(hit["pos"] - tag["pos"]))
        ar = float(hit["param"]) / float(tag["area"]) - 1.0
        ok = dc <= least and abs(ar) <= 0.25
        return ok, "region centroid %.2f mm, area %+.1f%%" % (dc, 100 * ar)
    return False, "no agreement test for kind %s" % feat["kind"]


def _invariant(h0, h1, Q, s):
    """INVARIANT (3.3): the moved template's hit is the unmoved hit moved by (Q, s): same vertices, and the hit's
    position within INVARIANT_MM of Q pos + s. Returns the worst error in mm (inf when the vertices differ)."""
    if not (h0.get("found") and h1.get("found")):
        return float("inf")
    if not np.array_equal(np.sort(h0["vertices"]), np.sort(h1["vertices"])):
        return float("inf")
    return float(np.linalg.norm(h1["pos"] - (Q @ h0["pos"] + s)))


def print_detect(code="tar", fields=None, meshes=None, log=print):
    """--detect (3.3): every detector run on the template, then on the template moved by a known rigid motion (5
    degrees, 3 mm). Per feature: INVARIANT (the moved hit against the moved unmoved hit), AGREE (the unmoved hit
    against its own tag, within the least resolvable scale), CONF (the definition printed once above). A feature under
    CONF_MIN is printed MISSING with its reason. Pass when every kept feature passes INVARIANT and AGREE."""
    if fields is None:
        fields = avg_frame.template(code, log=lambda *a: None)
    if meshes is None:
        meshes = {b: avg_frame.fine_mesh(fields[b]) for b in avg_frame.group(code)["bones"]}
    frames = template_frames()
    tg = tags(code, fields, meshes)
    W = template_windows(code, fields, meshes, tg)
    h0 = detect_all(meshes, frames, W)
    Q, s = rigid_motion()
    m1, f1 = rigid_apply(meshes, frames, Q, s)
    h1 = detect_all(m1, f1, W)
    least = 3.0 * avg_frame.FEATURE_SPACING * avg_frame.spacing_mm(code)
    for kind, text in CONF_TEXT.items():
        log("CONF %s: %s" % (kind, text))
    log("CONF kept when confidence >= %.2f; INVARIANT within %.2f mm; AGREE within the least scale %.2f mm"
        % (CONF_MIN, INVARIANT_MM, least))
    ok = True
    worst_inv = 0.0
    kept = 0
    for feat in FEATURES:
        key = feature_key(feat)
        tag = _tag_of(tg, key)
        if tag is None:
            log("MISSING %-42s %s" % (key, tg[key]["missing"]))
            continue
        a, b = h0[key], h1[key]
        if not a.get("found"):
            log("MISSING %-42s not found on the template: %s; replaced by %s" % (
                key, a.get("reason", ""), REPLACED_BY.get(key, "(no replacement named: the list is short)")))
            continue
        conf = float(a.get("conf", 0.0))
        if conf < CONF_MIN:
            log("MISSING %-42s conf %.2f under %.2f (%s): replaced by %s" % (
                key, conf, CONF_MIN, feat["kind"], REPLACED_BY.get(key, "(no replacement named: the list is short)")))
            continue
        agree_ok, agree_txt = _agree(feat, tag, a, meshes, least)
        inv = _invariant(a, b, Q, s)
        worst_inv = max(worst_inv, inv) if np.isfinite(inv) else worst_inv
        good = agree_ok and np.isfinite(inv) and inv <= INVARIANT_MM
        ok = ok and good
        kept += 1
        log("DETECT %-42s %-6s conf %.2f %s %.3f  INVARIANT %.3f mm  AGREE %s  %s"
            % (key, feat["kind"], conf, a.get("param_name", "") or "-", a.get("param", float("nan")),
               inv if np.isfinite(inv) else float("nan"), agree_txt, "PASS" if good else "FAIL"))
    log("DETECT kept %d features with confidence >= %.2f; worst INVARIANT %.3f mm (rotation %.1f deg, shift %.1f mm): %s"
        % (kept, CONF_MIN, worst_inv, RIGID_DEG, float(np.linalg.norm(s)), "PASS" if ok else "FAIL"))
    return ok


def check_A6(ctx=None, log=print):
    """A6 (CONSENSUS 9.3), the template as if it were a result: every found feature's detector finds its own feature
    (a hit with a vertex inside its window, confidence at least 0.5), and prints the measured parameter. The residual of
    a template feature is zero (its own value is the average). Returns (verdict, text)."""
    ctx = ctx or {}
    code = ctx.get("group", "tar")
    fields = ctx.get("fields") or avg_frame.template(code, log=lambda *a: None)
    meshes = ctx.get("meshes") or {b: avg_frame.fine_mesh(fields[b]) for b in avg_frame.group(code)["bones"]}
    tg = tags(code, fields, meshes)
    W = template_windows(code, fields, meshes, tg)
    H = detect_all(meshes, template_frames(), W)
    lines = []
    ok = True
    n_found = 0
    for feat in FEATURES:
        key = feature_key(feat)
        tag = _tag_of(tg, key)
        if tag is None:
            continue
        h = H[key]
        if not h.get("found"):
            # not kept (3.3): its detector cannot seed it within the window, so it is listed missing with its reason and
            # another part takes its place; the check counts only the kept features
            lines.append("A6 %-42s %-7s MISSING (not kept): %s; replaced by %s" % (
                key, feat["kind"], h.get("reason", ""), REPLACED_BY.get(key, "(no replacement named)")))
            continue
        if h["conf"] < CONF_MIN:
            # not kept (3.3): listed as missing with its reason, and another part takes its place in the table
            lines.append("A6 %-42s %-7s MISSING (not kept): conf %.2f under %.2f, %s; replaced by %s" % (
                key, feat["kind"], h["conf"], CONF_MIN, "the template does not show it clearly enough",
                REPLACED_BY.get(key, "(no replacement named)")))
            continue
        n_found += 1
        w = W[key]
        # the hit's own vertices, in the bone's frame: inside the window (a point or a region's seed within r of the
        # centre; a curve's every vertex within the band about its template curve)
        R, t = template_frames()[h["bone"]]
        vb = (np.asarray(meshes[h["bone"]][0], float)[h["vertices"]] - t) @ R
        if feat["kind"] == "curve":
            dmax = float(np.max(cKDTree(w["prior"]).query(vb, k=1)[0]))
            inside = dmax <= CURVE_BAND_MM + 1e-6
        else:
            inside = float(np.min(np.linalg.norm(vb - w["centre"], axis=1))) <= w["r"] + 1e-9
        good = inside and h["conf"] >= 0.5
        ok = ok and good
        resid = "residual 0.00 mm (template)" if feat["kind"] != "region" else "residual n/a (area is checked only)"
        lines.append("A6 %-42s %-7s conf %.2f  %s %.3f  window %.2f mm  %s  %s"
                     % (key, feat["kind"], h["conf"], h["param_name"], h["param"], w["r"], resid,
                        "PASS" if good else "FAIL"))
    verdict = "PASS" if (ok and n_found > 0) else "FAIL"
    text = "%d kept features (confidence >= %.2f) found by their detectors, each within its window; %s" % (
        n_found, CONF_MIN, verdict)
    for line in lines:
        log(line)
    log("A6 " + verdict + " " + text)
    return verdict, "\n".join(lines + [text])


def joint_toy(trials=100, seed0=0, sep=4.0, jitter=3.0, spread=3.0, log=print):
    """--joint: two points 4 mm apart, each observed with a 3 mm jitter in a random direction, 100 seeded trials. Each
    feature is assigned among the two observed points by assign_points. Counted per feature: right, abstained, swapped.
    The pass: no swap (every assignment is right or abstained)."""
    counts = dict(right=0, abstain=0, swap=0)
    trials_with_swap = 0
    T = np.array([[0.0, 0.0, 0.0], [sep, 0.0, 0.0]])
    for t in range(trials):
        rng = np.random.default_rng(seed0 + t)
        u = rng.normal(size=(2, 3))
        u /= np.linalg.norm(u, axis=1, keepdims=True)
        C = T + jitter * u
        cost = np.linalg.norm(C[None, :, :] - T[:, None, :], axis=2) / spread
        res = assign_points(cost)
        swapped = False
        for i in range(2):
            j, _ = res[i]
            if j < 0:
                counts["abstain"] += 1
            elif j == i:
                counts["right"] += 1
            else:
                counts["swap"] += 1
                swapped = True
        trials_with_swap += int(swapped)
    ok = counts["swap"] == 0
    log("JOINT toy: %d trials of two points %.1f mm apart, jitter %.1f mm, spread %.1f mm" % (trials, sep, jitter, spread))
    log("JOINT per feature: right %d, abstained %d, swapped %d; trials with a swap %d"
        % (counts["right"], counts["abstain"], counts["swap"], trials_with_swap))
    log("JOINT %s" % ("PASS (no swap)" if ok else "FAIL (swaps)"))
    return ok, counts


SENSE_KEEP_SHARE = 0.0     # the flattening test cuts down to the ring plane itself: the tip is left at most the grid's own
                           # step over it, which removes at least 80% of its height (A6, sense)
SENSE_MARGIN_MM = 1.0      # added to the cut's reach (see sense_test)


def _flatten_tip(G, plane, tip, keep_mm, radius):
    """A scratch copy of a field in which the protrusion at tip is cut down: inside a ball of `radius` about the tip,
    the bone above the plane (its ring's plane, outward) by more than keep_mm is made outside. The tip then stands at
    most keep_mm over its ring. Returns (the new Grid, voxels taken off); the input is not changed."""
    c, n = plane
    lo, h = G.lo, G.h
    D = G.D.copy()
    r_idx = int(np.ceil(radius / h)) + 1
    ci = np.round((tip - lo) / h).astype(int)
    sl = tuple(slice(max(ci[k] - r_idx, 0), min(ci[k] + r_idx + 1, D.shape[k])) for k in range(3))
    axes = [lo[k] + h * np.arange(sl[k].start, sl[k].stop) for k in range(3)]
    P = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
    ball = np.linalg.norm(P - tip, axis=-1) <= radius
    above = (P - c) @ n > keep_mm
    sub = D[sl]
    cut = ball & above & (sub < 0)
    sub = sub.copy()
    sub[cut] = 0.5 * h
    D[sl] = sub
    return avg_frame.Grid(D, lo, h), int(cut.sum())


def _ring_plane_of(S, tip, centre=None):
    return _prominence_plane(S, tip, centre)


def smoothstep(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def _residual_candidates(H0):
    """The features the residual test may use (4.3): the points and the ridge curves that were found on the template,
    each with its cap min(1.5 mm, 0.5 x p_W). Returns [(key, p_W, cap)] in table order."""
    out = []
    for key, h in H0.items():
        if not h.get("found") or h.get("conf", 0.0) < CONF_MIN or not np.isfinite(h.get("param", np.nan)):
            continue                                  # only kept features (3.3) may be edited
        if DET[key][0] == "point" or (DET[key][0] == "curve" and DET[key][1] > 0):
            p_w = float(h["param"])
            out.append((key, p_w, min(1.5, 0.5 * p_w)))
    return out


def sense_test(code="tar", fields=None, meshes=None, log=print):
    """--sense (A6, sense). (1) In a scratch copy of the calcaneus's field, the sustentaculum tali is cut down until
    the tip stands at most 20% of its height over its ring: at least 80% of its height is removed (both heights are
    printed). Its detector must then report it missing or its parameter down by more than 50%, and every other found
    feature stays within 5%. (2) The residual edit of 4.3 steps 1 to 3 on the point or crest with the largest cap
    min(1.5 mm, 0.5 x p_W) (every cap printed), asked for min(0.5 mm, 0.8 x cap): the measured change must match the
    request to within 0.1 mm, and no other feature may move by more than 0.05 mm."""
    if fields is None:
        fields = avg_frame.template(code, log=lambda *a: None)
    if meshes is None:
        meshes = {b: avg_frame.fine_mesh(fields[b]) for b in avg_frame.group(code)["bones"]}
    frames = template_frames()
    tg = tags(code, fields, meshes)
    W = template_windows(code, fields, meshes, tg)
    H0 = detect_all(meshes, frames, W)
    kept = [k for k in H0 if _tag_of(tg, k) is not None and H0[k].get("found") and H0[k]["conf"] >= CONF_MIN]
    ok = True
    # (1) the flattened sustentaculum tali
    sus = "calcaneus/sustentaculum tali"
    p0 = float(H0[sus]["param"])
    cal = _Bone("calcaneus", meshes["calcaneus"][0], meshes["calcaneus"][1], frame=frames["calcaneus"])
    tip0 = H0[sus]["vertices"][0]
    plane = _ring_plane_of(cal, tip0, W[sus]["centre"])
    keep = SENSE_KEEP_SHARE * p0
    # the cut covers everything the detector can reach from the tip: its window (from the tag's centre, which may lie
    # off the tip) and the ring its prominence is read from, plus a margin
    reach = float(np.linalg.norm(W[sus]["centre"] - cal.vb[tip0])) + W[sus]["r"] + RING_MM[1] + SENSE_MARGIN_MM
    G2, n_cut = _flatten_tip(fields["calcaneus"], plane, cal.v[tip0], keep, radius=reach)
    meshes2 = dict(meshes)
    meshes2["calcaneus"] = avg_frame.fine_mesh(G2)
    H1 = detect_all(meshes2, frames, W)
    cal2 = _Bone("calcaneus", meshes2["calcaneus"][0], meshes2["calcaneus"][1], frame=frames["calcaneus"])
    tip_after = int(np.argmin(np.linalg.norm(cal2.v - cal.v[tip0], axis=1)))
    h_after = float((cal2.v[tip_after] - plane[0]) @ plane[1])
    log("SENSE flattened the sustentaculum tali: %d voxels taken off; its height over the ring plane before %.3f mm, "
        "after %.3f mm at the same place (%.0f%% removed, need >= 80%%): %s"
        % (n_cut, p0, h_after, 100 * (1 - h_after / p0), "PASS" if (1 - h_after / p0) >= 0.8 else "FAIL"))
    s_ok = (1 - h_after / p0) >= 0.8
    for key in kept:
        if key == sus:
            continue
        p0k = float(H0[key]["param"])
        b = H1[key]
        if not b.get("found"):
            log("SENSE %-42s param %.3f -> missing (other features must stay found)  FAIL" % (key, p0k))
            ok = False
            continue
        p1 = float(b["param"])
        rel = 0.0 if p0k == 0 else abs(p1 - p0k) / abs(p0k)
        good = rel <= 0.05
        ok = ok and good
        log("SENSE %-42s param %.3f -> %.3f  change %.1f%%  %s" % (key, p0k, p1, 100 * rel, "PASS" if good else "FAIL"))
    b = H1[sus]
    p1 = float(b["param"]) if b.get("found") else float("nan")
    sus_ok = (not b.get("found")) or (np.isfinite(p1) and abs(p1) <= 0.5 * abs(p0))
    log("SENSE %-42s param %.3f -> %s  (needs missing or down by more than 50%%)  %s"
        % (sus, p0, ("%.3f" % p1) if b.get("found") else "missing", "PASS" if sus_ok else "FAIL"))
    s_ok = s_ok and sus_ok
    ok = ok and s_ok
    # (2) the residual edit on the largest cap
    cands = _residual_candidates(H0)
    for key, p_w, cap in sorted(cands, key=lambda c: -c[2]):
        log("RESIDUAL cap %-42s p_W %.3f mm  cap min(1.5, 0.5 p_W) = %.3f mm" % (key, p_w, cap))
    crest, p_w, cap = max(cands, key=lambda c: c[2])
    req = min(0.5, 0.8 * cap)
    resid = req                                  # p_bar = p_W + request, so the residual is the request
    applied = min(resid, cap)
    listed = resid > cap
    log("RESIDUAL feature %s: p_W %.3f mm, asked for +%.3f mm = min(0.5, 0.8 x cap), residual %.3f, cap %.3f mm, "
        "applied %.3f mm%s" % (crest, p_w, req, resid, cap, applied, ", capped: needs eyes" if listed else ""))
    bone = H0[crest]["bone"]
    S = _Bone(bone, meshes[bone][0], meshes[bone][1], frame=frames[bone])
    path = H0[crest]["vertices"]
    dpath, _ = cKDTree(S.vb[path]).query(S.vb, k=1)
    phi = smoothstep(1.0 - dpath / RESIDUAL_RADIUS_MM)
    # a point is raised along the direction its prominence is measured in (the normal of its ring plane); a ridge along
    # the normal its height is measured along (the surface normal, as _curve_height reads it)
    if DET[crest][0] == "point":
        pl = _prominence_plane(S, int(path[0]), W[crest]["centre"])
        direction = np.tile(pl[1], (len(S.v), 1))
    else:
        direction = S.n
    v_edit = meshes[bone][0] + (applied * phi)[:, None] * direction
    meshes3 = dict(meshes)
    meshes3[bone] = (v_edit, meshes[bone][1])
    H2 = detect_all(meshes3, frames, W)
    p_2 = float(H2[crest]["param"]) if H2[crest].get("found") else float("nan")
    change = p_2 - p_w
    err = abs(change - req)
    log("RESIDUAL measured after the edit: %.3f mm (change %+.3f mm, asked %+.3f, error %.3f mm: %s)"
        % (p_2, change, req, err, "PASS" if err <= 0.1 else "FAIL"))
    if H2[crest].get("found"):
        log("RESIDUAL diagnostic: the hit after the edit is the same vertex as before: %s; it moved %.3f mm"
            % (bool(H2[crest]["vertices"][0] == int(path[0])),
               float(np.linalg.norm(H2[crest]["pos"] - H0[crest]["pos"]))))
    worst_move, worst_key = 0.0, ""
    for key in kept:
        if key == crest or not H2[key].get("found"):
            continue
        mv = float(np.linalg.norm(H2[key]["pos"] - H0[key]["pos"]))
        if mv > worst_move:
            worst_move, worst_key = mv, key
    moved_ok = worst_move <= 0.05
    log("RESIDUAL worst move of any other kept feature: %.3f mm (%s): %s" % (worst_move, worst_key,
                                                                             "PASS" if moved_ok else "FAIL"))
    ok = ok and err <= 0.1 and moved_ok
    log("SENSE %s" % ("PASS" if ok else "FAIL"))
    return ok


def print_contact(code="tar", fields=None, meshes=None, log=print):
    """--contact: the joint surfaces tagged by contact with their partner bone, each region's area in mm2, and the
    calcaneus's cuboid surface before (the forward-facing normals of the first half) and after the contact tag."""
    if fields is None:
        fields = avg_frame.template(code, log=lambda *a: None)
    if meshes is None:
        meshes = {b: avg_frame.fine_mesh(fields[b]) for b in avg_frame.group(code)["bones"]}
    tg = tags(code, fields, meshes)
    talus = _Bone("talus", meshes["talus"][0], meshes["talus"][1])
    calc = _Bone("calcaneus", meshes["calcaneus"][0], meshes["calcaneus"][1])
    pm = _pair_table(meshes)
    import foot
    head = _mask_of(talus, tg["talus/head"]["vertices"])
    before = {}
    cub_c = (calc.nb[:, 2] > CONVEX_NORMAL) & (calc.vb[:, 2] > calc.zhi - ANTERIOR_SHARE * calc.length)
    before["calcaneus/cuboid surface"] = calc.comp(cub_c)
    nav_c = head & (talus.nb @ _head_q(talus, _talus_build())[2][:, 2] > CONVEX_NORMAL)
    before["talus/navicular surface"] = talus.comp(nav_c)
    for k, nm in enumerate(["posterior", "middle", "anterior"]):
        up = calc.nb[:, 1] > 0.3
        before["calcaneus/%s talar facet" % nm] = calc.comp(up & _inside(calc.vb[:, 0], calc.vb[:, 2], foot.CALC_FACETS[k]))
    joint = ["talus/navicular surface", "talus/posterior calcaneal facet", "talus/middle calcaneal facet",
             "talus/anterior calcaneal facet", "calcaneus/cuboid surface", "calcaneus/posterior talar facet",
             "calcaneus/middle talar facet", "calcaneus/anterior talar facet"]
    log("CONTACT contact distances (mm): talus-calcaneus %.2f, talus-navicular %.2f, calcaneus-cuboid %.2f"
        % (pm.get("talus_calc", float("nan")), pm.get("talus_nav", float("nan")), pm.get("calc_cub", float("nan"))))
    for key in joint:
        tag = _tag_of(tg, key)
        b = before.get(key)
        bone = key.split("/")[0]
        Sb = talus if bone == "talus" else calc
        if bone == "talus" and key != "talus/navicular surface":
            before_txt = "unchanged (contact with the calcaneal facets in the first half)"
        elif b is not None and len(b):
            before_txt = "%d vertices, %.2f mm2" % (len(b), _tri_area(Sb, b))
        else:
            before_txt = "none"
        if tag is None:
            log("CONTACT %-36s before %s  after MISSING" % (key, before_txt))
        else:
            log("CONTACT %-36s before %s  after %d vertices, %.2f mm2 (tagged by contact)"
                % (key, before_txt, int(tag["size"]), tag["area"]))
    tag = _tag_of(tg, "calcaneus/cuboid surface")
    if tag is not None:
        log("CUBOID before (forward-facing normals): %d vertices; after (contact with the cuboid): %d vertices, %.2f mm2"
            % (len(before["calcaneus/cuboid surface"]), int(tag["size"]), tag["area"]))
    return tg


# ---------------------------------------------------------------------------------------------- command line
if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser(description="the named features of the group's bones (table, tags)")
    ap.add_argument("--table", action="store_true")
    ap.add_argument("--tags", action="store_true")
    ap.add_argument("--masks", action="store_true")
    ap.add_argument("--spacing", action="store_true")
    ap.add_argument("--contact", action="store_true")
    ap.add_argument("--detect", action="store_true")
    ap.add_argument("--joint", action="store_true")
    ap.add_argument("--a6", action="store_true")
    ap.add_argument("--sense", action="store_true")
    ap.add_argument("--code", default="tar")
    a = ap.parse_args()
    if not any(getattr(a, k) for k in ("table", "tags", "masks", "spacing", "contact", "detect", "joint", "a6", "sense")):
        ap.error("give one of --table --tags --masks --spacing --contact --detect --joint --a6 --sense")
    failed = False
    if a.joint:
        ok, _ = joint_toy()
        failed = failed or not ok
    if a.table or a.tags or a.masks or a.spacing or a.contact or a.detect or a.a6 or a.sense:
        fields = avg_frame.template(a.code)
        meshes = {b: avg_frame.fine_mesh(fields[b]) for b in avg_frame.group(a.code)["bones"]}
    if a.table:
        print_table(a.code, fields, meshes)
    if a.tags:
        print_tags(a.code, fields, meshes)
    if a.masks:
        print_masks(a.code, fields, meshes)
    if a.contact:
        print_contact(a.code, fields, meshes)
    if a.detect:
        ok = print_detect(a.code, fields, meshes)
        failed = failed or not ok
    if a.a6:
        verdict, _ = check_A6({"group": a.code, "fields": fields, "meshes": meshes})
        failed = failed or verdict != "PASS"
    if a.sense:
        ok = sense_test(a.code, fields, meshes)
        failed = failed or not ok
    if a.spacing:
        ok, _ = check_spacing(a.code, fields, meshes)
        failed = failed or not ok
    if failed:
        sys.exit(1)
