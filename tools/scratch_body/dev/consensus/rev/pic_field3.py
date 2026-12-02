import numpy as np, sys
sys.path.insert(0,'../attack')
from bs1d import design
R=12.0; s=np.linspace(-60,60,4801); ne=np.abs(np.sin(np.clip(s/R,-np.pi/2,np.pi/2)))
w=np.clip(1-ne/0.15,0,1)
def sstep(t): t=np.clip(t,0,1); return t*t*t*(t*(6*t-15)+10)
def fieldP(L,lam=0.05,lo=0.02,hi=1.0):
    B,j=design(s,L,-65,65); D=np.diff(np.eye(len(j)),axis=0)/L
    A=B.T@(w[:,None]*B)+lam*D.T@D
    c=np.linalg.solve(A+1e-9*np.eye(len(j)),B.T@(w*1.0))
    I=np.diag(B.T@(w[:,None]*B)); x=B@(I/I.max())
    return B@c, sstep((x-lo)/(hi-lo)), x
for L in (8,4):
  for lo,hi in ((0.05,0.5),(0.02,1.0),(0.0,1.0)):
    f,P,x=fieldP(L,lo=lo,hi=hi); fin=P*f/(1+P)
    g=np.gradient(fin,s); k=np.gradient(g,s)
    print("L=%d P ramp %.2f..%.2f: rim %.3f, FWHM %.1f, support |s|<=%.1f, slope %.2f deg, max|curv| %.4f"%(L,lo,hi,fin[len(s)//2],np.ptp(s[fin>fin.max()/2]),abs(s[P>0]).max(),np.degrees(np.arctan(abs(g).max())),abs(k).max()))
