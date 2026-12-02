import numpy as np, sys
sys.path.insert(0,'../attack')
from bs1d import design
R=12.0; s=np.linspace(-40,40,3201); ne=np.abs(np.sin(np.clip(s/R,-np.pi/2,np.pi/2)))
w=np.clip(1-ne/0.15,0,1)
def sstep(t): t=np.clip(t,0,1); return t*t*t*(t*(6*t-15)+10)   # C2 smootherstep
def run(L,r,lam=0.05,Ls=None):
    B,j=design(s,L,-45,45); D=np.diff(np.eye(len(j)),axis=0)/L
    A=B.T@(w[:,None]*B)+lam*D.T@D
    c=np.linalg.solve(A+1e-9*np.eye(len(j)),B.T@(w*r))
    I=np.diag(B.T@(w[:,None]*B)); x=B@(I/(0.5*I.max()))
    P=sstep((x-0.05)/0.45)          # 0 below 0.05 of half the peak information, 1 above 0.5
    return B@c,P
for L in (8,4):
  for r in (1.0,):
    f,P=run(L,r); fin=P*f/(1+P)
    g=np.gradient(fin,s); k=np.gradient(g,s)
    print("L=%d r=%.1f: rim %.3f, FWHM %.1f, support |s|<=%.1f, slope %.2f deg, max|curv| %.4f 1/mm, max step %.5f"%(L,r,fin[len(s)//2],np.ptp(s[fin>fin.max()/2]),abs(s[P>0]).max(),np.degrees(np.arctan(abs(g).max())),abs(k).max(),abs(np.diff(fin)).max()))
# two levels: picture's 8 mm field, then its 4 mm detail on top (picture with pixel <= 4/3 mm)
