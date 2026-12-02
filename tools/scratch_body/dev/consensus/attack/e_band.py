# Picture rim band: spec 5.4 (Pi_c projector, S^+ value) and 4.2 step 3, CT voting everywhere.
import numpy as np, sys; sys.path.insert(0,'.')
from bs1d import hfit
R=12.0                         # radius of curvature across the rim (mm)
s=np.linspace(-15,15,601)      # arc length across the rim (mm); rim at s=0
ne=np.abs(np.sin(s/R))         # |n.e_view|
w=np.clip(1-ne/0.15,0,1)       # spec taper
U_ct=np.zeros_like(s)          # CT class says 0
r=1.0                          # the plate says +1 mm (value u_c along d)
tau=0.25
Pi=(w>tau).astype(float)       # eigenvalue of S_c = w -> projector 1 or 0
u_g=np.where(w>tau, (w*r)/np.maximum(w,1e-12), 0)   # S^+ w r = r
fin=(1*U_ct+Pi*u_g)/(1+Pi)
# what the taper was meant to give (weight w, not the projector):
fin_int=(U_ct+w*r)/(1+w)
i=np.argmax(np.abs(np.diff(fin)))
print("rim band half-width where picture counts: %.2f mm"%(s[w>tau].max()))
print("spec: largest jump between neighbouring samples (0.05 mm apart): %.3f mm at s=%.2f"%(abs(np.diff(fin)).max(),s[i]))
print("intended taper: largest jump %.4f mm"%abs(np.diff(fin_int)).max())
for L in ([8,4],[8,4,2]):
    f=hfit(s,fin,L,-20,20,lam=0.05)(s)
    g=np.gradient(f,s)
    print("refit levels",L,": peak %.3f mm, min %.3f (overshoot), max slope %.1f deg"%(f.max(),f.min(),np.degrees(np.arctan(np.abs(g).max()))))
# A4 style check: share of voted points where |refit - xbar|>0.15
    print("   points off xbar by >0.15 mm: %.1f%%"%(100*np.mean(np.abs(f-fin)>0.15)))
print("--- with the taper honoured (weight w instead of the projector)")
for L in ([8,4],[8,4,2]):
    f=hfit(s,fin_int,L,-20,20,lam=0.05)(s); g=np.gradient(f,s)
    print("refit",L,": belt peak %.3f mm, slope %.1f deg, FWHM %.1f mm"%(f.max(),np.degrees(np.arctan(np.abs(g).max())),np.ptp(s[f>f.max()/2])))
