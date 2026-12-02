"""avg_bspline.py: the hierarchical cubic B-spline displacement that the average of all sources rests on
(CONSENSUS.md sections 1 "Lattices", 3 "The B-spline", 3.1, 4.5 steps 1 and 2; check A19).

A displacement is u(x) = sum over levels L of sum_j c_j^L beta3(x/L - j): cubic, C2, on lattices of step L mm (8, 4
and 2) over the group's box padded by 12 mm. Only the *active* control points of a lattice are unknowns: those whose
support (a cube of 4L) meets the template's 6 mm surface band. The rest are held at zero, and the active set is kept as
a bitmask so a rebuild does not depend on recomputing it.

What is here:
  Lattice                    a lattice of step L with its active set (bitmask to and from a dict)
  design(lat, P, d)          the sparse design matrix of points P (64 non-zeros per row before inactive columns drop)
  evaluate(levels, P)        u at points by ndimage.map_coordinates(order=3, prefilter=False)
  grad(levels, P)            grad u at points (n, 3, 3), G[i, a, b] = du_a / dx_b
  jacobian(levels, P)        det(I + grad u) and the largest singular value of grad u
  fit(lattices, tpl, src)    two-sided, label-matched point-to-plane fit, hierarchical (8, then 4 to what 8 left, ...)
  refit(lattices, P, U, w)   section 4.5 step 1: a given displacement at points fitted to the lattices, hierarchically
  mean_levels(list)          the mean of several donors' coefficients (equal to the mean of their displacements)
  warp_field(D, lo, h, lv)   D_W(x) = D(W^-1(x)) in z-slabs, fixed-point then Newton, with the largest residual
  penalty_at(L)              the membrane penalty at any step: 8, 4, 2 mm as given; other steps interpolated in log2(L)
  size_case / check_sizes    SIZES: A19a and A19c at a femur-sized box (16, 8, 4 mm) and an ossicle-sized one (1, 0.5,
                             0.25 mm); run by `python3 avg_bspline.py --sizes`
  check_A19(ctx)             the acceptance check (sub-checks a to e, LABEL, REFIT), run small; `--check` runs it

A "levels" value is a list of (Lattice, c) with c the active coefficients, shape (n_active, 3), in mm.
Only numpy and scipy. Fields are float32; no dense matrix is ever formed.
"""
import base64
import os
import resource
import sys
import time

import numpy as np
from scipy import ndimage as ndi, sparse
from scipy.sparse.linalg import LinearOperator, cg
from scipy.spatial import cKDTree

PAD = 12.0                                  # the group's box is padded by this much on every side (section 1)
BAND = 6.0                                  # control points whose support meets this surface band are active
LAMBDA = {8.0: 0.3, 4.0: 0.5, 2.0: 1.0}     # membrane penalty per level, times (data points / active coefficients)
REFIT_LAMBDA = 0.05                         # the refit's small penalty (4.5 step 1)
HUBER = 1.0                                 # mm
ROUNDS = 4                                  # Gauss-Newton rounds per level
CG_OPTS = dict(rtol=1e-6, atol=0.0, maxiter=400)
SLAB = 64                                   # z-planes per slab of the warp
FP_STEPS = 8                                # fixed-point steps of the inverse
NEWTON = 4                                  # Newton steps where the residual is still above NEWTON_TOL
NEWTON_TOL = 0.005                          # mm
CHUNK = 400_000                             # points per piece when a slab or a point set is large


# ---------------------------------------------------------------- the lattice
class Lattice:
    """Control points at origin + L * j over the box [lo - pad, hi + pad]. The origin is lo - pad - L, so the 8, 4
    and 2 mm lattices of one box nest (every coarse knot is a fine knot), and a coarse level is exactly representable
    on a finer one. One spare control point on the low side and two on the high side cover the cubic's support."""

    def __init__(self, lo, hi, L, pad=PAD):
        self.L = float(L)
        self.pad = float(pad)
        self.lo = np.asarray(lo, float)
        self.hi = np.asarray(hi, float)
        a = self.lo - self.pad
        b = self.hi + self.pad
        self.origin = a - self.L
        self.shape = tuple(int(np.ceil((b[k] - a[k]) / self.L - 1e-9)) + 4 for k in range(3))
        self.set_active(np.ones(self.shape, bool))

    def set_active(self, mask):
        self.active = np.asarray(mask, bool).reshape(self.shape)
        self.ids = np.flatnonzero(self.active.ravel())
        self.pos = np.full(int(np.prod(self.shape)), -1, np.int64)
        self.pos[self.ids] = np.arange(len(self.ids))
        self.n_active = len(self.ids)

    def activate(self, P, band=BAND):
        """Active = the control points whose support (|t - j| < 2 per axis) meets the band of `band` mm round the
        points P (the template's surface points). The band is taken cell by cell: a lattice cell is in the band if a
        point lies within `band` of it along every axis (a box test, slightly generous, never short)."""
        t = (np.asarray(P, float) - self.origin) / self.L
        lo = np.floor(t - band / self.L).astype(int)
        hi = np.floor(t + band / self.L).astype(int)
        occ = np.zeros(self.shape, np.int32)
        s = np.array(self.shape)
        lo = np.clip(lo, 0, s - 1)
        hi = np.clip(hi, 0, s - 1)
        # mark the box of cells [lo, hi] of every point with a 3D difference array (inclusion-exclusion at 8 corners)
        diff = np.zeros(tuple(s + 1), np.int32)
        for cx, sx in ((lo[:, 0], 1), (hi[:, 0] + 1, -1)):
            for cy, sy in ((lo[:, 1], 1), (hi[:, 1] + 1, -1)):
                for cz, sz in ((lo[:, 2], 1), (hi[:, 2] + 1, -1)):
                    np.add.at(diff, (cx, cy, cz), sx * sy * sz)
        occ = np.cumsum(np.cumsum(np.cumsum(diff, 0), 1), 2)[:s[0], :s[1], :s[2]] > 0
        # a cell i is touched by the supports of control points i-1 .. i+2
        act = np.zeros(self.shape, bool)
        for ox in range(-1, 3):
            for oy in range(-1, 3):
                for oz in range(-1, 3):
                    src = tuple(slice(max(0, -o), s[k] - max(0, o)) for k, o in enumerate((ox, oy, oz)))
                    dst = tuple(slice(max(0, o), s[k] - max(0, -o)) for k, o in enumerate((ox, oy, oz)))
                    act[dst] |= occ[src]
        self.set_active(act)
        return self

    def activate_field(self, D, lo, h, band=BAND):
        """The same, with the band read from a field: the grid points where |D| < band."""
        I = np.argwhere(np.abs(D) < band)
        return self.activate(np.asarray(lo, float) + h * I, band=0.0)

    def full(self, c):
        """Active coefficients (n_active, 3) to the whole array (3, *shape), zero where inactive."""
        C = np.zeros((3, int(np.prod(self.shape))))
        C[:, self.ids] = np.asarray(c, float).T
        return C.reshape((3,) + self.shape)

    def to_dict(self):
        return dict(L=self.L, pad=self.pad, lo=[float(v) for v in self.lo], hi=[float(v) for v in self.hi],
                    shape=list(self.shape), active=base64.b64encode(np.packbits(self.active.ravel()).tobytes()).decode())

    @staticmethod
    def from_dict(d):
        lat = Lattice(d["lo"], d["hi"], d["L"], d["pad"])
        if list(lat.shape) != list(d["shape"]):
            raise ValueError("lattice shape %s does not match the stored %s" % (lat.shape, d["shape"]))
        bits = np.unpackbits(np.frombuffer(base64.b64decode(d["active"]), np.uint8))[:int(np.prod(lat.shape))]
        lat.set_active(bits.astype(bool))
        return lat


def lattices(lo, hi, Ls=(8.0, 4.0), P=None, band=BAND, pad=PAD):
    """One lattice per step, each made active round the template's surface points P (all active if P is None)."""
    out = []
    for L in Ls:
        lat = Lattice(lo, hi, L, pad)
        if P is not None:
            lat.activate(P, band)
        out.append(lat)
    return out


# ---------------------------------------------------------------- evaluation
def _basis(u, deriv=False):
    """The four cubic B-spline weights (or their derivatives in t) for the control points floor(t) - 1 .. + 2."""
    if not deriv:
        return np.stack([(1 - u) ** 3 / 6, (3 * u ** 3 - 6 * u ** 2 + 4) / 6, (-3 * u ** 3 + 3 * u ** 2 + 3 * u + 1) / 6,
                         u ** 3 / 6], 1)
    return np.stack([-(1 - u) ** 2 / 2, (3 * u ** 2 - 4 * u) / 2, (-3 * u ** 2 + 2 * u + 1) / 2, u ** 2 / 2], 1)


def design(lat, P, d=None, full=False):
    """Sparse matrix A (n, n_active) with u(P) = A @ c (64 non-zeros per row; columns of inactive or out-of-lattice
    control points are dropped, as they are zero). d = 0, 1 or 2 gives the derivative along that axis (per mm).
    full=True keeps every lattice column (n, prod(shape))."""
    P = np.asarray(P, float)
    n = len(P)
    t = (P - lat.origin) / lat.L
    i0 = np.floor(t).astype(np.int64)
    u = t - i0
    W = [_basis(u[:, k], d == k) for k in range(3)]
    if d is not None:
        W[d] = W[d] / lat.L
    s = lat.shape
    idx, ok = [], []
    for k in range(3):
        ii = i0[:, k, None] + np.arange(-1, 3)[None, :]
        ok.append((ii >= 0) & (ii < s[k]))
        idx.append(np.clip(ii, 0, s[k] - 1))
    flat = ((idx[0][:, :, None, None] * s[1] + idx[1][:, None, :, None]) * s[2] + idx[2][:, None, None, :]).reshape(n, 64)
    val = (W[0][:, :, None, None] * W[1][:, None, :, None] * W[2][:, None, None, :]).reshape(n, 64)
    good = (ok[0][:, :, None, None] & ok[1][:, None, :, None] & ok[2][:, None, None, :]).reshape(n, 64)
    if full:
        col = flat
        ncol = int(np.prod(s))
    else:
        col = lat.pos[flat]
        good &= col >= 0
        ncol = lat.n_active
    rows = np.repeat(np.arange(n), 64).reshape(n, 64)
    return sparse.csr_matrix((val[good], (rows[good], col[good])), shape=(n, ncol))


def _mc(C3, lat, X):
    """map_coordinates of a whole coefficient array (3, *shape) at points X (n, 3): the array is read as cubic
    B-spline coefficients (no prefilter), and outside the lattice the coefficients are zero."""
    t = ((X - lat.origin) / lat.L).T
    return np.stack([ndi.map_coordinates(C3[k], t, order=3, prefilter=False, mode="grid-constant", cval=0.0)
                     for k in range(3)], 1)


def evaluate(levels, P, fulls=None):
    """u(P), (n, 3) mm, summed over the levels, by map_coordinates."""
    P = np.asarray(P, float)
    out = np.zeros((len(P), 3))
    for i, (lat, c) in enumerate(levels):
        C3 = fulls[i] if fulls is not None else lat.full(c)
        for a in range(0, len(P), CHUNK):
            out[a:a + CHUNK] += _mc(C3, lat, P[a:a + CHUNK])
    return out


def evaluate_matrix(levels, P):
    """u(P) by the sparse design matrices (the same numbers as evaluate, to 1e-9; A19a)."""
    P = np.asarray(P, float)
    out = np.zeros((len(P), 3))
    for lat, c in levels:
        for a in range(0, len(P), CHUNK // 4):
            out[a:a + CHUNK // 4] += design(lat, P[a:a + CHUNK // 4]) @ c
    return out


def grad(levels, P):
    """G (n, 3, 3), G[i, a, b] = d u_a / d x_b at P."""
    P = np.asarray(P, float)
    G = np.zeros((len(P), 3, 3))
    step = CHUNK // 8
    for lat, c in levels:
        for a in range(0, len(P), step):
            for b in range(3):
                G[a:a + step, :, b] += design(lat, P[a:a + step], d=b) @ c
    return G


def jacobian(levels, P):
    """(det(I + grad u), largest singular value of grad u) at P."""
    G = grad(levels, P)
    det = np.linalg.det(G + np.eye(3))
    smax = np.linalg.norm(G, 2, axis=(1, 2))
    return det, smax


def mean_levels(many):
    """The level-by-level mean of several displacements on the same lattices. u is linear in c, so this is the mean
    of the displacements exactly (section 3, 'The B-spline')."""
    out = []
    for i, (lat, _) in enumerate(many[0]):
        out.append((lat, np.mean([lv[i][1] for lv in many], 0)))
    return out


# ---------------------------------------------------------------- the solver
def membrane(lat):
    """R^T R of the first differences along the three lattice axes (membrane energy of the coefficients), restricted
    to the active coefficients. A difference with an inactive neighbour counts that neighbour as zero, so the field
    fades to zero at the edge of the active set instead of being free there."""
    s = lat.shape
    I = np.arange(int(np.prod(s))).reshape(s)
    rows_a, rows_b = [], []
    for ax in range(3):
        rows_a.append(np.take(I, range(0, s[ax] - 1), axis=ax).ravel())
        rows_b.append(np.take(I, range(1, s[ax]), axis=ax).ravel())
    a = lat.pos[np.concatenate(rows_a)]
    b = lat.pos[np.concatenate(rows_b)]
    keep = (a >= 0) | (b >= 0)
    a, b = a[keep], b[keep]
    m = len(a)
    r = np.r_[np.arange(m)[a >= 0], np.arange(m)[b >= 0]]
    cc = np.r_[a[a >= 0], b[b >= 0]]
    v = np.r_[np.ones(int((a >= 0).sum())), -np.ones(int((b >= 0).sum()))]
    R = sparse.csr_matrix((v, (r, cc)), shape=(m, lat.n_active))
    return (R.T @ R).tocsr()


def solve(A, M, g, RtR, mu, c, opts=None):
    """One Gauss-Newton step on the active coefficients c (n_active, 3):
        minimise  sum_v 1/2 (A_v d)^T M_v (A_v d) + (A_v d)^T g_v  +  mu/2 |R (c + d)|^2
    with M (n, 3, 3) the per-point weight matrices and g (n, 3) the per-point weighted residuals (every term of the fit
    is gathered onto its anchor point). Solved by conjugate gradients with a Jacobi preconditioner on a
    LinearOperator, so the normal matrix is never formed. Returns (d, iterations, relative residual, seconds)."""
    opts = dict(CG_OPTS, **(opts or {}))
    t0 = time.time()
    na = A.shape[1]
    At = A.T.tocsr()
    ridge = 1e-9 * max(float(RtR.diagonal().mean()) * mu, 1e-12)   # only keeps a constant mode with no data defined

    def mv(x):
        X = x.reshape(na, 3)
        AX = A @ X
        return (At @ np.einsum("nij,nj->ni", M, AX) + mu * (RtR @ X) + ridge * X).ravel()

    A2 = A.multiply(A).T.tocsr()
    diag = np.stack([A2 @ M[:, k, k] for k in range(3)], 1) + mu * RtR.diagonal()[:, None] + ridge
    inv = (1.0 / np.maximum(diag, 1e-30)).ravel()
    op = LinearOperator((3 * na, 3 * na), matvec=mv, dtype=float)
    pre = LinearOperator((3 * na, 3 * na), matvec=lambda x: inv * x, dtype=float)
    b = -(At @ g + mu * (RtR @ c)).ravel()
    it = [0]

    def count(_):
        it[0] += 1
    x, _ = cg(op, b, M=pre, callback=count, **opts)
    nb = float(np.linalg.norm(b))
    rel = float(np.linalg.norm(b - mv(x)) / nb) if nb > 0 else 0.0
    return x.reshape(na, 3), it[0], rel, time.time() - t0


def penalty_at(L, lam=None):
    """The membrane penalty lambda at a lattice step L. The method gives it at 8, 4 and 2 mm (0.3, 0.5, 1.0). Any
    other step (the sizes of a femur or an ossicle, section 1 and SIZES) reads the same table: linear in log2(L)
    between the given steps, and the nearest given value beyond them (np.interp clamps). The notes say so."""
    table = dict(LAMBDA, **(lam or {}))
    if L in table:
        return float(table[L])
    ks = sorted(table)
    return float(np.interp(np.log2(L), np.log2(ks), [table[k] for k in ks]))


def _huber(r, delta):
    a = np.abs(r)
    return np.where(a <= delta, 1.0, delta / np.maximum(a, 1e-12))


def _labels(d, n):
    b = d.get("bone")
    return np.zeros(n, np.int64) if b is None else np.asarray(b)


def _unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-12)


def fit(lats, tpl, src, lam=None, rounds=ROUNDS, huber=HUBER, landmarks=(), curves=(), start=None, labelled=True,
        log=None, opts=None):
    """Fit a displacement u (template frame) that carries the template's surface points onto a source, level by level.

    tpl: dict p (n, 3) mm, n (n, 3) unit normals, bone (n,) labels. src: the same for the source's oriented points.
    Data, two-sided point-to-plane (section 3):
      template to source: x_v = p_v + u(p_v) against the tangent plane of the nearest source point of its own bone;
      source to template: each source point against the tangent plane of the nearest warped template point of its own
                          bone (normal carried by (I + grad u)^-T), attached to that template point.
    Each side weighs half (weights N / (2 n_side), N = n_tpl + n_src); Huber weights at `huber` mm, recomputed every
    round. labelled=False pools the bones (only to show what label matching prevents).
    landmarks: dicts {p (m, 3) template positions, y (m, 3) targets, sigma mm}: |x - y|^2 / sigma^2.
    curves: dicts {p (m, 3) template curve points, y (k, 3) the target curve's ordered points, sigma}: the part of
            x - y_nearest across the target curve's tangent, / sigma.
    Membrane penalty lam[L] * N / n_active (lam defaults to LAMBDA). Each level is fitted to what the coarser ones
    left (start: an optional fixed displacement at the template points, e.g. a previous round's consensus).
    Returns (levels, info) with info one dict per level: seconds, cg iterations and relative residuals per round,
    and the median and p95 of the template-to-source distance after the level."""
    P = np.asarray(tpl["p"], float)
    Nrm = _unit(np.asarray(tpl["n"], float))
    Q = np.asarray(src["p"], float)
    Nq = _unit(np.asarray(src["n"], float))
    nt, ns = len(P), len(Q)
    lt = _labels(tpl, nt)
    ls = _labels(src, ns)
    if not labelled:
        lt = np.zeros(nt, np.int64)
        ls = np.zeros(ns, np.int64)
    N = nt + ns
    wf, wb = 0.5 * N / nt, 0.5 * N / max(ns, 1)
    groups = []
    for b in np.unique(lt):
        it_ = np.flatnonzero(lt == b)
        is_ = np.flatnonzero(ls == b)
        if len(is_):
            groups.append((it_, is_, cKDTree(Q[is_])))
    # anchors: the template points, then the landmark and curve points (each its own rows of the design matrix)
    extra = [np.asarray(t["p"], float) for t in landmarks] + [np.asarray(t["p"], float) for t in curves]
    anchors = np.vstack([P] + extra) if extra else P
    u_fixed = np.zeros((len(anchors), 3))
    if start is not None:
        u_fixed[:nt] = np.asarray(start, float)
    levels, info = [], []
    for lat in lats:
        t0 = time.time()
        A = design(lat, anchors)
        RtR = membrane(lat)
        mu = penalty_at(lat.L, lam) * N / max(lat.n_active, 1)
        c = np.zeros((lat.n_active, 3))
        prev = u_fixed + (evaluate(levels, anchors) if levels else 0.0)
        its, rels = [], []
        for r in range(rounds):
            X = anchors + prev + A @ c
            Xt = X[:nt]
            M = np.zeros((len(anchors), 3, 3))
            g = np.zeros((len(anchors), 3))
            G = grad(levels + [(lat, c)], P)      # a fixed `start` has no gradient here: its normals are not turned
            nW = _unit(np.einsum("nji,nj->ni", np.linalg.inv(np.eye(3) + G), Nrm))     # (I + G)^-T n
            for it_, is_, tree in groups:
                # template to source
                _, j = tree.query(Xt[it_])
                q = Q[is_[j]]
                d = Nq[is_[j]]
                res = np.einsum("ij,ij->i", d, Xt[it_] - q)
                w = wf * _huber(res, huber)
                M[it_] += w[:, None, None] * d[:, :, None] * d[:, None, :]
                g[it_] += (w * res)[:, None] * d
                # source to template
                _, v = cKDTree(Xt[it_]).query(Q[is_])
                v = it_[v]
                d = nW[v]
                res = np.einsum("ij,ij->i", d, Xt[v] - Q[is_])
                w = wb * _huber(res, huber)
                np.add.at(M, v, w[:, None, None] * d[:, :, None] * d[:, None, :])
                np.add.at(g, v, (w * res)[:, None] * d)
            k = nt
            for t in landmarks:
                m = len(t["p"])
                s2 = 1.0 / float(t["sigma"]) ** 2
                M[k:k + m] += s2 * np.eye(3)
                g[k:k + m] += s2 * (X[k:k + m] - np.asarray(t["y"], float))
                k += m
            for t in curves:
                m = len(t["p"])
                Y = np.asarray(t["y"], float)
                tan = _unit(np.gradient(Y, axis=0))
                _, j = cKDTree(Y).query(X[k:k + m])
                Pj = np.eye(3) - tan[j][:, :, None] * tan[j][:, None, :]
                s2 = 1.0 / float(t["sigma"]) ** 2
                M[k:k + m] += s2 * Pj
                g[k:k + m] += s2 * np.einsum("nij,nj->ni", Pj, X[k:k + m] - Y[j])
                k += m
            dc, n_it, rel, _ = solve(A, M, g, RtR, mu, c, opts)
            c = c + dc
            its.append(n_it)
            rels.append(rel)
        levels.append((lat, c))
        Xt = P + (prev + A @ c)[:nt]
        dist = np.zeros(nt)
        for it_, is_, tree in groups:
            dist[it_] = tree.query(Xt[it_])[0]
        rec = dict(L=lat.L, n_active=lat.n_active, mu=mu, seconds=round(time.time() - t0, 2), cg_iterations=its,
                   cg_relres=[float("%.2e" % v) for v in rels], dist_median=round(float(np.median(dist)), 3),
                   dist_p95=round(float(np.percentile(dist, 95)), 3))
        info.append(rec)
        if log:
            log("  level %g mm: %d active, %.1f s, cg iterations %s, residual %s, distance median %.3f p95 %.3f mm"
                % (lat.L, lat.n_active, rec["seconds"], its, rec["cg_relres"], rec["dist_median"], rec["dist_p95"]))
    return levels, info


def refit(lats, P, U, w=None, lam=REFIT_LAMBDA, opts=None):
    """Section 4.5 step 1: the displacement U (n, 3) given at points P with weights w (n,) (trace(M^L)/3 in the
    build) fitted to the lattices hierarchically: the coarsest level first, each finer level to what the coarser
    left, each with the membrane penalty lam * n / n_active. Returns (levels, info)."""
    P = np.asarray(P, float)
    R = np.asarray(U, float).copy()
    w = np.ones(len(P)) if w is None else np.asarray(w, float)
    M = w[:, None, None] * np.eye(3)[None]
    levels, info = [], []
    for lat in lats:
        A = design(lat, P)
        mu = lam * len(P) / max(lat.n_active, 1)
        c0 = np.zeros((lat.n_active, 3))
        c, n_it, rel, sec = solve(A, M, -w[:, None] * R, membrane(lat), mu, c0, opts)
        R = R - A @ c
        levels.append((lat, c))
        info.append(dict(L=lat.L, cg_iterations=n_it, cg_relres=rel, seconds=round(sec, 2),
                         left_p95=float(np.percentile(np.linalg.norm(R, axis=1), 95))))
    return levels, info


# ---------------------------------------------------------------- the warp of a field
def _sample(D, lo, h, X):
    """Linear interpolation of a field at points, nearest value beyond its block."""
    return ndi.map_coordinates(D, ((X - lo) / h).T, order=1, mode="nearest")


def inverse(levels, Y, fulls=None, steps=FP_STEPS, newton=NEWTON, tol=NEWTON_TOL):
    """x with x + u(x) = y: `steps` fixed-point steps x <- y - u(x) (they converge where the largest singular value of
    grad u is below 1), then up to `newton` Newton steps where |W(x) - y| > tol. Returns (x, |W(x) - y|, newton
    points)."""
    fulls = fulls or [lat.full(c) for lat, c in levels]
    X = Y.copy()
    for _ in range(steps):
        X = Y - evaluate(levels, X, fulls)
    Rv = X + evaluate(levels, X, fulls) - Y
    r = np.linalg.norm(Rv, axis=1)
    bad = np.flatnonzero(r > tol)
    n_newton = len(bad)
    for _ in range(newton):
        if not len(bad):
            break
        G = grad(levels, X[bad])
        X[bad] -= np.linalg.solve(np.eye(3) + G, Rv[bad][:, :, None])[:, :, 0]
        Rv[bad] = X[bad] + evaluate(levels, X[bad], fulls) - Y[bad]
        r[bad] = np.linalg.norm(Rv[bad], axis=1)
        bad = bad[r[bad] > tol]
    return X, r, n_newton


def warp_field(D, lo, h, levels, band=4.0, slab=SLAB, steps=FP_STEPS, newton=NEWTON, tol=NEWTON_TOL, log=None):
    """D_W(x) = D(W^-1(x)), W(x) = x + u(x) (4.5 step 2), for a float32 field D on the block (lo, h). Runs in z-slabs
    of `slab` planes (pieces of at most CHUNK points inside a slab) so memory stays small. The residual |W(x) - y| is
    taken at every grid point; the largest one on the band (|D_W| < band mm) and over the whole block are returned.
    The result is not redistanced here (the build redistances it in its 4 mm band afterwards).
    Returns (D_W float32, info)."""
    t0 = time.time()
    lo = np.asarray(lo, float)
    fulls = [lat.full(c) for lat, c in levels]
    nx, ny, nz = D.shape
    out = np.empty(D.shape, np.float32)
    worst_band, worst_all, n_newton = 0.0, 0.0, 0
    ax = [lo[k] + h * np.arange(D.shape[k]) for k in range(3)]
    plane = nx * ny
    per = max(1, min(slab, CHUNK // max(plane, 1)))
    for z0 in range(0, nz, slab):
        z1 = min(nz, z0 + slab)
        for a in range(z0, z1, per):
            b = min(z1, a + per)
            X, Yy, Z = np.meshgrid(ax[0], ax[1], ax[2][a:b], indexing="ij")
            Y = np.stack([X.ravel(), Yy.ravel(), Z.ravel()], 1)
            Xi, r, nn = inverse(levels, Y, fulls, steps, newton, tol)
            v = _sample(D, lo, h, Xi).astype(np.float32)
            out[:, :, a:b] = v.reshape(nx, ny, b - a)
            inb = np.abs(v) < band
            if inb.any():
                worst_band = max(worst_band, float(r[inb].max()))
            worst_all = max(worst_all, float(r.max()))
            n_newton += nn
    info = dict(max_residual_band=worst_band, max_residual=worst_all, newton_points=n_newton,
                seconds=round(time.time() - t0, 2))
    if log:
        log("  warp: %.1f s, %d points needed Newton, largest residual %.2e mm on the band, %.2e overall"
            % (info["seconds"], n_newton, worst_band, worst_all))
    return out, info


# ---------------------------------------------------------------- A19
def _peak_mb():
    return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024.0


def _synth():
    here = os.path.dirname(os.path.abspath(__file__))
    sys.path.insert(0, os.path.join(here, "dev"))
    import avg_synth
    return avg_synth


def _check_a(rng):
    """Matrix and map_coordinates evaluations of the same coefficients at 10,000 random points."""
    lo, hi = np.array([-30., -20., -25.]), np.array([30., 20., 25.])
    worst = {}
    for L in (8.0, 4.0, 2.0):
        lat = Lattice(lo, hi, L)
        lat.set_active(rng.random(lat.shape) < 0.7)        # a random active set, so the packing is tested too
        c = rng.normal(0, 2.0, (lat.n_active, 3))
        P = lo - lat.pad + (hi - lo + 2 * lat.pad) * rng.random((10000, 3))
        lv = [(lat, c)]
        worst[L] = float(np.abs(evaluate_matrix(lv, P) - evaluate(lv, P)).max())
    # the full design matrix (every lattice column) has 64 non-zeros per row at interior points: the packet's count
    lat = Lattice(lo, hi, 8.0)
    P = lo + (hi - lo) * rng.random((1000, 3))
    nnz = np.diff(design(lat, P, full=True).indptr)
    ok = all(v <= 1e-9 for v in worst.values()) and int(nnz.min()) == 64 and int(nnz.max()) == 64
    return ok, ("max |matrix - map_coordinates| at 10000 points: L8 %.1e, L4 %.1e, L2 %.1e mm; full design matrix "
                "non-zeros per row %d to %d (64 expected)" % (worst[8.0], worst[4.0], worst[2.0], nnz.min(), nnz.max()))


def _check_b(S):
    """The synthetic set: fit every donor at 8 and 4 mm, average the coefficients, warp the template."""
    data = S.donors()
    lats = lattices(data["lo"], data["hi"], (8.0, 4.0), P=data["tpl"]["p"])
    fits = []
    for k, dn in enumerate(data["donors"]):
        lv, inf = fit(lats, data["tpl"], dn["pts"])
        fits.append(lv)
    mean = mean_levels(fits)
    DW, winfo = warp_field(data["T"], data["glo"], data["h"], mean)
    e_t = S.surf_dist(data["T"], data["truth"], data["glo"], data["h"])
    e_a = S.surf_dist(data["sdf_mean"], data["truth"], data["glo"], data["h"])
    e_b = S.surf_dist(DW, data["truth"], data["glo"], data["h"])
    pc = data["canal"]
    p_true = pc + evaluate(data["true_warp"], pc[None])[0]
    p_fit = pc + evaluate(mean, pc[None])[0]
    dep_true = S.canal_depth(data["truth"], data["glo"], data["h"], p_true)
    dep_fit = S.canal_depth(DW, data["glo"], data["h"], p_fit)
    dep_avg = S.canal_depth(data["sdf_mean"], data["glo"], data["h"], p_true)
    dep_tpl = S.canal_depth(data["T"], data["glo"], data["h"], pc)
    pk = data["crest"]
    cr_true = S.crest_height(data["truth"], data["glo"], data["h"], pk + evaluate(data["true_warp"], pk[None])[0])
    cr_fit = S.crest_height(DW, data["glo"], data["h"], pk + evaluate(mean, pk[None])[0])
    ratio = dep_fit / dep_true
    ok = e_b[1] < e_t[1] and e_b[1] < e_a[1] and ratio >= 0.95
    text = ("%d donors; p95 surface error to the true mean: template %.3f, field average %.3f, mean B-spline %.3f mm; "
            "canal depth true %.2f, B-spline %.2f (ratio %.3f), field average %.2f, template %.2f mm; crest height "
            "true %.2f, B-spline %.2f mm" % (len(fits), e_t[1], e_a[1], e_b[1], dep_true, dep_fit, ratio, dep_avg,
                                            dep_tpl, cr_true, cr_fit))
    return ok, text, dict(data=data, mean=mean, fits=fits, winfo=winfo)


def _check_c(ctx_b):
    """The mean warp's Jacobian on the template's surface band, the largest singular value, the inverse residual."""
    data, mean, winfo = ctx_b["data"], ctx_b["mean"], ctx_b["winfo"]
    T = data["T"]
    I = np.argwhere(np.abs(T) < 3.0)
    det, smax = jacobian(mean, data["glo"] + data["h"] * I)
    ok = det.min() >= 0.5 and det.max() <= 2.0 and winfo["max_residual_band"] <= 0.01
    return ok, ("Jacobian determinant on the band (%d points) min %.3f max %.3f; largest singular value of grad u %.3f; "
                "inverse residual max %.2e mm on the band (%.2e overall, %d Newton points)"
                % (len(I), det.min(), det.max(), smax.max(), winfo["max_residual_band"], winfo["max_residual"],
                   winfo["newton_points"]))


SIZE_CASES = {
    "femur": dict(box=(460.0, 100.0, 100.0), steps=(16.0, 8.0, 4.0)),
    "ossicle": dict(box=(5.0, 5.0, 5.0), steps=(1.0, 0.5, 0.25)),
}


def size_case(name, box, steps, seed=0, log=print):
    """SIZES: the same A19a and A19c checks on a box of another size and with other steps. The displacement is random,
    smooth, with each level's largest coefficient at 0.3 x its step; the template is an ellipsoid filling 0.4 of the
    box, sampled at half the finest step. Returns (ok, text) and prints one line."""
    t0 = time.time()
    rng = np.random.default_rng(seed)
    box = np.asarray(box, float)
    lo, hi = -box / 2, box / 2
    levels = []
    for L in steps:
        lat = Lattice(lo, hi, L)
        C = ndi.gaussian_filter(rng.normal(0, 1, (3,) + lat.shape), (0, 1, 1, 1))
        c = C.reshape(3, -1)[:, lat.ids].T
        levels.append((lat, c / np.abs(c).max() * 0.3 * L))
    # A19a: the sparse design and map_coordinates agree at 10,000 random points
    P = lo + (hi - lo) * rng.random((10000, 3))
    err_a = float(np.abs(evaluate_matrix(levels, P) - evaluate(levels, P)).max())
    ok_a = err_a <= 1e-9
    # A19c: the warp of an ellipsoid field on the band
    h = min(steps) / 2.0
    n = np.round(box / h).astype(int) + 1
    ax = [lo[k] + h * np.arange(n[k]) for k in range(3)]
    X, Y, Z = np.meshgrid(*ax, indexing="ij")
    r = 0.4 * box
    q = np.sqrt((X / r[0]) ** 2 + (Y / r[1]) ** 2 + (Z / r[2]) ** 2)
    D = ((q - 1) * r.min()).astype(np.float32)
    del X, Y, Z, q
    DW, winfo = warp_field(D, lo, h, levels)
    I = np.argwhere(np.abs(D) < 3.0)
    det, smax = jacobian(levels, lo + h * I)
    ok_c = (det.min() >= 0.5 and det.max() <= 2.0 and winfo["max_residual_band"] <= 0.01)
    ok = ok_a and ok_c
    text = ("box %s mm, steps %s, field step %.3f mm: A19a max |matrix - map_coordinates| %.1e mm; A19c Jacobian on "
            "the band (%d points) min %.3f max %.3f; largest singular value of grad u %.3f; inverse residual max %.2e mm "
            "on the band (%d Newton points)" % (tuple(map(float, box)), tuple(map(float, steps)), h, err_a, len(I),
                                              det.min(), det.max(),
                                              smax.max(), winfo["max_residual_band"], winfo["newton_points"]))
    line = "SIZES %s %s %s [%.1f s, peak %.0f MB]" % (name, "PASS" if ok else "FAIL", text, time.time() - t0, _peak_mb())
    log(line)
    return ok, line


def check_sizes(names=("femur", "ossicle"), log=print):
    oks, lines = [], []
    for nm in names:
        c = SIZE_CASES[nm]
        ok, line = size_case(nm, c["box"], c["steps"], log=log)
        oks.append(ok)
        lines.append(line)
    return all(oks), lines


def _check_d(S):
    """One donor's 4 mm level on a talus-sized problem (about 6,000 template points)."""
    data = S.donors(k=1, tpl_spacing=S.TALUS_SPACING, src_spacing=0.75)
    tpl, src = data["tpl"], data["donors"][0]["pts"]
    lats = lattices(data["lo"], data["hi"], (8.0, 4.0), P=tpl["p"])
    lv8, _ = fit(lats[:1], tpl, src)
    t0 = time.time()
    _, inf = fit(lats[1:], tpl, src, start=evaluate(lv8, tpl["p"]))
    sec = time.time() - t0
    i4 = inf[0]
    ok = sec <= 120.0 and max(i4["cg_relres"]) <= 1e-6 * 1.0001
    return ok, ("%d template points, %d source points, %d active coefficients x 3 at 4 mm; %.1f s; cg iterations per "
                "round %s; relative residual %s; distance after median %.3f p95 %.3f mm"
                % (len(tpl["p"]), len(src["p"]), i4["n_active"], sec, i4["cg_iterations"], i4["cg_relres"],
                   i4["dist_median"], i4["dist_p95"]))


def _check_label(S):
    """Two touching blobs with different labels; the source's first blob is smaller. A fit that pools the labels lets
    the first blob's template points borrow the second blob's surface where they touch."""
    tpl, src, truth = S.two_blobs()
    lats = lattices(*S.box_of(tpl["p"]), (8.0, 4.0), P=tpl["p"])
    res = {}
    for name, lab in (("labelled", True), ("unlabelled", False)):
        lv, _ = fit(lats, tpl, src, labelled=lab)
        X = tpl["p"] + evaluate(lv, tpl["p"])
        own, other, near = truth(X, tpl["bone"])
        res[name] = (float(np.percentile(own[near], 95)), float(np.mean(other[near] < own[near])))
    # the requirement: the unlabelled fit borrows the neighbour's surface, the labelled fit does not, and the labelled
    # fit is closer to the first blob's own surface. The membrane penalty keeps the labelled fit short of the full
    # 3 mm shrink at the contact (measured, see the notes); that is not a borrowing and is printed, not hidden.
    ok = (res["labelled"][1] == 0.0 and res["unlabelled"][1] > 0.0 and res["labelled"][0] < res["unlabelled"][0])
    return ok, ("first blob's points within 6 mm of the contact: error to their own surface p95 labelled %.3f, "
                "unlabelled %.3f mm; share nearer the other blob's surface labelled %.3f, unlabelled %.3f"
                % (res["labelled"][0], res["unlabelled"][0], res["labelled"][1], res["unlabelled"][1]))


def _check_refit(S, rng):
    """A known displacement, made on the 8 and 4 mm lattices (so representable), given at scattered surface points with
    per-point weights, refitted hierarchically; and the linearity of the mean."""
    data = S.donors(k=0)
    P = data["tpl"]["p"]
    lats = lattices(data["lo"], data["hi"], (8.0, 4.0), P=P)
    known = [(lat, rng.normal(0, 1.0 if lat.L == 8 else 0.4, (lat.n_active, 3))) for lat in lats]
    # smooth the random coefficients a little, as a real displacement is smooth
    known = [(lat, ndi.gaussian_filter(lat.full(c), (0, 1, 1, 1)).reshape(3, -1)[:, lat.ids].T) for lat, c in known]
    pick = rng.random(len(P)) < 0.6
    w = rng.uniform(0.2, 1.0, len(P))
    U = evaluate(known, P)
    lv, inf = refit(lats, P[pick], U[pick], w[pick])
    err_in = np.linalg.norm(evaluate(lv, P[pick]) - U[pick], axis=1)
    err_out = np.linalg.norm(evaluate(lv, P[~pick]) - U[~pick], axis=1)
    many = [[(lat, rng.normal(0, 1, (lat.n_active, 3))) for lat in lats] for _ in range(5)]
    lin = float(np.abs(evaluate(mean_levels(many), P) - np.mean([evaluate(m, P) for m in many], 0)).max())
    ok = np.percentile(err_in, 95) <= 0.05 and lin <= 1e-9
    return ok, ("known |u| p95 %.2f mm; refit error p95 %.4f mm at the %d given points (%.4f at %d held-out surface "
                "points); cg iterations %s; |u(mean c) - mean u| max %.1e mm"
                % (np.percentile(np.linalg.norm(U, axis=1), 95), np.percentile(err_in, 95), int(pick.sum()),
                   np.percentile(err_out, 95), int((~pick).sum()), [i["cg_iterations"] for i in inf], lin))


def check_A19(ctx=None, log=print):
    """A19 a to e plus the LABEL and REFIT checks, at a small size. Returns ("PASS"|"FAIL", text)."""
    ctx = ctx or {}
    t_all = time.time()
    S = _synth()
    rng = np.random.default_rng(19)
    lines, oks = [], []

    def run(name, f, *a):
        t0 = time.time()
        r = f(*a)
        sec = time.time() - t0
        line = "A19%s %s %s [%.1f s, peak %.0f MB]" % (name, "PASS" if r[0] else "FAIL", r[1], sec, _peak_mb())
        log(line)
        lines.append(line)
        oks.append(bool(r[0]))
        return r
    run("a", _check_a, rng)
    rb = run("b", _check_b, S)
    run("c", _check_c, rb[2])
    del rb
    run("d", _check_d, S)
    run("-LABEL", _check_label, S)
    run("-REFIT", _check_refit, S, rng)
    sec = time.time() - t_all
    ok_e = sec <= 180.0
    line = "A19e %s whole check %.1f s (<= 180), peak %.0f MB" % ("PASS" if ok_e else "FAIL", sec, _peak_mb())
    log(line)
    lines.append(line)
    oks.append(ok_e)
    verdict = "PASS" if all(oks) else "FAIL"
    return verdict, "; ".join(lines)


def _main(argv):
    if "--check" in argv:
        v, _ = check_A19({})
        print("A19 %s" % v)
        return 0 if v == "PASS" else 1
    if "--sizes" in argv:
        # one process per case when given by name, so each peak memory is that case's own
        i = argv.index("--sizes")
        names = [a for a in argv[i + 1:] if a in SIZE_CASES] or list(SIZE_CASES)
        ok, _ = check_sizes(names)
        print("SIZES %s" % ("PASS" if ok else "FAIL"))
        return 0 if ok else 1
    print(__doc__)
    return 0


if __name__ == "__main__":
    # run through the module's own import, so that dev/avg_synth.py and this file share one copy of the classes
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import avg_bspline
    sys.exit(avg_bspline._main(sys.argv[1:]))
