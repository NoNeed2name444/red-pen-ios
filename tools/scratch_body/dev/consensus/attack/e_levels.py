# Spec 4.2 steps 1-3 literally, one point, picture normal d = x.
import numpy as np
d=np.array([1.,0,0]); I=np.eye(3)
# CT votes at 8 and 4 mm; mesh (median edge 2 mm > 4/3) only at 8; Gray plate rim at this point.
u={'ct':{8:0*d,4:1.0*d},'mesh':{8:0*d,4:None}}
A={'ct':{8:1,4:1},'mesh':{8:1,4:0}}
U={}
for L in (8,4):
    num=sum(A[c][L]*(u[c][L] if u[c][L] is not None else 0) for c in u); den=sum(A[c][L] for c in u)
    U[L]=num/den if den>0 else 0*d
Ubar={c:sum(A[c][L]*(u[c][L] if u[c][L] is not None else 0)+(1-A[c][L])*U[L] for L in (8,4)) for c in u}
Pi=np.outer(d,d); ug=0.0*d          # plate: outline says no change here
M=A['ct'][8]*I+A['mesh'][8]*I+Pi
fin=np.linalg.pinv(M)@(A['ct'][8]*Ubar['ct']+A['mesh'][8]*Ubar['mesh']+Pi@ug)
print("spec final along d: %.3f mm"%fin[0])
print("equal weight of classes that speak at the fine scale (ct, gray): coarse 0 + fine (1+0)/2 = 0.500")
print("CT's share of the fine-scale vote: %.0f%% (should be 50%%)"%(100*fin[0]/1.0))
for k in range(1,5):
    # k 3D classes abstaining at 4mm (filled by CT) + 1 picture class
    print(" %d coarse-only 3D classes -> final %.3f (CT fine weight %.0f%%)"%(k,(1+k)/(2+k),100*(1+k)/(2+k)))
