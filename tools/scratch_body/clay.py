"""clay.py: a bone sculpted by hand from clay, pass by pass (plan.md F12).

A sculpt is a list of passes: one clay pass, then up to 3 fill, up to 4 detail and up to 2 paint passes, in that order.
A pass is a list of strokes. A ball, a coil (the round cone between two balls), a slab (a turned box, its edges rounded
or not) and a sheet (a grid of points thickened by r) each add clay, or with press take it away, always blended over k mm:
nothing is cut once the surface is made, because a cut leaves slivers (the lesson of 26 Nov). A paint stroke only colours
the surface, so the sculptor can mark a facet or a rough patch on the turn. A pass that made the bone worse is kept in the
file with undone set, so the record shows what was tried.

This file is the clay only: it checks a sculpt, makes its distance field and mesh, colours the mesh and draws the 24-view
turn the sculptor looks at after every pass. It sculpts nothing itself.

  python3 clay.py <sculpt.json> [--upto NAME] [--out DIR] [--size N]

writes <bone>-<last>.npz (v, f, rgb) and <bone>-<last>-turn.png in DIR and prints one line of JSON.
Frame: millimetres, x the body's left, y up, z forward (as the rest of the from-scratch body, README.md).
"""
import json
import math
import os
import sys
import time

import numpy as np
from scipy import sparse
from skimage import measure

BAND = 4.0                  # mm: the field is held to [-BAND, BAND]; only what lies within BAND of the surface matters
K_MAX = 3.0                 # mm: the softest blend a stroke may ask for
GRID_MIN = 0.25             # mm: the finest grid step a sculpt may ask for
GRID_MAX = 2.0              # mm: the coarsest
MAX_VOXELS = 60_000_000     # grid points: more would not fit the memory a sculpt is allowed
MAX_STROKES = 20_000
MAX_SHEET_POINTS = 400
MIN_TRI_AREA = 1e-6         # mm2: a sheet's triangle smaller than this has no direction to measure from
ZERO_NUDGE = 1e-9           # a grid point exactly on the surface breaks the mesh's closing; it is moved off by this much
KINDS = ('clay', 'fill', 'detail', 'paint')
MAX_PASSES = {'clay': 1, 'fill': 3, 'detail': 4, 'paint': 2}
SHAPES = ('ball', 'coil', 'slab', 'sheet')
BONE = (226, 214, 190)      # the colour of an unpainted vertex (view.BONE: the renderer gives it the dry-bone look)
ELEV = 20.0                 # degrees: the turn's eye sits this far above the horizon
VIEWS = 24                  # the turn: 24 views, 15 degrees apart
COLS = 6                    # views in a row of the turn's sheet

SIDES = ('right', 'left', 'mid')
TOP_NEED = ('bone', 'side', 'grid_mm', 'passes')
TOP_MAY = ('frame', 'plates', 'note')
PASS_NEED = ('name', 'kind', 'strokes')
PASS_MAY = ('undone', 'note')
# each kind of stroke: the keys it must have and the keys it may have ('kind' itself aside)
STROKE_KEYS = {
    'ball': (('c', 'r', 'k'), ('press', 'note')),
    'coil': (('a', 'b', 'ra', 'rb', 'k'), ('press', 'note')),
    'slab': (('c', 'half', 'turn', 'k'), ('round', 'press', 'note')),
    'sheet': (('points', 'r', 'k'), ('press', 'note')),
    'paint': (('c', 'r', 'colour', 'label'), ('note',)),
}


# ---------------------------------------------------------------- checking a sculpt

def _is_num(x):
    """A finite number. A bool is not one: JSON's true would otherwise pass as 1."""
    if isinstance(x, (bool, np.bool_)) or not isinstance(x, (int, float, np.integer, np.floating)):
        return False
    try:
        return math.isfinite(float(x))
    except OverflowError:
        return False


def _is_vec(x):
    return isinstance(x, (list, tuple)) and len(x) == 3 and all(_is_num(e) for e in x)


def _keys(d, need, may, where):
    have = set(d)
    missing = [k for k in need if k not in have]
    if missing:
        raise ValueError('%s: missing %s' % (where, ', '.join(missing)))
    extra = sorted(str(k) for k in have - set(need) - set(may))
    if extra:
        raise ValueError('%s: unknown key %s' % (where, ', '.join(extra)))


def _positive(s, key, where):
    if not _is_num(s[key]) or not s[key] > 0:
        raise ValueError('%s: %s must be a number above 0, not %r' % (where, key, s[key]))


def _vector(s, key, where):
    if not _is_vec(s[key]):
        raise ValueError('%s: %s must be three finite numbers, not %r' % (where, key, s[key]))


def _tri_corners(P):
    """A sheet's triangles as three (t, 3) arrays: for each cell (i, j), (a, b, c) and (a, c, d) with a = P[i][j],
    b = P[i+1][j], c = P[i+1][j+1], d = P[i][j+1]."""
    a, b = P[:-1, :-1].reshape(-1, 3), P[1:, :-1].reshape(-1, 3)
    c, d = P[1:, 1:].reshape(-1, 3), P[:-1, 1:].reshape(-1, 3)
    # cell by cell, the two triangles of a cell next to each other (the order the brief lists them in)
    A = np.stack([a, a], 1).reshape(-1, 3)
    B = np.stack([b, c], 1).reshape(-1, 3)
    C = np.stack([c, d], 1).reshape(-1, 3)
    return A, B, C


def _check_sheet(s, where):
    pts = s['points']
    if not isinstance(pts, (list, tuple)) or len(pts) < 2:
        raise ValueError('%s: points must be a grid of at least 2 rows' % where)
    if not all(isinstance(row, (list, tuple)) for row in pts):
        raise ValueError('%s: each row of points must be a list' % where)
    n = len(pts[0])
    if n < 2 or any(len(row) != n for row in pts):
        raise ValueError('%s: points must be rows of one length, at least 2' % where)
    if len(pts) * n > MAX_SHEET_POINTS:
        raise ValueError('%s: %d points, more than %d' % (where, len(pts) * n, MAX_SHEET_POINTS))
    if not all(_is_vec(p) for row in pts for p in row):
        raise ValueError('%s: every point must be three finite numbers' % where)
    A, B, C = _tri_corners(np.asarray(pts, np.float64))
    area = 0.5 * np.linalg.norm(np.cross(B - A, C - A), axis=1)
    if not (area >= MIN_TRI_AREA).all():
        t = int(np.flatnonzero(~(area >= MIN_TRI_AREA))[0])
        raise ValueError('%s: triangle %d (cell %d) has an area of %.3g mm2, under %g'
                         % (where, t, t // 2, float(area[t]), MIN_TRI_AREA))


def _check_stroke(s, where, pass_kind):
    if not isinstance(s, dict):
        raise ValueError('%s: a stroke is a dict' % where)
    kind = s.get('kind')
    if not isinstance(kind, str) or kind not in STROKE_KEYS:
        raise ValueError('%s: unknown kind %r' % (where, kind))
    where = '%s (%s)' % (where, kind)
    if (pass_kind == 'paint') != (kind == 'paint'):
        raise ValueError('%s: a paint pass holds only paint strokes, and only a paint pass holds them' % where)
    need, may = STROKE_KEYS[kind]
    _keys({k: v for k, v in s.items() if k != 'kind'}, need, may, where)
    if 'note' in s and not isinstance(s['note'], str):
        raise ValueError('%s: note must be text' % where)
    if kind != 'paint':
        if not _is_num(s['k']) or not 0 <= s['k'] <= K_MAX:
            raise ValueError('%s: k must be a number in [0, %g], not %r' % (where, K_MAX, s['k']))
        if 'press' in s and not isinstance(s['press'], bool):
            raise ValueError('%s: press must be true or false, not %r' % (where, s['press']))
    if kind in ('ball', 'paint'):
        _vector(s, 'c', where)
        _positive(s, 'r', where)
    if kind == 'paint':
        col = s['colour']
        if not (isinstance(col, (list, tuple)) and len(col) == 3
                and all(isinstance(e, (int, np.integer)) and not isinstance(e, (bool, np.bool_)) and 0 <= e <= 255 for e in col)):
            raise ValueError('%s: colour must be three whole numbers in 0..255, not %r' % (where, col))
        if not isinstance(s['label'], str) or not s['label']:
            raise ValueError('%s: label must be non-empty text' % where)
    elif kind == 'coil':
        _vector(s, 'a', where)
        _vector(s, 'b', where)
        _positive(s, 'ra', where)
        _positive(s, 'rb', where)
        gap = float(np.linalg.norm(np.asarray(s['b'], np.float64) - np.asarray(s['a'], np.float64)))
        if not gap > abs(float(s['ra']) - float(s['rb'])):
            raise ValueError('%s: one end\'s ball holds the other (|b - a| = %.3g, |ra - rb| = %.3g): use a ball'
                             % (where, gap, abs(float(s['ra']) - float(s['rb']))))
    elif kind == 'slab':
        _vector(s, 'c', where)
        _vector(s, 'turn', where)
        half = s['half']
        if not (_is_vec(half) and all(e > 0 for e in half)):
            raise ValueError('%s: half must be three numbers above 0, not %r' % (where, half))
        if 'round' in s:
            rnd = s['round']
            if not _is_num(rnd) or not 0 <= rnd < min(half):
                raise ValueError('%s: round must be in [0, %g), not %r' % (where, min(half), rnd))
    elif kind == 'sheet':
        _positive(s, 'r', where)
        _check_sheet(s, where)


def validate(sculpt):
    """None for a good sculpt; ValueError naming the pass and stroke of the first thing the rules refuse."""
    if not isinstance(sculpt, dict):
        raise ValueError('a sculpt is a dict')
    _keys(sculpt, TOP_NEED, TOP_MAY, 'the sculpt')
    if not isinstance(sculpt['bone'], str) or not sculpt['bone']:
        raise ValueError('the sculpt: bone must be non-empty text')
    if not isinstance(sculpt['side'], str) or sculpt['side'] not in SIDES:
        raise ValueError('the sculpt: side must be one of %s, not %r' % (', '.join(SIDES), sculpt['side']))
    g = sculpt['grid_mm']
    if not _is_num(g) or not GRID_MIN <= g <= GRID_MAX:
        raise ValueError('the sculpt: grid_mm must be a number in [%g, %g], not %r' % (GRID_MIN, GRID_MAX, g))
    if 'note' in sculpt and not isinstance(sculpt['note'], str):
        raise ValueError('the sculpt: note must be text')
    passes = sculpt['passes']
    if not isinstance(passes, list) or not passes:
        raise ValueError('the sculpt: passes must be a non-empty list')
    names, count, rank, total = set(), dict.fromkeys(KINDS, 0), 0, 0
    for i, p in enumerate(passes):
        where = 'pass %d' % i
        if not isinstance(p, dict):
            raise ValueError('%s: a pass is a dict' % where)
        _keys(p, PASS_NEED, PASS_MAY, where)
        name, kind = p['name'], p['kind']
        if not isinstance(name, str) or not name:
            raise ValueError('%s: name must be non-empty text' % where)
        where = 'pass %d (%s)' % (i, name)
        if name in names:
            raise ValueError('%s: a second pass of this name' % where)
        names.add(name)
        if not isinstance(kind, str) or kind not in KINDS:
            raise ValueError('%s: kind must be one of %s, not %r' % (where, ', '.join(KINDS), kind))
        if i == 0 and kind != 'clay':
            raise ValueError('%s: the first pass is the clay pass' % where)
        if KINDS.index(kind) < rank:
            raise ValueError('%s: a %s pass after a %s pass (the order is %s)' % (where, kind, KINDS[rank], ', '.join(KINDS)))
        rank = KINDS.index(kind)
        count[kind] += 1
        if count[kind] > MAX_PASSES[kind]:
            raise ValueError('%s: more than %d %s pass%s' % (where, MAX_PASSES[kind], kind, '' if MAX_PASSES[kind] == 1 else 'es'))
        if 'undone' in p and not isinstance(p['undone'], bool):
            raise ValueError('%s: undone must be true or false, not %r' % (where, p['undone']))
        if 'note' in p and not isinstance(p['note'], str):
            raise ValueError('%s: note must be text' % where)
        if not isinstance(p['strokes'], list):
            raise ValueError('%s: strokes must be a list' % where)
        total += len(p['strokes'])
        if total > MAX_STROKES:
            raise ValueError('%s: more than %d strokes in all' % (where, MAX_STROKES))
        for j, s in enumerate(p['strokes']):
            _check_stroke(s, '%s, stroke %d' % (where, j), kind)
    return None


def load(path):
    """The sculpt in a JSON file, checked."""
    with open(path, encoding='utf-8') as fh:
        sculpt = json.load(fh)
    validate(sculpt)
    return sculpt


def _counted(sculpt, upto=None):
    """The passes that count: every pass up to and including the one named upto (all when None), less the undone."""
    passes = sculpt['passes']
    if upto is not None:
        names = [p['name'] for p in passes]
        if upto not in names:
            raise ValueError('no pass is named %r' % (upto,))
        passes = passes[:names.index(upto) + 1]
    return [p for p in passes if not p.get('undone', False)]


# ---------------------------------------------------------------- one stroke's distance

def _rotation(turn):
    """Rodrigues: axis turn/|turn|, angle |turn| in degrees; the identity for a zero turn."""
    w = np.radians(np.asarray(turn, np.float64))
    th = float(np.linalg.norm(w))
    if th == 0.0:
        return np.eye(3)
    a = w / th
    K = np.array([[0.0, -a[2], a[1]], [a[2], 0.0, -a[0]], [-a[1], a[0], 0.0]])
    return np.eye(3) + math.sin(th) * K + (1.0 - math.cos(th)) * (K @ K)


def _coil(X, s):
    """The round cone of Quilez (ra at a, rb at b), as the brief writes it; each branch worked out only where it holds."""
    a, b = np.asarray(s['a'], np.float64), np.asarray(s['b'], np.float64)
    ra, rb = float(s['ra']), float(s['rb'])
    ba = b - a
    l2 = float(ba @ ba)
    rr = ra - rb
    a2 = l2 - rr * rr
    il2 = 1.0 / l2
    pa = X - a
    y = pa @ ba
    z = y - l2
    x2 = ((pa * l2 - y[:, None] * ba) ** 2).sum(1)
    del pa
    y2 = y * y * l2
    z2 = z * z * l2
    k = np.sign(rr) * rr * rr * x2
    end_b = np.sign(z) * a2 * z2 > k
    end_a = ~end_b & (np.sign(y) * a2 * y2 < k)
    side = ~(end_b | end_a)
    out = np.empty(len(X))
    out[end_b] = np.sqrt(x2[end_b] + z2[end_b]) * il2 - rb
    out[end_a] = np.sqrt(x2[end_a] + y2[end_a]) * il2 - ra
    out[side] = (np.sqrt(x2[side] * a2 * il2) + y[side] * rr) * il2 - ra
    return out


def _slab(X, s):
    R = _rotation(s['turn'])
    rnd = float(s.get('round', 0.0))
    q = np.abs((X - np.asarray(s['c'], np.float64)) @ R) - np.asarray(s['half'], np.float64) + rnd
    return np.sqrt((np.maximum(q, 0.0) ** 2).sum(1)) + np.minimum(q.max(1), 0.0) - rnd


def _sheet(X, s):
    """The exact distance to the sheet's triangles, less r. The nearest point of a triangle is the foot of the
    perpendicular when that falls inside it, and otherwise lies on one of its edges; so the least over the triangles is
    the least of (the perpendicular, for each triangle the point falls over) and (every edge of the grid, once)."""
    P = np.asarray(s['points'], np.float64)
    A, B, C = _tri_corners(P)
    d2 = np.full(len(X), np.inf)
    # the grid's edges, each once: along the rows, along the columns, and each cell's diagonal
    starts = [P[:, :-1].reshape(-1, 3), P[:-1, :].reshape(-1, 3), P[:-1, :-1].reshape(-1, 3)]
    ends = [P[:, 1:].reshape(-1, 3), P[1:, :].reshape(-1, 3), P[1:, 1:].reshape(-1, 3)]
    for p0, p1 in zip(np.concatenate(starts), np.concatenate(ends)):
        e = p1 - p0
        q = X - p0
        t = np.clip((q @ e) / float(e @ e), 0.0, 1.0)
        q -= t[:, None] * e
        np.minimum(d2, (q * q).sum(1), out=d2)
    for a, b, c in zip(A, B, C):
        n = np.cross(b - a, c - a)
        q = X - a
        inside = (q @ np.cross(n, b - a) >= 0) & ((X - b) @ np.cross(n, c - b) >= 0) & ((X - c) @ np.cross(n, a - c) >= 0)
        if inside.any():
            h = (q[inside] @ n) ** 2 / float(n @ n)
            d2[inside] = np.minimum(d2[inside], h)
    return np.sqrt(d2) - float(s['r'])


def distance(X, stroke):
    """The stroke's own signed distance (mm, negative inside its clay) at the points X (n, 3): (n,) float64."""
    X = np.asarray(X, np.float64).reshape(-1, 3)
    kind = stroke['kind']
    if kind == 'ball':
        return np.linalg.norm(X - np.asarray(stroke['c'], np.float64), axis=1) - float(stroke['r'])
    if kind == 'coil':
        return _coil(X, stroke)
    if kind == 'slab':
        return _slab(X, stroke)
    if kind == 'sheet':
        return _sheet(X, stroke)
    raise ValueError('a %r stroke has no distance' % (kind,))


# ---------------------------------------------------------------- the field

def _smin(a, b, k):
    """Smooth union over k mm; the plain minimum for k <= 0."""
    if k <= 0:
        return np.minimum(a, b)
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def _clay_box(s):
    """The box that holds the stroke's clay."""
    kind = s['kind']
    if kind == 'ball':
        c = np.asarray(s['c'], np.float64)
        return c - s['r'], c + s['r']
    if kind == 'coil':
        a, b = np.asarray(s['a'], np.float64), np.asarray(s['b'], np.float64)
        return np.minimum(a - s['ra'], b - s['rb']), np.maximum(a + s['ra'], b + s['rb'])
    if kind == 'slab':
        e = np.abs(_rotation(s['turn'])) @ np.asarray(s['half'], np.float64)
        c = np.asarray(s['c'], np.float64)
        return c - e, c + e
    P = np.asarray(s['points'], np.float64).reshape(-1, 3)
    return P.min(0) - s['r'], P.max(0) + s['r']


def _grid(sculpt, counted, lo, shape):
    """lo (3,), shape (3 ints) of the field's grid: as given, or the default one round the added clay."""
    h = float(sculpt['grid_mm'])
    if lo is None or shape is None:
        adds = [s for p in counted if p['kind'] != 'paint' for s in p['strokes'] if not s.get('press', False)]
        if not adds:
            raise ValueError('no clay is added up to this pass, so there is no grid to build')
        boxes = [_clay_box(s) for s in adds]
        blo = np.min([b[0] for b in boxes], axis=0)
        bhi = np.max([b[1] for b in boxes], axis=0)
        with np.errstate(over='ignore', invalid='ignore'):          # clay near the largest numbers: refused just below
            lo = h * np.floor((blo - BAND - 2 * h) / h)
            hi = h * np.ceil((bhi + BAND + 2 * h) / h)
            n = np.round((hi - lo) / h) + 1
        if not np.isfinite(n).all() or float(np.prod(n)) > MAX_VOXELS:
            raise ValueError('a grid of %s points is more than %d: use a coarser grid_mm' % (' by '.join('%g' % x for x in n), MAX_VOXELS))
        shape = tuple(int(x) for x in n)
    else:
        lo = np.asarray(lo, np.float64).reshape(3)
        if not np.isfinite(lo).all():
            raise ValueError('lo must be three finite numbers')
        shape = tuple(shape)
        if len(shape) != 3 or not all(isinstance(n, (int, np.integer)) and not isinstance(n, bool) and n > 0 for n in shape):
            raise ValueError('shape must be three whole numbers above 0, not %r' % (shape,))
        shape = tuple(int(n) for n in shape)
    if shape[0] * shape[1] * shape[2] > MAX_VOXELS:
        raise ValueError('a grid of %d by %d by %d points (%d) is more than %d: use a coarser grid_mm'
                         % (shape + (shape[0] * shape[1] * shape[2], MAX_VOXELS)))
    return lo, shape, h


def _index_range(x0, x1, lo, h, n):
    """The grid indices along one axis whose points lie in [x0, x1], with one point to spare each side (an empty range,
    i0 > i1, when none do). Each end is held to just off the grid first: clay far off a given grid is only off it."""
    f0 = min(max((x0 - lo) / h, -2.0), n + 2.0)
    f1 = min(max((x1 - lo) / h, -2.0), n + 2.0)
    i0 = max(int(math.floor(f0)) - 1, 0)
    i1 = min(int(math.ceil(f1)) + 1, n - 1)
    return i0, i1


def _regions(s, reach, lo, h, shape):
    """Disjoint blocks of the grid (index ranges) that hold every grid point within reach of the stroke's clay. Outside
    them the stroke's distance is at least reach (>= BAND + k), where its step leaves the field as it was. A coil is cut
    into slices across its longest way, each only as wide as the part of the coil near it: a long slanting coil's box
    would be mostly empty."""
    blo, bhi = _clay_box(s)
    rng = [_index_range(blo[d] - reach, bhi[d] + reach, lo[d], h, shape[d]) for d in range(3)]
    if any(i0 > i1 for i0, i1 in rng):
        return []
    if s['kind'] != 'coil':
        return [rng]
    a, b = np.asarray(s['a'], np.float64), np.asarray(s['b'], np.float64)
    ba = b - a
    ax = int(np.argmax(np.abs(ba)))
    if abs(ba[ax]) < 8 * h:
        return [rng]
    rm = max(float(s['ra']), float(s['rb'])) + reach       # every point within reach of the coil is within rm of its axis
    out = []
    i0, i1 = rng[ax]
    step = 6
    for c0 in range(i0, i1 + 1, step):
        c1 = min(c0 + step - 1, i1)
        x0, x1 = lo[ax] + h * c0 - rm, lo[ax] + h * c1 + rm
        t = sorted(((x0 - a[ax]) / ba[ax], (x1 - a[ax]) / ba[ax]))
        t0, t1 = max(t[0], 0.0), min(t[1], 1.0)
        if t0 > t1:
            continue
        p, q = a + t0 * ba, a + t1 * ba
        r = list(rng)
        r[ax] = (c0, c1)
        for d in range(3):
            if d != ax:
                j0, j1 = _index_range(min(p[d], q[d]) - rm, max(p[d], q[d]) + rm, lo[d], h, shape[d])
                r[d] = (max(j0, rng[d][0]), min(j1, rng[d][1]))
        if all(j0 <= j1 for j0, j1 in r):
            out.append(r)
    return out


def _ball_block(s, xs, ys, zs):
    """A ball's distance on the block of grid points xs by ys by zs, one axis at a time (no list of points is built)."""
    c = np.asarray(s['c'], np.float64)
    dx, dy, dz = (xs - c[0]) ** 2, (ys - c[1]) ** 2, (zs - c[2]) ** 2
    return np.sqrt(dx[:, None, None] + dy[None, :, None] + dz[None, None, :]) - float(s['r'])


def _sheet_block(s, xs, ys, zs, near):
    """A sheet's distance on the block of grid points xs by ys by zs, exact wherever it is under near - r. Each edge and
    triangle is worked only on the points within near of its own box: a point further from all of them is further than
    near from the sheet, and is left at inf (the field's step caps it)."""
    P = np.asarray(s['points'], np.float64)
    d2 = np.full((len(xs), len(ys), len(zs)), np.inf)

    def part(lo_, hi_):
        sl = []
        for ax, a0, a1 in zip((xs, ys, zs), lo_, hi_):
            i0, i1 = int(np.searchsorted(ax, a0 - near, 'left')), int(np.searchsorted(ax, a1 + near, 'right'))
            if i0 >= i1:
                return None
            sl.append(slice(i0, i1))
        return tuple(sl)

    def offsets(sl, p):
        return ((xs[sl[0]] - p[0])[:, None, None], (ys[sl[1]] - p[1])[None, :, None], (zs[sl[2]] - p[2])[None, None, :])

    starts = np.concatenate([P[:, :-1].reshape(-1, 3), P[:-1, :].reshape(-1, 3), P[:-1, :-1].reshape(-1, 3)])
    ends = np.concatenate([P[:, 1:].reshape(-1, 3), P[1:, :].reshape(-1, 3), P[1:, 1:].reshape(-1, 3)])
    for p0, p1 in zip(starts, ends):
        sl = part(np.minimum(p0, p1), np.maximum(p0, p1))
        if sl is None:
            continue
        qx, qy, qz = offsets(sl, p0)
        e = p1 - p0
        t = np.clip((qx * e[0] + qy * e[1] + qz * e[2]) / float(e @ e), 0.0, 1.0)
        dx, dy, dz = qx - t * e[0], qy - t * e[1], qz - t * e[2]
        np.minimum(d2[sl], dx * dx + dy * dy + dz * dz, out=d2[sl])
    A, B, C = _tri_corners(P)
    for a, b, c in zip(A, B, C):
        sl = part(np.minimum(np.minimum(a, b), c), np.maximum(np.maximum(a, b), c))
        if sl is None:
            continue
        n = np.cross(b - a, c - a)
        inside = None
        for p, q in ((a, b), (b, c), (c, a)):
            m = np.cross(n, q - p)
            ox, oy, oz = offsets(sl, p)
            side = (ox * m[0] + oy * m[1] + oz * m[2]) >= 0
            inside = side if inside is None else inside & side
        if not inside.any():
            continue
        ox, oy, oz = offsets(sl, a)
        h = (ox * n[0] + oy * n[1] + oz * n[2]) ** 2 / float(n @ n)
        np.minimum(d2[sl], np.where(inside, h, np.inf), out=d2[sl])
    return np.sqrt(d2) - float(s['r'])


def _block_distance(s, xs, ys, zs, reach):
    """The stroke's distance on the block of grid points xs by ys by zs (3D), exact wherever it is under reach."""
    kind = s['kind']
    if kind == 'ball':
        return _ball_block(s, xs, ys, zs)
    if kind == 'sheet':
        return _sheet_block(s, xs, ys, zs, reach + float(s['r']))
    gx, gy, gz = np.meshgrid(xs, ys, zs, indexing='ij')
    X = np.stack([gx.ravel(), gy.ravel(), gz.ravel()], 1)
    del gx, gy, gz
    return distance(X, s).reshape(len(xs), len(ys), len(zs))


PIECE = 2_000_000           # grid points worked at once (a list of that many points is 48 MB)


def _pieces_of(blocks):
    """The blocks cut across their first two axes into disjoint pieces of at most about PIECE points."""
    for (i0, i1), (j0, j1), (l0, l1) in blocks:
        nz = l1 - l0 + 1
        nyz = (j1 - j0 + 1) * nz
        si = max(1, PIECE // nyz)
        sj = (j1 - j0 + 1) if nyz <= PIECE else max(1, PIECE // nz)
        for a in range(i0, i1 + 1, si):
            for b in range(j0, j1 + 1, sj):
                yield (a, min(a + si - 1, i1)), (b, min(b + sj - 1, j1)), (l0, l1)


def field(sculpt, upto=None, lo=None, shape=None):
    """(D, lo, h): the sculpt's signed distance (mm, held to [-BAND, BAND]) at the grid points lo + h * (i, j, l).
    D starts at BAND; each counted stroke, in order, blends in: D = smin(D, d, k), or with press D = smax(D, -d, k);
    then D = clip(D, -BAND, BAND). Each stroke is worked only where it can change D (within BAND + k of its clay)."""
    validate(sculpt)
    counted = _counted(sculpt, upto)
    lo, shape, h = _grid(sculpt, counted, lo, shape)
    D = np.full(shape, BAND, np.float64)
    axes = [lo[d] + h * np.arange(shape[d]) for d in range(3)]
    for p in counted:
        if p['kind'] == 'paint':
            continue
        for s in p['strokes']:
            k = float(s['k'])
            reach = BAND + k
            press = bool(s.get('press', False))
            for (i0, i1), (j0, j1), (l0, l1) in _pieces_of(_regions(s, reach, lo, h, shape)):
                d = _block_distance(s, axes[0][i0:i1 + 1], axes[1][j0:j1 + 1], axes[2][l0:l1 + 1], reach)
                # far points are given BAND + k + 1, never inf: inf - inf in smin would turn into NaN, and any value from
                # BAND + k up leaves D as it was
                np.minimum(d, reach + 1.0, out=d)
                block = D[i0:i1 + 1, j0:j1 + 1, l0:l1 + 1]
                new = -_smin(-block, d, k) if press else _smin(block, d, k)
                block[...] = np.clip(new, -BAND, BAND)
    return D, lo, h


# ---------------------------------------------------------------- the mesh and its paint

def mesh(sculpt, upto=None):
    """(v (n, 3) float64 mm, f (m, 3) int64): marching cubes of the field at 0 on the default grid, faces wound outward.
    Every piece is kept: a stroke that floats free shows as its own piece."""
    D, lo, h = field(sculpt, upto)
    if not (D < 0).any():
        raise ValueError('no clay is left up to this pass: nothing to mesh')
    # a grid point exactly on the surface breaks the mesh's closing. The meshing reads the field in single precision, so a
    # value too small for that counts as exactly 0 too; it is moved off by ZERO_NUDGE on its own side.
    tiny = np.abs(D) < np.finfo(np.float32).tiny
    D[tiny] = np.where(D[tiny] < 0, -ZERO_NUDGE, ZERO_NUDGE)
    v, f, _, _ = measure.marching_cubes(D, 0.0, spacing=(h, h, h), method='lewiner')
    v = v.astype(np.float64) + lo
    f = f.astype(np.int64)
    if _signed_volume(v, f) < 0:
        f = np.ascontiguousarray(f[:, ::-1])
    return v, f


def _signed_volume(v, f):
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    return float(np.einsum('ij,ij->i', a, np.cross(b, c)).sum() / 6.0)


def paint(v, sculpt, upto=None):
    """(n, 3) uint8: every vertex BONE, then each counted paint stroke in order gives its colour to the vertices it holds."""
    validate(sculpt)
    v = np.asarray(v, np.float64).reshape(-1, 3)
    col = np.empty((len(v), 3), np.uint8)
    col[:] = BONE
    for p in _counted(sculpt, upto):
        if p['kind'] != 'paint':
            continue
        for s in p['strokes']:
            col[np.linalg.norm(v - np.asarray(s['c'], np.float64), axis=1) <= s['r']] = s['colour']
    return col


def _closed(f):
    """Every edge in exactly two faces."""
    if not len(f):
        return False
    e = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), axis=1)
    _, cnt = np.unique(e, axis=0, return_counts=True)
    return bool((cnt == 2).all())


def _pieces(v, f):
    """How many connected pieces the faces make."""
    if not len(f):
        return 0
    n = len(v)
    A = sparse.coo_matrix((np.ones(3 * len(f)), (f.ravel(), f[:, [1, 2, 0]].ravel())), shape=(n, n))
    _, lab = sparse.csgraph.connected_components(A, directed=False)
    return int(len(np.unique(lab[np.unique(f)])))


# ---------------------------------------------------------------- pictures

def eye_of(az, elev=ELEV):
    """The direction from the bone to the eye: az (degrees) turns from the front (z) toward the body's left (x), elev
    (degrees) lifts it above the horizon."""
    a, e = math.radians(az), math.radians(elev)
    return (math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e))


def _view():
    """view.py, from beside this file: only the drawing needs it, so the rest loads without it."""
    here = os.path.dirname(os.path.abspath(__file__))
    if here not in sys.path:
        sys.path.insert(0, here)
    import view
    return view


def _parts(v, f, rgb):
    """The mesh as view.picture's list [(v, faces, rgb tuple)], one part per colour; a face takes its first corner's."""
    rgb = np.asarray(rgb, np.uint8)
    key = rgb[f[:, 0]].astype(np.int64) @ np.array([65536, 256, 1], np.int64)
    out = []
    for kk in np.unique(key):
        col = (int(kk >> 16), int((kk >> 8) & 255), int(kk & 255))
        out.append((v, f[key == kk], col))
    return out


def _turn(v, f, rgb, path, title, size):
    view = _view()
    parts = _parts(v, f, rgb)
    centre = (v.max(0) + v.min(0)) / 2.0
    span = 2.1 * float(np.linalg.norm(v - centre, axis=1).max())     # one frame for every view: the bone never jumps
    cells = []
    for i in range(VIEWS):
        az = 360.0 * i / VIEWS
        cells.append((view.picture(parts, eye_of(az), size=size, frame=(centre, span)), '%g deg' % az))
    rows = [cells[r:r + COLS] for r in range(0, VIEWS, COLS)]
    view.sheet(rows, path, title=title, cell=size)
    return path


def _last(sculpt, upto):
    return upto if upto is not None else sculpt['passes'][-1]['name']


def turn(sculpt, path, upto=None, size=300):
    """The 24-view turn (15 degrees apart, from ELEV above) of the painted mesh, held to one frame, as a sheet at path."""
    v, f = mesh(sculpt, upto)
    rgb = paint(v, sculpt, upto)
    title = '%s up to %s: %d views, %g degrees apart, %g degrees above' % (sculpt['bone'], _last(sculpt, upto), VIEWS,
                                                                          360.0 / VIEWS, ELEV)
    return _turn(v, f, rgb, path, title, size)


def beside(sculpt, path, pairs, upto=None, size=300):
    """Each view of the painted mesh beside its plate: pairs [(eye (3 numbers), plate image path, caption)], one row each."""
    from PIL import Image
    view = _view()
    v, f = mesh(sculpt, upto)
    parts = _parts(v, f, paint(v, sculpt, upto))
    rows = []
    for eye, plate, caption in pairs:
        with Image.open(plate) as im:
            pic = im.convert('RGB')
        rows.append([(view.picture(parts, tuple(float(e) for e in eye), size=size), caption), (pic, 'plate')])
    view.sheet(rows, path, title='%s up to %s beside its plates' % (sculpt['bone'], _last(sculpt, upto)), cell=size)
    return path


# ---------------------------------------------------------------- the command

USAGE = 'usage: python3 clay.py <sculpt.json> [--upto NAME] [--out DIR] [--size N]'


def _safe_name(s):
    """A bone or pass name that can stand in a file name without leading anywhere else."""
    return s not in ('.', '..') and os.sep not in s and (os.altsep is None or os.altsep not in s) and '\0' not in s


def main(argv):
    path, upto, out, size = None, None, '.', 300
    args = list(argv)
    i = 0
    while i < len(args):
        a = args[i]
        if a in ('--upto', '--out', '--size'):
            if i + 1 >= len(args):
                print(USAGE, file=sys.stderr)
                return 2
            val = args[i + 1]
            if a == '--upto':
                upto = val
            elif a == '--out':
                out = val
            else:
                try:
                    size = int(val)
                except ValueError:
                    size = 0
                if size < 16:
                    print('--size must be a whole number of 16 or more', file=sys.stderr)
                    return 2
            i += 2
        elif a.startswith('--') or path is not None:
            print(USAGE, file=sys.stderr)
            return 2
        else:
            path = a
            i += 1
    if path is None:
        print(USAGE, file=sys.stderr)
        return 2
    t0 = time.time()
    try:
        sculpt = load(path)
        counted = _counted(sculpt, upto)
        last = _last(sculpt, upto)
        if not (_safe_name(sculpt['bone']) and _safe_name(last)):
            raise ValueError('the bone and pass names make the file names, so they cannot hold a path')
        v, f = mesh(sculpt, upto)
        rgb = paint(v, sculpt, upto)
    except (ValueError, OSError) as e:
        print('clay.py: %s' % e, file=sys.stderr)
        return 1
    os.makedirs(out, exist_ok=True)
    stem = os.path.join(out, '%s-%s' % (sculpt['bone'], last))
    np.savez_compressed(stem + '.npz', v=v, f=f, rgb=rgb)
    title = '%s up to %s: %d views, %g degrees apart, %g degrees above' % (sculpt['bone'], last, VIEWS, 360.0 / VIEWS, ELEV)
    _turn(v, f, rgb, stem + '-turn.png', title, size)
    report = {
        'bone': sculpt['bone'],
        'upto': last,
        'strokes': sum(len(p['strokes']) for p in counted),
        'passes': [p['name'] for p in counted],
        'pieces': _pieces(v, f),
        'closed': _closed(f),
        'volume_cm3': round(_signed_volume(v, f) / 1000.0, 4),
        'bounds_mm': [[round(float(x), 3) for x in v.min(0)], [round(float(x), 3) for x in v.max(0)]],
        'seconds': round(time.time() - t0, 2),
    }
    print(json.dumps(report))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
