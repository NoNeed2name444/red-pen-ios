"""avg_warp.py: the first half of the averaging engine's warp (CONSENSUS.md 4.5 steps 1 and 2, 9.3 A4 and the W part
of A7).

    refit(p, comb, lats, log)      -> (levels, info)   the combined displacement refitted to the lattices, level by level
    band_map(fields, levels)       -> dict             det(I + grad u) and the largest singular value on each bone's band
    warp(fields, levels, log)      -> dict             every template bone warped by the one map, then redistanced

The combine gives a displacement at the template's points; the build needs it as coefficients (one map W(x) = x + u(x)
for every bone). So the displacement is refitted one lattice at a time, each level weighted by its own presence, the
map's conditions are measured where the surfaces are, and only a map inside them is used: D_b^W(x) = D_b^T(W^-1(x)).

A warped field is no longer a distance, so it is redistanced: within 6 mm of its surface (the band the carve reads)
each grid point gets the exact signed distance to the warped field's own marching-cubes zero surface, point to
triangle. A voxel distance eased by a blur moved the surface 0.4 to 0.5 mm at h = 1 mm, which is why it is not used.

Feature edits, posture, placement, size, the carve, the split and the mesh are the second half and are not here.
Computation is float64; the fields returned are float32.
"""
import time

import numpy as np
from scipy.spatial import cKDTree
from skimage.measure import marching_cubes

import avg_bspline as B

MAP_BAND = 4.0        # mm: the band the map is judged on, |D_T| < 4 (A7)
DET_RANGE = (0.5, 2.0)   # A7: det(I + grad u) on the band
SIGMA_MAX = 0.7       # A7: the largest singular value of grad u stays below this, so the fixed-point inverse converges
RESIDUAL_MAX = 0.01   # mm, A7: the largest |W(W^-1(y)) - y| on the band
REACH = 6.0           # mm: the redistanced band, JOINT_REACH + 1 (what the carve needs)
CHUNK = 200_000       # points per piece, so no step holds more than a few hundred MB
K_FIRST = 4           # nearest centroids tried first; a point not settled by them tries four times as many


def _quiet(*a):
    pass


# ---------------------------------------------------------------- 4.5 step 1: the refit
def refit(p, comb, lats, log=print):
    """The combined displacement comb['u'] at the points p fitted to the lattices, one at a time, coarsest first, each
    to what the coarser ones left and each weighted by its own level's presence comb['levels'][L]['mu'] (a level
    votes only where it was seen, so a hole at 2 mm does not pull the 2 mm lattice towards what 8 and 4 left there).
    lats is {L: lattice}. Returns (levels, info): the (lattice, coefficients) pairs in the order fitted, and one
    {'L', 'left_p95'} per level, the 95th percentile of what is left after it."""
    log = log or _quiet
    p = np.asarray(p, np.float64)
    R = np.asarray(comb['u'], np.float64).copy()
    levels, info = [], []
    for L in sorted(comb['levels'], reverse=True):
        w = np.asarray(comb['levels'][L]['mu'], np.float64)
        lv, _ = B.refit([lats[L]], p, R, w=w)
        R = R - B.evaluate(lv, p)
        levels += lv
        left = float(np.percentile(np.linalg.norm(R, axis=1), 95))
        info.append({'L': float(L), 'left_p95': left})
        log('  refit: level %g mm, %d coefficients, left p95 %.4f mm' % (L, lv[0][0].n_active, left))
    return levels, info


# ---------------------------------------------------------------- A7: the map on the band
def band_map(fields, levels):
    """For each bone, on the template grid's points with |D_T| < 4 mm: the smallest and largest det(I + grad u) and the
    largest singular value of grad u. A shear can keep the determinant at 1 and still have a large gradient, so both
    are bounded. ok is True only when every bone is inside A7."""
    bones, ok = {}, True
    for b, G in fields.items():
        X = np.asarray(G.lo, np.float64) + float(G.h) * np.argwhere(np.abs(G.D) < MAP_BAND)
        lo_d, hi_d, sig = np.inf, -np.inf, 0.0
        for s in range(0, len(X), CHUNK):
            g = B.grad(levels, X[s:s + CHUNK])
            det = np.linalg.det(np.eye(3)[None] + g)
            lo_d, hi_d = min(lo_d, float(det.min())), max(hi_d, float(det.max()))
            sig = max(sig, float(np.linalg.svd(g, compute_uv=False)[:, 0].max()))
        bones[b] = {'det_min': float(lo_d), 'det_max': float(hi_d), 'sigma_max': float(sig), 'points': int(len(X))}
        # a bone with no band point has nothing to judge, and nothing to warp either: it does not fail the map
        if len(X) and not (lo_d >= DET_RANGE[0] and hi_d <= DET_RANGE[1] and sig < SIGMA_MAX):
            ok = False
    return {'bones': bones, 'ok': bool(ok)}


# ---------------------------------------------------------------- the exact distance to a triangle mesh
def _closest(P, A, Bv, C):
    """The closest point of triangle (A, Bv, C) to P, row by row: the foot of the perpendicular when it falls inside,
    else the closest point of the edge or corner whose region P lies in."""
    ab, ac, ap = Bv - A, C - A, P - A
    d1, d2 = np.einsum('ij,ij->i', ab, ap), np.einsum('ij,ij->i', ac, ap)
    bp = P - Bv
    d3, d4 = np.einsum('ij,ij->i', ab, bp), np.einsum('ij,ij->i', ac, bp)
    cp = P - C
    d5, d6 = np.einsum('ij,ij->i', ab, cp), np.einsum('ij,ij->i', ac, cp)
    va, vb, vc = d3 * d6 - d5 * d4, d5 * d2 - d1 * d6, d1 * d4 - d3 * d2

    def ratio(a, b):                     # a / b, with 0 where an edge has no length
        return np.clip(a / np.where(b == 0, 1.0, b), 0.0, 1.0)

    den = va + vb + vc
    den = np.where(np.abs(den) < 1e-30, 1e-30, den)     # a triangle of no area: an edge or corner case takes over
    out = A + (vb / den)[:, None] * ab + (vc / den)[:, None] * ac
    # edges first, corners last: a corner's region overrides the edges that meet in it
    m = (vc <= 0) & (d1 >= 0) & (d3 <= 0)
    out[m] = (A + ratio(d1, d1 - d3)[:, None] * ab)[m]
    m = (vb <= 0) & (d2 >= 0) & (d6 <= 0)
    out[m] = (A + ratio(d2, d2 - d6)[:, None] * ac)[m]
    m = (va <= 0) & (d4 - d3 >= 0) & (d5 - d6 >= 0)
    out[m] = (Bv + ratio(d4 - d3, (d4 - d3) + (d5 - d6))[:, None] * (C - Bv))[m]
    m = (d1 <= 0) & (d2 <= 0)
    out[m] = A[m]
    m = (d3 >= 0) & (d4 <= d3)
    out[m] = Bv[m]
    m = (d6 >= 0) & (d5 <= d6)
    out[m] = C[m]
    return out


def mesh_distance(X, V, F):
    """The distance from each point of X to the triangle mesh (V, F), exact: the nearest triangle is never missed.
    A triangle nearer than the best found so far has its centroid within that best distance plus the largest
    centroid-to-vertex reach, so a point is settled once its k-th nearest centroid lies beyond that; the points not
    settled try four times as many centroids, until all are settled or every triangle has been tried."""
    X = np.asarray(X, np.float64)
    A, Bv, C = (np.asarray(V, np.float64)[F[:, k]] for k in range(3))
    cen = (A + Bv + C) / 3.0
    own = np.max([np.linalg.norm(Q - cen, axis=1) for Q in (A, Bv, C)], axis=0)     # each triangle's own reach
    reach = float(own.max())
    tree = cKDTree(cen)
    best = np.full(len(X), np.inf)
    todo, k, done = np.arange(len(X)), min(K_FIRST, len(cen)), 0
    while len(todo):
        left = []
        piece = max(1, 4_000_000 // k)
        for s in range(0, len(todo), piece):
            idx = todo[s:s + piece]
            dc, j = tree.query(X[idx], k=k)
            dc, j = dc.reshape(len(idx), -1)[:, done:], j.reshape(len(idx), -1)[:, done:]   # the nearer ones are tried
            # a triangle is at least its centroid's distance less its own reach away: one that cannot beat the best so
            # far is not tested (most of the far ones, since a triangle's own reach is about half the largest)
            r, c = np.nonzero(dc - own[j] <= best[idx][:, None])
            cols = j[r, c]
            d = np.full(j.shape, np.inf)
            d[r, c] = np.linalg.norm(X[idx[r]] - _closest(X[idx[r]], A[cols], Bv[cols], C[cols]), axis=1)
            best[idx] = np.minimum(best[idx], d.min(1))
            left.append(idx[dc[:, -1] <= best[idx] + reach + 1e-9])
        if k >= len(cen):
            break
        todo, done, k = np.concatenate(left), k, min(4 * k, len(cen))
    return best


def redistance(DW, lo, h, reach=REACH):
    """A warped field made a distance again near its surface. The surface is the marching-cubes zero surface of DW (as
    float32); every grid point with |DW| < reach gets the exact distance to it, capped at reach and signed by DW; the
    rest is DW clipped to +-reach. Returns (D float32, triangle count)."""
    lo = np.asarray(lo, np.float64)
    DW = np.asarray(DW, np.float32)
    out = np.clip(DW, -reach, reach).astype(np.float32)
    if not (DW.min() < 0.0 < DW.max()):
        return out, 0                                   # no zero surface in the block: nothing to redistance
    V, F, _, _ = marching_cubes(DW, 0.0, spacing=(float(h),) * 3)
    V = V.astype(np.float64) + lo
    idx = np.argwhere(np.abs(DW) < reach)
    for s in range(0, len(idx), CHUNK):
        ii = tuple(idx[s:s + CHUNK].T)
        d = np.minimum(mesh_distance(lo + float(h) * idx[s:s + CHUNK], V, F), reach)
        out[ii] = np.where(DW[ii] < 0, -d, d).astype(np.float32)
    return out, int(len(F))


# ---------------------------------------------------------------- 4.5 step 2: the shape warp
def warp(fields, levels, log=print):
    """Every template bone warped by the one map and redistanced. fields is {bone: Grid (D, lo, h)}. A map that breaks
    A7 on the band is reported and never used: then nothing is warped and ok is False with fields None. Returns
    {'fields': {bone: {'D' float32, 'lo' (3,), 'h'}} or None, 'map': band_map's dict, 'residual': {bone: the largest
    inverse residual on the band, mm}, 'triangles': {bone: triangles of the warped zero surface}, 'ok': bool}."""
    log = log or _quiet
    bm = band_map(fields, levels)
    for b, r in bm['bones'].items():
        log('  map: %s det [%.4f, %.4f], largest singular value %.4f on %d band points'
            % (b, r['det_min'], r['det_max'], r['sigma_max'], r['points']))
    if not bm['ok']:
        log('  map: outside A7 (det in [%g, %g], singular value < %g): nothing is warped' % (DET_RANGE + (SIGMA_MAX,)))
        return {'fields': None, 'map': bm, 'residual': {}, 'triangles': {}, 'ok': False}
    out, residual, triangles = {}, {}, {}
    for b, G in fields.items():
        DW, wi = B.warp_field(G.D, G.lo, G.h, levels, band=MAP_BAND)
        residual[b] = float(wi['max_residual_band'])
        t0 = time.time()
        D, triangles[b] = redistance(DW, G.lo, G.h)
        out[b] = {'D': D, 'lo': np.asarray(G.lo, np.float64).copy(), 'h': float(G.h)}
        log('  warp: %s in %.1f s, inverse residual %.2e mm on the band; redistanced to %d triangles in %.1f s'
            % (b, wi['seconds'], residual[b], triangles[b], time.time() - t0))
    ok = all(r <= RESIDUAL_MAX for r in residual.values())
    return {'fields': out, 'map': bm, 'residual': residual, 'triangles': triangles, 'ok': bool(ok)}
