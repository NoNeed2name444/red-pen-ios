# Toy: N closed curves, each a circle (radius varies) with a crest (bump) whose place jitters.
# Compare four ways of averaging: (a) mean of signed-distance fields, (b) naive same-angle average,
# (c) correspondence after aligning the crest (landmark), (d) template + averaged feature parameters.
import numpy as np
from scipy import ndimage as ndi
rng = np.random.default_rng(1)
N, w, h = 20, 0.06, 3.0            # crest width (rad), height (mm)
th = np.linspace(0, 2*np.pi, 2000, endpoint=False)
def curve(R, c, hh, ww): return R + hh*np.exp(-0.5*((np.angle(np.exp(1j*(th-c))))/ww)**2)
for sig in (0.02, 0.06, 0.12):     # crest position jitter (rad); 0.06 rad at R=30 mm = 1.8 mm
    R = 30 + rng.normal(0, 1.5, N); c = 1.0 + rng.normal(0, sig, N); hs = h + rng.normal(0, .3, N)
    rs = np.array([curve(R[i], c[i], hs[i], w) for i in range(N)])
    # (b) same angle
    rb = rs.mean(0); pb = rb.max() - np.median(rb)
    # (a) SDF average on a 0.1 mm grid
    g = np.linspace(-40, 40, 801); X, Y = np.meshgrid(g, g, indexing='ij')
    A = np.zeros_like(X)
    for i in range(N):
        m = np.zeros(X.shape, bool)
        T = np.arctan2(Y, X) % (2*np.pi); Rr = np.hypot(X, Y)
        ri = np.interp(T, th, rs[i], period=2*np.pi); m = Rr < ri
        A += ndi.distance_transform_edt(~m)*0.1 - ndi.distance_transform_edt(m)*0.1
    A /= N
    # radius of zero level along angles
    ra = []
    for t in th[::10]:
        s = np.linspace(20, 39, 1900); v = ndi.map_coordinates(A, [(s*np.cos(t)+40)/0.1, (s*np.sin(t)+40)/0.1], order=1)
        k = np.argmax(v > 0); ra.append(s[k])
    ra = np.array(ra); pa = ra.max() - np.median(ra)
    # (c) landmark correspondence: shift each curve so its crest sits at mean c
    rc = np.array([np.interp(th + (c[i]-c.mean()), th, rs[i], period=2*np.pi) for i in range(N)]).mean(0)
    pc = rc.max() - np.median(rc)
    # (d) parameters averaged
    pd = hs.mean()
    print(f"jitter {sig:.2f} rad ({sig*30:.1f} mm): crest height kept  sdf-mean {pa/pd:.2f}  same-angle {pb/pd:.2f}  landmark-corr {pc/pd:.2f}  params 1.00   (true mean {pd:.2f} mm)")
