"""Experiment for design-simplest.md: template displacement averaging with a cubic B-spline field
(two-sided SDF fit) + a fine normal-offset layer, against the plain average of aligned SDFs.

Synthetic 'bone': an ellipsoid with a crest (ridge), a groove and a pit (features 1.5-2 mm across).
Truth for donor k: template warped by a random smooth field d_k (amplitude ~3 mm, scale ~20 mm),
then the crest made taller by a random amount, then a random similarity (rot 12 deg, scale +-10%),
then voxelised at 1 mm (stair steps, as a CT segmentation) and turned back into an SDF.
'True mean' = template warped by mean(d_k), crest raised by the mean amount.
Prints: surface distance of each result to the true mean, and each feature's prominence ratio.
numpy, scipy, scikit-image only.
"""
import sys, time
import numpy as np
from scipy import ndimage as ndi, sparse
from scipy.sparse.linalg import spsolve
from scipy.optimize import least_squares
from scipy.spatial.transform import Rotation
from skimage import measure

rng = np.random.default_rng(int(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1].isdigit() else 3)
H = 1.0
LO = np.array([-50., -36., -32.]); N = np.array([101, 73, 65])
AX = [LO[k] + H * np.arange(N[k]) for k in range(3)]
X, Y, Z = np.meshgrid(*AX, indexing="ij")


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1); return b + (a - b) * h - k * h * (1 - h)


def template(crest=1.6):
    r = np.array([36., 21., 17.])
    q = np.sqrt((X / r[0]) ** 2 + (Y / r[1]) ** 2 + (Z / r[2]) ** 2)
    D = (q - 1) * 17.0                                   # rough distance
    # crest along x on top (y = 21): a tube radius crest/1.6*1.4 standing out
    t = np.sqrt((Y - (21 - 0.4 + crest * 0.6)) ** 2 + Z ** 2) - 1.4
    t = np.where(np.abs(X) < 22, t, np.maximum(t, np.abs(X) - 22))
    D = smin(D, t, 1.2)
    g = np.sqrt((X - 10) ** 2 + (Y) ** 2) - 1.2          # groove along z through... cut only near z>0 side surface
    g = np.maximum(g, -(Z - 8))
    D = np.maximum(D, -g)
    p = np.sqrt((X + 18) ** 2 + (Y + 8) ** 2 + (Z - 13.4) ** 2) - 2.2   # pit on the front face
    D = np.maximum(D, -p)
    return redistance(D)


def redistance(D):
    m = D < 0
    return (ndi.distance_transform_edt(~m) - ndi.distance_transform_edt(m)).astype(np.float32) * H


def sample(D, P, cval=20.0):
    return ndi.map_coordinates(D, ((P - LO) / H).T, order=1, mode="constant", cval=cval)


def grad(D, P):
    e = 0.5
    return np.stack([(sample(D, P + e * np.eye(3)[k]) - sample(D, P - e * np.eye(3)[k])) / (2 * e) for k in range(3)], 1)


def surface(D, step=1):
    v, f, n, _ = measure.marching_cubes(D, 0.0, spacing=(H, H, H), step_size=step)
    return v + LO, f


# ---------------------------------------------------------------- cubic B-spline displacement field
class BSpline:
    def __init__(self, lo, hi, g):
        self.g = g; self.lo = np.asarray(lo, float) - 2 * g
        self.m = (np.ceil((np.asarray(hi, float) - self.lo) / g).astype(int) + 3)
        self.M = int(np.prod(self.m))

    def matrix(self, P):
        t = (P - self.lo) / self.g; i0 = np.floor(t).astype(int) - 1; u = t - np.floor(t)
        W = [np.stack([(1 - a) ** 3 / 6, (3 * a ** 3 - 6 * a ** 2 + 4) / 6, (-3 * a ** 3 + 3 * a ** 2 + 3 * a + 1) / 6, a ** 3 / 6], 1) for a in u.T]
        rows, cols, vals = [], [], []
        n = len(P)
        for a in range(4):
            for b in range(4):
                for c in range(4):
                    ii = np.clip(i0[:, 0] + a, 0, self.m[0] - 1); jj = np.clip(i0[:, 1] + b, 0, self.m[1] - 1); kk = np.clip(i0[:, 2] + c, 0, self.m[2] - 1)
                    rows.append(np.arange(n)); cols.append((ii * self.m[1] + jj) * self.m[2] + kk)
                    vals.append(W[0][:, a] * W[1][:, b] * W[2][:, c])
        return sparse.csr_matrix((np.concatenate(vals), (np.concatenate(rows), np.concatenate(cols))), shape=(n, self.M))

    def reg(self):
        """first differences along the three grid axes (membrane energy)"""
        I = np.arange(self.M).reshape(self.m); ops = []
        for ax in range(3):
            a = np.take(I, range(0, self.m[ax] - 1), axis=ax).ravel(); b = np.take(I, range(1, self.m[ax]), axis=ax).ravel()
            ops.append(sparse.csr_matrix((np.r_[np.ones(len(a)), -np.ones(len(a))], (np.r_[np.arange(len(a)), np.arange(len(a))], np.r_[a, b])), shape=(len(a), self.M)))
        return sparse.vstack(ops).tocsr()

    def eval(self, C, P):
        """u(P) for many points: the same cubic B-spline, evaluated by map_coordinates (order 3, no prefilter)."""
        t = ((P - self.lo) / self.g).T
        return np.stack([ndi.map_coordinates(C[:, k].reshape(self.m), t, order=3, prefilter=False, mode="nearest") for k in range(3)], 1)


def fit_field(T, S, Pt, Ps, bs, lam=0.3, rounds=8):
    """Displacement u (template frame) so that template surface points Pt + u land on S's surface and S's surface
    points Ps land on the warped template (T(Ps - u(Ps)) = 0). Returns coefficients C (M x 3)."""
    At = bs.matrix(Pt); As = bs.matrix(Ps); R = bs.reg(); M = bs.M
    C = np.zeros((M, 3))
    RtR = R.T @ R
    for it in range(rounds):
        x = Pt + At @ C; r1 = sample(S, x); g1 = grad(S, x)
        y = Ps - As @ C; r2 = sample(T, y); g2 = -grad(T, y)
        blocks = []; rhs = []
        J1 = sparse.hstack([sparse.diags(g1[:, k]) @ At for k in range(3)]).tocsr()
        J2 = sparse.hstack([sparse.diags(g2[:, k]) @ As for k in range(3)]).tocsr()
        w1 = 1.0 / len(Pt); w2 = 1.0 / len(Ps)
        Ahat = w1 * (J1.T @ J1) + w2 * (J2.T @ J2) + lam * sparse.block_diag([RtR] * 3) / M + 1e-6 * sparse.identity(3 * M)
        bhat = -(w1 * (J1.T @ r1) + w2 * (J2.T @ r2)) - lam * sparse.block_diag([RtR] * 3) @ C.T.ravel() / M
        d = spsolve(Ahat.tocsc(), bhat)
        C = C + d.reshape(3, M).T
        if np.abs(d).max() < 0.01:
            break
    return C


def similarity(T, S, Pt, Ps):
    """x_source = s R x_template + t; fitted two-sided on SDFs."""
    def tf(q):
        return Rotation.from_rotvec(q[:3]).as_matrix(), np.exp(q[3]), q[4:]
    def res(q):
        R, s, t = tf(q)
        a = sample(S, s * Pt @ R.T + t); b = sample(T, ((Ps - t) @ R) / s)
        return np.r_[a / np.sqrt(len(a)), b / np.sqrt(len(b))]
    # init by centroids and moments (here: identity rotation; real sources need the axis-flip search)
    q0 = np.zeros(7); q0[4:] = Ps.mean(0) - Pt.mean(0)
    r = least_squares(res, q0, x_scale=np.r_[0.1, 0.1, 0.1, 0.05, 2, 2, 2])
    return tf(r.x)


def warp_field(T, bs, C, iters=6):
    """D(x) = T(x - u(x)) with the inverse taken by fixed-point iteration."""
    P = np.stack([X.ravel(), Y.ravel(), Z.ravel()], 1)
    Q = P.copy()
    for _ in range(iters):
        Q = P - bs.eval(C, Q)
    return sample(T, Q).reshape(X.shape).astype(np.float32)


def random_field(bs, amp, seed):
    r = np.random.default_rng(seed)
    C = r.normal(0, 1, (bs.M, 3))
    C = ndi.gaussian_filter(C.reshape(*bs.m, 3), (1, 1, 1, 0)).reshape(bs.M, 3)
    return C * amp / np.abs(C).max()


def prominence(D, p0, sigma=3.0):
    """Smoothed field at the nearest surface point to p0: >0 for a crest, <0 for a groove or pit."""
    p = p0.copy()
    for _ in range(8):
        g = grad(D, p[None])[0]; p = p - sample(D, p[None])[0] * g / max(np.dot(g, g), 1e-6)
    Ds = ndi.gaussian_filter(np.clip(D, -8, 8), sigma / H)
    return float(sample(Ds, p[None])[0]), p


def best_prom(D, p0, kind, r=2.5, sigma=3.0):
    """the strongest crest (max) or hollow (min) of the smoothed field on the surface within r mm of p0"""
    Ds = ndi.gaussian_filter(np.clip(D, -8, 8), sigma / H)
    m = (np.abs(D) < 0.75) & ((X - p0[0]) ** 2 + (Y - p0[1]) ** 2 + (Z - p0[2]) ** 2 < r * r)
    if not m.any():
        return float("nan")
    return float(Ds[m].max() if kind == "crest" else Ds[m].min())


def depth_z(D, p, ring=4.0, look=0.8):
    """How deep a hollow opening toward +z goes at (x, y) near p: the first solid met marching down z from z = 30,
    on the axis (best of points within `look` mm) against the mean over a ring of radius `ring` round it. A crest gives < 0."""
    zs = np.arange(30.0, -10.0, -0.1)
    def first(x, y):
        P = np.stack([np.full_like(zs, x), np.full_like(zs, y), zs], 1); d = sample(D, P)
        i = int(np.argmax(d < 0)); return zs[i] if d[i] < 0 else np.nan
    a = np.linspace(0, 2 * np.pi, 16, endpoint=False)
    rim = np.nanmean([first(p[0] + ring * np.cos(t), p[1] + ring * np.sin(t)) for t in a])
    best = np.nanmin([first(p[0] + dx, p[1] + dy) for dx in (-look, 0, look) for dy in (-look, 0, look)])
    return float(rim - best)


def surf_dist(Da, Db):
    va, _ = surface(Da); vb, _ = surface(Db)
    a = np.abs(sample(Db, va)); b = np.abs(sample(Da, vb)); d = np.r_[a, b]
    return round(float(d.mean()), 3), round(float(np.percentile(d, 95)), 3), round(float(d.max()), 3)


def main():
    t0 = time.time()
    _b = BSpline(LO, LO + 50, 6.0); _C = np.random.default_rng(0).normal(size=(_b.M, 3)); _P = LO + 10 + 30 * np.random.default_rng(1).random((50, 3))
    print('eval check', np.abs(_b.matrix(_P) @ _C - _b.eval(_C, _P)).max(), flush=True)
    K = int(sys.argv[2]) if len(sys.argv) > 2 else 5
    T = template(1.6)
    big = BSpline(LO, LO + H * (N - 1), 12.0)         # the truth's deformation scale
    fit_bs = BSpline(LO + 4, LO + H * (N - 1) - 4, 4.0)    # the fitted field's control spacing
    feats = {"crest": np.array([0., 22.5, 0.]), "groove": np.array([10., 0., 16.]), "pit": np.array([-18., -8., 14.])}
    Pt, _ = surface(T, 2)
    crests = rng.uniform(1.0, 2.6, K)
    truths, Cs, aligned, dks = [], [], [], []
    for k in range(K):
        Ck = random_field(big, 5.0, 100 + k); dks.append(Ck)
        Tk = template(crests[k])
        Dk = warp_field(Tk, big, Ck)                    # donor shape in the template frame
        # a random similarity, then voxelised (binary) and re-distanced: a CT-like segmentation
        R = Rotation.from_rotvec(rng.normal(0, np.radians(7), 3)).as_matrix(); s = np.exp(rng.normal(0, 0.06)); t = rng.normal(0, 2, 3)
        P = np.stack([X.ravel(), Y.ravel(), Z.ravel()], 1)
        src = sample(Dk, ((P - t) @ R) / s).reshape(X.shape)          # source frame: x_s = s R x + t
        S = redistance(src)
        Ps, _ = surface(S, 2)
        Rf, sf, tf = similarity(T, S, Pt, Ps)
        # bring the source into the template frame by the fitted similarity (shape only, size kept apart)
        Sback = sample(S, (sf * P @ Rf.T + tf)).reshape(X.shape) / sf
        Sb = redistance(Sback)
        Pb, _ = surface(Sb, 2)
        C = fit_field(T, Sb, Pt, Pb, fit_bs)
        Cs.append(C); aligned.append(Sb)
        res = np.abs(sample(Sb, Pt + fit_bs.matrix(Pt) @ C))
        print("donor %d: true scale %.3f fitted %.3f; after field fit |S| median %.2f p95 %.2f" % (k, s, sf, np.median(res), np.percentile(res, 95)), flush=True)
    np.savez_compressed("cache_hard4.npz", Cs=np.array(Cs), aligned=np.array(aligned), dks=np.array(dks), crests=crests)
    post(T, big, fit_bs, feats, Pt, Cs, aligned, dks, crests, K, t0)


def post(T, big, fit_bs, feats, Pt, Cs, aligned, dks, crests, K, t0):
    # truth of the mean shape
    Ttrue = warp_field(template(crests.mean()), big, np.mean(dks, 0))
    # (a) plain mean of aligned SDFs
    Da = redistance(np.mean(aligned, 0))
    # (b) mean displacement applied to the template
    Cm = np.mean(Cs, 0)
    Db = warp_field(T, fit_bs, Cm)
    # (c) + fine normal-offset layer: each donor's leftover along the normal, smoothed, averaged, applied
    vT, fT = surface(Db, 1)
    off = np.zeros(len(vT))
    for k in range(K):
        # leftover of donor k against its own fitted warp, read at the mean-warped surface points carried to donor k
        P_k = vT + fit_bs.eval(Cs[k] - Cm, vT)
        off += np.clip(sample(aligned[k], P_k), -3, 3)
    off /= K
    # spread the per-vertex offset into a thin band of the grid and subtract it from the field
    acc = np.zeros(N); cnt = np.zeros(N)
    ijk = np.round((vT - LO) / H).astype(int)
    np.add.at(acc, tuple(ijk.T), off); np.add.at(cnt, tuple(ijk.T), 1)
    sm = 1.2
    O = ndi.gaussian_filter(acc, sm) / np.maximum(ndi.gaussian_filter(cnt, sm), 1e-6)
    O = np.where(ndi.gaussian_filter(cnt, sm) > 1e-3, O, 0.0)
    # extend into the band by nearest
    idx = ndi.distance_transform_edt(ndi.gaussian_filter(cnt, sm) <= 1e-3, return_distances=False, return_indices=True)
    O = O[tuple(idx)]
    Dc = redistance(Db + O.astype(np.float32))
    print("\nsurface distance to the true mean shape (mean, p95, max mm):")
    for name, D in (("template (no averaging)", T), ("(a) mean of aligned SDFs", Da), ("(b) mean B-spline displacement", Db), ("(c) (b) + fine normal layer", Dc)):
        print("  %-32s %s" % (name, surf_dist(D, Ttrue)))
    print("\nfeature prominence (smoothed field at the feature, mm; crest > 0, groove/pit < 0):")
    print("  %-32s %s" % ("", "  ".join("%8s" % f for f in feats)))
    dm = np.mean(dks, 0)
    tp = {f: p + big.eval(dm, p[None])[0] for f, p in feats.items()}
    print("  %-32s %s" % ("(true feature moved by)", "  ".join("%8.2f" % np.linalg.norm(tp[f] - feats[f]) for f in feats)))
    for name, D in (("true mean", Ttrue), ("template (at its own point)", T), ("(a) mean of aligned SDFs", Da), ("(b) mean B-spline displacement", Db), ("(c) (b) + fine normal layer", Dc)):
        pts = feats if name.startswith("template") else tp
        print("  %-32s %s" % (name, "  ".join("%8.3f" % prominence(D, pts[f])[0] for f in feats)))
    print("  best within 2.5 mm of the true place:")
    for name, D in (("true mean", Ttrue), ("template (at its own point)", T), ("(a) mean of aligned SDFs", Da), ("(b) mean B-spline displacement", Db), ("(c) (b) + fine normal layer", Dc)):
        pts = feats if name.startswith("template") else tp
        print("  %-32s %s" % (name, "  ".join("%8.3f" % best_prom(D, pts[f], f) for f in feats)))
    cp = {f: p + fit_bs.eval(Cm, p[None])[0] for f, p in feats.items()}
    for name, D in (("true mean", Ttrue), ("(a) mean of aligned SDFs", Da), ("(b) mean B-spline displacement", Db), ("(c) (b) + fine normal layer", Dc)):
        print("  at (b)'s carried point %-24s %s" % (name, "  ".join("%8.3f" % prominence(D, cp[f])[0] for f in feats)))
    print("  where (b) puts each feature vs the truth (mm):", "  ".join("%8.2f" % np.linalg.norm(p + fit_bs.eval(Cm, p[None])[0] - tp[f]) for f, p in feats.items()))
    print("  hollow depth along z (mm), at the true place for the truth and (a), at the carried place for (b), (c):")
    for name, D, pts in (("true mean", Ttrue, tp), ("template", T, feats), ("(a) mean of aligned SDFs", Da, tp), ("(b) mean B-spline displacement", Db, cp), ("(c) (b) + fine normal layer", Dc, cp)):
        print("  %-32s groove %6.2f  pit %6.2f" % (name, depth_z(D, pts["groove"]), depth_z(D, pts["pit"], ring=4.5)))
    print("fine layer offset: mean %.3f, |max| %.3f" % (off.mean(), np.abs(off).max()), "O range", float(O.min()), float(O.max()))
    # 'is it the average': the mean field equals the mean of the per-donor fields at the template's points (trivially, by linearity)
    At = fit_bs.matrix(Pt)
    dev = np.abs(At @ Cm - np.mean([At @ C for C in Cs], 0)).max()
    print("\nmax |u_mean - mean_k u_k| at the template points: %.2e mm" % dev)
    # fold check: Jacobian determinant of x -> x + u(x) on the grid
    U = np.moveaxis(fit_bs.eval(Cm, np.stack([X.ravel(), Y.ravel(), Z.ravel()], 1)).reshape(*X.shape, 3), -1, 0)
    J = np.stack([np.stack(np.gradient(U[k], H), 0) for k in range(3)]) + np.eye(3)[:, :, None, None, None]
    det = np.linalg.det(np.moveaxis(J, (0, 1), (-2, -1)))
    print("Jacobian determinant of the mean warp: min %.3f max %.3f" % (det.min(), det.max()))
    print("seconds %.0f" % (time.time() - t0))


def again():
    z = np.load("cache_hard4.npz"); T = template(1.6)
    big = BSpline(LO, LO + H * (N - 1), 12.0); fit_bs = BSpline(LO + 4, LO + H * (N - 1) - 4, 4.0)
    feats = {"crest": np.array([0., 22.5, 0.]), "groove": np.array([10., 0., 16.]), "pit": np.array([-18., -8., 14.])}
    Pt, _ = surface(T, 2)
    post(T, big, fit_bs, feats, Pt, list(z["Cs"]), list(z["aligned"]), list(z["dks"]), z["crests"], len(z["Cs"]), time.time())


if __name__ == "__main__":
    again() if sys.argv[1] == "again" else main()
