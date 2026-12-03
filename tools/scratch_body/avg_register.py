"""avg_register.py: registration of a 3D source for the all-sources average (CONSENSUS.md sections 2.1, 2.3, 3, 3.2,
3.4 and 8.1).

surface_points() samples a mesh by area, with each point's face normal (2.3). mirror() is a point set seen in a
mirror (2.1). similarity() is stage R-a: one similarity for the whole group, fitted on the source as labelled and on
its mirror image, with the side verdict (gate g5) and the gate g1. articulated() is stage R-b: each bone's rigid
motion against the group, the source's posture; a bone the source does not show abstains and is held to the group.
nonrigid() is stage R-c: the source brought back into the template's frame and posture, avg_bspline.fit on every
lattice, the displacement at the template's points split by level, the vote weight per level (3.2, 3.4) and the gate
g2. allowed_levels() is 3.2's rule of who may vote at which level.

Every length the gates judge by is in the template's mm (3.4, 'Ruled after T6a'): the fitted scale s carries a source
given in other units, so g1, g5 and R-b's view coverage divide by s or count within a distance times s, and R-a
refuses what it cannot judge (values that are not finite, a shared bone of fewer than 3 points, a scale that is not
finite or below S_MIN).

A point set is a dict with 'p' (n, 3) in mm, 'n' (n, 3) unit normals and 'bone' (n,) integer labels that mean the same
on both sides. The map found is template to source: y = s R p + t for the group and, for bone b,
y = s R (R_b p + t_b) + t.

Every term is label-matched (a point reads only the other side's points of its own bone) and two-sided (the template
against the source and the source against the template, each side counting half), so a source that shows only a part
of a bone, or a bone under the wrong label, cannot hide behind the side that happens to fit.
"""
import itertools
import math

import numpy as np
from scipy.optimize import least_squares
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation

# called through the module (B.fit, B.evaluate, B.grad), so a wrapped avg_bspline.fit is the one R-c calls
import avg_bspline as B

TRIM = 0.10            # the worst tenth of each side is left out of the second solve
F_SCALE = 1.0          # mm: soft_l1's scale, the residual beyond which a point pulls only linearly
SIM_NFEV = 50          # R-a: function evaluations per solve
ART_NFEV = 20          # R-b: function evaluations per solve
SIDE_MM = 0.3          # g5: a mirrored fit better by this much says the side label is wrong
VIEW_MM = 3.0          # R-b: a template point is seen when the source's bone is within this
VIEW_FRAC = 0.5        # R-b: a bone with less than this share of its points seen is out of view
G1_RMS = 3.0           # g1: the trimmed rms, mm
G1_MM = 2.0            # g1: a template point is covered when the source's bone is within this
G1_FRAC = 0.70         # g1: the share of template points that must be covered
MAX_PER_BONE = 6000    # a source's points per bone in a solve; the gates' counts read the whole source
S_MIN = 1e-6           # R-a: a starting or fitted scale below this (or not finite) cannot be judged and is refused
MIN_BONE = 3           # R-a: a bone both sides share needs this many points on each side

_FLIPS = ((1.0, 1.0, 1.0), (1.0, -1.0, -1.0), (-1.0, 1.0, -1.0), (-1.0, -1.0, 1.0))


# ---------------------------------------------------------------- point sets

def surface_points(V, F, spacing=0.5, seed=0):
    """Points spread over a mesh by area, about one per spacing**2, each with its face's unit normal.

    The normal follows the winding (cross(b - a, c - a)), so a mesh wound outward gives outward normals. Faces of no
    area are dropped: they hold no point and have no normal.
    """
    V = np.asarray(V, np.float64)
    F = np.asarray(F, np.int64).reshape(-1, 3)
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    cr = np.cross(b - a, c - a)
    area = 0.5 * np.linalg.norm(cr, axis=1)
    ok = area > 0
    if not ok.any():
        raise ValueError('the mesh has no face of positive area')
    a, b, c, cr, area = a[ok], b[ok], c[ok], cr[ok], area[ok]
    total = float(area.sum())
    n = max(1, int(round(total / float(spacing) ** 2)))
    rng = np.random.default_rng(seed)
    k = rng.choice(len(area), n, p=area / total)
    # the square-root rule: uniform over the triangle without rejecting or folding
    s1 = np.sqrt(rng.random(n))[:, None]
    r2 = rng.random(n)[:, None]
    p = (1 - s1) * a[k] + s1 * (1 - r2) * b[k] + s1 * r2 * c[k]
    return {'p': p, 'n': cr[k] / (2.0 * area[k])[:, None]}


def mirror(src):
    """The point set seen in the mirror x -> -x: a new dict, the input untouched.

    For a mesh the faces' winding would be flipped; for points, negating the normals' x is the same thing.
    """
    out = dict(src)
    for key in ('p', 'n'):
        a = np.array(src[key], dtype=np.float64, copy=True)
        a[:, 0] *= -1.0
        out[key] = a
    return out


def _arrays(ps):
    return (np.asarray(ps['p'], np.float64).reshape(-1, 3), np.asarray(ps['n'], np.float64).reshape(-1, 3),
            np.asarray(ps['bone']).reshape(-1).astype(np.int64))


def _thin(P, N, label):
    """Indices (into the bone's rows P, N) of at most MAX_PER_BONE of a bone's source points, chosen once.

    The rows are first put in the order of their coordinates (points, then normals as a tie-break) and the choice is
    seeded by the bone's label only, so the same source is thinned to the same points in every stage and every run,
    whatever order its rows come in. A bone at or under the cap keeps every row as given."""
    n = len(P)
    if n <= MAX_PER_BONE:
        return np.arange(n)
    P, N = np.asarray(P, np.float64), np.asarray(N, np.float64)
    # lexsort's last key is the primary one: the point's x, y, z, then the normal's x, y, z
    order = np.lexsort((N[:, 2], N[:, 1], N[:, 0], P[:, 2], P[:, 1], P[:, 0]))
    pick = np.sort(np.random.default_rng(abs(int(label))).choice(n, MAX_PER_BONE, replace=False))
    return order[pick]


def _covered(X, src_p, mm):
    """How many of the points X lie within mm of the points src_p (the whole source's bone)."""
    if len(X) == 0 or len(src_p) == 0:
        return 0
    d, _ = cKDTree(src_p).query(X, distance_upper_bound=mm * (1 + 1e-9))
    return int((d <= mm).sum())


# ---------------------------------------------------------------- the two-sided point-to-plane problem

def _jr(w):
    """The right Jacobian of the rotation vector: d(R(w) u) / dw = -R(w) [u]x Jr(w)."""
    th = float(np.linalg.norm(w))
    K = np.array([[0.0, -w[2], w[1]], [w[2], 0.0, -w[0]], [-w[1], w[0], 0.0]])
    if th < 1e-6:
        return np.eye(3) - 0.5 * K + K @ K / 6.0
    return np.eye(3) - (1 - math.cos(th)) / th ** 2 * K + (th - math.sin(th)) / th ** 3 * (K @ K)


class _Pair:
    """Template points A (normals MA) and source points Q (normals NQ) of the bones both have, in coordinates the
    caller centred, with the unknowns x = (rotation vector w, shift d[, log scale u]):

      template side   r = k NQ_near . (sc Rw A + d - Q_near)
      source side     r = k sc MA_near . (Rw^T (Q - d) / sc - A_near)

    sc = sc0 exp(u) when the scale is free (R-a), 1 when it is not (R-b); k puts both sides in the template's mm
    (1/sc0 for R-a, 1 for R-b, whose source is already in the template's frame).
    The nearest points are looked up again at every evaluation, each in its own bone's tree, and held still within
    the Jacobian (the usual closest-point linearisation).
    """

    def __init__(self, A, MA, LA, Q, NQ, LQ, bones, sc0=1.0, k=1.0, free_scale=True):
        self.A, self.MA, self.Q, self.NQ = A, MA, Q, NQ
        self.sc0, self.k, self.free = float(sc0), float(k), bool(free_scale)
        self.nt, self.ns = len(A), len(Q)
        self.groups = []
        for b in bones:
            ia, iq = np.flatnonzero(LA == b), np.flatnonzero(LQ == b)
            self.groups.append((ia, iq, cKDTree(A[ia]), cKDTree(Q[iq])))
        self.keep_t = np.ones(self.nt, bool)
        self.keep_s = np.ones(self.ns, bool)

    def nx(self):
        return 7 if self.free else 6

    def _parts(self, x):
        Rw = Rotation.from_rotvec(x[:3]).as_matrix()
        sc = self.sc0 * math.exp(x[6]) if self.free else 1.0
        return Rw, x[3:6], sc

    def _match(self, Rw, d, sc):
        X = sc * self.A @ Rw.T + d                    # the template in the source's coordinates
        G = (self.Q - d) @ Rw                         # the source turned back: Rw^T (Q - d), still at its own size
        jt = np.empty(self.nt, np.int64)              # each template point's nearest source point
        js = np.empty(self.ns, np.int64)              # each source point's nearest template point
        for ia, iq, ta, tq in self.groups:
            jt[ia] = iq[tq.query(X[ia])[1]]
            js[iq] = ia[ta.query(G[iq] / sc)[1]]
        return X, G, jt, js

    def raw(self, x):
        """The unweighted residuals of every point: (template side, source side), in the template's mm."""
        Rw, d, sc = self._parts(x)
        X, G, jt, js = self._match(Rw, d, sc)
        rt = self.k * np.einsum('ij,ij->i', self.NQ[jt], X - self.Q[jt])
        rs = self.k * np.einsum('ij,ij->i', self.MA[js], G - sc * self.A[js])
        return rt, rs

    def _weights(self):
        nt, ns = int(self.keep_t.sum()), int(self.keep_s.sum())
        N = nt + ns
        return math.sqrt(N / (2.0 * max(nt, 1))), math.sqrt(N / (2.0 * max(ns, 1)))

    def fun(self, x):
        rt, rs = self.raw(x)
        wt, ws = self._weights()
        return np.concatenate([wt * rt[self.keep_t], ws * rs[self.keep_s]])

    def jac(self, x):
        Rw, d, sc = self._parts(x)
        X, G, jt, js = self._match(Rw, d, sc)
        Jr = _jr(x[:3])
        wt, ws = self._weights()
        kt, ks = self.keep_t, self.keep_s
        n1 = int(kt.sum())
        J = np.empty((n1 + int(ks.sum()), self.nx()))
        # template side
        A, Nq = self.A[kt], self.NQ[jt[kt]]
        H = Nq @ Rw                                   # Rw^T n
        J[:n1, :3] = (wt * self.k * sc) * np.cross(A, H) @ Jr
        J[:n1, 3:6] = (wt * self.k) * Nq
        # source side
        Mj, Aj, Gk = self.MA[js[ks]], self.A[js[ks]], G[ks]
        J[n1:, :3] = (ws * self.k) * np.cross(Mj, Gk) @ Jr
        J[n1:, 3:6] = -(ws * self.k) * Mj @ Rw.T
        if self.free:
            J[:n1, 6] = (wt * self.k) * np.einsum('ij,ij->i', Nq, X[kt] - d)
            J[n1:, 6] = -(ws * self.k * sc) * np.einsum('ij,ij->i', Mj, Aj)
        return J

    def cost(self, x):
        """The soft_l1 cost least_squares minimises, with whatever points are kept now."""
        z = (self.fun(x) / F_SCALE) ** 2
        return float(0.5 * F_SCALE ** 2 * np.sum(2.0 * (np.sqrt(1.0 + z) - 1.0)))

    def _solve(self, x, nfev):
        return least_squares(self.fun, x, jac=self.jac, method='trf', loss='soft_l1', f_scale=F_SCALE,
                             x_scale='jac', max_nfev=nfev).x

    def solve(self, x0, nfev):
        """Solve with every point, drop each side's worst TRIM by |r|, solve again from there.
        Returns (x, rms of the kept residuals, median |r| of every point)."""
        self.keep_t[:] = True
        self.keep_s[:] = True
        x = self._solve(np.asarray(x0, np.float64), nfev)
        rt, rs = self.raw(x)
        q = 100.0 * (1.0 - TRIM)
        self.keep_t = np.abs(rt) <= np.percentile(np.abs(rt), q)
        self.keep_s = np.abs(rs) <= np.percentile(np.abs(rs), q)
        x = self._solve(x, nfev)
        rt, rs = self.raw(x)
        kept = np.concatenate([rt[self.keep_t], rs[self.keep_s]])
        rms = float(np.sqrt(np.mean(kept ** 2)))
        median = float(np.median(np.abs(np.concatenate([rt, rs]))))
        self.keep_t = np.ones(self.nt, bool)
        self.keep_s = np.ones(self.ns, bool)
        return x, rms, median


# ---------------------------------------------------------------- R-a

def _axes(P):
    """Centroid, principal axes (columns, largest spread first, a proper basis) and the spreads."""
    c = P.mean(0)
    w, E = np.linalg.eigh(np.cov((P - c).T))
    order = np.argsort(w)[::-1]
    w, E = w[order], E[:, order]
    if np.linalg.det(E) < 0:
        E[:, 2] *= -1.0
    return c, E, np.maximum(w, 0.0)


def _finite(arrs):
    """Refuse a point set that holds a value that is not finite: no distance to it, and so no gate, can be judged."""
    for what, a in arrs:
        if not np.all(np.isfinite(a)):
            raise ValueError('%s hold a value that is not finite (%d of them)' % (what, int((~np.isfinite(a)).sum())))


def _scale_ok(s, what):
    """Refuse a scale that is not finite or below S_MIN: every gate divides by it."""
    if not (math.isfinite(s) and s >= S_MIN):
        raise ValueError('the %s scale %r is not finite or below %g, so the source cannot be judged'
                         % (what, s, S_MIN))


def _shared(tpl, src):
    tp, tn, tb = _arrays(tpl)
    sp, sn, sb = _arrays(src)
    _finite((("the template's points", tp), ("the template's normals", tn), ("the source's points", sp),
             ("the source's normals", sn)))
    bones = sorted(set(tb.tolist()) & set(sb.tolist()))
    if not bones:
        raise ValueError('the source shares no bone with the template')
    for b in bones:
        nt, ns = int((tb == b).sum()), int((sb == b).sum())
        if min(nt, ns) < MIN_BONE:
            raise ValueError('bone %d has %d points in the template and %d in the source; at least %d are needed on '
                             'each side' % (b, nt, ns, MIN_BONE))
    return tp, tn, tb, sp, sn, sb, bones


def _fit_similarity(tp, tn, tb, sp, sn, sb, bones):
    """R-a on one source as given: the seven numbers and the shared bones."""
    mt = np.isin(tb, bones)
    P, M, LA = tp[mt], tn[mt], tb[mt]
    ms = np.isin(sb, bones)
    ct, Et, wt = _axes(P)
    cs, Es, ws = _axes(sp[ms])
    s0 = math.sqrt(max(float(ws.sum()), 1e-300) / max(float(wt.sum()), 1e-300))
    _scale_ok(s0, 'starting')
    # the solve reads at most MAX_PER_BONE source points per bone
    pick = np.concatenate([np.flatnonzero(sb == b)[_thin(sp[sb == b], sn[sb == b], b)] for b in bones])
    Q, NQ, LQ = sp[pick] - cs, sn[pick], sb[pick]
    best = []
    for D in _FLIPS:
        R0 = Es @ np.diag(D) @ Et.T
        # k = 1/s0: the solver's residuals, soft_l1's F_SCALE and its stops read the template's mm (3.4)
        pair = _Pair((P - ct) @ R0.T, M @ R0.T, LA, Q, NQ, LQ, bones, sc0=s0, k=1.0 / s0, free_scale=True)
        best.append((pair.cost(np.zeros(7)), R0, pair))
    best.sort(key=lambda e: e[0])
    out = None
    for _, R0, pair in best[:2]:
        x, rms, median = pair.solve(np.zeros(7), SIM_NFEV)
        if out is None or rms < out['rms']:
            R = Rotation.from_rotvec(x[:3]).as_matrix() @ R0
            u = float(x[6])
            s = s0 * math.exp(u) if math.isfinite(u) and abs(u) < 700.0 else float('nan')   # no overflow
            _scale_ok(s, 'fitted')
            # rms and median back in the source's units (times the same s0 the residuals were divided by)
            out = {'R': R, 't': cs + x[3:6] - s * R @ ct, 's': float(s), 'rms': rms * s0, 'median': median * s0}
    # g1's coverage: the template's points against the whole source, bone by bone, within G1_MM of the template's mm
    # (G1_MM * s in the source's units)
    hit = 0
    for b in bones:
        X = out['s'] * tp[tb == b] @ out['R'].T + out['t']
        hit += _covered(X, sp[sb == b], G1_MM * out['s'])
    out['within2'] = hit / float(mt.sum())
    out['bones'] = [int(b) for b in bones]
    return out


def similarity(tpl, src, log=None):
    """Stage R-a: the group's similarity, template to source (y = s R p + t), with the gates g1 and g5.

    The fit runs on the source as labelled and on its mirror image; when the mirrored fit's median residual is better
    by SIDE_MM or more, the side label is not believed ('mislabelled'). The gates judge in the template's mm: each
    fit's median and the trimmed rms are divided by that fit's s ('rms' and 'median' themselves stay in the source's
    units), and within2 is the share of template points within G1_MM * s source units of the source's same bone.
    A value that is not finite, a shared bone of fewer than MIN_BONE points on either side and a scale that is not
    finite or below S_MIN are refused with a ValueError.
    """
    tp, tn, tb, sp, sn, sb, bones = _shared(tpl, src)
    res = _fit_similarity(tp, tn, tb, sp, sn, sb, bones)
    flip = np.array([-1.0, 1.0, 1.0])
    res['mirror'] = _fit_similarity(tp, tn, tb, sp * flip, sn * flip, sb, bones)
    med, med_m = res['median'] / res['s'], res['mirror']['median'] / res['mirror']['s']
    res['side'] = 'mislabelled' if med_m <= med - SIDE_MM else 'ok'
    res['g1'] = bool(res['rms'] / res['s'] <= G1_RMS and res['within2'] >= G1_FRAC)
    if log is not None:
        log("R-a: bones %s scale %.4f; in the template's mm rms %.3f median %.3f (mirrored %.3f); within2 %.3f "
            "side %s g1 %s" % (res['bones'], res['s'], res['rms'] / res['s'], med, med_m, res['within2'], res['side'],
                               res['g1']))
    return res


# ---------------------------------------------------------------- R-b

def articulated(tpl, src, sim, log=None):
    """Stage R-b: each bone's rigid motion against the group, y = s R (R_b p + t_b) + t with the group's s, R, t
    fixed. A bone the source shows too little of (or not at all) is out of view: it abstains, and its motion is
    held to the group's. A template point is seen when the source's bone is within VIEW_MM of the template's mm
    (VIEW_MM * s source units)."""
    tp, tn, tb = _arrays(tpl)
    sp, sn, sb = _arrays(src)
    R, t, s = np.asarray(sim['R'], np.float64), np.asarray(sim['t'], np.float64), float(sim['s'])
    out, notes = {}, []
    for b in sorted(set(tb.tolist())):
        ia, iq = tb == b, sb == b
        rec = {'R': np.eye(3), 't': np.zeros(3), 'angle': 0.0, 'shift': 0.0, 'frac': 0.0, 'in_view': False}
        if iq.any():
            P, c = tp[ia], tp[ia].mean(0)
            pick = np.flatnonzero(iq)[_thin(sp[iq], sn[iq], b)]
            # the source pulled into the group's template frame: the residuals are in the template's mm (3.4)
            Q = ((sp[pick] - t) @ R) / s - c
            NQ = sn[pick] @ R
            lab = np.zeros(len(P), np.int64)
            pair = _Pair(P - c, tn[ia], lab, Q, NQ, np.zeros(len(Q), np.int64), [0], k=1.0, free_scale=False)
            x, rms, median = pair.solve(np.zeros(6), ART_NFEV)
            Rb = Rotation.from_rotvec(x[:3]).as_matrix()
            tb_ = c + x[3:6] - Rb @ c
            Y = s * (P @ Rb.T + tb_) @ R.T + t
            frac = _covered(Y, sp[iq], VIEW_MM * s) / float(len(P))   # VIEW_MM in the template's mm
            rec['frac'] = float(frac)
            if frac >= VIEW_FRAC:
                rec = {'R': Rb, 't': tb_,
                       'angle': float(np.degrees(np.linalg.norm(Rotation.from_matrix(Rb).as_rotvec()))),
                       'shift': float(np.linalg.norm(Rb @ c + tb_ - c)), 'frac': float(frac), 'in_view': True,
                       'rms': rms * s, 'median': median * s}       # in the source's units
        out[int(b)] = rec
        notes.append('%d %s %.2f' % (b, 'in view' if rec['in_view'] else 'held', rec['frac']))
    if log is not None:
        log('R-b: bone, state, frac: ' + '; '.join(notes))
    return {'bones': out}


# ---------------------------------------------------------------- R-c

VOTE_ALONG = 1.5       # 3.4: a source point of the bone within this along the template's normal ...
VOTE_ACROSS = 1.0      # ... and within this across it (a cylinder, ruled with T6b)
FOV_MM = 3.0           # 3.4: a voting point lies at least this far inside the source's field of view
ERODE_MM = 1.0         # 3.4: the least erosion radius; a bone's median sample spacing when that is larger
SMOOTH_MM = 1.0        # 3.4: the Gaussian's sigma, over the same bone's points within 3 sigma
G2_MEDIAN = 0.5        # g2: the two-way residual's median, mm
G2_P95 = 1.5           # g2: its p95 for a source sampled at 1 mm or finer
G2_P95_COARSE = 2.0    # g2: its p95 for a coarser source
G2_JAC = 0.3           # g2: the least det(I + grad u)
G2_SMALL_MEDIAN = 0.4  # g2 for a class of one or two members (8.1)
G2_SMALL_P95 = 1.2
RESOLUTION = {'intensity': 2.0, 'mask': 3.0, 'mesh': 3.0}   # 3.2: a level L needs spacing <= L / this


def allowed_levels(levels, kind, spacing):
    """The levels (in the order given) a source of this kind and spacing (mm) may vote at (3.2): a picture at 8 mm
    only; surfaces from intensities at spacing <= L/2; from masks, and meshes (median edge), at spacing <= L/3."""
    if kind == 'picture':
        return [float(L) for L in levels if float(L) == 8.0]
    if not isinstance(kind, str) or kind not in RESOLUTION:
        raise ValueError('allowed_levels: unknown kind %r (kinds are picture, %s)'
                         % (kind, ', '.join(sorted(RESOLUTION))))
    sp = float(spacing)
    if not (math.isfinite(sp) and sp > 0):
        raise ValueError('allowed_levels: the spacing %r is not a positive length' % (spacing,))
    return [float(L) for L in levels if sp <= float(L) / RESOLUTION[kind]]


def _unit(v):
    v = np.asarray(v, np.float64)
    return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-12)


def _posture_free(src, sim, art):
    """The source in the template's frame and posture (section 3, 'Posture is taken out before shape'): a point q of
    bone b goes to R_b^T (R^T (q - t) / s - t_b), its normal m to R_b^T R^T m. Only the bones R-b found in view are
    kept (ruled with T6b), in the source's order. Returns (the posture-free point set, {label: in view})."""
    R, t, s = np.asarray(sim['R'], np.float64), np.asarray(sim['t'], np.float64), float(sim['s'])
    _scale_ok(s, 'similarity')
    p = np.asarray(src['p'], np.float64).reshape(-1, 3)
    n = _unit(np.asarray(src['n'], np.float64).reshape(-1, 3))
    sb = np.asarray(src['bone']).reshape(-1).astype(np.int64)
    keep = np.zeros(len(p), bool)
    P, N = np.zeros_like(p), np.zeros_like(n)
    in_view = {}
    for b, rec in art['bones'].items():
        in_view[int(b)] = bool(rec['in_view'])
        if not rec['in_view']:
            continue
        m = sb == int(b)
        Rb, tb = np.asarray(rec['R'], np.float64), np.asarray(rec['t'], np.float64)
        P[m] = (((p[m] - t) @ R) / s - tb) @ Rb
        N[m] = (n[m] @ R) @ Rb
        keep |= m
    if not keep.any():
        raise ValueError('no bone of the source is in view')
    out = {'p': P[keep], 'n': N[keep], 'bone': sb[keep].copy()}
    _finite((("the source's points", out['p']), ("the source's normals", out['n'])))
    return out, in_view


def _image(X, tb, sim, art):
    """Template-frame points X of bones tb in the source's own coordinates: y = s R (R_b X + t_b) + t."""
    R, t, s = np.asarray(sim['R'], np.float64), np.asarray(sim['t'], np.float64), float(sim['s'])
    out = s * X @ R.T + t                             # a bone R-b does not list moves with the group
    for b, rec in art['bones'].items():
        m = tb == int(b)
        out[m] = s * (X[m] @ np.asarray(rec['R'], np.float64).T + np.asarray(rec['t'], np.float64)) @ R.T + t
    return out


def _pairs(lists):
    """query_ball_point's lists as two flat index arrays (row, neighbour)."""
    cnt = np.fromiter((len(x) for x in lists), np.int64, len(lists))
    rows = np.repeat(np.arange(len(lists), dtype=np.int64), cnt)
    cols = np.fromiter(itertools.chain.from_iterable(lists), np.int64, int(cnt.sum()))
    return rows, cols


def _vote_mask(X, tn, tb, srcT, in_view, fov, image):
    """3.4's 0/1 condition at each template point k of bone b (read as ruled with T6b): b is in view; a source point
    of b lies within VOTE_ALONG along n_k of X_k and within VOTE_ACROSS across it; and, with a field of view (lo, hi)
    in the source's own coordinates, X_k's image lies at least FOV_MM inside it on every axis."""
    mask = np.zeros(len(X), bool)
    reach = math.hypot(VOTE_ALONG, VOTE_ACROSS) * (1 + 1e-9)   # the cylinder lies inside this ball, rim included
    for b in np.unique(tb):
        if not in_view.get(int(b), False):
            continue
        it = np.flatnonzero(tb == b)
        q = srcT['p'][srcT['bone'] == b]
        if not len(q):
            continue
        rows, cols = _pairs(cKDTree(q).query_ball_point(X[it], reach))
        if not len(rows):
            continue
        nk = tn[it][rows]
        d = q[cols] - X[it][rows]
        al = np.einsum('ij,ij->i', d, nk)
        ac = np.linalg.norm(d - al[:, None] * nk, axis=1)
        hit = (np.abs(al) <= VOTE_ALONG) & (ac <= VOTE_ACROSS)
        mask[it] = np.bincount(rows[hit], minlength=len(it)) > 0
    if fov is not None:
        lo = np.asarray(fov[0], np.float64).reshape(3)
        hi = np.asarray(fov[1], np.float64).reshape(3)
        Y = image(X)
        mask &= np.all((Y >= lo + FOV_MM) & (Y <= hi - FOV_MM), axis=1)
    return mask


def _fade(P, tb, mask):
    """3.4's weight from the 0/1 mask, bone by bone on the template's points P: eroded (a point keeps 1 only if every
    point of its bone within r_b is 1, r_b the larger of ERODE_MM and the bone's median distance to the nearest other
    point, so at least one ring goes), then a Gaussian of SMOOTH_MM over the bone's points within 3 SMOOTH_MM,
    normalised, so a vote fades in and out instead of switching."""
    a = np.zeros(len(P))
    for b in np.unique(tb):
        ix = np.flatnonzero(tb == b)
        Q = P[ix]
        tree = cKDTree(Q)
        r = ERODE_MM
        if len(Q) > 1:
            r = max(ERODE_MM, float(np.median(tree.query(Q, 2)[0][:, 1])))
        mb = mask[ix]
        rows, cols = _pairs(tree.query_ball_point(Q, r))
        e = (np.bincount(rows[~mb[cols]], minlength=len(Q)) == 0).astype(np.float64)
        rows, cols = _pairs(tree.query_ball_point(Q, 3.0 * SMOOTH_MM))
        w = np.exp(-0.5 * (np.linalg.norm(Q[cols] - Q[rows], axis=1) / SMOOTH_MM) ** 2)
        a[ix] = np.bincount(rows, w * e[cols], len(Q)) / np.bincount(rows, w, len(Q))
    return a


def _g2(levels, P, tn, tb, X, srcT, in_view, spacing, small):
    """Gate g2 (8.1, read as ruled with T6b): the two-way point-to-plane residual over the in-view bones, pooled.
    Template side: each template point whose nearest source point of its bone is within VIEW_MM, on that point's
    normal; source side: every source point against its nearest warped template point of the bone, on the warped
    normal (I + grad u)^-T n. With the least det(I + grad u) over those bones' template points."""
    G = B.grad(levels, P)
    J = np.linalg.det(np.eye(3) + G)
    nW = _unit(np.einsum('nji,nj->ni', np.linalg.inv(np.eye(3) + G), tn))
    res, jac = [], []
    for b in np.unique(tb):
        ms = srcT['bone'] == b
        if not in_view.get(int(b), False) or not ms.any():
            continue
        it = np.flatnonzero(tb == b)
        q, qn = srcT['p'][ms], srcT['n'][ms]
        d, j = cKDTree(q).query(X[it])
        near = d <= VIEW_MM
        res.append(np.abs(np.einsum('ij,ij->i', qn[j[near]], X[it][near] - q[j[near]])))
        _, v = cKDTree(X[it]).query(q)
        res.append(np.abs(np.einsum('ij,ij->i', nW[it][v], q - X[it][v])))
        jac.append(J[it])
    r = np.concatenate(res)
    if small:
        lm, lp = G2_SMALL_MEDIAN, G2_SMALL_P95
    else:
        lm, lp = G2_MEDIAN, (G2_P95 if spacing <= 1.0 else G2_P95_COARSE)
    med, p95, jmin = float(np.median(r)), float(np.percentile(r, 95)), float(np.concatenate(jac).min())
    return {'median': med, 'p95': p95, 'jac_min': jmin, 'limit_median': lm, 'limit_p95': lp,
            'ok': bool(med <= lm and p95 <= lp and jmin >= G2_JAC)}


def nonrigid(tpl, src, sim, art, lats, kind, spacing, fov=None, small=False, log=None):
    """Stage R-c: the source's shape as a displacement of the template's points, level by level.

    tpl: the template's sample points (p, n, bone); src: the source as given to R-a and R-b; sim, art: their results;
    lats: {L: avg_bspline Lattice}; kind ('intensity', 'mask', 'mesh' or 'picture') and spacing (mm) say which levels
    it may vote at (3.2); fov: an optional box (lo, hi) in the source's own coordinates; small: the source's class has
    one or two members (g2's tighter limits). The source is brought into the template's frame and posture (the bones
    out of view dropped) and avg_bspline.fit is run on every lattice, coarsest first, with its defaults: every level
    is fitted, and 3.2 limits only the vote. Returns {'levels', 'u' {L: (n, 3)}, 'a' {L: (n,)}, 'allowed', 'mask',
    'g2', 'info', 'in_view'}, every L a float.
    """
    Ls = sorted((float(L) for L in lats), reverse=True)
    allowed = allowed_levels(Ls, kind, spacing)
    tp, tn, tb = _arrays(tpl)
    _finite((("the template's points", tp), ("the template's normals", tn)))
    srcT, in_view = _posture_free(src, sim, art)
    levels, info = B.fit([lats[L] for L in Ls], {'p': tp, 'n': tn, 'bone': tb}, srcT)
    u = {float(lat.L): B.evaluate([(lat, c)], tp) for lat, c in levels}
    X = tp + sum(u[float(lat.L)] for lat, _ in levels)
    nt = _unit(tn)
    mask = _vote_mask(X, nt, tb, srcT, in_view, fov, lambda Z: _image(Z, tb, sim, art))
    fade = _fade(tp, tb, mask)
    a = {L: (fade.copy() if L in allowed else np.zeros(len(tp))) for L in u}
    g2 = _g2(levels, tp, nt, tb, X, srcT, in_view, float(spacing), bool(small))
    if log is not None:
        log('R-c: in view %s; allowed %s; voting at %d of %d points (mask %d); g2 median %.3f p95 %.3f '
            '(limits %.1f %.1f) jac %.3f ok %s' % (in_view, allowed, int((fade > 0).sum()), len(tp), int(mask.sum()),
                                                  g2['median'], g2['p95'], g2['limit_median'], g2['limit_p95'],
                                                  g2['jac_min'], g2['ok']))
    return {'levels': levels, 'u': u, 'a': a, 'allowed': allowed, 'mask': mask, 'g2': g2, 'info': info,
            'in_view': in_view}
