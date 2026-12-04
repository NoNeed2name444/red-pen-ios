"""make_armature.py: the armature of the from-scratch skeleton (plan.md F12, S2).

Before any clay goes on, every one of the 206 bones gets its place in one man, 1750 mm tall, standing in the
anatomical position (palms forward, thumbs out, feet together and pointing forward, looking ahead). For each of the
120 shapes of skeleton/bones.json (a paired bone is one shape, built as the left; the right is its mirror image) the
armature gives its box (centre, axes, size), named points on it (its ends and its joint surfaces) and the pages of
Gray's Anatomy (1918) it follows; and it lists every joint between the shapes with its kind and gap.

Sources: Gray 1918 (text and plates, cited by page and figure) and textbook proportions only. Heights, lengths and
the head come from landmarks.py (metres there, millimetres here).

Frame: millimetres; x the body's left, y up with the soles at y = 0, z forward; the midline is x = 0; the porion
midpoint (landmarks.HEAD) is at (0, 1629, 0).

    python3 tools/scratch_body/skeleton/make_armature.py [--out PATH]

writes the armature as JSON to PATH (default: armature.json beside this file) and nothing else.
"""
import argparse
import json
import math
import os
import sys

import numpy as np

sys.dont_write_bytecode = True        # importing landmarks must leave no cache file behind
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import landmarks as LM  # noqa: E402

STATURE = round(LM.STATURE * 1000.0)                 # 1750 mm
HEAD0 = np.asarray(LM.HEAD, float) * 1000.0          # the porion midpoint in the body frame, (0, 1629, 0)

# The gaps of each kind of joint (mm): a suture is closed, a synovial joint has two cartilage caps between its bone
# ends, the ossicles touch, a disc is a few mm (neck) to a centimetre (loins), a costal cartilage spans its length.
KINDS = {"suture": (0.0, 3.0), "synovial": (0.5, 8.0), "ossicle": (0.0, 1.5), "disc": (2.0, 16.0),
         "cartilage": (0.0, 150.0), "syndesmosis": (0.0, 6.0)}

PTS = {}          # shape -> {point name: np.array}
JOINTS = []       # (a, pa, b, pb, kind, note)
REF = {}          # reference centres of small bones (not written; joints are placed between them)


def V(*a):
    return np.asarray(a, float)


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def H(p):
    """A point of landmarks.py's head frame (mm) in the body frame (mm)."""
    return HEAD0 + np.asarray(p, float)


def put(shape, name, p):
    PTS.setdefault(shape, {})[name] = np.asarray(p, float)
    return PTS[shape][name]


def pt(shape, name):
    return PTS[shape][name]


def joint(a, pa, b, pb, kind, note=None):
    """A joint between two named points that already exist."""
    JOINTS.append((a, pa, b, pb, kind, note))


def jat(a, b, kind, at, d, gap, pa=None, pb=None, note=None):
    """A joint whose surfaces lie either side of the contact point `at`, `gap` mm apart along d (from a toward b)."""
    d = unit(d)
    pa = pa or "to_" + b
    pb = pb or "to_" + a
    put(a, pa, np.asarray(at, float) - d * gap / 2.0)
    put(b, pb, np.asarray(at, float) + d * gap / 2.0)
    joint(a, pa, b, pb, kind, note)


def jto(a, pa, b, pb, gap, kind, toward=None, note=None):
    """b's point pb exists; a's surface pa is put gap mm from it, toward a's reference centre (or along `toward`)."""
    q = pt(b, pb)
    d = unit(toward) if toward is not None else unit(REF[a] - q)
    put(a, pa, q + d * gap)
    joint(a, pa, b, pb, kind, note)


def jmid(a, b, kind, gap, pa=None, pb=None):
    """A joint between two small bones, placed halfway between their reference centres."""
    ca, cb = REF[a], REF[b]
    jat(a, b, kind, (ca + cb) / 2.0, cb - ca, gap, pa, pb)


def jmirror(a, name, p, kind):
    """A paired bone meeting its own mirror image across the midline: its point at x = gap / 2."""
    put(a, name, p)
    joint(a, name, a + "@", name, kind)


# =====================================================================================================================
# 1. The head (landmarks.py SKULL, MANDIBLE, DENS_TIP, HYOID; Gray pp. 129-199, the skull from the side Fig. 188,
#    from in front Fig. 190, the base from below Fig. 187). Head frame mm: origin the porion midpoint, Frankfurt
#    plane level.
# =====================================================================================================================
SK, MD = LM.SKULL, LM.MANDIBLE

def head_points():
    # frontal (Gray pp. 135-138, Figs. 135-136): nasion, glabella, metopion, frontotemporale, frontomalare side
    for n in ("nasion", "glabella", "metopion", "frontotemporale"):
        put("frontal", n, H(SK[n]))
    # parietal (Gray pp. 133-135, Fig. 131): the vertex, bregma and lambda on the sagittal border, the eminence (euryon)
    for n in ("vertex", "euryon", "obelion"):
        put("parietal", n, H(SK[n]))
    put("parietal", "bregma", H(SK["bregma"])); put("parietal", "lambda", H(SK["lambda"]))
    # occipital (Gray pp. 129-133, Figs. 129-130): inion, opisthion, basion, opisthocranion, condyle
    for n in ("inion", "opisthion", "basion", "opisthocranion"):
        put("occipital", n, H(SK[n]))
    put("occipital", "condyle", H(SK["occipital condyle"]))
    # temporal (Gray pp. 138-147, Figs. 137-140): porion, mastoidale, styloid tip, mandibular fossa, articular tubercle,
    # asterion; the styloid process about 2.5 cm long (p. 144), the meatus nearly 2 cm (p. 145)
    for n in ("porion", "mastoidale", "asterion"):
        put("temporal", n, H(SK[n]))
    put("temporal", "styloid_tip", H(SK["styloid tip"]))
    put("temporal", "mandibular_fossa", H(SK["mandibular fossa"]))
    put("temporal", "articular_tubercle", H(SK["articular tubercle"]))
    # zygomatic (Gray pp. 164-166, Fig. 164): zygion on the arch, the orbital margin at ectoconchion and orbitale
    put("zygomatic", "zygion", H(SK["zygion"]))
    put("zygomatic", "ectoconchion", H(SK["ectoconchion"]))
    put("zygomatic", "orbitale", H(SK["orbitale"]))
    # maxilla (Gray pp. 157-163, Figs. 155-158): prosthion, anterior nasal spine, nasospinale
    put("maxilla", "prosthion", H(SK["prosthion"]))
    put("maxilla", "anterior_nasal_spine", H(SK["anterior nasal spine"]))
    put("maxilla", "nasospinale", H(SK["nasospinale"]))
    # palatine (Gray pp. 166-169, Fig. 159-162): the posterior nasal spine
    put("palatine", "posterior_nasal_spine", H(SK["posterior nasal spine"]))
    # nasal (Gray pp. 156-157, Fig. 153): rhinion at the lower end of the internasal suture
    put("nasal", "rhinion", H(np.array(SK["rhinion"]) + V(1.0, 0, 0)))
    # mandible (Gray pp. 172-177, Figs. 175-177), as built (landmarks.MANDIBLE)
    for n in ("menton", "condylion", "gonion", "pogonion", "coronion", "infradentale"):
        put("mandible", n, H(MD[n]))
    # hyoid (Gray pp. 177-178, Fig. 180): level of the lower half of C3 (landmarks.HYOID)
    put("hyoid", "body", H(LM.HYOID["body"]))
    put("hyoid", "greater_horn_tip", H(LM.HYOID["greater horn tip"]))
    put("hyoid", "lesser_horn_tip", H(LM.HYOID["lesser horn tip"]))
    # sphenoid (Gray pp. 147-153, Figs. 145-150): sella and the tip of the lateral pterygoid plate
    put("sphenoid", "sella", H((0, 18, 16)))
    put("sphenoid", "pterygoid_tip", H((18, -32, 40)))
    # ethmoid (Gray pp. 153-156, Figs. 151-152): crista galli and the perpendicular plate's lower edge
    put("ethmoid", "crista_galli", H((0, 26, 62)))
    put("ethmoid", "perpendicular_plate_low", H((0, -8, 70)))
    # vomer (Gray pp. 170-172, Fig. 168): from the sphenoid's rostrum to the nasal crest of the palate
    put("vomer", "ala", H((0, -2, 34)))
    put("vomer", "lower_border_front", H((0, -27, 80)))
    # inferior concha (Gray pp. 169-170, Fig. 166-167): its two ends on the lateral wall of the nose
    put("inferior_concha", "anterior_end", H((17, -14, 84)))
    put("inferior_concha", "posterior_end", H((15, -18, 48)))
    # lacrimal (Gray pp. 163-164, Fig. 163): the posterior lacrimal crest's hamulus
    put("lacrimal", "hamulus", H((14, 4, 80)))

    # The sutures (Gray pp. 178-199 and each bone's articulations), contact points in the head frame, 1 mm apart.
    S = [("frontal", "parietal", (35, 88, 22), (0, 0, -1)), ("frontal", "sphenoid", (49, 34, 47), (0, -0.4, -1)),
         ("frontal", "ethmoid", (10, 22, 56), (0, -1, 0)), ("frontal", "nasal", (4, 26, 93.5), (0, -1, 0.3)),
         ("frontal", "maxilla", (10, 24, 89), (0, -1, 0)), ("frontal", "lacrimal", (15, 19.5, 82), (0, -1, 0)),
         ("frontal", "zygomatic", tuple(SK["frontomalare"]), (0, -1, 0)),
         ("parietal", "occipital", (35, 55, -75), (0, -0.5, -1)), ("parietal", "temporal", (62, 28, -5), (0, -1, 0)),
         ("parietal", "sphenoid", (53, 31, 39), (0, -1, 0.5)), ("occipital", "temporal", (52, 3, -48), (1, 0, 0)),
         ("occipital", "sphenoid", (0, -6, 12), (0, 0.3, 1)), ("temporal", "sphenoid", (48, 12, 28), (-1, 0, 0.3)),
         ("temporal", "zygomatic", (66, -3, 26), (0, 0, 1)), ("sphenoid", "ethmoid", (8, 16, 42), (0, 0, 1)),
         ("sphenoid", "vomer", (0, -4, 32), (0, -1, 0.5)), ("sphenoid", "palatine", (14, -10, 42), (0, -1, 0.3)),
         ("sphenoid", "zygomatic", (44, 14, 62), (1, 0, 0.5)), ("ethmoid", "vomer", (0, -6, 55), (0, -1, 0)),
         ("ethmoid", "lacrimal", (16, 13, 78), (0, 0, 1)), ("ethmoid", "maxilla", (21, 4, 70), (0, -1, 0)),
         ("ethmoid", "palatine", (17, -2, 52), (0, -1, -0.3)), ("ethmoid", "inferior_concha", (15, -10, 66), (0, -1, 0)),
         ("ethmoid", "nasal", (2.5, 21, 92), (0, 0, 1)), ("maxilla", "nasal", (9, 10, 99), (-1, 0, 0.3)),
         ("maxilla", "lacrimal", (14, 10, 82), (0, 1, 0)), ("maxilla", "zygomatic", (40, -4, 72), (1, 0, 0)),
         ("maxilla", "palatine", (18, -31, 48), (0, 0, -1)), ("maxilla", "vomer", (1.5, -27, 72), (-1, 0, 0)),
         ("maxilla", "inferior_concha", (19, -14, 70), (-1, 0, 0)), ("palatine", "vomer", (1.5, -27, 49), (-1, 0, 0)),
         ("palatine", "inferior_concha", (17, -16, 52), (0, 1, 0.3)),
         ("lacrimal", "inferior_concha", (15, -3, 78), (0, -1, 0))]
    for a, b, at, d in S:
        jat(a, b, "suture", H(at), d, 1.0)
    # sutures across the midline (sagittal, intermaxillary, interpalatine, internasal): the point at x = 0.5
    jmirror("parietal", "sagittal_suture", H((0.5, 100, -60)), "suture")
    jmirror("maxilla", "intermaxillary_suture", H((0.5, -30, 75)), "suture")
    jmirror("palatine", "interpalatine_suture", H((0.5, -30, 50)), "suture")
    jmirror("nasal", "internasal_suture", H((0.5, 15, 98.5)), "suture")

    # the jaw joint (Gray p. 172 and the temporomandibular articulation): condylion under the mandibular fossa
    joint("temporal", "mandibular_fossa", "mandible", "condylion", "synovial")

    # the ossicles in the tympanic cavity (Gray pp. 1044-1046, Figs. 913-916), medial to the meatus (nearly 2 cm,
    # p. 145): malleus head and handle, incus body and long crus, stapes head and footplate on the oval window
    put("malleus", "head", H((33.0, 2.0, 4.0))); put("malleus", "manubrium_tip", H((36.0, -6.0, 5.0)))
    put("incus", "short_crus_tip", H((30.5, 1.0, -3.0))); put("incus", "long_crus_tip", H((32.0, -5.0, 0.0)))
    put("stapes", "head", H((31.0, -5.5, 0.0)))
    jat("malleus", "incus", "ossicle", H((32.5, 1.8, 2.5)), (-0.6, 0, -0.8), 0.5, "incus_facet", "malleus_facet")
    jat("incus", "stapes", "ossicle", H((31.4, -5.6, 0.0)), (-1, 0, 0), 0.5, "lenticular_process", "head_socket")
    put("stapes", "base", H((28.5, -5.5, 0.5)))
    jto("temporal", "oval_window", "stapes", "base", 0.5, "ossicle", toward=(-1, 0, 0))


# =====================================================================================================================
# 2. The column (Gray pp. 96-116; lengths p. 114: cervical 12.5 cm, thoracic about 28, lumbar 18, sacrum and coccyx
#    12.5, the whole about 71 cm in the male). The neck as landmarks.CERVICAL lays it (body heights and discs).
# =====================================================================================================================
CERV = ["c%d" % i for i in range(1, 8)]
THOR = ["t%d" % i for i in range(1, 13)]
LUMB = ["l%d" % i for i in range(1, 6)]
VERT = CERV + THOR + LUMB
# forward position (z, mm) of each body's centre: the cervical curve forward (least marked of all, p. 114), the
# thoracic curve backward to its most prominent point at the seventh (p. 114), the lumbar forward, mostly in the lower
# three (p. 114); c1 is its anterior arch in front of the dens
ZC = {"c1": 5.0, "c2": -3.0, "c3": 1.0, "c4": 3.5, "c5": 3.5, "c6": 1.0, "c7": -4.0,
      "t1": -12.0, "t2": -20.0, "t3": -28.0, "t4": -35.0, "t5": -40.0, "t6": -44.0, "t7": -46.0, "t8": -46.0,
      "t9": -44.0, "t10": -40.0, "t11": -35.0, "t12": -29.0,
      "l1": -22.0, "l2": -14.0, "l3": -5.0, "l4": -6.0, "l5": -10.0}
# heights of the thoracic bodies grow from about 17 to 23 mm, their discs the thinnest (about 4 mm); the lumbar bodies
# about 25 to 27 mm with discs of 8 to 12 mm (textbook proportions, giving Gray's 28 and 18 cm of p. 114)
TH_H = [17.0 + 6.0 * i / 11.0 for i in range(12)]
TH_DISC = 4.0
LU_H = [25.0, 26.0, 27.0, 27.0, 26.0]
LU_DISC = [8.0, 9.0, 10.0, 11.0, 11.0, 12.0]      # t12-l1, l1-l2, l2-l3, l3-l4, l4-l5, l5-sacrum
YT, YB = {}, {}                                   # body top and bottom heights (body frame)


def column():
    # c1: no body; the middle of its anterior arch's upper and lower edges (Gray p. 99, Fig. 89), in front of the dens
    YT["c1"], YB["c1"] = HEAD0[1] - 31.0, HEAD0[1] - 41.0
    # c2: the body's upper surface at the level of the axis's upper joint surfaces (landmarks.C2_FACET_Y), its front
    # height landmarks.CERVICAL; the dens tip landmarks.DENS_TIP (Gray p. 100, Fig. 90)
    y = HEAD0[1] + LM.C2_FACET_Y
    for i, v in enumerate(CERV[1:], start=2):
        c = LM.CERVICAL["C%d" % i]
        YT[v], YB[v] = y, y - c["body"]
        y = y - c["body"] - c["disc"]
    for v, h in zip(THOR, TH_H):
        YT[v], YB[v] = y, y - h
        y = y - h - TH_DISC
    y += TH_DISC
    for v, h, dsc in zip(LUMB, LU_H, LU_DISC):
        y -= dsc
        YT[v], YB[v] = y, y - h
        y -= h
    # end plates tilted with the curve: each body's top and bottom follow the slope between its neighbours' centres
    yc = {v: (YT[v] + YB[v]) / 2.0 for v in VERT}
    for i, v in enumerate(VERT):
        up, dn = VERT[max(i - 1, 0)], VERT[min(i + 1, len(VERT) - 1)]
        s = 0.0 if up == dn else (ZC[up] - ZC[dn]) / (yc[up] - yc[dn])
        if v in ("c1", "c2"):
            s = 0.0
        h = YT[v] - YB[v]
        put(v, "top", V(0, YT[v], ZC[v] + s * h / 2.0))
        put(v, "bottom", V(0, YB[v], ZC[v] - s * h / 2.0))
    # the dens and the atlas (Gray pp. 99-101; the atlantoaxial joints)
    put("c2", "dens_tip", H(LM.DENS_TIP))
    jat("c1", "c2", "synovial", H((0, -36, 0.3)), (0, 0, -1), 2.5, "dens_facet", "dens_front")
    jat("c1", "c2", "synovial", H((17, -42, -6)), (0, -1, 0), 2.0, "inferior_facet_l", "superior_facet_l")
    jto("c1", "superior_facet_l", "occipital", "condyle", 3.0, "synovial", toward=(0, -1, 0))
    put("c1", "posterior_tubercle", H((0, -38, -45)))
    put("c1", "transverse_tip_l", H((38, -38, -10)))
    # spinous processes and transverse processes: the cervical short and horizontal (bifid), c2's large, c7's long
    # (vertebra prominens, Gray p. 101), the thoracic sloping down most in the middle, the lumbar nearly horizontal
    # (p. 115); widths of the processes after Gray's figures (Figs. 87-97)
    for v in VERT[1:]:
        t, b = pt(v, "top"), pt(v, "bottom")
        m = (t + b) / 2.0
        if v in CERV:
            back, drop, wide = (62.0, 8.0, 30.0) if v == "c7" else ((48.0, 6.0, 27.0) if v == "c2" else (42.0, 6.0, 27.0))
            put(v, "spine_tip", V(0, b[1] - drop, m[2] - back))
            put(v, "transverse_tip_l", V(wide, m[1], m[2] - 6.0))
        elif v in THOR:
            k = THOR.index(v)
            drop = 10.0 + 18.0 * math.sin(math.pi * (k + 1) / 13.0)
            put(v, "spine_tip", V(0, m[1] - drop, m[2] - 58.0))
            put(v, "transverse_tip_l", V(36.0 - 1.0 * k, m[1] + 1.0, m[2] - 32.0))
        else:
            put(v, "spine_tip", V(0, m[1] - 4.0, m[2] - 72.0))
            put(v, "transverse_tip_l", V(38.0 + 4.0 * (LUMB.index(v) == 2), m[1], m[2] - 22.0))
    # the discs (Gray p. 96 and the intervertebral fibrocartilages)
    for a, b in zip(VERT[1:], VERT[2:]):
        joint(a, "bottom", b, "top", "disc")

    # sacrum (Gray pp. 106-111, Figs. 98-100): its base (the promontory) ahead of its apex, the pelvic curve concave
    # forward; a male sacrum about 10 cm long; the auricular surface on the ala
    l5b = pt("l5", "bottom")
    st = put("sacrum", "top", l5b + V(0, -LU_DISC[-1], 4.0))
    sb = put("sacrum", "bottom", st + V(0, -89.0, -45.0))
    put("sacrum", "ala_l", st + V(48, -6, -12))
    put("sacrum", "dorsal_crest", st + V(0, -40, -52))
    put("sacrum", "s1_spine", st + V(0, -18, -55))
    joint("l5", "bottom", "sacrum", "top", "disc")
    # coccyx (Gray pp. 111-114, Fig. 101): four pieces, about 3 cm, curving forward
    ct = put("coccyx", "top", sb + V(0, -4.0, -1.0))
    put("coccyx", "bottom", ct + V(0, -23.0, 11.0))
    put("coccyx", "cornu_l", ct + V(6, 2, -4))
    joint("sacrum", "bottom", "coccyx", "top", "disc")


# =====================================================================================================================
# 3. The thorax (Gray pp. 116-128): the sternum about 17 cm, oblique downward and forward (pp. 119-120); twelve ribs
#    (pp. 123-127, Figs. 122-125); the upper opening about 5 cm deep and 10 cm wide (p. 118).
# =====================================================================================================================
NOTCH = V(0, 1414.0, 44.0)          # the jugular notch (landmarks.LEVELS suprasternal notch 0.815 x 1750 = 1426)
XIPH = V(0, 1244.0, 84.0)           # the xiphoid tip (landmarks.LEVELS xiphoid 0.690 x 1750 = 1208; Gray's 17 cm)
ST_T = [0.10, 0.28, 0.42, 0.55, 0.66, 0.76, 0.84]       # the costal notches along the sternum (Fig. 117)
RIB_X = [62, 92, 112, 125, 133, 138, 140, 140, 137, 132, 122, 100]      # half the width of the thorax at each rib
RIB_DROP = [20, 35, 45, 52, 58, 62, 65, 65, 62, 58, 52, 40]             # the rib's fall from head to its side
RIB_ZL = [25, 30, 32, 32, 32, 30, 25, 20, 10, 0, -10, -20]              # its side ahead of its vertebra's centre


def thorax():
    put("sternum", "jugular_notch", NOTCH)
    put("sternum", "xiphoid_tip", XIPH)
    s = lambda t: NOTCH + t * (XIPH - NOTCH)
    put("sternum", "sternal_angle", s(0.28) + V(0, 0, 3))
    put("sternum", "xiphisternal_joint", s(0.88))
    put("sternum", "clavicular_notch_l", NOTCH + V(20, -2, -2))
    for i, t in enumerate(ST_T, start=1):
        put("sternum", "costal_notch_%d_l" % i, s(t) + V(14, 0, -2))
    for i in range(1, 13):
        r, v = "rib%d" % i, "t%d" % i
        top, bot = pt(v, "top"), pt(v, "bottom")
        m = (top + bot) / 2.0
        # the head: ribs 2 to 9 span the disc between their own vertebra and the one above (two facets, Gray p. 124);
        # ribs 1, 10, 11 and 12 meet their own vertebra only (pp. 125-127)
        if 2 <= i <= 9:
            u = pt("t%d" % (i - 1), "bottom")
            put(v, "rib_facet_upper_l", top + V(12, -2, -6))
            put("t%d" % (i - 1), "rib%d_facet_l" % i, u + V(12, 2, -6))
            jto(r, "head_lower_facet", v, "rib_facet_upper_l", 2.5, "synovial", toward=(1, 0, 0))
            jto(r, "head_upper_facet", "t%d" % (i - 1), "rib%d_facet_l" % i, 2.5, "synovial", toward=(1, 0, 0))
            head = (pt(r, "head_lower_facet") + pt(r, "head_upper_facet")) / 2.0
        else:
            f = put(v, "rib_facet_l", (top if i == 1 else m) + V(12, -3 if i == 1 else 0, -6))
            jto(r, "head_facet", v, "rib_facet_l", 2.5, "synovial", toward=(1, 0, 0))
            head = pt(r, "head_facet")
        # the tubercle on the transverse process (ribs 1 to 10; the eleventh and twelfth have none, p. 127)
        if i <= 10:
            jto(r, "tubercle", v, "transverse_tip_l", 2.5, "synovial", toward=(0.6, -0.2, -0.8),
                note="costotransverse joint")
        # the angle a little lateral of the tubercle, the rib then turning forward round the side (p. 124)
        put(r, "angle", V(55.0 + 2.0 * min(i, 8), head[1] - 8.0, m[2] - 44.0))
        lat = put(r, "lateral", V(RIB_X[i - 1], head[1] - RIB_DROP[i - 1], m[2] + RIB_ZL[i - 1]))
        if i <= 7:
            # the true ribs: the costal cartilage runs to the sternum (Gray p. 127)
            n = pt("sternum", "costal_notch_%d_l" % i)
            dy = [5, 11, 20, 30, 40, 52, 65][i - 1]
            dz = [18, 15, 15, 17, 20, 25, 30][i - 1]
            xe = [35, 55, 70, 80, 88, 95, 100][i - 1]
            put(r, "anterior_end", V(xe, n[1] - dy, n[2] - dz))
            joint(r, "anterior_end", "sternum", "costal_notch_%d_l" % i, "cartilage", note="costal cartilage")
        else:
            # the false ribs: 8 to 10 join the cartilage above; 11 and 12 float (Gray p. 116)
            # (x, fall below the rib's side, z) of the front end
            e = {8: (108, 22, 35), 9: (118, 38, 25), 10: (126, 52, 15), 11: (128, 40, -5), 12: (100, 20, -40)}[i]
            put(r, "anterior_end", V(e[0], lat[1] - e[1], e[2]))
            if i <= 10:
                joint(r, "anterior_end", "rib%d" % (i - 1), "anterior_end", "cartilage", note="costal cartilage")


# =====================================================================================================================
# 4. The upper limb (Gray pp. 200-231), hanging at the side, palm forward, thumb lateral.
# =====================================================================================================================
def upper_limb():
    # clavicle (Gray pp. 200-202, Figs. 200-201): from the sternum's clavicular notch to the acromion
    jto("clavicle", "end_medial", "sternum", "clavicular_notch_l", 3.5, "synovial", toward=(0.8, 0.5, 0.3))
    put("clavicle", "end_lateral", V(165.0, 1436.0, -15.0))
    put("clavicle", "conoid_tubercle", V(140.0, 1430.0, -12.0))
    put("clavicle", "costal_tuberosity", V(45.0, 1408.0, 35.0))
    # scapula (Gray pp. 202-208, Figs. 202-203): on the back of ribs 2 to 7; acromion level landmarks.LEVELS
    # acromion 0.818 x 1750 = 1431.5
    put("scapula", "acromion_top", V(183.0, 1440.0, -22.0))
    jto("scapula", "acromion_facet", "clavicle", "end_lateral", 3.0, "synovial", toward=(1, 0, -0.2))
    put("scapula", "superior_angle", V(85.0, 1445.0, -95.0))
    put("scapula", "inferior_angle", V(95.0, 1282.0, -100.0))
    put("scapula", "spine_root", V(78.0, 1395.0, -105.0))
    put("scapula", "coracoid_tip", V(160.0, 1408.0, 8.0))
    # humerus (Gray pp. 209-213, Figs. 207-208): head centre, the head 24 mm in radius; its end at the elbow
    # (landmarks.LEVELS elbow 0.630 x 1750 = 1102.5)
    hc = V(182.0, 1400.0, -32.0)
    put("humerus", "head_centre", hc)
    put("humerus", "end_proximal", hc + V(0, 24.0, 0))
    put("humerus", "greater_tubercle", V(205.0, 1405.0, -25.0))
    put("humerus", "end_distal", V(192.0, 1092.0, -34.0))            # the lowest point of the trochlea
    put("humerus", "capitulum", V(217.0, 1097.0, -26.0))
    put("humerus", "medial_epicondyle", V(165.0, 1105.0, -40.0))
    put("humerus", "lateral_epicondyle", V(225.0, 1107.0, -32.0))
    d = unit(V(-1.0, 0.0, -0.35))      # the glenoid faces outward and a little forward (p. 205)
    put("humerus", "head_articular", hc + 24.0 * d)
    put("scapula", "glenoid", hc + 27.0 * d)
    joint("scapula", "glenoid", "humerus", "head_articular", "synovial")
    # radius (Gray pp. 219-221, Figs. 213-214): head under the capitulum; its styloid at the wrist (landmarks.LEVELS
    # wrist 0.485 x 1750 = 849); lateral in the forearm with the palm forward
    jto("radius", "end_proximal", "humerus", "capitulum", 3.0, "synovial", toward=(0, -1, 0))
    put("radius", "styloid", V(256.0, 842.0, -8.0))
    put("radius", "end_distal", V(256.0, 842.0, -8.0))
    put("radius", "tuberosity", V(210.0, 1070.0, -22.0))
    # ulna (Gray pp. 214-219, Figs. 211-212): the trochlear notch on the trochlea, the olecranon behind and above
    jto("ulna", "trochlear_notch", "humerus", "end_distal", 3.0, "synovial", toward=(0, -1, 0))
    put("ulna", "end_proximal", V(190.0, 1112.0, -52.0))             # the olecranon's top
    put("ulna", "coronoid_tip", V(193.0, 1086.0, -20.0))
    put("ulna", "end_distal", V(207.0, 838.0, -18.0))                # the styloid's tip
    put("ulna", "styloid", V(207.0, 838.0, -18.0))
    put("ulna", "head", V(212.0, 851.0, -14.0))
    # the radio-ulnar joints, proximal and distal (Gray p. 219 and p. 216)
    put("ulna", "radial_notch", V(209.0, 1086.0, -30.0))
    jto("radius", "head_circumference", "ulna", "radial_notch", 3.0, "synovial", toward=(1, 0, 0.2))
    put("ulna", "head_lateral", V(215.0, 852.0, -12.0))
    jto("radius", "ulnar_notch", "ulna", "head_lateral", 3.0, "synovial", toward=(1, 0, 0))

    # the carpus (Gray pp. 221-227, Figs. 215-216): two rows, the proximal under the radius, the pisiform on the
    # palmar face of the triquetral; reference centres (mm)
    REF.update({"scaphoid": V(248, 836, -5), "lunate": V(232, 836, -9), "triquetral": V(218, 832, -10),
                "pisiform": V(216, 831, 3), "trapezium": V(259, 816, 0), "trapezoid": V(246, 815, -3),
                "capitate": V(232, 814, -5), "hamate": V(219, 812, -5)})
    put("radius", "scaphoid_facet", V(247.0, 849.0, -8.0))
    put("radius", "lunate_facet", V(231.0, 848.5, -11.0))
    jto("scaphoid", "radial_surface", "radius", "scaphoid_facet", 2.5, "synovial")
    jto("lunate", "radial_surface", "radius", "lunate_facet", 2.5, "synovial")
    for a, b in [("scaphoid", "lunate"), ("scaphoid", "trapezium"), ("scaphoid", "trapezoid"), ("scaphoid", "capitate"),
                 ("lunate", "triquetral"), ("lunate", "capitate"), ("lunate", "hamate"), ("triquetral", "hamate"),
                 ("triquetral", "pisiform"), ("trapezium", "trapezoid"), ("trapezoid", "capitate"),
                 ("capitate", "hamate")]:
        jmid(a, b, "synovial", 1.5)
    put("scaphoid", "tubercle", REF["scaphoid"] + V(6, -4, 9))
    put("pisiform", "palmar", REF["pisiform"] + V(0, 0, 5))
    put("hamate", "hamulus", REF["hamate"] + V(0, -3, 11))
    put("trapezium", "tubercle", REF["trapezium"] + V(-2, -2, 9))
    put("capitate", "head", REF["capitate"] + V(0, 11, 0))

    # metacarpals (Gray pp. 227-229, Figs. 217-221): the second the longest, the first the shortest and stoutest,
    # turned so the thumb's palmar face looks inward and forward; base and head (the end of the head)
    MC = {1: (V(262, 806, 6), V(275, 767, 20)), 2: (V(245, 801, -4), V(247, 733, -2)), 3: (V(232, 800, -5), V(233, 736, -3)),
          4: (V(220, 798, -6), V(220, 741, -4)), 5: (V(209, 796, -6), V(206, 743, -3))}
    for i, (b, h) in MC.items():
        put("mc%d" % i, "base", b)
        put("mc%d" % i, "head", h)
        REF["mc%d" % i] = (b + h) / 2.0
    jto("trapezium", "mc1_facet", "mc1", "base", 2.0, "synovial")
    put("mc2", "base_lateral", MC[2][0] + V(5, 1, 1))
    jto("trapezium", "mc2_facet", "mc2", "base_lateral", 2.0, "synovial")
    jto("trapezoid", "mc2_facet", "mc2", "base", 2.0, "synovial")
    jto("capitate", "mc3_facet", "mc3", "base", 2.0, "synovial")
    jto("hamate", "mc4_facet", "mc4", "base", 2.0, "synovial")
    jto("hamate", "mc5_facet", "mc5", "base", 2.0, "synovial")
    for i in (2, 3, 4):
        a, b = MC[i][0], MC[i + 1][0]
        jat("mc%d" % i, "mc%d" % (i + 1), "synovial", (a + b) / 2.0 + V(0, -6, 0), b - a, 1.5)
    # phalanges (Gray pp. 230-231, Fig. 221): three in each finger, two in the thumb; lengths after the textbook
    # proportions of the rows (first row longest, third shortest; the middle finger the longest)
    L = {1: [31, 23], 2: [40, 24, 17], 3: [43, 27, 19], 4: [41, 26, 18], 5: [33, 19, 16]}
    for i, lens in L.items():
        b, h = MC[i]
        d = unit(h - b)
        names = ["hand_pp%d" % i] + (["hand_dp1"] if i == 1 else ["hand_mp%d" % i, "hand_dp%d" % i])
        prev, prevp = "mc%d" % i, "head"
        q = h
        for n, ln in zip(names, lens):
            base = put(n, "base", q + d * 2.0)
            joint(prev, prevp, n, "base", "synovial")
            q = put(n, "head" if not n.startswith("hand_dp") else "tip", base + d * ln)
            put(n, "dorsal_mid", (base + q) / 2.0 + V(0, 0, -5.0 if i > 1 else -3.0))
            prev, prevp = n, "head"


# =====================================================================================================================
# 5. The pelvis and lower limb (Gray pp. 231-275), feet together, pointing forward.
# =====================================================================================================================
def lower_limb():
    # hip bone (Gray pp. 231-238, Figs. 234-235; the pelvis pp. 238-242): the plane of the superior aperture 50 to 60
    # degrees to the horizontal (p. 241), so the symphysis lies well below and ahead of the promontory; the anterior
    # superior spines and the pubic tubercles in one coronal plane; the crest's tubercle about 5 cm behind the spine
    # (p. 234). Levels: landmarks.LEVELS iliac crest top 0.600, anterior superior iliac spine 0.555, pubic symphysis
    # 0.500 of 1750 mm.
    ac = V(88.0, 932.0, 10.0)
    put("hip_bone", "acetabulum", ac)
    put("hip_bone", "crest_top", V(128.0, 1050.0, -15.0))
    put("hip_bone", "asis", V(118.0, 971.0, 55.0))
    put("hip_bone", "iliac_tubercle", V(138.0, 1040.0, 8.0))
    put("hip_bone", "psis", V(40.0, 1002.0, -68.0))
    put("hip_bone", "symphysis_top", V(2.5, 898.0, 55.0))
    put("hip_bone", "pubic_tubercle", V(24.0, 896.0, 54.0))
    put("hip_bone", "ischial_tuberosity", V(55.0, 860.0, -15.0))
    put("hip_bone", "ischial_spine", V(45.0, 895.0, -30.0))
    jmirror("hip_bone", "symphysis_face", V(2.5, 885.0, 53.0), "disc")
    put("sacrum", "auricular_l", pt("sacrum", "top") + V(38, -23, -33))
    jto("hip_bone", "auricular", "sacrum", "auricular_l", 4.0, "synovial", toward=(1, 0, -0.2))
    # femur (Gray pp. 242-254, Figs. 244-245): head 23 mm in radius in the acetabulum; the greater trochanter about
    # 1 cm lower than the head (p. 244; landmarks.LEVELS greater trochanter 0.530); neck-shaft angle about 125 degrees
    # (p. 243); the shaft runs in to the knee
    put("femur", "head", ac)
    put("femur", "end_proximal", ac + V(0, 23.0, 0))
    d = unit(V(-0.5, 1.0, 0.2))
    put("femur", "head_articular", ac + 23.0 * d)
    put("hip_bone", "lunate_surface", ac + 26.0 * d)
    joint("hip_bone", "lunate_surface", "femur", "head_articular", "synovial")
    put("femur", "trochanter_top", V(136.0, 945.0, 0.0))
    put("femur", "lesser_trochanter", V(92.0, 880.0, -5.0))
    put("femur", "neck_middle", V(110.0, 918.0, 6.0))
    # its lower end: the condyles on the tibia's plateau; the knee joint line (landmarks.LEVELS knee joint 0.285)
    put("femur", "end_distal", V(52.0, 475.0, -15.0))
    put("femur", "medial_epicondyle", V(18.0, 505.0, -15.0))
    put("femur", "lateral_epicondyle", V(86.0, 505.0, -15.0))
    # tibia (Gray pp. 256-260, Figs. 254-255)
    put("tibia", "plateau", V(52.0, 471.0, -15.0))
    put("tibia", "end_proximal", V(52.0, 480.0, -15.0))     # the intercondyloid eminence
    for side, x in (("medial", 30.0), ("lateral", 74.0)):
        put("femur", side + "_condyle_low", V(x, 475.0, -15.0))
        put("tibia", side + "_plateau", V(x, 471.0, -15.0))
        joint("femur", side + "_condyle_low", "tibia", side + "_plateau", "synovial")
    put("tibia", "tuberosity", V(54.0, 440.0, 18.0))
    put("tibia", "end_distal", V(40.0, 79.0, -40.0))        # the middle of the inferior articular surface
    put("tibia", "medial_malleolus_tip", V(20.0, 60.0, -38.0))
    # patella (Gray pp. 255-256, Fig. 253): in front of the femur's lower end
    put("patella", "base", V(52.0, 530.0, 30.0))
    put("patella", "apex", V(52.0, 484.0, 28.0))
    put("patella", "front", V(52.0, 508.0, 42.0))
    put("femur", "patellar_surface", V(52.0, 503.0, 18.0))
    jto("patella", "articular", "femur", "patellar_surface", 3.0, "synovial", toward=(0, 0, 1))
    # fibula (Gray pp. 260-262, Figs. 256-257): lateral, its head under the tibia's lateral condyle, its malleolus
    # lower than the tibia's
    put("fibula", "end_proximal", V(82.0, 462.0, -32.0))
    put("fibula", "end_distal", V(68.0, 55.0, -48.0))
    put("tibia", "fibular_facet", V(76.0, 455.0, -28.0))
    jto("fibula", "head_facet", "tibia", "fibular_facet", 3.0, "synovial", toward=(1, -0.3, -0.6))
    put("tibia", "fibular_notch", V(58.0, 95.0, -45.0))
    jto("fibula", "notch_surface", "tibia", "fibular_notch", 3.0, "syndesmosis", toward=(1, 0, -0.3),
        note="the inferior tibiofibular union")
    # talus (Gray pp. 266-269, Figs. 268-269): its trochlea under the tibia (landmarks.LEVELS ankle joint 0.039 x
    # 1750 = 68), between the malleoli
    jto("talus", "trochlea_top", "tibia", "end_distal", 4.0, "synovial", toward=(0, -1, 0))
    put("tibia", "malleolar_facet", V(24.0, 64.0, -40.0))
    jto("talus", "medial_facet", "tibia", "malleolar_facet", 3.5, "synovial", toward=(1, 0, 0))
    put("fibula", "malleolar_facet", V(64.0, 64.0, -43.0))
    jto("talus", "lateral_facet", "fibula", "malleolar_facet", 4.0, "synovial", toward=(-1, 0, 0))
    put("talus", "head", V(36.0, 50.0, -3.0))
    put("talus", "posterior_process", V(44.0, 56.0, -64.0))
    # calcaneus (Gray pp. 262-266, Figs. 266-267): the heel; its tuberosity's medial process the lowest point, over
    # the heel pad
    put("calcaneus", "tuberosity_back", V(46.0, 38.0, -95.0))
    put("calcaneus", "lowest", V(44.0, 14.0, -78.0))
    put("calcaneus", "sustentaculum", V(28.0, 40.0, -22.0))
    put("talus", "posterior_calcaneal_facet", V(44.0, 48.0, -45.0))
    jto("calcaneus", "posterior_facet", "talus", "posterior_calcaneal_facet", 3.0, "synovial", toward=(0, -1, 0))
    put("talus", "middle_calcaneal_facet", V(32.0, 45.0, -22.0))
    jto("calcaneus", "middle_facet", "talus", "middle_calcaneal_facet", 3.0, "synovial", toward=(0, -1, 0))
    put("calcaneus", "cuboid_facet", V(60.0, 32.0, -14.0))
    # the rest of the tarsus (Gray pp. 269-272, Figs. 270-273): navicular before the talus's head, three cuneiforms
    # before it, the cuboid before the calcaneus
    REF.update({"navicular": V(34, 48, 8), "cuboid": V(62, 29, 6), "cuneiform_medial": V(24, 36, 30),
                "cuneiform_intermediate": V(37, 42, 28), "cuneiform_lateral": V(49, 39, 28)})
    jto("navicular", "talar_facet", "talus", "head", 3.0, "synovial", toward=(0, -0.2, 1))
    jto("cuboid", "calcaneal_facet", "calcaneus", "cuboid_facet", 3.0, "synovial", toward=(0, -0.2, 1))
    for b, at in (("cuneiform_medial", V(25, 42, 17.5)), ("cuneiform_intermediate", V(36, 47, 17.5)),
                  ("cuneiform_lateral", V(47, 45, 16.5))):
        jat("navicular", b, "synovial", at, (0, -0.3, 1), 3.0)
    jat("cuneiform_medial", "cuneiform_intermediate", "synovial", V(30.5, 40, 28), (1, 0, 0), 2.0)
    jat("cuneiform_intermediate", "cuneiform_lateral", "synovial", V(43, 41, 28), (1, 0, 0), 2.0)
    jat("cuneiform_lateral", "cuboid", "synovial", V(56, 36, 22), (1, -0.2, 0), 2.0)
    put("navicular", "tuberosity", V(18.0, 40.0, 8.0))
    put("cuboid", "peroneal_groove", V(70.0, 18.0, 8.0))
    # metatarsals (Gray pp. 272-274, Figs. 274-279): the first the shortest and thickest, the second the longest;
    # base and head (the end of the head)
    MT = {1: (V(24, 31, 45), V(22, 18, 105)), 2: (V(37, 40, 40), V(35, 14, 115)), 3: (V(50, 38, 40), V(47, 13, 110)),
          4: (V(63, 29, 30), V(58, 13, 103)), 5: (V(73, 24, 25), V(72, 13, 95))}
    for i, (b, h) in MT.items():
        put("mt%d" % i, "base", b)
        put("mt%d" % i, "head", h)
        REF["mt%d" % i] = (b + h) / 2.0
    put("mt5", "tuberosity", MT[5][0] + V(8, -6, -4))
    jto("cuneiform_medial", "mt1_facet", "mt1", "base", 2.5, "synovial", toward=(0, 0.3, -1))
    jto("cuneiform_intermediate", "mt2_facet", "mt2", "base", 2.5, "synovial", toward=(0, 0.3, -1))
    jto("cuneiform_lateral", "mt3_facet", "mt3", "base", 2.5, "synovial", toward=(0, 0.3, -1))
    jto("cuboid", "mt4_facet", "mt4", "base", 2.5, "synovial", toward=(0, 0.3, -1))
    jto("cuboid", "mt5_facet", "mt5", "base", 2.5, "synovial", toward=(-0.3, 0.3, -1))
    # the second metatarsal's base in its mortise between the three cuneiforms (Gray p. 273)
    jat("cuneiform_medial", "mt2", "synovial", V(31.5, 38, 39), (1, 0, 0), 2.0, "mt2_facet", "medial_cuneiform_facet")
    jat("mt2", "cuneiform_lateral", "synovial", V(42.5, 39, 38), (1, 0, 0), 2.0, "lateral_cuneiform_facet", "mt2_facet")
    jat("mt2", "mt3", "synovial", V(44, 37, 43), (1, 0, 0), 2.0)
    jat("mt3", "mt4", "synovial", V(56.5, 33, 36), (1, -0.3, -0.5), 2.0)
    jat("mt4", "mt5", "synovial", V(68.5, 26, 28), (1, -0.3, -0.4), 2.0)
    # the toes (Gray p. 275, Figs. 274-275): two phalanges in the great toe, three in the others; lengths after the
    # textbook proportions; the second toe the longest reach
    L = {1: [32, 25], 2: [28, 11, 10], 3: [25, 10, 9], 4: [23, 9, 8], 5: [21, 8, 8]}
    for i, lens in L.items():
        b, h = MT[i]
        d = unit(V(0.0, -0.18, 1.0))       # the toes point forward, falling a little to the ground
        names = ["foot_pp%d" % i] + (["foot_dp1"] if i == 1 else ["foot_mp%d" % i, "foot_dp%d" % i])
        prev, prevp, q = "mt%d" % i, "head", h
        for n, ln in zip(names, lens):
            base = put(n, "base", q + d * 2.5)
            joint(prev, prevp, n, "base", "synovial")
            q = put(n, "head" if not n.startswith("foot_dp") else "tip", base + d * ln)
            put(n, "dorsal_mid", (base + q) / 2.0 + V(0, 4.0, 0))
            prev, prevp = n, "head"


# =====================================================================================================================
# 6. Boxes: each shape's axes (a long bone's long axis first), its centre and its whole extent (Gray's size of the
#    bone, never less than the span of its points).
# =====================================================================================================================
# The long axis of each shape that has one: (from point, to point, a direction it is not parallel to).
LONG = {"humerus": ("end_proximal", "end_distal", (1, 0, 0)), "radius": ("end_proximal", "end_distal", (1, 0, 0)),
        "ulna": ("end_proximal", "end_distal", (1, 0, 0)), "femur": ("end_proximal", "end_distal", (1, 0, 0)),
        "tibia": ("end_proximal", "end_distal", (1, 0, 0)), "fibula": ("end_proximal", "end_distal", (1, 0, 0)),
        "clavicle": ("end_medial", "end_lateral", (0, 1, 0)), "scapula": ("superior_angle", "inferior_angle", (1, 0, 0.3)),
        "sternum": ("jugular_notch", "xiphoid_tip", (1, 0, 0)), "sacrum": ("top", "bottom", (1, 0, 0)),
        "coccyx": ("top", "bottom", (1, 0, 0)), "calcaneus": ("tuberosity_back", "cuboid_facet", (0, 1, 0)),
        "talus": ("posterior_process", "head", (0, 1, 0)), "patella": ("base", "apex", (1, 0, 0))}
for _i in range(1, 6):
    LONG["mc%d" % _i] = ("base", "head", (1, 0, 0))
    LONG["mt%d" % _i] = ("base", "head", (1, 0, 0))
for _n in ["hand_pp%d" % i for i in range(1, 6)] + ["hand_mp%d" % i for i in range(2, 6)] + \
        ["foot_pp%d" % i for i in range(1, 6)] + ["foot_mp%d" % i for i in range(2, 6)]:
    LONG[_n] = ("base", "head", (1, 0, 0))
for _n in ["hand_dp%d" % i for i in range(1, 6)] + ["foot_dp%d" % i for i in range(1, 6)]:
    LONG[_n] = ("base", "tip", (1, 0, 0))
for _i in range(1, 13):
    LONG["rib%d" % _i] = ("angle", "anterior_end", (0, 1, 0))

# Gray's (or the textbook's) whole size of each bone along its axes, mm. A long bone: length, breadth, depth.
# The clavicle's depth is its S-curve seen from above: Gray's Fig. 200 draws it 0.28 of the length front to back.
NOMINAL = {
    "frontal": (125, 115, 100), "parietal": (75, 115, 130), "occipital": (120, 100, 90), "temporal": (60, 75, 85),
    "sphenoid": (110, 60, 60), "ethmoid": (30, 45, 50), "malleus": (4, 9, 5), "incus": (4, 7, 7), "stapes": (3.5, 3, 3),
    "mandible": (105, 100, 100), "vomer": (6, 40, 50), "hyoid": (50, 15, 35), "maxilla": (45, 60, 60),
    "zygomatic": (25, 45, 45), "nasal": (10, 25, 15), "lacrimal": (5, 25, 12), "palatine": (20, 50, 30),
    "inferior_concha": (12, 15, 40), "sternum": (172, 50, 25), "clavicle": (150, 25, 40), "scapula": (160, 105, 60),
    "humerus": (335, 60, 50), "radius": (255, 50, 30), "ulna": (275, 40, 45), "hip_bone": (140, 200, 140),
    "femur": (485, 100, 60), "patella": (50, 45, 22), "tibia": (405, 75, 60), "fibula": (410, 25, 25),
    "calcaneus": (85, 45, 40), "talus": (60, 35, 45), "navicular": (40, 25, 20), "cuboid": (30, 25, 35),
    "cuneiform_medial": (20, 30, 25), "cuneiform_intermediate": (16, 22, 20), "cuneiform_lateral": (18, 25, 22),
    "sacrum": (105, 110, 60), "coccyx": (30, 30, 15),
    "scaphoid": (25, 15, 15), "lunate": (18, 18, 18), "triquetral": (18, 15, 13), "pisiform": (10, 12, 10),
    "trapezium": (20, 18, 18), "trapezoid": (15, 15, 15), "capitate": (20, 28, 18), "hamate": (20, 22, 20),
}
# the small long bones: length from their points; breadth and depth of the shaft's ends (textbook proportions; the
# first metacarpal and metatarsal and the great toe's phalanges the stoutest, Gray pp. 228, 272, 275)
for _i in range(1, 6):
    NOMINAL["mc%d" % _i] = (0, 16, 13) if _i == 1 else (0, 14, 12)
    NOMINAL["hand_pp%d" % _i] = (0, 15, 11) if _i == 1 else (0, 14, 10)
    NOMINAL["hand_dp%d" % _i] = (0, 12, 8) if _i == 1 else (0, 10, 7)
    NOMINAL["mt%d" % _i] = (0, 25, 22) if _i == 1 else (0, 15, 15)
    NOMINAL["foot_pp%d" % _i] = (0, 22, 15) if _i == 1 else (0, 10, 10)
    NOMINAL["foot_dp%d" % _i] = (0, 20, 12) if _i == 1 else (0, 8, 7)
    if _i > 1:
        NOMINAL["hand_mp%d" % _i] = (0, 12, 8)
        NOMINAL["foot_mp%d" % _i] = (0, 9, 8)
# a rib's shaft is about 15 mm broad and its curve bowed out of the plane of its points (Gray pp. 123-125)
for _i in range(1, 13):
    NOMINAL["rib%d" % _i] = (0, 15, 0)


def box(name):
    P = PTS[name]
    if name in LONG:
        a, b, hint = LONG[name]
        e1 = unit(P[b] - P[a])
        h = np.asarray(hint, float)
        e2 = unit(h - e1 * (h @ e1))
        R = np.vstack([e1, e2, np.cross(e1, e2)])
    else:
        R = np.eye(3)
    X = np.vstack(list(P.values()))
    q = X @ R.T
    lo, hi = q.min(axis=0), q.max(axis=0)
    c = R.T @ ((lo + hi) / 2.0)
    if SIDE[name] == "mid":
        c[0] = 0.0
    half = np.abs((X - c) @ R.T).max(axis=0) + 1.0
    nom = np.asarray(NOMINAL.get(name, (0, 0, 0)), float) / 2.0
    size = 2.0 * np.maximum(half, nom)
    return c, R, size


# =====================================================================================================================
# 7. Gray 1918 pages each shape follows.
# =====================================================================================================================
def gray_pages(name):
    G = {"frontal": [135, 136, 137, 138, 188], "parietal": [133, 134, 135, 178], "occipital": [129, 130, 131, 132, 133],
         "temporal": [138, 139, 140, 141, 142, 143, 144, 145, 146, 147], "sphenoid": [147, 148, 149, 150, 151, 152, 153],
         "ethmoid": [153, 154, 155, 156], "malleus": [1044, 1045], "incus": [1045, 1046], "stapes": [1046],
         "mandible": [172, 173, 174, 175, 176, 177], "vomer": [170, 171, 172], "hyoid": [177, 178],
         "maxilla": [157, 158, 159, 160, 161, 162, 163], "zygomatic": [164, 165, 166], "nasal": [156, 157],
         "lacrimal": [163, 164], "palatine": [166, 167, 168, 169], "inferior_concha": [169, 170],
         "c1": [99, 100, 114], "c2": [100, 101, 114], "c7": [101, 102, 114], "sacrum": [106, 107, 108, 109, 110, 111, 241],
         "coccyx": [111, 112, 113, 114], "sternum": [119, 120, 121], "clavicle": [200, 201, 202],
         "scapula": [202, 203, 204, 205, 206, 207, 208], "humerus": [209, 210, 211, 212, 213],
         "ulna": [214, 215, 216, 217, 218, 219], "radius": [219, 220, 221], "hip_bone": [231, 232, 233, 234, 235, 236, 237, 238, 239, 241],
         "femur": [242, 243, 244, 245, 246, 247, 248], "patella": [255, 256], "tibia": [256, 257, 258, 259, 260],
         "fibula": [260, 261, 262], "calcaneus": [262, 263, 264, 265, 266], "talus": [266, 267, 268, 269],
         "cuboid": [269, 270], "navicular": [270], "cuneiform_medial": [270, 271], "cuneiform_intermediate": [271],
         "cuneiform_lateral": [271, 272]}
    if name in G:
        return G[name]
    if name in ("c3", "c4", "c5", "c6"):
        return [97, 98, 99, 114]
    if name in THOR:
        return [102, 103, 104, 114]
    if name in LUMB:
        return [104, 105, 106, 114]
    if name.startswith("rib"):
        return [123, 124, 125, 126, 127]
    if name in ("scaphoid", "lunate", "triquetral", "pisiform", "trapezium", "trapezoid", "capitate", "hamate"):
        return [221, 222, 223, 224, 225, 226, 227]
    if name.startswith("mc"):
        return [227, 228, 229]
    if name.startswith("hand_"):
        return [230, 231]
    if name.startswith("mt"):
        return [272, 273, 274]
    if name.startswith("foot_"):
        return [275]
    raise SystemExit("no Gray pages for %s" % name)


# =====================================================================================================================
SIDE = {}


def build():
    head_points()
    column()
    thorax()
    upper_limb()
    lower_limb()
    table = json.load(open(os.path.join(HERE, "bones.json")))
    names = [s["shape"] for s in table["shapes"]]
    for s in table["shapes"]:
        SIDE[s["shape"]] = "left" if s["paired"] else "mid"
    if set(names) != set(PTS):
        raise SystemExit("shapes differ from bones.json: missing %s, extra %s"
                         % (sorted(set(names) - set(PTS)), sorted(set(PTS) - set(names))))
    # round every point to 0.01 mm first, so the gaps below are those of the written points
    for s in PTS:
        for k in PTS[s]:
            PTS[s][k] = np.round(PTS[s][k], 2) + 0.0
    shapes = {}
    for n in names:
        c, R, size = box(n)
        shapes[n] = {"side": SIDE[n], "centre": [round(float(v), 3) + 0.0 for v in c],
                     "axes": [[float(v) + 0.0 for v in row] for row in R],
                     "size_mm": [math.ceil(float(v) * 10.0) / 10.0 for v in size],
                     "points": {k: [float(v) for v in p] for k, p in PTS[n].items()},
                     "gray": gray_pages(n)}
    joints = []
    for a, pa, b, pb, kind, note in JOINTS:
        mirror = b.endswith("@")
        q = PTS[b[:-1] if mirror else b][pb] * (V(-1, 1, 1) if mirror else 1.0)
        g = round(float(np.linalg.norm(PTS[a][pa] - q)), 2)
        lo, hi = KINDS[kind]
        if not lo <= g <= hi:
            raise SystemExit("joint %s %s - %s %s: a %s gap of %.2f mm is outside %s" % (a, pa, b, pb, kind, g, KINDS[kind]))
        j = {"a": a, "pa": pa, "b": b, "pb": pb, "gap_mm": g, "kind": kind}
        if note:
            j["note"] = note
        joints.append(j)
    return {"frame": "mm; x the body's left, y up from the soles, z forward; midline x = 0; porion midpoint (0, 1629, 0)",
            "stature_mm": STATURE, "shapes": shapes, "joints": joints,
            "note": "Anatomical position, one 1750 mm man; a paired shape is the left bone, the right its mirror image "
                    "(x to -x). Sources: Gray's Anatomy (1918) by page and figure, landmarks.py, textbook proportions."}


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", default=os.path.join(HERE, "armature.json"))
    args = ap.parse_args()
    arm = build()
    with open(args.out, "w") as f:
        json.dump(arm, f, indent=1)
        f.write("\n")


if __name__ == "__main__":
    main()
