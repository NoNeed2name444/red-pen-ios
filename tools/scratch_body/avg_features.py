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

    def __init__(self, bone, v, f):
        self.bone = bone
        self.v = np.asarray(v, float)
        self.f = np.asarray(f)
        self.R, self.t = _frame(bone)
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


def _walk(idx, A, P):
    """A closed boundary (vertex indices) in the order of its own edges: from one vertex to the nearest unvisited
    boundary neighbour, until the walk returns. An outline with holes or pieces yields its longest run."""
    idx = np.asarray(idx, int)
    if len(idx) < 3:
        return idx
    on = set(idx.tolist())
    seen = {int(idx[0])}
    order = [int(idx[0])]
    cur = int(idx[0])
    while True:
        nb = [j for j in A.indices[A.indptr[cur]:A.indptr[cur + 1]] if j in on and j not in seen]
        if not nb:
            break
        nxt = min(nb, key=lambda j: np.linalg.norm(P[j] - P[cur]))
        seen.add(nxt)
        order.append(nxt)
        cur = nxt
    return np.asarray(order, int)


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
    loop = _walk(g.boundary(tro), g.A, g.vb)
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
    talus = _talus_build()
    q, outward, AX = _head_q(g, talus)
    fwd = g.nb @ AX[:, 2]
    hd = _need(done, "talus/head")["vertices"]
    m = np.zeros(len(g.v), bool)
    m[hd] = True
    cand = m & (fwd > CONVEX_NORMAL)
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
    cand = up & inside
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
    cand = (g.nb[:, 2] > CONVEX_NORMAL) & (g.vb[:, 2] > g.zhi - ANTERIOR_SHARE * g.length)
    return _tag_region(g, g.comp(cand))


def rule_calc_anterior_tubercle(g, done):
    cand = np.flatnonzero((g.nb[:, 1] < -0.3) & (g.vb[:, 2] > g.zlo + (1 - ANTERIOR_SHARE) * g.length))
    return _tag_point(g, _argmax(cand, -g.vb[:, 1], "the anterior tubercle"))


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
    t, c = bones["talus"], bones["calcaneus"]
    d, _ = cKDTree(c.v).query(t.v, k=1)
    return float(max(1.0, np.percentile(d, 5) * 1.5))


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
        win = min(6.0, 0.45 * d_bone) if d_bone is not None else 6.0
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
            reason = _overlap_reason(feats[a], feats[b]) or "UNEXPLAINED: no Gray 'on' relation between the two parts"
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
PALETTE = [(230, 60, 60), (60, 200, 90), (70, 140, 255), (250, 200, 40), (210, 80, 220), (60, 220, 220),
           (255, 140, 40), (160, 255, 120), (255, 255, 255), (150, 110, 255)]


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
    colour = {k: PALETTE[i % len(PALETTE)] for i, k in enumerate(names)}
    for bone, views in PICTURE_VIEWS.items():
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


# ---------------------------------------------------------------------------------------------- command line
if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser(description="the named features of the group's bones (table, tags)")
    ap.add_argument("--table", action="store_true")
    ap.add_argument("--tags", action="store_true")
    ap.add_argument("--masks", action="store_true")
    ap.add_argument("--spacing", action="store_true")
    ap.add_argument("--code", default="tar")
    a = ap.parse_args()
    if not (a.table or a.tags or a.masks or a.spacing):
        ap.error("give --table, --tags, --masks or --spacing")
    fields = avg_frame.template(a.code)
    meshes = {b: avg_frame.fine_mesh(fields[b]) for b in avg_frame.group(a.code)["bones"]}
    if a.table:
        print_table(a.code, fields, meshes)
    if a.tags:
        print_tags(a.code, fields, meshes)
    if a.masks:
        print_masks(a.code, fields, meshes)
    if a.spacing:
        ok, _ = check_spacing(a.code, fields, meshes)
        if not ok:
            sys.exit(1)
