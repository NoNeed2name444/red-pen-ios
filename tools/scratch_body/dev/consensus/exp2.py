"""2D vote test. Template T = ellipsoid (26,16,13). Truth = ellipsoid (28.6,16,12) x 1.07 overall (a bigger, longer bone).
Three 'plates': orthographic silhouettes of the truth along z, x, y, each at an unknown scale (px/mm), in-plane turn
and shift, plus 4 deg of unknown tilt. Fit (2 tilt angles, turn, scale, shift) of the template's projection to each plate,
then each rim vertex of the template votes r = signed gap along the in-image outline normal (mm, at the fitted scale).
Compare the votes with the truth's displacement along that same direction, after removing overall size (the vote cannot
see size)."""
import numpy as np
from scipy import ndimage as ndi, optimize
rng=np.random.default_rng(1)
def fib(n):
    i=np.arange(n)+0.5; phi=np.arccos(1-2*i/n); th=np.pi*(1+5**0.5)*i
    return np.stack([np.cos(th)*np.sin(phi),np.sin(th)*np.sin(phi),np.cos(phi)],1)
U=fib(6000)
rT=np.array([26,16,13.]); rS=np.array([28.6,16,12.])*1.07
PT=U*rT; NT=U/rT**2; NT/=np.linalg.norm(NT,axis=1,keepdims=True)
PS=U*rS
def R3(a,b,c):
    ca,sa,cb,sb,cc,sc=np.cos(a),np.sin(a),np.cos(b),np.sin(b),np.cos(c),np.sin(c)
    Rx=np.array([[1,0,0],[0,ca,-sa],[0,sa,ca]]);Ry=np.array([[cb,0,sb],[0,1,0],[-sb,0,cb]]);Rz=np.array([[cc,-sc,0],[sc,cc,0],[0,0,1]])
    return Rz@Ry@Rx
VIEWS={'along z':np.eye(3),'along x':np.array([[0,0,1],[0,1,0],[-1,0,0.]]),'along y':np.array([[1,0,0],[0,0,1],[0,-1,0.]])}
W=400
def mask(P,B,s,t):
    q=(P@B.T)[:,:2]*s+t
    m=np.zeros((W,W),bool); ij=np.round(q).astype(int); ok=(ij>=0).all(1)&(ij<W).all(1); m[ij[ok,1],ij[ok,0]]=True
    return ndi.binary_fill_holes(ndi.binary_closing(m,iterations=3))
res=[]
for name,B0 in VIEWS.items():
    true=dict(tilt=rng.normal(0,4,2),turn=rng.normal(0,5),s=rng.uniform(3.0,4.5),t=rng.uniform(180,220,2))
    Bt=R3(np.radians(true['tilt'][0]),np.radians(true['tilt'][1]),np.radians(true['turn']))@B0
    plate=mask(PS,Bt,true['s'],true['t'])
    sd=(ndi.distance_transform_edt(~plate)-ndi.distance_transform_edt(plate))   # px, + outside
    def cost(p):
        B=R3(np.radians(p[0]),np.radians(p[1]),np.radians(p[2]))@B0
        q=(PT@B.T)[:,:2]*p[3]+p[4:6]
        rim=np.abs(NT@B[2])<0.12
        v=ndi.map_coordinates(sd,[q[rim,1],q[rim,0]],order=1,mode='nearest')
        return np.mean(v**2)
    best=None
    for a in (-6,0,6):
        for b in (-6,0,6):
            r=optimize.minimize(cost,[a,b,0,3.7,200,200],method='Nelder-Mead',options=dict(maxiter=3000,xatol=1e-3,fatol=1e-4))
            if best is None or r.fun<best.fun: best=r
    p=best.x; B=R3(np.radians(p[0]),np.radians(p[1]),np.radians(p[2]))@B0
    q=(PT@B.T)[:,:2]*p[3]+p[4:6]
    rim=np.abs(NT@B[2])<0.12
    n2=(NT@B.T)[:,:2]; n2/=np.linalg.norm(n2,axis=1,keepdims=True)
    vote=-ndi.map_coordinates(sd,[q[:,1],q[:,0]],order=1,mode='nearest')/p[3]   # mm, + = surface should move out
    nin=n2@B[:2]                                                   # the in-image normal as a 3D direction
    # truth: where is the truth's outline along that direction, in the shape normalised to the template's projected size
    k=p[3]/true['s']                                               # fitted scale / true scale = size factor the fit absorbed
    truth_disp=np.einsum('ij,ij->i',PS*k-PT,nin)                   # same-index points (exact correspondence on the ellipsoid param)
    # exact: the truth's silhouette under the TRUE camera, scaled so its picture scale equals the fitted one, placed at the fitted pose
    Bt_=Bt
    qs=(PS@Bt_.T)[:,:2]*p[3]
    qt=(PT@B.T)[:,:2]*p[3]
    # align centres (the fit's shift absorbs the plate's placement)
    m1=mask(PS,Bt_,p[3],np.array([200.,200.])); sd1=(ndi.distance_transform_edt(~m1)-ndi.distance_transform_edt(m1))
    q2=qt+np.array([200.,200.])
    # remove residual turn/shift between two outlines by the fit's own logic: exact gap at the fitted pose
    ideal=-ndi.map_coordinates(sd1,[q2[:,1],q2[:,0]],order=1,mode='nearest')/p[3]
    e=vote[rim]-ideal[rim]
    angerr=np.degrees(np.arccos(np.clip((np.trace(B@Bt.T)-1)/2,-1,1)))
    print(name,'camera angle error %.2f deg'%angerr,'vote range %.2f..%.2f mm'%(vote[rim].min(),vote[rim].max()),'ideal range %.2f..%.2f'%(ideal[rim].min(),ideal[rim].max()))
    res.append((name,true['s'],p[3],k,np.abs(e).mean(),np.percentile(np.abs(e),95),rim.sum()))
for r in res: print('%-8s plate scale %.3f fitted %.3f (size absorbed x%.3f, true overall 1.07 but per view differs)  |vote-truth| mean %.2f p95 %.2f mm on %d rim vertices'%r)
print('check against the exact outline gap (truth drawn with its own camera, brought to the fitted scale):')
