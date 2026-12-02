import numpy as np, hashlib
rng=np.random.default_rng(0)
D=rng.uniform(-6,6,5_000_000).astype(np.float32)   # band values, float32 like Grid
Dp=np.nextafter(D, np.float32(np.inf))              # one-ulp difference (other BLAS/SIMD/version)
q=lambda a: np.round(a/0.01).astype(np.int16)
print("voxels whose int16 code flips after 1 ulp:", int((q(D)!=q(Dp)).sum()))
print(hashlib.sha256(q(D).tobytes()).hexdigest()[:12], hashlib.sha256(q(Dp).tobytes()).hexdigest()[:12])
