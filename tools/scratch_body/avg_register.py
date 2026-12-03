"""avg_register.py: the rigid half of registration for the all-sources average (CONSENSUS.md sections 2.1, 2.3, 3
and 8.1).

surface_points() samples a mesh by area, with each point's face normal (2.3). mirror() is a point set seen in a
mirror (2.1). similarity() is stage R-a: one similarity for the whole group, fitted on the source as labelled and on
its mirror image, with the side verdict (gate g5) and the gate g1. articulated() is stage R-b: each bone's rigid
motion against the group, the source's posture; a bone the source does not show abstains and is held to the group.

A point set is a dict with 'p' (n, 3) in mm, 'n' (n, 3) unit normals and 'bone' (n,) integer labels that mean the same
on both sides. The map found is template to source: y = s R p + t for the group and, for bone b,
y = s R (R_b p + t_b) + t.

Every term is label-matched (a point reads only the other side's points of its own bone) and two-sided (the template
against the source and the source against the template, each side counting half), so a source that shows only a part
of a bone, or a bone under the wrong label, cannot hide behind the side that happens to fit.
"""
import math

import numpy as np
from scipy.optimize import least_squares
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation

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


def _thin(n, label):
    """Indices of at most MAX_PER_BONE of a bone's n source points, chosen once: the choice depends on the bone's
    label only, so the same source is thinned the same way in every stage and every run."""
    if n <= MAX_PER_BONE:
        return np.arange(n)
    return np.sort(np.random.default_rng(abs(int(label))).choice(n, MAX_PER_BONE, replace=False))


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

    sc = sc0 exp(u) when the scale is free (R-a), 1 when it is not (R-b); k puts both sides in the source's mm.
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
        """The unweighted residuals of every point: (template side, source side), in the source's mm."""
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


def _shared(tpl, src):
    tp, tn, tb = _arrays(tpl)
    sp, sn, sb = _arrays(src)
    bones = sorted(set(tb.tolist()) & set(sb.tolist()))
    if not bones:
        raise ValueError('the source shares no bone with the template')
    return tp, tn, tb, sp, sn, sb, bones


def _fit_similarity(tp, tn, tb, sp, sn, sb, bones):
    """R-a on one source as given: the seven numbers and the shared bones."""
    mt = np.isin(tb, bones)
    P, M, LA = tp[mt], tn[mt], tb[mt]
    ms = np.isin(sb, bones)
    ct, Et, wt = _axes(P)
    cs, Es, ws = _axes(sp[ms])
    s0 = math.sqrt(max(float(ws.sum()), 1e-300) / max(float(wt.sum()), 1e-300))
    # the solve reads at most MAX_PER_BONE source points per bone
    pick = np.concatenate([np.flatnonzero(sb == b)[_thin(int((sb == b).sum()), b)] for b in bones])
    Q, NQ, LQ = sp[pick] - cs, sn[pick], sb[pick]
    best = []
    for D in _FLIPS:
        R0 = Es @ np.diag(D) @ Et.T
        pair = _Pair((P - ct) @ R0.T, M @ R0.T, LA, Q, NQ, LQ, bones, sc0=s0, k=1.0, free_scale=True)
        best.append((pair.cost(np.zeros(7)), R0, pair))
    best.sort(key=lambda e: e[0])
    out = None
    for _, R0, pair in best[:2]:
        x, rms, median = pair.solve(np.zeros(7), SIM_NFEV)
        if out is None or rms < out['rms']:
            R = Rotation.from_rotvec(x[:3]).as_matrix() @ R0
            s = s0 * math.exp(x[6])
            out = {'R': R, 't': cs + x[3:6] - s * R @ ct, 's': float(s), 'rms': rms, 'median': median}
    # g1's coverage: the template's points against the whole source, bone by bone
    hit = 0
    for b in bones:
        X = out['s'] * tp[tb == b] @ out['R'].T + out['t']
        hit += _covered(X, sp[sb == b], G1_MM)
    out['within2'] = hit / float(mt.sum())
    out['bones'] = [int(b) for b in bones]
    return out


def similarity(tpl, src, log=None):
    """Stage R-a: the group's similarity, template to source (y = s R p + t), with the gates g1 and g5.

    The fit runs on the source as labelled and on its mirror image; when the mirrored fit's median residual is better
    by SIDE_MM or more, the side label is not believed ('mislabelled').
    """
    tp, tn, tb, sp, sn, sb, bones = _shared(tpl, src)
    res = _fit_similarity(tp, tn, tb, sp, sn, sb, bones)
    flip = np.array([-1.0, 1.0, 1.0])
    res['mirror'] = _fit_similarity(tp, tn, tb, sp * flip, sn * flip, sb, bones)
    res['side'] = 'mislabelled' if res['median'] - res['mirror']['median'] >= SIDE_MM else 'ok'
    res['g1'] = bool(res['rms'] <= G1_RMS and res['within2'] >= G1_FRAC)
    if log is not None:
        log('R-a: bones %s scale %.4f rms %.3f mm median %.3f mm (mirrored %.3f) within2 %.3f side %s g1 %s'
            % (res['bones'], res['s'], res['rms'], res['median'], res['mirror']['median'], res['within2'],
               res['side'], res['g1']))
    return res


# ---------------------------------------------------------------- R-b

def articulated(tpl, src, sim, log=None):
    """Stage R-b: each bone's rigid motion against the group, y = s R (R_b p + t_b) + t with the group's s, R, t
    fixed. A bone the source shows too little of (or not at all) is out of view: it abstains, and its motion is
    held to the group's."""
    tp, tn, tb = _arrays(tpl)
    sp, sn, sb = _arrays(src)
    R, t, s = np.asarray(sim['R'], np.float64), np.asarray(sim['t'], np.float64), float(sim['s'])
    out, notes = {}, []
    for b in sorted(set(tb.tolist())):
        ia, iq = tb == b, sb == b
        rec = {'R': np.eye(3), 't': np.zeros(3), 'angle': 0.0, 'shift': 0.0, 'frac': 0.0, 'in_view': False}
        if iq.any():
            P, c = tp[ia], tp[ia].mean(0)
            pick = np.flatnonzero(iq)[_thin(int(iq.sum()), b)]
            # the source pulled into the group's template frame; residuals times s are in the source's mm
            Q = ((sp[pick] - t) @ R) / s - c
            NQ = sn[pick] @ R
            lab = np.zeros(len(P), np.int64)
            pair = _Pair(P - c, tn[ia], lab, Q, NQ, np.zeros(len(Q), np.int64), [0], k=s, free_scale=False)
            x, rms, median = pair.solve(np.zeros(6), ART_NFEV)
            Rb = Rotation.from_rotvec(x[:3]).as_matrix()
            tb_ = c + x[3:6] - Rb @ c
            Y = s * (P @ Rb.T + tb_) @ R.T + t
            frac = _covered(Y, sp[iq], VIEW_MM) / float(len(P))
            rec['frac'] = float(frac)
            if frac >= VIEW_FRAC:
                rec = {'R': Rb, 't': tb_,
                       'angle': float(np.degrees(np.linalg.norm(Rotation.from_matrix(Rb).as_rotvec()))),
                       'shift': float(np.linalg.norm(Rb @ c + tb_ - c)), 'frac': float(frac), 'in_view': True,
                       'rms': rms, 'median': median}
        out[int(b)] = rec
        notes.append('%d %s %.2f' % (b, 'in view' if rec['in_view'] else 'held', rec['frac']))
    if log is not None:
        log('R-b: bone, state, frac: ' + '; '.join(notes))
    return {'bones': out}
