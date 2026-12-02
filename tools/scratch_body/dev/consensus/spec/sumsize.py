import numpy as np, zlib, base64
rng=np.random.default_rng(0)
N=11000; L=3
# smooth-ish per-point mean displacement (mm), weights, spread
pts=rng.normal(size=(N,3))*20
def smooth(a): return np.tanh(pts@rng.normal(size=3)/30)[:,None]*a
for lev,amp in zip(range(L),(3.0,1.0,0.4)):
    pass
mean=np.concatenate([smooth(rng.normal(size=3)*a)+rng.normal(size=(N,3))*a*0.1 for a in (3.0,1.0,0.4)],1)  # N x 9
q=np.round(mean/0.01).astype('<i2')                       # 0.01 mm
w=np.clip(np.round(rng.uniform(0,12,size=(N,L))*20),0,65535).astype('<u2')  # sum of weights x20
sp=np.clip(np.round(np.abs(rng.normal(0.5,0.2,size=(N,L)))/0.001),0,65535).astype('<u2')  # rms spread um
for name,arr in (("mean",q),("w",w),("spread",sp)):
    pass
raw=q.tobytes()+w.tobytes()+sp.tobytes()
z=zlib.compress(raw,9); b=base64.b64encode(z)
print("raw %d KB  zlib %d KB  base64 %d KB"%(len(raw)/1024,len(z)/1024,len(b)/1024))
# order by component planes (better compression): delta along a sorted point order
z2=zlib.compress(np.ascontiguousarray(q.T).tobytes()+np.ascontiguousarray(w.T).tobytes()+np.ascontiguousarray(sp.T).tobytes(),9)
print("planar zlib %d KB base64 %d KB"%(len(z2)/1024,len(base64.b64encode(z2))/1024))
