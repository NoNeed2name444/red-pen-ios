# A plate 1.0 mm thick in the template; every source says 0.5 mm (each face 0.25 mm inward).
# One shared displacement field across the plate (4.5: "the same W moves every bone").
import numpy as np, sys; sys.path.insert(0,'.')
from bs1d import hfit
for nb in (4.0,6.0,10.0):
    x=np.array([0.0,1.0,-nb,1+nb]); y=np.array([+0.25,-0.25,0,0])   # u along +x; neighbours keep still
    xs=np.repeat(x,1); 
    for Ls in ([8],[8,4],[8,4,2]):
        f=hfit(xs,y,Ls,-20,20,lam=0.05)
        t=1.0+f(np.array([1.0]))[0]-f(np.array([0.0]))[0]
        q=np.linspace(-1,2,301); J=1+np.gradient(f(q),q)
        print("neighbour surfaces %4.1f mm away, levels %-9s: thickness %.2f mm (asked 0.50); Jacobian min %.2f"%(nb,str(Ls),t,J.min()))
# and a thickening case (CT partial volume makes thin plates look thicker): faces +-0.4 outward
x=np.array([0.0,1.0,-6,7]); y=np.array([-0.4,0.4,0,0])
for Ls in ([8],[8,4],[8,4,2]):
    f=hfit(x,y,Ls,-20,20,lam=0.05); print("thicken ask 1.8 mm, levels",Ls,": got %.2f"%(1+f(np.array([1.]))[0]-f(np.array([0.]))[0]))
