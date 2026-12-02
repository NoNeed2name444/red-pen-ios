# Spec 4.3 write-back on top of 4.5 warp: is the crest counted twice?
import numpy as np, sys; sys.path.insert(0,'.')
from bs1d import hfit
x=np.linspace(-20,20,801); sig=1.5
g=np.exp(-x**2/(2*sig**2))
hT=1.0; hs=np.linspace(1.0,2.6,9)            # donors' crest heights; mean 1.8
def prom(y): return y[np.abs(x)<0.05].mean()-y[np.abs(np.abs(x)-4)<0.05].mean()
phi=np.clip(1-np.abs(x)/3,0,1); phi=phi*phi*(3-2*phi)   # smoothstep falloff 3 mm
tmpl=hT*g
for Ls in ([8,4],[8,4,2]):
    u=np.mean([hfit(x,(h-hT)*g,Ls,-25,25,lam=0.05)(x) for h in hs],axis=0)  # mean of per-donor fits (exact correspondence)
    warp_only=tmpl+u
    pbar=np.mean(hs); edit=(pbar-hT)*phi; edit=np.minimum(edit,min(1.5,0.5*hT))  # cap min(1.5, 0.5 p_T)
    both=tmpl+edit+u
    print(Ls,"true mean prominence %.2f | warp only %.2f | spec (edit + warp) %.2f | edit uncapped + warp %.2f"%(
        prom(np.mean([h*g for h in hs],axis=0)),prom(warp_only),prom(both),prom(tmpl+(pbar-hT)*phi+u)))
