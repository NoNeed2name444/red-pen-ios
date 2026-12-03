"""skeleton_clay.py: the whole skeleton put together from its clay sculpts, pass by pass (plan.md F12).

The owner, 3 Dec: "build the entire 206 bone skeleton from clay at once not bone by bone". Each of the 120 shapes is
sculpted in its own file, sculpt/<shape>.json, a clay.py sculpt in body coordinates (mm), where the armature puts the
bone: the left bone of a pair, or the midline bone. This file puts the 206 bones of skeleton/bones.json together from
those sculpts (the right of a pair is the left mirrored, x to -x), up to any pass of the whole skeleton; draws the whole
skeleton's 24-view turn and one per region; finds where two bones run into each other; and reports each shape's numbers.
It sculpts nothing.

  python3 skeleton_clay.py --sculpts DIR --armature PATH --upto PASS --out OUT [--size N] [--regions]

writes OUT/skeleton-<upto>-turn.png, with --regions OUT/skeleton-<upto>-<region>.png for each region that has a bone,
and OUT/skeleton-<upto>-report.json, and prints one line of JSON.
Frame: millimetres, x the body's left, y up, z forward (as clay.py and the rest of the from-scratch body).
"""
import json
import os
import sys
import time

import numpy as np
from scipy import sparse

import clay

PASSES = ('clay', 'fill1', 'fill2', 'fill3', 'detail1', 'detail2', 'detail3', 'detail4', 'paint1', 'paint2')
CLASH_MM = 0.5              # mm: an overlap no deeper than this is the marching cubes' own error, not a clash
VIEWS = 24                  # the turn: 24 views, 15 degrees apart (as clay.py's)
COLS = 6                    # views in a row of the sheet
MIRROR = np.array([-1.0, 1.0, 1.0])     # the right bone of a pair is its left one with x turned to -x

HERE = os.path.dirname(os.path.abspath(__file__))
BONES_JSON = os.path.join(HERE, 'skeleton', 'bones.json')


# ---------------------------------------------------------------- reading the sculpts

def _kind_of(name):
    """The kind a pass name gives: its name less the trailing digits (fill2 is a fill pass)."""
    return name.rstrip('0123456789')


def _check_passes(sculpt, where):
    """Every pass named from PASSES, of the kind its name gives, the names going strictly up in PASSES's order."""
    last = -1
    for p in sculpt['passes']:
        name = p['name']
        if name not in PASSES:
            raise ValueError('%s: pass %r is not one of %s' % (where, name, ', '.join(PASSES)))
        if p['kind'] != _kind_of(name):
            raise ValueError('%s: pass %s is of kind %r, its name makes it %r' % (where, name, p['kind'], _kind_of(name)))
        at = PASSES.index(name)
        if at <= last:
            raise ValueError('%s: pass %s comes after %s, out of the order %s' % (where, name, PASSES[last], ', '.join(PASSES)))
        last = at


def load(sculpt_dir, armature_path, bones_path=None):
    """sk: {'arm', 'bones', 'sculpts', 'missing'} (and caches under keys beginning with '_').
    Every file of sculpt_dir ending in .json is read, in sorted order; anything a sculpt may not be raises ValueError
    naming the file."""
    with open(armature_path, encoding='utf-8') as fh:
        arm = json.load(fh)
    if not isinstance(arm, dict) or not isinstance(arm.get('shapes'), dict):
        raise ValueError('%s: the armature has no shapes' % armature_path)
    with open(bones_path or BONES_JSON, encoding='utf-8') as fh:
        bones = json.load(fh)['bones']
    shapes = arm['shapes']
    sculpts = {}
    for fn in sorted(os.listdir(sculpt_dir)):
        if not fn.endswith('.json'):
            continue
        path = os.path.join(sculpt_dir, fn)
        stem = fn[:-len('.json')]
        try:
            with open(path, encoding='utf-8') as fh:
                sculpt = json.load(fh)
            clay.validate(sculpt)
        except ValueError as e:                          # a JSON error is a ValueError too
            raise ValueError('%s: %s' % (fn, e)) from e
        if sculpt['bone'] != stem:
            raise ValueError('%s: the sculpt is of %r, not of the shape its file names' % (fn, sculpt['bone']))
        if stem not in shapes:
            raise ValueError('%s: %r is no shape of the armature' % (fn, stem))
        want = shapes[stem].get('side')
        if sculpt['side'] != want:
            raise ValueError('%s: side %r, the armature has the shape on side %r' % (fn, sculpt['side'], want))
        _check_passes(sculpt, fn)
        sculpts[stem] = sculpt
    missing = sorted(s for s in shapes if s not in sculpts)
    return {'arm': arm, 'bones': bones, 'sculpts': sculpts, 'missing': missing, '_mesh': {}, '_field': {}}


def pass_for(sculpt, upto):
    """The name of the sculpt's last pass at or before upto in PASSES: a bone sculpted only to fill1 stands at fill1 in
    the skeleton's detail2."""
    if not isinstance(upto, str) or upto not in PASSES:
        raise ValueError('upto must be one of %s, not %r' % (', '.join(PASSES), upto))
    at = PASSES.index(upto)
    best = None
    for p in sculpt['passes']:
        if p['name'] in PASSES and PASSES.index(p['name']) <= at:
            best = p['name']
    if best is None:
        raise ValueError('the sculpt has no pass at or before %s' % upto)
    return best


# ---------------------------------------------------------------- the bones in place

def shape_mesh(sk, shape, upto):
    """(v, f, rgb) of the shape's own sculpt (the left or midline bone) at pass_for: meshed once per pass and kept."""
    sculpt = sk['sculpts'][shape]
    name = pass_for(sculpt, upto)
    cache = sk.setdefault('_mesh', {})
    key = (shape, name)
    if key not in cache:
        v, f = clay.mesh(sculpt, name)
        cache[key] = (v, f, clay.paint(v, sculpt, name))
    return cache[key]


def placed(sk, upto):
    """One dict per bone of bones.json whose shape has a sculpt, in its order: id, shape, side, region, v, f, rgb.
    A right bone is its left mirrored, with each face's corners reversed so it stays wound outward."""
    out = []
    for b in sk['bones']:
        if b['shape'] not in sk['sculpts']:
            continue
        v, f, rgb = shape_mesh(sk, b['shape'], upto)
        if b['side'] == 'r':
            v, f = v * MIRROR, f[:, ::-1]
        out.append({'id': b['id'], 'shape': b['shape'], 'side': b['side'], 'region': b['region'], 'v': v, 'f': f, 'rgb': rgb})
    return out


# ---------------------------------------------------------------- where two bones run into each other

def _field(sk, shape, upto):
    sculpt = sk['sculpts'][shape]
    name = pass_for(sculpt, upto)
    cache = sk.setdefault('_field', {})
    key = (shape, name)
    if key not in cache:
        cache[key] = clay.field(sculpt, name)
    return cache[key]


def _trilinear(D, lo, h, P):
    """The field at points P: BAND off the grid, else the eight grid values around each point, weighted trilinearly."""
    P = np.asarray(P, np.float64).reshape(-1, 3)
    n = np.array(D.shape)
    g = (P - np.asarray(lo, np.float64)) / h
    out = np.full(len(P), clay.BAND, np.float64)
    ins = np.all((g >= 0) & (g <= n - 1), axis=1)
    if not ins.any():
        return out
    g = g[ins]
    i0 = np.minimum(np.floor(g), n - 2).astype(np.int64)      # the last grid point is reached from the cell before it
    t = g - i0
    acc = np.zeros(len(g))
    for dx in (0, 1):
        wx = t[:, 0] if dx else 1.0 - t[:, 0]
        for dy in (0, 1):
            wy = t[:, 1] if dy else 1.0 - t[:, 1]
            for dz in (0, 1):
                wz = t[:, 2] if dz else 1.0 - t[:, 2]
                acc += wx * wy * wz * D[i0[:, 0] + dx, i0[:, 1] + dy, i0[:, 2] + dz]
    out[ins] = acc
    return out


def field_at(sk, bone, upto, P):
    """(n,) float64: the bone's clay field at points P (mm, body frame); a right bone reads its left one's field at the
    mirrored points."""
    D, lo, h = _field(sk, bone['shape'], upto)
    P = np.asarray(P, np.float64).reshape(-1, 3)
    if bone['side'] == 'r':
        P = P * MIRROR
    return _trilinear(D, lo, h, P)


def clashes(sk, upto, min_mm=CLASH_MM):
    """[{'a', 'b', 'depth_mm'}]: every pair of placed bones (a before b in bones.json) whose boxes overlap and which run
    more than min_mm into each other, deepest first. The depth is read from each one's field at the other's vertices, so
    a bone wholly inside another is found from its own vertices; the field is held to +-BAND, so a deeper overlap reads 4."""
    P = placed(sk, upto)
    if len(P) < 2:
        return []
    lo = np.array([p['v'].min(0) for p in P])
    hi = np.array([p['v'].max(0) for p in P])
    # boxes overlap on every axis: the larger minimum at or below the smaller maximum (pairs apart are never sampled)
    ok = np.all(np.maximum(lo[:, None, :], lo[None, :, :]) <= np.minimum(hi[:, None, :], hi[None, :, :]), axis=2)
    out = []
    for i, j in zip(*np.nonzero(np.triu(ok, 1))):
        a, b = P[int(i)], P[int(j)]
        da = -float(field_at(sk, b, upto, a['v']).min())
        db = -float(field_at(sk, a, upto, b['v']).min())
        depth = max(0.0, da, db)
        if depth > min_mm:
            out.append({'a': a['id'], 'b': b['id'], 'depth_mm': depth})
    order = {b['id']: k for k, b in enumerate(sk['bones'])}
    out.sort(key=lambda c: (-c['depth_mm'], order[c['a']], order[c['b']]))
    return out


# ---------------------------------------------------------------- each shape's numbers

def _counted(sculpt, name):
    """The passes that count up to and including the named one, less those undone."""
    out = []
    for p in sculpt['passes']:
        if not p.get('undone', False):
            out.append(p)
        if p['name'] == name:
            break
    return out


def _signed_volume(v, f):
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    return float(np.einsum('ij,ij->i', a, np.cross(b, c)).sum() / 6.0)


def _pieces(v, f):
    """Connected pieces of the mesh: vertices joined by its faces' edges."""
    if not len(f):
        return 0
    n = len(v)
    A = sparse.coo_matrix((np.ones(3 * len(f)), (f.ravel(), f[:, [1, 2, 0]].ravel())), shape=(n, n))
    _, lab = sparse.csgraph.connected_components(A, directed=False)
    return int(len(np.unique(lab[np.unique(f)])))


def _closed(f):
    """Every edge in exactly two faces."""
    if not len(f):
        return False
    e = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), axis=1)
    _, cnt = np.unique(e, axis=0, return_counts=True)
    return bool((cnt == 2).all())


def report(sk, upto):
    """A plain-JSON dict: upto, placed, missing, clashes and, for each sculpted shape, its pass, strokes, volume, pieces,
    closedness, bounds, how far it pokes out of the armature's box and its field at the armature's points."""
    shapes = {}
    for shape in sorted(sk['sculpts']):
        sculpt = sk['sculpts'][shape]
        name = pass_for(sculpt, upto)
        v, f, _ = shape_mesh(sk, shape, upto)
        A = sk['arm']['shapes'][shape]
        R = np.asarray(A['axes'], np.float64).reshape(3, 3)
        half = np.asarray(A['size_mm'], np.float64).reshape(3) / 2.0
        out = float(max(0.0, (np.abs((v - np.asarray(A['centre'], np.float64)) @ R.T) - half).max()))
        names = sorted(A.get('points') or {})
        vals = field_at(sk, {'shape': shape, 'side': 'l'}, upto, [A['points'][n] for n in names]) if names else []
        shapes[shape] = {
            'pass': name,
            'strokes': int(sum(len(p['strokes']) for p in _counted(sculpt, name))),
            'volume_cm3': _signed_volume(v, f) / 1000.0,
            'pieces': _pieces(v, f),
            'closed': _closed(f),
            'bounds_mm': [[float(x) for x in v.min(0)], [float(x) for x in v.max(0)]],
            'box_out_mm': out,
            'points': {n: float(x) for n, x in zip(names, vals)},
        }
    return {'upto': upto, 'placed': len(placed(sk, upto)), 'missing': list(sk['missing']),
            'clashes': clashes(sk, upto), 'shapes': shapes}


# ---------------------------------------------------------------- the turn

def _view():
    """view.py, from beside this file: only the drawing needs it, so the rest loads without it."""
    if HERE not in sys.path:
        sys.path.insert(0, HERE)
    import view
    return view


def _parts(bones):
    """view.picture's list [(v, faces, rgb tuple)]: each bone's mesh split into one mesh per colour (a face takes its first
    corner's colour), and the parts of one colour of all the bones joined into one mesh (their vertices side by side, no
    face shared). Why joined: view.picture works out the dry-bone channels of each mesh it draws and keeps those of only
    seven, so 206 bones drawn apart would be worked out again in every view (85% of a turn's time); joined, each colour
    is worked out once per sheet, and the channels are the same, since they follow each vertex's place and its own edges."""
    groups = {}
    for b in bones:
        v, f, rgb = b['v'], b['f'], np.asarray(b['rgb'], np.uint8)
        key = rgb[f[:, 0]].astype(np.int64) @ np.array([65536, 256, 1], np.int64)
        for kk in np.unique(key):
            groups.setdefault(int(kk), []).append((v, f[key == kk]))
    out = []
    for kk in sorted(groups):
        vs, fs, n = [], [], 0
        for v, f in groups[kk]:
            vs.append(v)
            fs.append(f + n)
            n += len(v)
        out.append((np.concatenate(vs), np.concatenate(fs), (kk >> 16, (kk >> 8) & 255, kk & 255)))
    return out


def turn(sk, path, upto, size=300, region=None):
    """The 24-view turn of the placed bones (or of one region's), held to one frame, as a sheet of 4 rows of COLS at path."""
    view = _view()
    bones = [b for b in placed(sk, upto) if region is None or b['region'] == region]
    if not bones:
        raise ValueError('no bone is placed%s up to %s' % ('' if region is None else ' in the region %r' % region, upto))
    parts = _parts(bones)
    allv = np.concatenate([b['v'] for b in bones])
    centre = (allv.max(0) + allv.min(0)) / 2.0
    span = 2.1 * float(np.linalg.norm(allv - centre, axis=1).max())     # one frame for every view: nothing jumps
    cells = []
    for i in range(VIEWS):
        az = 360.0 * i / VIEWS
        cells.append((view.picture(parts, clay.eye_of(az), size=size, frame=(centre, span)), '%g deg' % az))
    rows = [cells[r:r + COLS] for r in range(0, VIEWS, COLS)]
    title = 'skeleton%s up to %s: %d bones, %d views, %g degrees apart' % ('' if region is None else ' (%s)' % region, upto,
                                                                          len(bones), VIEWS, 360.0 / VIEWS)
    view.sheet(rows, path, title=title, cell=size)
    return path


# ---------------------------------------------------------------- the command

USAGE = 'usage: python3 skeleton_clay.py --sculpts DIR --armature PATH --upto PASS --out OUT [--size N] [--regions]'


def _safe_name(s):
    """A name that can stand in a file name without leading anywhere else."""
    return isinstance(s, str) and s not in ('', '.', '..') and '/' not in s and '\\' not in s and '\0' not in s


def _args(argv):
    opts = {'size': '300', 'regions': False}
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == '--regions':
            opts['regions'] = True
            i += 1
        elif a in ('--sculpts', '--armature', '--upto', '--out', '--size'):
            if i + 1 >= len(argv):
                raise ValueError('%s needs a value' % a)
            opts[a[2:]] = argv[i + 1]
            i += 2
        else:
            raise ValueError('unknown argument %r' % a)
    for k in ('sculpts', 'armature', 'upto', 'out'):
        if k not in opts:
            raise ValueError('--%s is needed' % k)
    if opts['upto'] not in PASSES:
        raise ValueError('--upto must be one of %s, not %r' % (', '.join(PASSES), opts['upto']))
    try:
        opts['size'] = int(opts['size'])
    except ValueError:
        raise ValueError('--size must be a whole number, not %r' % opts['size'])
    if not 16 <= opts['size'] <= 4000:
        raise ValueError('--size must be from 16 to 4000, not %d' % opts['size'])
    return opts


def main(argv):
    t0 = time.time()
    try:
        o = _args(list(argv))
        sk = load(o['sculpts'], o['armature'])
        up, out = o['upto'], o['out']
        os.makedirs(out, exist_ok=True)
        turn(sk, os.path.join(out, 'skeleton-%s-turn.png' % up), up, o['size'])
        if o['regions']:
            here = {b['region'] for b in sk['bones'] if b['shape'] in sk['sculpts']}
            for g in [r for r in dict.fromkeys(b['region'] for b in sk['bones']) if r in here]:
                if not _safe_name(g):
                    raise ValueError('the region %r cannot stand in a file name' % (g,))
                turn(sk, os.path.join(out, 'skeleton-%s-%s.png' % (up, g)), up, o['size'], region=g)
        rep = report(sk, up)
        with open(os.path.join(out, 'skeleton-%s-report.json' % up), 'w', encoding='utf-8') as fh:
            json.dump(rep, fh)
    except (ValueError, OSError, KeyError, TypeError) as e:
        print('skeleton_clay.py: %s' % str(e).replace('\n', ' '), file=sys.stderr)
        return 1
    print(json.dumps({'upto': up, 'placed': rep['placed'], 'missing': len(rep['missing']), 'clashes': len(rep['clashes']),
                      'seconds': round(time.time() - t0, 2)}))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
