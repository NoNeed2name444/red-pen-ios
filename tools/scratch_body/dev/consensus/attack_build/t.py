import sys, time, resource
sys.path.insert(0, "/home/user/red-pen-ios/tools/scratch_body")
import os; os.environ["SCRATCH_OUT"]=os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
import tarsus, numpy as np
t=time.time(); bn, A, rep = tarsus.bones(h=0.4, log=lambda *a: None)
print("s", time.time()-t, "rss MB", resource.getrusage(resource.RUSAGE_SELF).ru_maxrss/1024)
for b,g in bn.items(): print(b, g.D.dtype, g.D.shape)
