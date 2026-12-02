"""dev/avg_synth.py: the synthetic donors behind check A19 (avg_bspline.py).

One template shape: an ellipsoidal "bone" (radii 30, 18, 15 mm) with a crest along its top (a tube of radius 1.4 mm,
standing out by an amount that varies from donor to donor) and a canal: a blind bore of radius 2 mm going about 5 mm
into its front face. Donor k is the template, with its own crest height, carried by a known smooth warp
W_k = x + u_k(x): a cubic B-spline on a 12 mm lattice, made of a part shared by every donor (so the population's
mean is not the template) and a part of the donor's own. The true mean shape is the template with the mean crest
height carried by the mean warp. Each donor is given to the fit as oriented surface points (marching cubes of its
field, binned to a spacing, normals from the field's gradient), and its field is kept for the plain average of
signed-distance fields that the method is compared against.

It is the experiment of dev/consensus/simplest/exp_bspline.py made into a small fixed set (that file is not
imported); the similarity step and the voxelisation of that experiment are left out, because the check is about the
B-spline displacement, not about registration.
Only numpy, scipy, scikit-image and avg_bspline.
"""
import os
import sys

import numpy as np
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
from skimage import measure

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import avg_bspline as B

H = 1.0
LO = np.array([-44.0, -32.0, -29.0])
HI = np.array([44.0, 32.0, 29.0])
RADII = (30.0, 18.0, 15.0)
CREST_TPL = 1.6                 # the template's crest (mm the tube is raised by, scaled 0.6 below)
CANAL_XY = (8.0, 0.0)           # the bore's axis runs along z through (x, y)
CANAL_R = 2.0
CANAL_FLOOR = 9.0               # z of the bore's flat floor; the front face is near z = 14.5 there
SHARED_AMP, OWN_AMP = 2.5, 3.0  # mm, largest displacement of the shared and of each donor's own part of the warp
TALUS_SPACING = 0.85            # template point spacing for the talus-sized problem of A19d (about 6,000 points)


def axes(h=H):
    n = np.round((HI - LO) / h).astype(int) + 1
    return [LO[k] + h * np.arange(n[k]) for k in range(3)]


def _smin(a, b, k):
    t = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * t - k * t * (1 - t)


def shape(crest, h=H):
    """The template's rough field (not yet a distance) with the crest raised by `crest`."""
    X, Y, Z = np.meshgrid(*axes(h), indexing="ij")
    r = RADII
    q = np.sqrt((X / r[0]) ** 2 + (Y / r[1]) ** 2 + (Z / r[2]) ** 2)
    D = (q - 1) * 17.0
    t = np.sqrt((Y - (r[1] - 0.4 + crest * 0.6)) ** 2 + Z ** 2) - 1.4
    t = np.where(np.abs(X) < 18, t, np.maximum(t, np.abs(X) - 18))
    D = _smin(D, t, 1.2)
    g = np.maximum(np.sqrt((X - CANAL_XY[0]) ** 2 + (Y - CANAL_XY[1]) ** 2) - CANAL_R, -(Z - CANAL_FLOOR))
    D = np.maximum(D, -g)
    return redistance(D.astype(np.float32), LO, h)


def redistance(D, lo, h, band=6.0):
    """A true signed distance of the field's zero set: point-to-plane distance to the nearest vertex of its marching
    cubes surface inside the band (sub-voxel), the voxel distance transform beyond it."""
    v, _, n, _ = measure.marching_cubes(D, 0.0, spacing=(h, h, h))
    v = v + lo
    nrm = -n                                      # marching cubes normals point toward lower values (inside)
    m = D < 0
    far = (ndi.distance_transform_edt(~m, sampling=h) - ndi.distance_transform_edt(m, sampling=h)).astype(np.float32)
    I = np.argwhere(np.abs(far) < band)
    P = lo + h * I
    _, j = cKDTree(v).query(P)
    d = np.einsum("ij,ij->i", nrm[j], P - v[j])
    out = far.copy()
    out[tuple(I.T)] = d.astype(np.float32)
    return out


def surface_points(D, lo, h, spacing):
    """Oriented surface points of a field: marching cubes vertices binned to `spacing`, normals from the gradient."""
    v, _, _, _ = measure.marching_cubes(D, 0.0, spacing=(h, h, h))
    v = v + lo
    key = np.floor(v / spacing).astype(np.int64)
    _, first = np.unique(key, axis=0, return_index=True)
    p = v[np.sort(first)]
    gx = [np.gradient(D, h, axis=k) for k in range(3)]
    n = np.stack([ndi.map_coordinates(g, ((p - lo) / h).T, order=1, mode="nearest") for g in gx], 1)
    return dict(p=p, n=n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12), bone=np.zeros(len(p), np.int64))


def random_warp(amp, seed):
    """A smooth known warp: random coefficients on a 12 mm lattice over the block, smoothed, scaled to `amp` mm."""
    lat = B.Lattice(LO, HI, 12.0, pad=0.0)
    r = np.random.default_rng(seed)
    C = ndi.gaussian_filter(r.normal(0, 1, (3,) + lat.shape), (0, 1, 1, 1))
    c = C.reshape(3, -1)[:, lat.ids].T
    G = np.stack(np.meshgrid(*[np.linspace(LO[k], HI[k], 12) for k in range(3)], indexing="ij"), -1).reshape(-1, 3)
    u = B.evaluate([(lat, c)], G)
    return [(lat, c * amp / np.abs(u).max())]


def donors(k=5, seed=3, h=H, tpl_spacing=1.5, src_spacing=1.0):
    """The synthetic set. Returns a dict: lo, hi (the shape's box), h, T (template field), tpl (template points),
    donors (list of dicts: pts, crest, warp), truth (true mean field), true_warp, sdf_mean (plain mean of the donors'
    fields), canal and crest (template points at the canal's mouth and the crest's top)."""
    rng = np.random.default_rng(seed)
    T = shape(CREST_TPL, h)
    tpl = surface_points(T, LO, h, tpl_spacing)
    out = dict(lo=tpl["p"].min(0), hi=tpl["p"].max(0), h=h, T=T, tpl=tpl, donors=[],
               canal=np.array([CANAL_XY[0], CANAL_XY[1], RADII[2] * np.sqrt(1 - (CANAL_XY[0] / RADII[0]) ** 2)]),
               crest=np.array([0.0, RADII[1] - 0.4 + CREST_TPL * 0.6 + 1.4, 0.0]))
    out["glo"] = LO
    if k == 0:
        return out
    shared = random_warp(SHARED_AMP, 1000 + seed)
    crests = rng.uniform(1.0, 2.6, k)
    acc = np.zeros(T.shape, np.float64)
    own = []
    for i in range(k):
        w = random_warp(OWN_AMP, 100 + i + 17 * seed)
        lat = w[0][0]
        warp = [(lat, shared[0][1] + w[0][1])]
        own.append(w[0][1])
        Dk, _ = B.warp_field(shape(crests[i], h), LO, h, warp)
        acc += Dk
        out["donors"].append(dict(pts=surface_points(Dk, LO, h, src_spacing), crest=float(crests[i]), warp=warp))
        del Dk
    out["sdf_mean"] = (acc / k).astype(np.float32)
    out["true_warp"] = [(lat, shared[0][1] + np.mean(own, 0))]
    out["truth"], _ = B.warp_field(shape(float(crests.mean()), h), LO, h, out["true_warp"])
    return out


def surf_dist(Da, Db, lo, h):
    """Symmetric surface distance (mean, p95, max mm): each surface's vertices read in the other's field."""
    va, _, _, _ = measure.marching_cubes(Da, 0.0, spacing=(h, h, h))
    vb, _, _, _ = measure.marching_cubes(Db, 0.0, spacing=(h, h, h))
    s = lambda D, P: ndi.map_coordinates(D, (P / h).T, order=1, mode="nearest")
    d = np.abs(np.r_[s(Db, va), s(Da, vb)])
    return float(d.mean()), float(np.percentile(d, 95)), float(d.max())


def _first_solid(D, lo, h, x, y, z_from, z_to, axis=2):
    zs = np.arange(z_from, z_to, -0.05)
    P = np.zeros((len(zs), 3))
    oth = [k for k in range(3) if k != axis]
    P[:, oth[0]] = x
    P[:, oth[1]] = y
    P[:, axis] = zs
    d = ndi.map_coordinates(D, ((P - lo) / h).T, order=1, mode="nearest")
    i = int(np.argmax(d < 0))
    if d[i] >= 0:
        return np.nan
    # linear interpolation of the crossing between samples i-1 and i
    if i > 0:
        return zs[i - 1] + (zs[i] - zs[i - 1]) * d[i - 1] / (d[i - 1] - d[i])
    return zs[i]


def canal_depth(D, lo, h, p, ring=4.5, look=0.6):
    """How deep the bore at p goes along -z: the mean first-solid z on a ring of radius `ring` round its axis less the
    deepest first-solid z near the axis (a 3 x 3 look within `look` mm)."""
    a = np.linspace(0, 2 * np.pi, 16, endpoint=False)
    z0, z1 = p[2] + 12, p[2] - 14
    rim = np.nanmean([_first_solid(D, lo, h, p[0] + ring * np.cos(t), p[1] + ring * np.sin(t), z0, z1) for t in a])
    floor = np.nanmin([_first_solid(D, lo, h, p[0] + dx, p[1] + dy, z0, z1) for dx in (-look, 0, look)
                       for dy in (-look, 0, look)])
    return float(rim - floor)


def crest_height(D, lo, h, p, side=4.5):
    """How far the crest at p stands above the surface `side` mm to either side of it (along z), looking down -y."""
    top = _first_solid(D, lo, h, p[0], p[2], p[1] + 10, p[1] - 14, axis=1)
    base = np.nanmean([_first_solid(D, lo, h, p[0], p[2] + s, p[1] + 10, p[1] - 14, axis=1) for s in (-side, side)])
    return float(top - base)


def _sphere_points(c, r, spacing):
    n = int(4 * np.pi * r * r / spacing ** 2)
    i = np.arange(n) + 0.5
    phi = np.arccos(1 - 2 * i / n)
    th = np.pi * (1 + 5 ** 0.5) * i
    u = np.stack([np.cos(th) * np.sin(phi), np.sin(th) * np.sin(phi), np.cos(phi)], 1)
    return np.asarray(c, float) + r * u, u


def two_blobs(spacing=1.0):
    """Two touching spheres (radius 10 mm, centres at x = -10 and +10), labels 0 and 1. In the source the first has
    shrunk to radius 7 about its centre and the second is unchanged, so near the contact the first blob's template
    points have the second blob's surface closer than their own. Returns (tpl, src, truth) where truth(X, labels)
    gives, for the first blob's points, the distance to their own true surface, to the other blob's, and the mask of
    points within 6 mm of the contact."""
    ca, cb, r, ra = np.array([-10.0, 0, 0]), np.array([10.0, 0, 0]), 10.0, 7.0
    pa, na = _sphere_points(ca, r, spacing)
    pb, nb = _sphere_points(cb, r, spacing)
    tpl = dict(p=np.vstack([pa, pb]), n=np.vstack([na, nb]), bone=np.r_[np.zeros(len(pa), int), np.ones(len(pb), int)])
    qa, ma = _sphere_points(ca, ra, spacing * 0.75)
    qb, mb = _sphere_points(cb, r, spacing * 0.75)
    src = dict(p=np.vstack([qa, qb]), n=np.vstack([ma, mb]), bone=np.r_[np.zeros(len(qa), int), np.ones(len(qb), int)])
    first = tpl["bone"] == 0
    near = first & (np.linalg.norm(tpl["p"], axis=1) < 6.0)

    def truth(X, labels):
        own = np.abs(np.linalg.norm(X - ca, axis=1) - ra)
        other = np.abs(np.linalg.norm(X - cb, axis=1) - r)
        return own, other, near
    return tpl, src, truth


def box_of(P):
    return P.min(0), P.max(0)


if __name__ == "__main__":
    import time
    t0 = time.time()
    d = donors()
    print("template points %d, donor points %s, %.1f s" % (len(d["tpl"]["p"]), [len(x["pts"]["p"]) for x in d["donors"]],
                                                          time.time() - t0))
    for name, D in (("template", d["T"]), ("field average", d["sdf_mean"])):
        print(name, "to the true mean (mean, p95, max mm):", surf_dist(D, d["truth"], LO, H))
    p = d["canal"] + B.evaluate(d["true_warp"], d["canal"][None])[0]
    print("canal depth: template %.2f, truth %.2f, field average %.2f" % (
        canal_depth(d["T"], LO, H, d["canal"]), canal_depth(d["truth"], LO, H, p), canal_depth(d["sdf_mean"], LO, H, p)))
    print("talus-sized template points:", len(surface_points(d["T"], LO, H, TALUS_SPACING)["p"]))
