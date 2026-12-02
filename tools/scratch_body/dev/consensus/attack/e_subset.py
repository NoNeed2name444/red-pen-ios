# 4.1 within one class: 200 CT donors; 197 end their field of view at x=0 (a scan cut through the bone), 3 go on.
import numpy as np, sys; sys.path.insert(0,'.')
from scipy.ndimage import gaussian_filter1d
from bs1d import hfit
rng=np.random.default_rng(1)
x=np.linspace(-20,20,801); dx=x[1]-x[0]
n=200; dev=rng.normal(0,1.0,n)            # each donor's normal offset in this patch, sd 1 mm (smooth over the patch)
fov=np.where(np.arange(n)<3, 99.0, 0.0)   # 3 donors extend beyond x=0
ups=[]
for trial in range(200):
    dev=rng.normal(0,1.0,n)
    a=np.array([gaussian_filter1d(((x< f-1-3)).astype(float),1/dx) for f in fov])   # 3 mm inside FOV, erode 1 mm, smooth 1 mm
    A=np.minimum(1,a.sum(0)); A=gaussian_filter1d(A,1.5/dx)
    uc=(a*dev[:,None]).sum(0)/np.maximum(a.sum(0),1e-12)
    ups.append(np.abs(uc[x>2].mean()-uc[x<-8].mean()))
    if trial==0:
        f=hfit(x,uc,[8,4],-25,25)(x); g=np.gradient(f,x)
        print("trial 0: class presence A_c stays %.2f..%.2f across the cut (no fade)"%(A[x>-15].min(),A.max()))
        print("trial 0: class mean jumps %.2f mm within %.1f mm; refit slope %.0f deg"%(abs(uc[x>2].mean()-uc[x<-8].mean()),np.ptp(x[(np.abs(np.gradient(uc,x))>0.05)]) if np.any(np.abs(np.gradient(uc,x))>0.05) else 0,np.degrees(np.arctan(np.abs(g).max()))))
print("over 200 trials: median step %.2f mm, p90 %.2f mm"%(np.median(ups),np.percentile(ups,90)))
