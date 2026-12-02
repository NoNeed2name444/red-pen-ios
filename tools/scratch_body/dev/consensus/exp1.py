"""Synthetic test: 6 'donors' = template (ellipsoid + crest + foramen) under random smooth warps.
(a) average of signed distance fields after the (known) similarity alignment
(b) template displacement average: demons registration template->donor on SDFs, mean displacement applied to template mesh
(c) same as (b) but crest landmarks pinned (feature-curve term)
Measures: crest height above base, foramen open (min radius), surface error to the true mean shape."""
import numpy as np, time
from scipy import ndimage as ndi
from skimage import measure
rng=np.random.default_rng(3)
h=1.0; n=72; ax=(np.arange(n)-n/2+0.5)*h
X,Y,Z=np.meshgrid(ax,ax,ax,indexing='ij')
def ell(X,Y,Z,r=(26,16,13)):
    k0=np.sqrt((X/r[0])**2+(Y/r[1])**2+(Z/r[2])**2); k1=np.sqrt((X/r[0]**2)**2+(Y/r[1]**2)**2+(Z/r[2]**2)**2)
    return k0*(k0-1)/np.maximum(k1,1e-9)
def smin(a,b,k):
    hh=np.clip(0.5+0.5*(b-a)/k,0,1); return b+(a-b)*hh-k*hh*(1-hh)
def shape(X,Y,Z):
    d=ell(X,Y,Z)
    # crest: a thin ridge along the top in x (tube radius 1.2 at y=16)
    cr=np.sqrt((Y-15.6)**2+Z**2)-1.3; cr=np.where(np.abs(X)<14,cr,np.maximum(cr,np.abs(X)-14))
    d=smin(d,cr,1.0)
    # foramen: hole radius 1.5 through z, at x=12,y=4
    fo=np.sqrt((X-12)**2+(Y-4)**2)-1.5
    d=np.maximum(d,-fo)
    return d
def warp_field(amp,seed):
    r=np.random.default_rng(seed); U=[]
    for k in range(3):
        g=r.normal(size=(n,n,n)); g=ndi.gaussian_filter(g,10); g*=amp/g.std(); U.append(g)
    return np.stack(U)
T=shape(X,Y,Z)
ND=6; donors=[]; warps=[]
for i in range(ND):
    U=warp_field(3.0,100+i)       # donor(x) = T(x - U(x))   (approx forward warp of amplitude ~3 mm)
    D=ndi.map_coordinates(T,[(X-U[0])/h+n/2-0.5,(Y-U[1])/h+n/2-0.5,(Z-U[2])/h+n/2-0.5],order=1,mode='nearest')
    # re-distance (as a segmentation would give): from mask
    m=D<0; D=(ndi.distance_transform_edt(~m)-ndi.distance_transform_edt(m))*h
    D=ndi.gaussian_filter(D,0.7)
    donors.append(D.astype(np.float32)); warps.append(U)
Ubar=np.mean(warps,0)
truth=ndi.map_coordinates(T,[(X-Ubar[0])+n/2-0.5,(Y-Ubar[1])+n/2-0.5,(Z-Ubar[2])+n/2-0.5],order=1,mode='nearest')
def crest_height(D):
    # along x in [-10,10], z=0: the top surface y at z=0 vs at z=+-5 (base), mean difference
    hs=[]
    for x in np.arange(-10,10.1,2):
        def top(z):
            col=ndi.map_coordinates(D,[np.full(400,x)+n/2-0.5,np.linspace(0,25,400)+n/2-0.5,np.full(400,z)+n/2-0.5],order=1)
            ins=np.where(col<0)[0]; return np.linspace(0,25,400)[ins.max()] if len(ins) else np.nan
        hs.append(top(0)-0.5*(top(-5)+top(5)))
    return np.nanmean(hs)
def foramen_open(D):
    # is the line through the foramen axis outside the solid along its whole crossing?  return max SDF min along axis
    col=ndi.map_coordinates(D,[np.full(200,12)+n/2-0.5,np.full(200,4)+n/2-0.5,np.linspace(-20,20,200)+n/2-0.5],order=1)
    return float(col.min())   # > 0: open
# (a) field average
A=np.mean(donors,0)
# (b) demons: find v_i on template grid so donor(x+v(x)) ~ T(x)
def demons(T,S,iters=120,sig=2.5,step=1.0,pins=None):
    v=np.zeros((3,)+T.shape,np.float32)
    base=[X/h+n/2-0.5,Y/h+n/2-0.5,Z/h+n/2-0.5]
    band=np.abs(T)<6
    for s in (4.0,2.5,1.5):
      for it in range(iters//3):
        Sw=ndi.map_coordinates(S,[base[k]+v[k]/h for k in range(3)],order=1,mode='nearest')
        g=np.stack(np.gradient(Sw,h))
        diff=(Sw-T)
        den=(g**2).sum(0)+diff**2+1e-6
        upd=-(diff/den)*g*band
        v=v+step*upd
        v=np.stack([ndi.gaussian_filter(v[k],s) for k in range(3)])
        if pins is not None:
            for (p,q) in pins:   # soft landmark pull: template point p should map to donor point q
                idx=tuple(np.round(p/h+n/2-0.5).astype(int))
                r=q-p
                w=np.exp(-((X-p[0])**2+(Y-p[1])**2+(Z-p[2])**2)/(2*3.0**2))
                for k in range(3): v[k]+= 0.5*(r[k]-v[k][idx])*w
    return v
t0=time.time()
V=[demons(T,D) for D in donors]
print('demons %.0fs'%(time.time()-t0))
vbar=np.mean(V,0)
# mean shape via template mesh moved by vbar; field version: resample template SDF through inverse map approx: R(x)=T(x - vbar(x))
def apply(T,vb):
    return ndi.map_coordinates(T,[(X-vb[0])/h+n/2-0.5,(Y-vb[1])/h+n/2-0.5,(Z-vb[2])/h+n/2-0.5],order=1,mode='nearest')
B=apply(T,vbar)
# (c) pinned crest + foramen landmarks (true correspondences, as a person's or a detector's landmarks would give)
def mapped(p,U):
    # donor point corresponding to template p: q = p + U(q) ~ p + U(p) iterated
    q=p.copy()
    for _ in range(5): q=p+np.array([ndi.map_coordinates(U[k],[[q[0]+n/2-0.5],[q[1]+n/2-0.5],[q[2]+n/2-0.5]],order=1)[0] for k in range(3)])
    return q
lm=[np.array(p,float) for p in [(-10,16.9,0),(0,16.9,0),(10,16.9,0),(12,4,13),(12,4,-13)]]
t0=time.time()
Vp=[demons(T,D,pins=[(p,mapped(p,U)) for p in lm]) for D,U in zip(donors,warps)]
print('pinned demons %.0fs'%(time.time()-t0))
C=apply(T,np.mean(Vp,0))
def surf_err(D,ref):
    v,f,_,_=measure.marching_cubes(D,0.0,spacing=(h,h,h)); v=v-(n/2-0.5)*h
    d=ndi.map_coordinates(ref,[v[:,k]/h+n/2-0.5 for k in range(3)],order=1)
    return np.mean(np.abs(d)),np.percentile(np.abs(d),99)
for name,D in [('template',T),('truth mean',truth),('donor0',donors[0]),('(a) SDF average',A),('(b) displacement avg',B),('(c) + pinned features',C)]:
    e=surf_err(D,truth)
    print('%-24s crest %.2f mm  foramen %s (%.2f)  err to truth mean %.2f / p99 %.2f'%(name,crest_height(D),'open' if foramen_open(D)>0 else 'SHUT',foramen_open(D),e[0],e[1]))
print('Euler number of the solid (1 = no tunnel, 0 = one tunnel = foramen open):')
for name,D in [('template',T),('truth mean',truth)]+[('donor%d'%i,d) for i,d in enumerate(donors)]+[('(a) SDF average',A),('(b) displacement avg',B),('(c) + pinned',C)]:
    print('  %-22s %d'%(name,measure.euler_number(D<0,connectivity=3)))
