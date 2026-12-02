import numpy as np
def b3(t):
    t=np.abs(t); out=np.zeros_like(t)
    m=t<1; out[m]=2/3-t[m]**2+t[m]**3/2
    m=(t>=1)&(t<2); out[m]=(2-t[m])**3/6
    return out
def design(x,L,lo,hi):
    j=np.arange(np.floor(lo/L)-2,np.ceil(hi/L)+3)
    return b3(x[:,None]/L-j[None,:]), j
def fit(x,y,L,lo,hi,lam=0.05,w=None):
    B,j=design(x,L,lo,hi); w=np.ones_like(x) if w is None else w
    D=np.diff(np.eye(len(j)),axis=0)/L   # membrane on coefficients
    A=B.T@(w[:,None]*B)+lam*len(j)*D.T@D*0+lam*D.T@D
    c=np.linalg.solve(A+1e-9*np.eye(len(j)),B.T@(w*y))
    return lambda q: design(q,L,lo,hi)[0]@c
def hfit(x,y,Ls,lo,hi,lam=0.05,w=None):
    fs=[];r=y.copy()
    for L in Ls:
        f=fit(x,r,L,lo,hi,lam,w); fs.append(f); r=r-f(x)
    return lambda q: sum(f(q) for f in fs)
