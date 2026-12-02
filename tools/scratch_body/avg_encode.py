"""avg_encode.py: the committed shape of one group (CONSENSUS.md 13.3) and check A10, parts (a) and (b).

A committed shape is the averaged displacement written as B-spline coefficients: one array per lattice level, quantised
to 0.01 mm, the active set of each lattice as a bitmask, and the template's tolerant fingerprint. Decoding a file onto a
template whose fingerprint is off by more than the stored tolerance is refused, so a shape is never read back onto the
wrong template.

  encode(coefs, geom, fingerprint, meta=None) -> the file as a dict (13.3)
  to_bytes(doc)                               -> the JSON bytes that are committed
  decode(doc, diff_fn, fields, geom=None)     -> {"coefs", "geom", "meta"}; raises FingerprintRefused
  check_A10(ctx)                              -> (verdict, text): (a) a coefficient set on given lattices encodes,
                                                 decodes within 0.005 mm, and the file is <= 400 KB;
                                                 (b) decoding onto a template that fails the fingerprint is refused

Geometry and the fingerprint test are passed in. The geometry is
  {"lo": [x, y, z] mm, "levels": [{"L": step in mm, "active": bool array (nx, ny, nz)}, ...]}
and the coefficients are one array per level, shape (n_active, 3) in mm, in C order of the active set (the order of
avg_bspline.Lattice.ids). The fingerprint is the dict the template's own job produces, and diff_fn(ref, fields) returns
the largest difference in mm between that reference and a template (avg_frame.fingerprint_diff has this form). This
module computes no lattice and imports no other avg_* module.

Numpy and the standard library only.
"""
import base64
import json
import sys
import zlib

import numpy as np

Q_MM = 0.01                 # the coefficients' quantum in mm (13.3: shape.q_mm)
SIZE_LIMIT = 400_000        # bytes of the committed JSON (A2: each committed shape file <= 400 KB)
INT16_MAX = 32767
KEYS = ("v", "group", "frame", "build", "template", "ledger_sha256", "rounds", "classes", "lattice", "shape",
        "size", "posture", "joint_space_mm", "features", "sources", "report_sha256")
# the header of a fingerprint is kept in the template block of the file (13.3); everything else is packed into
# template.fingerprint.samples_b64, so the file keeps the layout of 13.3 whatever the fingerprint's own detail
FP_HEADER = ("h", "code_commit", "tol_mm", "sha_info")


class FingerprintRefused(ValueError):
    """The template does not match the fingerprint stored in the file, so the file is not decoded onto it."""


def _b64z(data):
    # zlib before base64: the file is JSON, so each array travels as text (scratch_ci refuses binary in requests)
    return base64.b64encode(zlib.compress(data, 9)).decode("ascii")


def _unb64z(text):
    return zlib.decompress(base64.b64decode(text))


def quantize(c, q=Q_MM):
    """Round to the quantum. Rounding (not truncation) keeps every error within q / 2. The int16 range is checked and
    not wrapped: a wrapped value would decode as a large, wrong displacement."""
    c = np.asarray(c, float)
    if not np.all(np.isfinite(c)):
        raise ValueError("a coefficient is not finite; nothing is encoded")
    r = np.rint(c / q)
    if r.size and (r.max() > INT16_MAX or r.min() < -INT16_MAX - 1):
        raise ValueError("a coefficient of %.2f mm is outside the int16 range at a %g mm quantum"
                         % (float(np.abs(c).max()), q))
    return r.astype("<i2")


def pack_coefs(c, q=Q_MM):
    """(n, 3) coefficients as zlib-compressed little-endian int16, base64."""
    return _b64z(np.ascontiguousarray(quantize(c, q)).tobytes())


def unpack_coefs(text, n, q=Q_MM):
    r = np.frombuffer(_unb64z(text), "<i2")
    if r.size != 3 * n:
        raise ValueError("coefficients: %d values stored, %d expected for %d active control points"
                         % (r.size, 3 * n, n))
    return r.reshape(n, 3).astype(float) * q


def pack_mask(active):
    """The active set as a bitmask (numpy packbits of C order), zlib-compressed, base64."""
    return _b64z(np.packbits(np.asarray(active, bool).ravel()).tobytes())


def unpack_mask(text, shape):
    n = int(np.prod(shape))
    bits = np.unpackbits(np.frombuffer(_unb64z(text), np.uint8))
    if bits.size < n:
        raise ValueError("bitmask: %d bits stored, %d needed" % (bits.size, n))
    return bits[:n].astype(bool).reshape(tuple(shape))


def pack_fingerprint(fp):
    rest = {k: v for k, v in fp.items() if k not in FP_HEADER}
    return _b64z(json.dumps(rest, sort_keys=True, separators=(",", ":")).encode("ascii"))


def _levels(geom):
    """The geometry's origin and its levels as (step, active array), with the checks a file needs."""
    out = []
    for lv in geom["levels"]:
        act = np.asarray(lv["active"], bool)
        if act.ndim != 3:
            raise ValueError("a lattice's active set must be a 3-D array, got shape %s" % (act.shape,))
        out.append((float(lv["L"]), act))
    return [float(v) for v in geom["lo"]], out


def to_bytes(doc):
    # json.dumps escapes everything it writes, so the file is plain ASCII
    return json.dumps(doc, separators=(",", ":")).encode("ascii")


def validate(doc):
    """The keys of 13.3 must all be there, with the shape each one is read with."""
    missing = [k for k in KEYS if k not in doc]
    if missing:
        raise ValueError("the file lacks %s" % ", ".join(missing))
    if doc["v"] != 1:
        raise ValueError("unknown file version %r" % (doc["v"],))
    t = doc["template"]
    for k in ("entry", "h", "code_commit", "fingerprint"):
        if k not in t:
            raise ValueError("template lacks %s" % k)
    for k in ("tol_mm", "samples_b64", "sha_info"):
        if k not in t["fingerprint"]:
            raise ValueError("template fingerprint lacks %s" % k)
    lat, sh = doc["lattice"], doc["shape"]
    if "lo" not in lat or "levels" not in lat:
        raise ValueError("lattice lacks lo or levels")
    for k in ("q_mm", "pooled", "sex_delta"):
        if k not in sh:
            raise ValueError("shape lacks %s" % k)
    if len(sh["pooled"]) != len(lat["levels"]):
        raise ValueError("%d coefficient blocks for %d lattice levels" % (len(sh["pooled"]), len(lat["levels"])))


def encode(coefs, geom, fingerprint, meta=None, q_mm=Q_MM):
    """The committed file as a dict. Raises when the encoded JSON is above SIZE_LIMIT."""
    meta = dict(meta or {})
    lo, levels = _levels(geom)
    if len(coefs) != len(levels):
        raise ValueError("%d coefficient arrays for %d lattice levels" % (len(coefs), len(levels)))
    lattice, pooled = [], []
    for c, (L, act) in zip(coefs, levels):
        n = int(act.sum())
        c = np.asarray(c, float)
        if c.shape != (n, 3):
            raise ValueError("level %g mm: coefficients of shape %s for %d active control points"
                             % (L, c.shape, n))
        lattice.append({"g": L, "dims": [int(s) for s in act.shape], "active_b64": pack_mask(act)})
        pooled.append(pack_coefs(c, q_mm))
    doc = {
        "v": 1,
        "group": meta.get("group", "tar"),
        "frame": meta.get("frame", "foot_frame"),
        "build": meta.get("build", "b1"),
        "template": {
            "entry": fingerprint.get("entry", meta.get("entry", "")),
            "h": float(fingerprint["h"]),
            "code_commit": fingerprint["code_commit"],
            "fingerprint": {"tol_mm": float(fingerprint["tol_mm"]),
                            "samples_b64": pack_fingerprint(fingerprint),
                            "sha_info": fingerprint["sha_info"]},
        },
        "ledger_sha256": meta.get("ledger_sha256", ""),
        "rounds": meta.get("rounds", 0),
        "classes": meta.get("classes", {}),
        "lattice": {"lo": lo, "levels": lattice},
        "shape": {"q_mm": float(q_mm), "pooled": pooled, "sex_delta": meta.get("sex_delta")},
        "size": meta.get("size", {}),
        "posture": meta.get("posture", {}),
        "joint_space_mm": meta.get("joint_space_mm", {}),
        "features": meta.get("features", {}),
        "sources": meta.get("sources", []),
        "report_sha256": meta.get("report_sha256", ""),
    }
    n_bytes = len(to_bytes(doc))
    if n_bytes > SIZE_LIMIT:
        raise ValueError("the committed file is %d bytes, above the %d-byte limit (A2)" % (n_bytes, SIZE_LIMIT))
    return doc


def decode(doc, diff_fn, fields, geom=None):
    """The coefficients of a committed file, read back onto a template.

    diff_fn(ref, fields) is the largest difference in mm between the stored reference fingerprint ref and the template's
    fields. The file is refused when that difference is above the stored tolerance (a NaN also refuses), or when no
    template is given. When geom is passed, the file's lattices must be exactly that geometry, or the file is refused."""
    if isinstance(doc, (bytes, str)):
        doc = json.loads(doc)
    validate(doc)
    t = doc["template"]
    fp = t["fingerprint"]
    ref = json.loads(_unb64z(fp["samples_b64"]).decode("ascii"))
    ref.update({"h": float(t["h"]), "code_commit": t["code_commit"], "tol_mm": float(fp["tol_mm"]),
                "sha_info": fp["sha_info"]})
    if fields is None:
        raise FingerprintRefused("refused: no template was given, so the file cannot be checked against one")
    mm = diff_fn(ref, fields)
    if not (mm <= ref["tol_mm"]):
        raise FingerprintRefused("refused: the template differs from the fingerprint by %.4f mm, above the %.3f mm "
                                 "tolerance (reference commit %s, h %g mm)"
                                 % (mm, ref["tol_mm"], t["code_commit"], float(t["h"])))
    lat, sh = doc["lattice"], doc["shape"]
    masks = [unpack_mask(lv["active_b64"], tuple(lv["dims"])) for lv in lat["levels"]]
    if geom is not None:
        lo, levels = _levels(geom)
        if len(levels) != len(masks) or not np.allclose(lo, lat["lo"]):
            raise ValueError("the file's lattices do not match the geometry passed in")
        for (L, act), lv, m in zip(levels, lat["levels"], masks):
            if float(lv["g"]) != L or act.shape != m.shape or not np.array_equal(act, m):
                raise ValueError("the file's %g mm lattice does not match the geometry passed in" % L)
    q = float(sh["q_mm"])
    coefs = [unpack_coefs(s, int(m.sum()), q) for s, m in zip(sh["pooled"], masks)]
    return {
        "coefs": coefs,
        "geom": {"lo": lat["lo"], "levels": [{"L": float(lv["g"]), "active": m}
                                             for lv, m in zip(lat["levels"], masks)]},
        "meta": {k: doc[k] for k in KEYS if k not in ("template", "lattice", "shape")},
    }


# ---------------------------------------------------------------------------------------------- check A10 (a), (b)
TEST_LO = np.zeros(3)
TEST_HI = np.array([60.0, 40.0, 50.0])      # mm: a stand-in box, the size of a foot's
TEST_PAD = 12.0                              # mm: the group's box is padded by this (CONSENSUS.md 1)
TEST_CENTRE = np.array([30.0, 20.0, 25.0])
TEST_RADII = np.array([28.0, 18.0, 22.0])


def _stand_in_geometry(steps, hi=None, counts=None, rng=None):
    """A lattice of each step, laid out as avg_bspline.Lattice lays its own out (origin lo - pad - L, four spare
    control points per axis), with a shell of active control points. The shell stands in for a template's surface
    band; the real active sets come from avg_bspline. counts (one per step) instead draws that many active control
    points at random, so that a file can be sized like a real group's."""
    hi = TEST_HI if hi is None else np.asarray(hi, float)
    levels = []
    for j, L in enumerate(steps):
        origin = TEST_LO - TEST_PAD - L
        n = np.ceil((hi + TEST_PAD - (TEST_LO - TEST_PAD)) / L - 1e-9).astype(int) + 4
        if counts is not None:
            act = np.zeros(int(np.prod(n)), bool)
            act[rng.choice(act.size, int(counts[j]), replace=False)] = True
            levels.append({"L": float(L), "active": act.reshape(tuple(int(v) for v in n))})
            continue
        idx = np.indices(tuple(int(v) for v in n)).reshape(3, -1).T
        pos = origin + L * idx
        s = np.linalg.norm((pos - TEST_CENTRE) / TEST_RADII, axis=1)
        act = (np.abs(s - 1.0) < 0.2).reshape(tuple(int(v) for v in n))
        levels.append({"L": float(L), "active": act})
    return {"lo": TEST_LO.tolist(), "levels": levels}


def _sphere(c, r):
    c = np.asarray(c, float)
    return lambda P: np.linalg.norm(np.asarray(P, float) - c, axis=-1) - r


def _stand_in_fields(offset=0.0):
    """Three spheres as stand-in bones: one signed distance each, in mm. offset moves every surface."""
    spec = {"a": ((10.0, 10.0, 10.0), 6.0), "b": ((40.0, 15.0, 20.0), 9.0), "c": ((25.0, 30.0, 30.0), 5.0)}
    return {k: _sphere(c, r + offset) for k, (c, r) in spec.items()}


def _stand_in_points(seed, n=2000):
    """The fixed draw of n points in the test box, from a seed (the same on every machine). As the template's own
    fingerprint does, the points are regenerated from the seed and not stored."""
    return np.random.default_rng(seed).uniform(TEST_LO, TEST_HI, (n, 3)).astype(np.float32)


def _stand_in_fingerprint(n=2000):
    """A fingerprint of the stand-in fields: for each bone a seed for its points and the field's values there, float32.
    Its size per bone (values only) is that of the template's fingerprint."""
    bones = {}
    for k, (name, fn) in enumerate(_stand_in_fields().items()):
        P = _stand_in_points(seed=k, n=n)
        v = fn(P).astype(np.float32)
        bones[name] = {"seed": k, "vals_b64": _b64z(v.tobytes())}
    return {"entry": "stand-in spheres", "h": 0.4, "code_commit": "stand-in", "tol_mm": 0.01,
            "sha_info": "stand-in", "bones": bones}


def _stand_in_diff(ref, fields):
    """diff_fn for the stand-in: the largest difference in mm at the stored points; inf if a bone is missing.
    A NaN or infinite value counts as inf: Python's max() silently drops NaN, so a NaN field would otherwise pass."""
    worst = 0.0
    for name, b in ref["bones"].items():
        if name not in fields:
            return float("inf")
        P = _stand_in_points(seed=b["seed"], n=2000)
        v = np.frombuffer(_unb64z(b["vals_b64"]), np.float32)
        d = np.abs(np.asarray(fields[name](P), np.float32) - v)
        if not np.all(np.isfinite(d)):
            return float("inf")
        worst = max(worst, float(np.max(d)))
    return worst


def check_A10(ctx=None):
    """(a) A random coefficient set on given lattices encodes to the 13.3 JSON, decodes within 0.005 mm, and the file
    is at most 400 KB; (b) decoding onto a template that fails the fingerprint is refused, with the reason printed."""
    rng = np.random.default_rng(0)
    fp = _stand_in_fingerprint()
    good = _stand_in_fields()
    lines, ok = [], True
    # the last case is sized like a real group (about 3,000 + 6,000 + 25,000 active points, CONSENSUS.md 13.3), so the
    # size bound is tested at the size it must hold at, not only on small lattices
    cases = [("8,4,2", _stand_in_geometry((8.0, 4.0, 2.0))),
             ("8,4", _stand_in_geometry((8.0, 4.0))),
             ("4", _stand_in_geometry((4.0,))),
             ("8,4,2 sized", _stand_in_geometry((8.0, 4.0, 2.0), hi=(80.0, 60.0, 70.0),
                                                counts=(3000, 6000, 25000), rng=rng))]
    for label, geom in cases:
        coefs = [rng.uniform(-3.0, 3.0, (int(lv["active"].sum()), 3)) for lv in geom["levels"]]
        data = to_bytes(encode(coefs, geom, fp, meta={"group": "tar", "build": "stand-in"}))
        back = decode(data, _stand_in_diff, good, geom)
        err = max(float(np.max(np.abs(b - c))) for b, c in zip(back["coefs"], coefs))
        n_act = [int(lv["active"].sum()) for lv in geom["levels"]]
        passed = err <= 0.005 + 1e-9 and len(data) <= SIZE_LIMIT
        ok = ok and passed
        lines.append("a steps %s: active %s, file %d bytes (limit %d), largest decoding error %.6f mm (limit 0.005) %s"
                     % (label, "+".join(str(v) for v in n_act), len(data), SIZE_LIMIT, err,
                        "ok" if passed else "FAIL"))
    geom = _stand_in_geometry((8.0, 4.0))
    data = to_bytes(encode([rng.uniform(-3.0, 3.0, (int(lv["active"].sum()), 3)) for lv in geom["levels"]],
                           geom, fp))
    for label, fields, want in (("template off by 0.02 mm", _stand_in_fields(offset=0.02), True),
                                ("template missing a bone", {k: v for k, v in good.items() if k != "c"}, True),
                                ("template with a NaN field", dict(good, a=lambda P: np.full(len(P), np.nan)), True),
                                ("template as the reference", good, False)):
        try:
            decode(data, _stand_in_diff, fields, geom)
            refused, reason = False, "decoded (the reference template is accepted)"
        except FingerprintRefused as e:
            refused, reason = True, str(e)
        passed = refused == want
        ok = ok and passed
        lines.append("b %s: %s" % (label, reason))
    return ("PASS" if ok else "FAIL"), "; ".join(lines)


if __name__ == "__main__":
    verdict, text = check_A10({})
    print("A10 %s %s" % (verdict, text))
    sys.exit(0 if verdict == "PASS" else 1)
