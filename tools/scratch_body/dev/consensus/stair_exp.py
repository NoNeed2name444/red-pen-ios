# A 'bone' (ellipsoid, radii 20,14,10 mm) scanned as CT: voxel 0.8 x 0.8 x vz, PSF blur, noise.
# Surface from (1) the binary mask (threshold, then marching cubes at 0.5), (2) the intensities (iso-level, sub-voxel).
import numpy as np
from scipy import ndimage as ndi
from skimage import measure
rng = np.random.default_rng(0)
a = np.array([20., 14., 10.])
def truth_dist(P):   # approx signed distance of points to the ellipsoid (radial along algebraic)
    k = np.sqrt(((P/a)**2).sum(1)); return (k-1)*np.linalg.norm(P,axis=1)/np.maximum(k,1e-9)
for vz in (0.8, 1.5, 3.0):
    sp = np.array([0.8, 0.8, vz]); lo = -26
    n = np.ceil(52/sp).astype(int)
    # simulate at fine 0.2 mm then average down (partial volume), then PSF
    f = 0.2; m = np.array([260, 260, 260])
    g = [lo + f*(np.arange(k)+0.5) for k in m]
    X, Y, Z = np.meshgrid(*g, indexing='ij', sparse=True)
    inside = ((X/a[0])**2 + (Y/a[1])**2 + (Z/a[2])**2 < 1).astype(np.float32)
    fac = np.round(sp/f).astype(int); mm = (m//fac)*fac
    v = inside[:mm[0],:mm[1],:mm[2]].reshape(mm[0]//fac[0],fac[0],mm[1]//fac[1],fac[1],mm[2]//fac[2],fac[2]).mean((1,3,5))
    hu = -50 + 1200*v; hu = ndi.gaussian_filter(hu, 0.6/sp*0+[0.5,0.5,0.5]) + rng.normal(0, 25, hu.shape)
    sp = fac*f
    for name, vol, lev in (("mask", (hu > 550).astype(float), 0.5), ("iso", ndi.gaussian_filter(hu, 0.5), 550.0)):
        vv, ff, _, _ = measure.marching_cubes(vol, lev, spacing=tuple(sp))
        vv = vv + lo + sp/2
        d = truth_dist(vv)
        print(f"slice {vz} mm  {name:4s}: surface error mean {d.mean():+.2f}  rms {np.sqrt((d**2).mean()):.2f}  p99 {np.percentile(abs(d),99):.2f} mm")
