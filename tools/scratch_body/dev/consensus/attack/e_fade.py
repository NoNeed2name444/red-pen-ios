# 4.1/4.2: a fine level (4 mm) that only CT speaks at, next to a region where it abstains
# (feature not found -> abstain in mask+3 mm; or field-of-view edge). CT's 4 mm vote there: +0.8 mm.
import numpy as np, sys; sys.path.insert(0,'.')
from scipy.ndimage import gaussian_filter1d
from bs1d import hfit
x=np.linspace(-25,25,1001); dx=x[1]-x[0]
a=(np.abs(x)>6).astype(float)                       # abstain inside |x|<6 (feature 6 mm wide + 3 mm)
a=gaussian_filter1d(np.minimum(a,(np.abs(x)>7).astype(float)),1/dx)   # erode 1 mm, smooth 1 mm
A=np.minimum(1,a); A=gaussian_filter1d(A,1.5/dx)    # class presence, smoothed 1.5 mm
u4=0.8
U4=np.where(A>=0.05,(A*u4)/np.maximum(A,1e-12),0)  # step 1: only CT speaks at 4 mm
Ubar=A*u4+(1-A)*U4                                  # step 2
print("intended: fade 0 -> 0.8 over ~4 mm. spec: largest jump between samples 0.05 mm apart = %.3f mm"%np.abs(np.diff(Ubar)).max())
print("value at A=0.06: %.3f ; at A=0.04: %.3f"%(Ubar[np.argmin(np.abs(A-0.06))],Ubar[np.argmin(np.abs(A-0.04))]))
f=hfit(x,Ubar,[4],-30,30,lam=0.05)(x)
print("after refit at 4 mm: overshoot %.2f mm above 0.8, dip %.2f below 0 (ringing)"%(f.max()-0.8,-f.min()))
