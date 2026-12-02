# A picture votes through its own smooth field: rim gaps fitted by a cubic B-spline (membrane prior),
# presence from the fit's information, smoothly saturated. CT votes 0 everywhere; plate says +1 mm on its rim.
import numpy as np, sys
sys.path.insert(0,'../attack')
from bs1d import design, b3
R=12.0; s=np.linspace(-40,40,1601); ne=np.abs(np.sin(np.clip(s/R,-np.pi/2,np.pi/2)))
w=np.clip(1-ne/0.15,0,1); r=1.0
def picfield(L,lam=0.05,I0=None):
    B,j=design(s,L,-45,45)
    D=np.diff(np.eye(len(j)),axis=0)/L
    A=B.T@(w[:,None]*B)+lam*D.T@D
    c=np.linalg.solve(A+1e-9*np.eye(len(j)),B.T@(w*r))
    I=np.diag(B.T@(w[:,None]*B))          # information per control point
    I0=I.max()*0.5 if I0 is None else I0
    x=B@(I/I0)                             # smooth information density at each point
    P=1-np.exp(-2*x)                       # smooth saturation in [0,1)
    P=np.where(P<0.02,0,P)                 # abstain where the picture says almost nothing
    return B@c, P
for L in (8,4):
    f,P=picfield(L)
    fin=(0*1+P*f)/(1+P)
    g=np.gradient(fin,s); k=np.gradient(g,s)
    sup=s[P>0]; half=s[fin>fin.max()/2]
    print("L=%d: rim value %.3f (ideal 0.5), peak %.3f, FWHM %.1f mm, support |s|<=%.1f mm, max slope %.2f deg, max |curv| %.4f 1/mm, max step between samples %.4f mm"%(
        L,fin[np.argmin(abs(s))],fin.max(),np.ptp(half),abs(sup).max(),np.degrees(np.arctan(abs(g).max())),abs(k).max(),abs(np.diff(fin)).max()))
# compare: per-point band (w honoured), the draft's intent
fin2=(w*r)/(1+w); g=np.gradient(fin2,s); k=np.gradient(g,s)
print("per-point band: peak %.3f, FWHM %.1f, max slope %.1f deg, max |curv| %.3f 1/mm"%(fin2.max(),np.ptp(s[fin2>fin2.max()/2]),np.degrees(np.arctan(abs(g).max())),abs(k).max()))
# a template bone's typical curvature: talus body radius ~ 12-20 mm -> 0.05-0.08 1/mm
