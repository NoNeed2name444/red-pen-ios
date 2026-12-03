"""avg_phantom.py: the phantom population of the all-sources average (CONSENSUS.md section 10), small form.

Synthetic sources are made from the 1 mm tarsus template's calcaneus and talus under a known truth, so that the
combine and the warp can each be scored as a number against that truth. Every source is a displacement on the
template's own lattices (8, 4 and 2 mm): the correspondences are known, nothing here registers, combines or warps.

    frame(form, log)            the shared part: sample points, normals, box, lattices, the joint, the two fields
    make(row, form, seed, log)  one row's population: its sources and the truth they were drawn round
    digest(pop)                 the sha256 of a canonical walk of a population (two runs of one seed agree)

A source's shape is  shared + own (+ its injection):  the shared part is the true mean warp (about 3 mm), and the own
parts are centred inside each class, so the mean over classes of the class means is the shared part exactly
(sections 4.1 and 4.2) and a class of one carries no own part. The rows, each testing one rule of the combine:
  a  three classes, nothing else             b  posture: half of each class supine, off the truth by up to 10 degrees
  c  two sexes at scales 1.00 and 0.92       e  a 4 mm lump on one of twenty
  f  a lone class member 3 mm off            j  a class that sees only the upper half
  k  one donor as a ct and as a mesh         o  one class alone at level 4, with two abstention holes
  s  200 donors, 197 stopping at one plane
Rows n and q and row a's feature sizes are not made here. Only numpy and scipy; every draw of a population comes from
one generator seeded by (seed, row), so a run is repeatable.
"""
import hashlib

import numpy as np
from scipy import ndimage as ndi
from scipy.spatial.transform import Rotation

import avg_bspline as B
import avg_frame as F

ROWS = ('a', 'b', 'c', 'e', 'f', 'j', 'k', 'o', 's')
BONES = ['calcaneus', 'talus']
JOINT = 'calcaneus-talus'
LEVELS = [8.0, 4.0, 2.0]
SHARED_AMP = {8.0: 2.5, 4.0: 0.8, 2.0: 0.2}     # mm per level, before the sum is brought to SHARED_MAX
SHARED_MAX = 3.0                                # mm: the true mean warp's largest displacement
OWN_AMP = {8.0: 1.2, 4.0: 0.5, 2.0: 0.15}       # mm per level of a source's own part, before centring in its class
OWN_SHARE_E = 0.4                               # row e's own parts are this share, so a 4 mm lump stands out of them
JOINT_REACH = 3.0                               # mm: talus points this near the calcaneus make the joint centre
CLASSES = {'a': (('ct', 8), ('mesh', 6), ('mri', 4)), 'b': (('ct', 8), ('mesh', 6)), 'c': (('ct', 8), ('mesh', 8)),
           'e': (('ct', 20), ('mesh', 6)), 'f': (('ct', 8), ('mri', 6), ('mesh', 1)), 'j': (('ct', 8), ('mesh', 6)),
           'k': (('ct', 6), ('mesh', 6)), 'o': (('ct', 8), ('mesh', 6)), 's': (('ct', 200),)}
POSE_AXIS = (1.0, 0.5, 0.2)                     # row b: the truth posture is POSE_DEG about this axis
POSE_DEG = 5.0
SUPINE_FIRST_DEG = 8.0                          # row b: each class's first supine source is this far off the truth
SUPINE_DEG = (0.5, 10.0)                        # the others, either sign
SEX_SCALE = {'m': 1.0, 'f': 0.92}               # row c
SEX_SPREAD = (0.01, 0.03)                       # row c: a source's log scale is this far from its sex's
LUMP = dict(kind='lump', level=4.0, amp=4.0, sigma=6.0)       # row e, at the back of the heel
OFFSET = dict(kind='offset', level=8.0, amp=3.0, sigma=8.0)   # row f, at the top of the talar dome
HOLES = (6.0, 20.0)                             # row o: diameters, mm (calcaneus, talus)
S_WHOLE = 3                                     # row s: the last this many sources see everything
K_OWN_MIN = 1.0                                 # row k: the copied source's own part, so a double count would show

_FRAME = {}


def _form(form):
    if form != 'small':
        raise NotImplementedError("avg_phantom: only form 'small' is built here, not %r" % (form,))


def frame(form='small', log=print):
    """The part every row shares: the calcaneus's and talus's sample points at h 1 mm, their box, the three lattices
    made active round them, the one joint and the two template fields. Built once per process."""
    _form(form)
    if form in _FRAME:
        return _FRAME[form]
    fl = F.template('tar', h=1.0, log=log, cache=True)
    pts = F.sample_points('tar', fl, masks={}, log=log)
    names = np.array(pts['bones'])[pts['bone']]
    keep = np.isin(names, BONES)
    p = np.ascontiguousarray(pts['p'][keep], np.float64)
    n = np.ascontiguousarray(pts['n'][keep], np.float64)
    bone = np.array([BONES.index(b) for b in names[keep]], np.int64)
    lo, hi = p.min(0), p.max(0)
    lats = dict(zip(LEVELS, B.lattices(lo, hi, Ls=tuple(LEVELS), P=p)))
    tal = p[bone == 1]
    centre = tal[F.sample(fl['calcaneus'], tal) < JOINT_REACH].mean(0)
    fr = {'h': 1.0, 'bones': list(BONES), 'p': p, 'n': n, 'bone': bone, 'lo': lo, 'hi': hi, 'levels': list(LEVELS),
          'lats': lats,
          'joints': [{'name': JOINT, 'parent': 'calcaneus', 'child': 'talus', 'centre': np.asarray(centre, np.float64)}],
          'fields': {b: fl[b] for b in BONES}}
    log('  phantom frame: %d points (calcaneus %d, talus %d), active control points %s'
        % (len(p), int((bone == 0).sum()), int((bone == 1).sum()), {L: lats[L].n_active for L in LEVELS}))
    _FRAME[form] = fr
    return fr


# ---------------------------------------------------------------- warps
def _size(lat, c, p):
    """The largest displacement (mm) of one level's coefficients over the points."""
    return float(np.linalg.norm(B.evaluate([(lat, c)], p), axis=1).max())


def _part(rng, lat, p, amp):
    """A random smooth level part of size amp: white coefficients, smoothed over neighbouring control points so the
    warp does not fold, the active ones kept, scaled so the largest displacement over the points is amp."""
    C = ndi.gaussian_filter(rng.normal(0.0, 1.0, (3,) + lat.shape), (0, 1, 1, 1))
    c = C.reshape(3, -1)[:, lat.ids].T
    return c * (amp / _size(lat, c, p))


def _shared(rng, fr):
    """The true mean warp: the three levels at their sizes, then one factor so their sum peaks at SHARED_MAX."""
    lats, p = fr['lats'], fr['p']
    c = {L: _part(rng, lats[L], p, SHARED_AMP[L]) for L in LEVELS}
    tot = np.linalg.norm(B.evaluate([(lats[L], c[L]) for L in LEVELS], p), axis=1).max()
    return {L: c[L] * (SHARED_MAX / tot) for L in LEVELS}


def _own(rng, fr, k, share):
    """The own parts of a class of k counting sources, centred level by level so that their mean is exactly zero
    (the class mean is then the shared part, and a class of one has no own part)."""
    lats, p = fr['lats'], fr['p']
    own = [{L: _part(rng, lats[L], p, share * OWN_AMP[L]) for L in LEVELS} for _ in range(k)]
    for L in LEVELS:
        m = np.mean([o[L] for o in own], 0)
        for o in own:
            o[L] = o[L] - m
    return own


def _inject(fr, spec, k):
    """A local change at point k along its outward normal: Gaussian weights on the level's active control points,
    scaled so the displacement at the point is exactly amp along the normal."""
    L = spec['level']
    lat, p, n = fr['lats'][L], fr['p'], fr['n']
    x = lat.origin + L * np.stack(np.unravel_index(lat.ids, lat.shape), 1)
    g = np.exp(-((x - p[k]) ** 2).sum(1) / (2.0 * spec['sigma'] ** 2))
    c = g[:, None] * n[k][None, :]
    at = B.evaluate([(lat, c)], p[k:k + 1])[0] @ n[k]
    c = c * (spec['amp'] / at)
    m = np.linalg.norm(B.evaluate([(lat, c)], p), axis=1)
    return {'kind': spec['kind'], 'level': float(L), 'amp': float(spec['amp']), 'index': int(k),
            'dir': n[k].astype(np.float64).copy(), 'c': np.ascontiguousarray(c, np.float64),
            'points': np.flatnonzero(m >= 0.9 * spec['amp']).astype(np.int64)}


def _bone_point(fr, b, axis, least):
    """The index of bone b's point of least (or greatest) coordinate along an axis."""
    idx = np.flatnonzero(fr['bone'] == b)
    v = fr['p'][idx, axis]
    return int(idx[np.argmin(v) if least else np.argmax(v)])


def _pose(rotvec=(0.0, 0.0, 0.0)):
    return {JOINT: {'rotvec': np.array(rotvec, np.float64), 'shift': np.zeros(3)}}


# ---------------------------------------------------------------- a row
def make(row, form='small', seed=0, log=print):
    """One row's population: the frame's keys (less the fields), its sources and its truth."""
    _form(form)
    if row not in ROWS:
        raise ValueError('avg_phantom: no row %r (rows are %s)' % (row, ', '.join(ROWS)))
    fr = frame(form, log)
    lats, p, n, bone = fr['lats'], fr['p'], fr['n'], fr['bone']
    npt = len(p)
    rng = np.random.default_rng([int(seed), ord(row)])
    pop = {k: v for k, v in fr.items() if k != 'fields'}
    pop.update(row=row, form='small', seed=seed)

    shared = _shared(rng, fr)
    share = OWN_SHARE_E if row == 'e' else 1.0
    while True:
        owns = {cls: _own(rng, fr, k, share) for cls, k in CLASSES[row]}
        if row != 'k':
            break
        # the source that is copied must stand clear of the mean, or counting it twice would move nothing
        ksize = [np.linalg.norm(B.evaluate([(lats[L], o[L]) for L in LEVELS], p), axis=1).max() for o in owns['ct']]
        if max(ksize) >= K_OWN_MIN:
            break

    truth_rot = np.zeros(3)
    if row == 'b':
        truth_rot = np.radians(POSE_DEG) * np.array(POSE_AXIS) / np.linalg.norm(POSE_AXIS)
    ones = np.ones(npt, np.uint8)
    zeros = np.zeros(npt, np.uint8)
    half = None
    if row == 'j':
        pop['plane'] = {'normal': np.array([0.0, 1.0, 0.0]), 'offset': float(np.median(p[:, 1]))}
    if row == 's':
        pop['plane'] = {'normal': np.array([0.0, 0.0, 1.0]), 'offset': float(np.median(p[bone == 0, 2]))}
    if 'plane' in pop:
        half = (p @ pop['plane']['normal'] >= pop['plane']['offset']).astype(np.uint8)
    open4 = None
    if row == 'o':
        pop['holes'] = []
        open4 = ones.copy()
        for b, (k, dia) in enumerate(zip((_bone_point(fr, 0, 2, True), _bone_point(fr, 1, 1, False)), HOLES)):
            inside = (bone == b) & (np.linalg.norm(p - p[k], axis=1) < dia / 2.0)
            pop['holes'].append({'bone': BONES[b], 'centre': p[k].copy(), 'diameter': float(dia),
                                 'points': np.flatnonzero(inside).astype(np.int64)})
            open4[inside] = 0

    sources = []
    total = sum(k for _, k in CLASSES[row])
    for cls, k in CLASSES[row]:
        for i in range(k):
            s = {'id': '%s-%s-%02d' % (row, cls, i), 'donor': '%s-d%03d' % (row, len(sources)), 'cls': cls,
                 'derived_from': None, 'sex': None, 'posture': 'standing', 'scale': 1.0, 'pose': _pose(truth_rot),
                 'inject': None}
            lv = {L: shared[L] + owns[cls][i][L] for L in LEVELS}
            a0 = {L: ones.copy() for L in LEVELS}
            if row == 'b' and i >= k // 2:
                # a supine source: the truth posture turned by a random rotation about the joint centre
                axis = rng.normal(0.0, 1.0, 3)
                axis /= np.linalg.norm(axis)
                deg = SUPINE_FIRST_DEG if i == k // 2 else rng.uniform(*SUPINE_DEG) * rng.choice([-1.0, 1.0])
                s['posture'] = 'supine'
                s['pose'] = _pose((Rotation.from_rotvec(np.radians(deg) * axis)
                                   * Rotation.from_rotvec(truth_rot)).as_rotvec())
            if row == 'c':
                if i % 4 == 0:
                    x, y = rng.uniform(*SEX_SPREAD, 2)
                    cell = (x, -x, y, -y)        # a cell's four sum to zero, so its mean log scale is its sex's
                s['sex'] = 'm' if i < k // 2 else 'f'
                s['scale'] = float(np.exp(np.log(SEX_SCALE[s['sex']]) + cell[i % 4]))
            if row == 'e' and cls == 'ct' and i == 0:
                s['inject'] = _inject(fr, LUMP, _bone_point(fr, 0, 2, True))
            if row == 'f' and cls == 'mesh':
                s['inject'] = _inject(fr, OFFSET, _bone_point(fr, 1, 1, False))
            if s['inject'] is not None:
                L = s['inject']['level']
                lv[L] = lv[L] + s['inject']['c']
            if row == 'j' and cls == 'mesh':
                a0 = {L: half.copy() for L in LEVELS}
            if row == 's' and len(sources) < total - S_WHOLE:
                a0 = {L: half.copy() for L in LEVELS}
            if row == 'o':
                # the mesh class is coarse and votes at 8 mm only, so the ct class is alone at level 4 round its holes
                a0 = ({8.0: ones.copy(), 4.0: open4.copy(), 2.0: ones.copy()} if cls == 'ct' else
                      {8.0: ones.copy(), 4.0: zeros.copy(), 2.0: zeros.copy()})
            s['levels'] = {L: np.ascontiguousarray(lv[L], np.float64) for L in LEVELS}
            s['u'] = {L: B.evaluate([(lats[L], s['levels'][L])], p).astype(np.float32) for L in LEVELS}
            s['a0'] = a0
            sources.append(s)

    if row == 'k':
        par = [s for s in sources if s['cls'] == 'ct'][int(np.argmax(ksize))]
        dup = dict(par)
        dup.update(id='k-mesh-%02d' % dict(CLASSES['k'])['mesh'], cls='mesh', derived_from=par['id'],
                   pose=_pose(truth_rot), levels={L: par['levels'][L].copy() for L in LEVELS},
                   u={L: par['u'][L].copy() for L in LEVELS}, a0={L: par['a0'][L].copy() for L in LEVELS})
        sources.append(dup)

    # size per sex: over the classes holding that sex, the mean of each class's mean log scale (section 6.1)
    scale = {}
    counting = [s for s in sources if s['derived_from'] is None]
    for sx in sorted({s['sex'] for s in counting}, key=str):
        per = [np.mean([np.log(s['scale']) for s in counting if s['cls'] == cls and s['sex'] == sx])
               for cls, _ in CLASSES[row] if any(s['cls'] == cls and s['sex'] == sx for s in counting)]
        scale['all' if sx is None else sx] = float(np.exp(np.mean(per)))
    pop['sources'] = sources
    pop['truth'] = {'levels': {L: np.ascontiguousarray(shared[L], np.float64) for L in LEVELS},
                    'u': {L: B.evaluate([(lats[L], shared[L])], p) for L in LEVELS},
                    'scale': scale, 'pose': _pose(truth_rot)}
    log('  phantom row %s (seed %s): %d sources in classes %s; truth warp %.2f mm at most'
        % (row, seed, len(sources), {c: k for c, k in CLASSES[row]},
           np.linalg.norm(sum(pop['truth']['u'][L] for L in LEVELS), axis=1).max()))
    return pop


# ---------------------------------------------------------------- digest
def _walk(x, h):
    """Feed x to the hash in one fixed order, so equal populations hash equal whatever order their dicts were built
    in: dict keys sorted by their repr, arrays by dtype, shape and bytes, a lattice by its stored form."""
    if isinstance(x, dict):
        h.update(b'{')
        for k in sorted(x, key=repr):
            h.update(repr(k).encode())
            _walk(x[k], h)
        h.update(b'}')
    elif isinstance(x, (list, tuple)):
        h.update(b'[')
        for v in x:
            _walk(v, h)
        h.update(b']')
    elif isinstance(x, np.ndarray):
        h.update(('%s%s' % (x.dtype, x.shape)).encode())
        h.update(np.ascontiguousarray(x).tobytes())
    elif hasattr(x, 'to_dict'):
        _walk(x.to_dict(), h)
    else:
        h.update(repr(x).encode())


def digest(pop):
    """The sha256 (hex) of a population's canonical walk."""
    h = hashlib.sha256()
    _walk(pop, h)
    return h.hexdigest()
