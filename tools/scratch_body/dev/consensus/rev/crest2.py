import numpy as np, sys; sys.path.insert(0,'../attack')
from bs1d import hfit
x=np.linspace(-20,20,801); sig=1.5; g=np.exp(-x**2/(2*sig**2)); hT=1.0; hs=np.linspace(1.0,2.6,9)
def prom(y): return y[np.abs(x)<0.05].mean()-y[np.abs(np.abs(x)-4)<0.05].mean()
phi=np.clip(1-np.abs(x)/3,0,1); phi=phi*phi*(3-2*phi)
pbar=np.mean([prom(h*g) for h in hs])
for Ls in ([8],[8,4],[8,4,2]):
    u=np.mean([hfit(x,(h-hT)*g,Ls,-25,25,lam=0.05)(x) for h in hs],axis=0); W=hT*g+u
    res=pbar-prom(W); cap=min(1.5,0.5*hT); e=np.clip(res,-cap,cap)
    print(Ls,"true %.3f warp %.3f residual edit %+.3f -> %.3f"%(pbar,prom(W),e,prom(W+e*phi)))
