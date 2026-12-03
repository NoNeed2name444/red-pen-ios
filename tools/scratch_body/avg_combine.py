"""Round 0 of the averaging engine's combine for 3D classes (CT, MRI, meshes): CONSENSUS 3.4, 4.1, 4.2 and 8.3.

    voters(sources)                          -> (kept, dropped)      one donor, one vote (8.3)
    combine(p, bone, levels, sources, log)   -> dict                 class means, presence, the level-by-level mean

The points p are already in correspondence (nothing here registers or warps), so every step is a weighted sum over
the surface graph of one bone: j is a neighbour of i within r when both lie on the same bone and are at most r apart.
Round 0 means every donor's Huber weight is 1; local-outlier abstention, pictures, feature sizes, size, sex, posture
and influence come in later steps and are not here.

The result of combine:
    'u'       (n, 3) float64, the sum over levels of each level's mean
    'levels'  {L: {'u': (n, 3), 'mu': (n,), 'classes': {cls: {'v': (n, 3) the class value with its holes filled,
               'A': (n,) presence, 'n_eff': (n,) before any fill, 'S': (n,) the summed vote weight, 'n_c': int,
               'small': (n,) bool, 'large': (n,) bool the hole patches under and over 2L across}}}}
    'voters'  the ids that vote; 'dropped' the (id, reason) list of voters().
"""
import numpy as np
import scipy.sparse as sp
from scipy.sparse.csgraph import connected_components
from scipy.sparse.linalg import spsolve
from scipy.spatial import cKDTree

ORDER = {'ct': 0, 'mri': 1, 'mesh': 2}   # the most direct class first (8.3)
ERODE_MM = 1.0       # 3.4: the 0/1 coverage is eroded by 1 mm on the surface ...
VOTE_SIGMA_MM = 1.0  # ... and smoothed with a 1 mm Gaussian, so a vote fades instead of switching
HOLE_GRAPH_MM = 2.6  # the graph the hole patches and their harmonic fill live on
FULL_CLASS = 5       # presence is n_eff against min(5, n_c): a class is fully present from five equal donors on


def voters(sources):
    """One donor, one vote. A copy of a source in the list goes first (it would count its parent twice); then, of
    one donor's sources, only the most direct class votes (ct, then mri, then mesh; the first in the list among
    equals). Returns the kept source dicts in list order and the (id, reason) of each one dropped."""
    ids = {s['id'] for s in sources}
    dropped, left = [], []
    for s in sources:
        parent = s.get('derived_from')
        if parent is not None and parent in ids:
            dropped.append((s['id'], 'derived from %s' % parent))
        else:
            left.append(s)
    best = {}
    for s in left:
        b = best.get(s['donor'])
        if b is None or ORDER[s['cls']] < ORDER[b['cls']]:
            best[s['donor']] = s
    kept = []
    for s in left:
        b = best[s['donor']]
        if b is s:
            kept.append(s)
        else:
            dropped.append((s['id'], 'donor %s already votes through %s (%s)' % (s['donor'], b['id'], b['cls'])))
    return kept, dropped


class _Graph:
    """The neighbour pairs of the surface, bone by bone, found once at the largest radius the call needs and cut
    down by distance for each smaller one, so no radius builds its own tree."""

    def __init__(self, p, bone, rmax):
        self.n = len(p)
        rows, cols, dist = [], [], []
        for b in np.unique(bone):
            ix = np.flatnonzero(bone == b)
            t = cKDTree(p[ix])
            pr = t.query_pairs(rmax, output_type='ndarray')
            i, j = ix[pr[:, 0]], ix[pr[:, 1]]
            d = np.linalg.norm(p[i] - p[j], axis=1)
            ok = d <= rmax   # the tree's own test and this distance can differ in the last bit; this one rules
            rows += [i[ok], j[ok]]
            cols += [j[ok], i[ok]]
            dist += [d[ok], d[ok]]
        cat = lambda x, t: np.concatenate(x) if x else np.zeros(0, t)
        self.i, self.j, self.d = cat(rows, np.int64), cat(cols, np.int64), cat(dist, float)
        self._made = {}

    def adjacency(self, r):
        """0/1 matrix of the neighbours within r, a point not its own neighbour."""
        key = ('adj', r)
        if key not in self._made:
            m = self.d <= r
            self._made[key] = sp.csr_matrix((np.ones(int(m.sum())), (self.i[m], self.j[m])), shape=(self.n, self.n))
        return self._made[key]

    def gauss(self, s):
        """Row-normalised Gaussian of sigma s over the neighbours within 4 s, the point itself included."""
        key = ('gauss', s)
        if key not in self._made:
            m = self.d <= 4.0 * s
            w = np.exp(-self.d[m] ** 2 / (2.0 * s * s))
            eye = np.arange(self.n)
            W = sp.csr_matrix((np.concatenate([w, np.ones(self.n)]),
                               (np.concatenate([self.i[m], eye]), np.concatenate([self.j[m], eye]))),
                              shape=(self.n, self.n))
            self._made[key] = sp.diags(1.0 / np.asarray(W.sum(1)).ravel()) @ W
        return self._made[key]


def _vote_weights(g, a0):
    """3.4 for a stack of sources, a0 (n, m) of 0 and 1: a point keeps its 1 only when every neighbour within 1 mm
    has one, and the eroded mask is then smoothed with the 1 mm Gaussian."""
    a0 = (np.asarray(a0) != 0).astype(float)
    holes_near = np.asarray(g.adjacency(ERODE_MM) @ (1.0 - a0))
    e = np.where(holes_near > 0, 0.0, a0)
    return np.asarray(g.gauss(VOTE_SIGMA_MM) @ e)


def _across(q, limit):
    """Is the largest distance between two of the points q under limit? The bounding box answers most patches;
    the rest are compared pair by pair, in blocks."""
    ext = q.max(0) - q.min(0)
    if ext.max() >= limit:
        return False
    if np.linalg.norm(ext) < limit:
        return True
    for k in range(0, len(q), 512):
        blk = q[k:k + 512]
        d2 = ((blk[:, None, :] - q[None, :, :]) ** 2).sum(-1)
        if np.sqrt(d2.max()) >= limit:
            return False
    return True


def _harmonic(g, x, inside):
    """x (n, k) with its values on the points 'inside' replaced by the harmonic extension of the values around
    them: each inside point becomes the mean of its neighbours on the hole graph. Solved directly."""
    ins = np.flatnonzero(inside)
    if not len(ins):
        return x
    A = g.adjacency(HOLE_GRAPH_MM)[ins]
    lap = sp.diags(np.asarray(A.sum(1)).ravel()) - A[:, ins]
    out = np.flatnonzero(~inside)
    rhs = np.asarray(A[:, out] @ x[out])
    y = x.copy()
    y[ins] = np.asarray(spsolve(lap.tocsc(), rhs)).reshape(len(ins), -1)
    return y


def _class_level(g, p, bone, members, L):
    """4.1 for one class at one level, round 0 (every donor's weight is 1)."""
    n = len(p)
    a = _vote_weights(g, np.stack([np.asarray(m['a0'][L]) for m in members], 1))    # (n, m)
    S = a.sum(1)
    on = S > 0
    num = np.zeros((n, 3))
    for k, m in enumerate(members):   # member by member: a class of hundreds never holds a (m, n, 3) stack
        num += a[:, k, None] * np.asarray(m['u'][L], dtype=np.float64)
    v = np.zeros((n, 3))
    v[on] = num[on] / S[on, None]
    n_eff = np.zeros(n)
    n_eff[on] = S[on] ** 2 / (a[on] ** 2).sum(1)
    p0 = np.minimum(1.0, n_eff / min(FULL_CLASS, len(members)))

    small, large = np.zeros(n, bool), np.zeros(n, bool)
    off = np.flatnonzero(~on)
    if len(off):
        # a bone the class says nothing about at all is not a hole: there is no border to fill from
        speaks = np.isin(bone, np.unique(bone[on]))
        off = off[speaks[off]]
    if len(off):
        H = g.adjacency(HOLE_GRAPH_MM)
        k, lab = connected_components(H[off][:, off], directed=False)
        order = np.argsort(lab, kind='stable')
        cuts = np.flatnonzero(np.diff(lab[order])) + 1
        for part in np.split(off[order], cuts):
            (small if _across(p[part], 2.0 * L) else large)[part] = True
        v = _harmonic(g, v, small | large)
        # presence is held across a small hole and stays 0 on a large one, which then fades under the Gaussian
        p0 = _harmonic(g, p0[:, None], small)[:, 0]
    A = np.asarray(g.gauss(L / 2.0) @ p0)
    return dict(v=v, A=A, n_eff=n_eff, S=S, n_c=len(members), small=small, large=large)


def combine(p, bone, levels, sources, log=print):
    """The level-by-level mean of the 3D classes (4.2): at each level, each class's value weighted by its
    presence, divided by max(1, total presence) so the level fades to zero detail where nobody speaks; the levels
    then add. See the module text for the result."""
    p = np.ascontiguousarray(p, dtype=np.float64)
    bone = np.asarray(bone)
    levels = tuple(levels)
    kept, dropped = voters(sources)
    for i, why in dropped:
        log('avg_combine: %s does not vote: %s' % (i, why))
    rmax = max([ERODE_MM, 4.0 * VOTE_SIGMA_MM, HOLE_GRAPH_MM] + [4.0 * (L / 2.0) for L in levels])
    g = _Graph(p, bone, rmax)
    classes = sorted({s['cls'] for s in kept}, key=ORDER.get)
    out = {'levels': {}, 'voters': [s['id'] for s in kept], 'dropped': dropped}
    total = np.zeros((len(p), 3))
    for L in levels:
        cl = {c: _class_level(g, p, bone, [s for s in kept if s['cls'] == c], L) for c in classes}
        mu = np.zeros(len(p))
        acc = np.zeros((len(p), 3))
        for d in cl.values():
            mu += d['A']
            acc += d['A'][:, None] * d['v']
        uL = acc / np.maximum(1.0, mu)[:, None]
        out['levels'][L] = dict(u=uL, mu=mu, classes=cl)
        total += uL
        log('avg_combine: level %g: %s; total presence %.3f to %.3f'
            % (L, ', '.join('%s n_c %d, small %d, large %d' % (c, d['n_c'], int(d['small'].sum()),
                                                                int(d['large'].sum())) for c, d in cl.items()),
               mu.min() if len(mu) else 0.0, mu.max() if len(mu) else 0.0))
    out['u'] = total
    return out
