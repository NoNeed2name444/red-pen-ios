# A picture whose stated view is 10 deg off; spec 5.3 bounds tilt to +-5 deg of the nominal view.
import numpy as np
from scipy import ndimage, optimize
rng=np.random.default_rng(0)
def sph(n):
    v=rng.normal(size=(n,3)); return v/np.linalg.norm(v,axis=1)[:,None]
P=sph(60000)*[25,15,12]                       # body
P=np.vstack([P, sph(8000)*5+[14,-10,11],       # a process 11 mm in front of the mid plane
                sph(8000)*4+[-17,6,-9]])       # one 9 mm behind it
def Ry(a): a=np.radians(a); return np.array([[np.cos(a),0,np.sin(a)],[0,1,0],[-np.sin(a),0,np.cos(a)]])
def Rx(a): a=np.radians(a); return np.array([[1,0,0],[0,np.cos(a),-np.sin(a)],[0,np.sin(a),np.cos(a)]])
px=0.25; N=320; c0=N//2
def mask(Q):
    i=np.round(Q[:,0]/px+c0).astype(int); j=np.round(Q[:,1]/px+c0).astype(int)
    m=np.zeros((N,N),bool); ok=(i>=0)&(i<N)&(j>=0)&(j<N); m[i[ok],j[ok]]=True
    return ndimage.binary_fill_holes(ndimage.binary_closing(m,iterations=3))
def proj(p):
    ty,tx,rot,s,dx,dy=p
    Q=(P@Ry(ty).T@Rx(tx).T)[:,:2]
    c,sn=np.cos(np.radians(rot)),np.sin(np.radians(rot)); Q=Q@np.array([[c,-sn],[sn,c]]).T
    return Q*s+[dx,dy]
truth=mask(proj([0,0,0,1,0,0]))[::-1,:]
edge=lambda m: m^ndimage.binary_erosion(m)
sd_true=ndimage.distance_transform_edt(~truth)-ndimage.distance_transform_edt(truth)  # signed, pixels
def cost(p):
    p=np.array(p); p[0]=np.clip(p[0],-5,5); p[1]=np.clip(p[1],-5,5)
    e=edge(mask(proj(p))); d=np.abs(sd_true[e])*px
    return np.mean(np.where(d<0.5,0.5*d*d,0.5*(d-0.25)))   # Huber 0.5 mm
best=[]
for k in range(6):
    x0=[rng.uniform(-5,5),rng.uniform(-5,5),0,1,0,0]
    r=optimize.minimize(cost,x0,method='Nelder-Mead',options={'maxiter':600,'xatol':1e-3,'fatol':1e-6,'initial_simplex':None})
    p=r.x.copy(); p[:2]=np.clip(p[:2],-5,5); best.append((r.fun,p))
best.sort(key=lambda t:t[0]); f0=best[0][0]
near=[p for f,p in best if f<=f0*1.01]
print("starts within 1%% of best: %d of %d; tilt_y spread %.2f deg; scale spread %.2f%%"%(len(near),len(best),np.ptp([p[0] for p in near]),100*np.ptp([p[3] for p in near])))
p=best[0][1]; print("fitted tilt_y %.2f (bound 5), tilt_x %.2f, scale %.3f"%(p[0],p[1],p[3]))
e=edge(mask(proj(p))); g=sd_true[e]*px
print("rim gaps the picture would vote: median|.| %.2f mm, p95 %.2f, max %.2f mm; share under the 3 mm cut %.0f%%"%(np.median(np.abs(g)),np.percentile(np.abs(g),95),np.abs(g).max(),100*np.mean(np.abs(g)<3)))
# same shape, correct nominal: residual floor
e=edge(mask(proj([10,0,0,1,0,0]))); print("control (true camera) p95 %.2f mm"%np.percentile(np.abs(sd_true[e]*px),95))
