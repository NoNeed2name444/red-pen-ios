import numpy as np, sys; sys.path.insert(0,'../attack')
from scipy.ndimage import gaussian_filter1d
from bs1d import hfit
x=np.linspace(-25,25,1001); dx=x[1]-x[0]; u4=0.8
a=np.minimum((np.abs(x)>6),(np.abs(x)>7)).astype(float); a=gaussian_filter1d(a,1/dx)
for sig in (1.5,2.0):
    A=gaussian_filter1d(np.minimum(1,a),sig/dx)
    fin=A*u4/np.maximum(1,A)                          # value fades with presence
    f=hfit(x,fin,[4],-30,30,lam=0.05)(x); g=np.gradient(f,x)
    print("sigma %.1f: max step %.4f mm, refit overshoot %.3f dip %.3f, slope %.1f deg"%(sig,abs(np.diff(fin)).max(),f.max()-0.8,-f.min(),np.degrees(np.arctan(abs(g).max()))))
# harmonic fill inside the patch instead (1D: linear between borders -> constant 0.8)
fin=np.full_like(x,u4); f=hfit(x,fin,[4],-30,30,lam=0.05)(x)
print("harmonic fill: max dev from 0.8 %.4f"%abs(f-u4).max())
