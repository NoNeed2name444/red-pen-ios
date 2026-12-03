"""Builds the source ledger (avg_ledger.json) of the all-sources average from committed files alone.

Usage: python3 dev/avg_ledger_build.py <output path>

It reads the licence verdicts in dev/consensus/inventory/<region>/*.verify.json, skeleton/bones.json (the shape
ids) and the Gray plate traces in traces/ (their key names only). It writes the one output file named on the
command line and nothing else. The Gray 1918 scan is a reference row: its checksum and size are written here as
values, so nothing reads or fetches the scan.

The decisions (class, shapes, donor, merges, status overrides) are the rulings of the consensus documents, written
in the tables below; licence, evidence and credit are read from the verdicts.
"""
import glob
import json
import os
import re
import sys

import numpy as np

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INV = REPO + "/dev/consensus/inventory"
READ = "2026-12-02"
BONES = json.load(open(REPO + "/skeleton/bones.json"))
ALL120 = [s["shape"] for s in BONES["shapes"]]

# ----------------------------------------------------------------------------------- verdicts, by id and region
VER = {}
for reg in ("foot", "head", "whole", "hand", "spine", "ossicles"):
    for f in sorted(glob.glob(INV + "/" + reg + "/*.verify.json")):
        for v in json.load(open(f))["verdicts"]:
            VER.setdefault(v["id"], []).append(dict(v, _reg=reg, _file=os.path.basename(f)))

# ----------------------------------------------------------------------------------- shape macros (bones.json ids)
SK = ["frontal", "occipital", "sphenoid", "ethmoid", "parietal", "temporal", "maxilla", "zygomatic", "nasal",
      "lacrimal", "palatine", "inferior_concha", "vomer"]
MAND = ["mandible"]
CERV = ["c%d" % i for i in range(1, 8)]
THOR = ["t%d" % i for i in range(1, 13)]
LUMB = ["l%d" % i for i in range(1, 6)]
RIBS = ["rib%d" % i for i in range(1, 13)]
TS3 = CERV + THOR + LUMB + ["sacrum"] + RIBS + ["sternum", "clavicle", "scapula", "humerus", "femur", "hip_bone"]
TARSI = ["calcaneus", "talus", "navicular", "cuboid", "cuneiform_medial", "cuneiform_intermediate", "cuneiform_lateral"]
MT = ["mt%d" % i for i in range(1, 6)]
FOOTP = ["foot_pp%d" % i for i in range(1, 6)] + ["foot_mp%d" % i for i in range(2, 6)] + ["foot_dp%d" % i for i in range(1, 6)]
FOOT = TARSI + MT + FOOTP
LEG = ["hip_bone", "femur", "patella", "tibia", "fibula"]
CARP = ["scaphoid", "lunate", "triquetral", "pisiform", "trapezium", "trapezoid", "capitate", "hamate"]
HANDP = ["hand_pp%d" % i for i in range(1, 6)] + ["hand_mp%d" % i for i in range(2, 6)] + ["hand_dp%d" % i for i in range(1, 6)]
HAND = CARP + ["mc%d" % i for i in range(1, 6)] + HANDP
ARM = ["clavicle", "scapula", "humerus", "radius", "ulna"]

# ----------------------------------------------------------------------------------- licence reading
LIC_URL = {
    "PD": "https://creativecommons.org/publicdomain/mark/1.0/",
    "CC0-1.0": "https://creativecommons.org/publicdomain/zero/1.0/",
    "CC-BY-3.0": "https://creativecommons.org/licenses/by/3.0/",
    "CC-BY-4.0": "https://creativecommons.org/licenses/by/4.0/",
    "US-Gov-PD": "https://www.usa.gov/government-copyright",
    "MIT": "https://opensource.org/license/mit",
}


def read_licence(text):
    """Map a verdict's licence sentence to the allow-set of 13.2, or to the refused name it names."""
    if not text or text.startswith("could not read"):
        return None
    m = re.search(r"CC[ -]BY(-NC-SA|-NC-ND|-NC|-SA|-ND)\b", text)
    named = re.search(r"Creative Commons Attribution (\d\.\d)", text)
    if named and not m:
        return "CC-BY-" + named.group(1)
    first_bare = re.search(r"CC[ -]BY[ -](\d\.\d)", text)
    if m and (first_bare is None or m.start() < first_bare.start()):
        return "CC-BY-" + m.group(1)[1:] + "-" + (first_bare.group(1) if first_bare else "4.0")
    if first_bare and first_bare.group(1) in ("3.0", "4.0"):
        return "CC-BY-" + first_bare.group(1)
    if re.search(r"\bCC0|cc-zero|CC0 1\.0", text):
        return "CC0-1.0"
    # a negated mention ("no 'public domain' ... was found") is not a licence: the lookbehinds skip it
    if re.search(r"Public Domain Mark|publicdomain/mark|\bpdm\b|NOT_IN_COPYRIGHT|PD-scan|PD-old|PD-US|(?<!no ')(?<!no )[Pp]ublic [Dd]omain|\bPD\b", text):
        if "U.S. government" in text or "NLM" in text:
            return "US-Gov-PD"
        return "PD"
    if re.search(r"\bMIT\b|mit-license", text):
        return "MIT"
    return None


# ----------------------------------------------------------------------------------- foot rows: reuse the earlier table
def foot_table():
    """The foot table: one ROWS list of the source rows the earlier table wrote, with the decisions as
    written there (cuneiform, metatarsal and phalanx names are mapped to the bones.json ids in foot_rows).
    It reads the foot licence verdicts and the committed Gray plate traces, nothing else."""
    INV = REPO + "/dev/consensus/inventory/foot"
    READ = "2026-12-02"
    SCAN_SHA = "845fc365d23451d9f8c5a676035855e11948efcdfb1c5acd5744396ffcf3254c"
    SCAN_BYTES = 139273607

    V = {}
    for f in sorted(glob.glob(INV + "/*.verify.json")):
        for v in json.load(open(f))["verdicts"]:
            V.setdefault(v["id"], []).append(dict(v, _file=os.path.basename(f)))

    TARS = ["calcaneus", "talus", "navicular", "cuboid", "first", "second", "third"]
    MT = ["metatarsal_%d" % i for i in range(1, 6)]
    LICN = {"PD": "PD", "CC0": "CC0-1.0", "BY4": "CC-BY-4.0", "MIT": "MIT", "GOV": "US-Gov-PD"}
    GRAY_SCAN = "gray1918-scan"
    AT = "https://archive.org/download/anatomyofhumanbo1918gray/anatomyofhumanbo1918gray.pdf"


    def trace_keys(fname, fig):
        z = np.load(REPO + "/traces/" + fname, allow_pickle=False)
        return sorted(k for k in z.files if k == fig or k.startswith(fig + "_"))


    ROWS = []


    def add(id, cls, bones, donor, donors, status, fetch, licence, upstream, modality, merged=(), reason="", title="",
            creators="", url="", sex=None, age=None, sides=None, posture=None, res=None, units=None, view=None,
            gives="", derived=None, member=None, trace=None, figure=None, page=None, licence_key=None, others=None):
        ROWS.append(dict(id=id, cls=cls, bones=list(bones), donor=donor, donors=donors, status=status, fetch=fetch,
                         licence=LICN[licence], upstream=upstream, modality=modality, merged=list(merged), reason=reason,
                         title=title, creators=creators, url=url, sex=sex, age=age, sides=sides, posture=posture, res=res,
                         units=units, view=view, gives=gives, derived=derived, member=member, trace=trace, figure=figure,
                         page=page))


    def ups(status, *ids):
        return {"status": status, "ids": list(ids)}


    NONE = ups("none")
    UNCLEAR = ups("unclear")
    PROBE = "probe"
    HELD = "held"
    REF = "refused"
    ADM = "admitted"
    LOGIN = "no anonymous fetch"
    ALLFOOT = TARS + MT + ["phalanges"]
    GRAY = ups("stated", GRAY_SCAN)
    GRAYQ = ups("stated", GRAY_SCAN, "Quain's Anatomy (the plate is credited '(Quain.)' in Gray)")

    # ----------------------------------------------------------------------------------------------------------- Gray plates
    # (id, figure, bones, file for trace or None, pdf page 1-based or None, view, sides, title words, upstream)
    GRAYROWS = [
        ("gray1918-fig264-267-calcaneus", 264, ["calcaneus"], "calcaneus_plates.npz", 262, "superior", ["left"], "left calcaneus, superior surface", GRAY),
        ("gray1918-fig270-273-talus", 270, ["talus"], "talus_plates.npz", 267, "superior", None, "talus from above", GRAY),
        ("gray1918-fig274-275-cuboid", 274, ["cuboid"], "cuboid_plates.npz", 269, "antero-medial", ["left"], "left cuboid, antero-medial view", GRAY),
        ("gray1918-fig276-277-navicular", 276, ["navicular"], "navicular_plates.npz", None, "antero-lateral", ["left"], "left navicular, antero-lateral view", GRAY),
        ("gray1918-fig278-283-cuneiforms", 278, ["first"], "cuneiform_plates.npz", 270, "antero-medial", ["left"], "left first cuneiform, antero-medial view", GRAY),
        ("gray1918-fig284-288-metatarsals", 284, ["metatarsal_1"], None, 273, "left first metatarsal", ["left"], "first metatarsal (left)", GRAY),
        ("gray1918-fig268-269-foot-articulated", 268, ALLFOOT, "tarsus_outlines.npz", 264, "dorsal", ["right"], "bones of the right foot, dorsal surface", GRAY),
        ("gray1918-fig290-291-foot-skeleton", 290, ALLFOOT, "tarsus_outlines.npz", 276, "medial", None, "skeleton of foot, medial aspect", GRAY),
        ("gray1918-fig258-259-leg-bones", 258, ["tibia_distal", "fibula_distal"], None, None, "anterior", ["right"], "bones of the right leg, anterior surface", GRAY),
        ("gray1918-fig262-fibula-lower", 262, ["fibula_distal"], None, 261, "medial", ["right"], "lower extremity of right fibula, medial aspect", GRAY),
        ("gray1918-fig259", 259, ["tibia_distal", "fibula_distal"], None, None, "posterior", ["right"], "bones of the right leg, posterior view", GRAY),
        ("gray1918-fig261", 261, ["tibia_distal", "fibula_distal"], None, 259, "anterior", None, "tibia and fibula, anterior view", GRAY),
        ("gray1918-fig279", 279, ["first"], "cuneiform_plates.npz", 270, "postero-lateral", None, "medial cuneiform, postero-lateral view", GRAY),
        ("gray1918-fig280", 280, ["second"], "cuneiform_plates.npz", 271, "antero-medial", None, "intermediate cuneiform, antero-medial view", GRAY),
        ("gray1918-fig281", 281, ["second"], "cuneiform_plates.npz", 271, "postero-lateral", None, "intermediate cuneiform, postero-lateral view", GRAY),
        ("gray1918-fig282", 282, ["third"], "cuneiform_plates.npz", None, "postero-medial", None, "lateral cuneiform, postero-medial view", GRAY),
        ("gray1918-fig283", 283, ["third"], "cuneiform_plates.npz", 272, "antero-lateral", None, "lateral cuneiform, antero-lateral view", GRAY),
        ("gray1918-fig285", 285, ["metatarsal_2"], None, None, "left second metatarsal", ["left"], "second metatarsal (left)", GRAY),
        ("gray1918-fig286", 286, ["metatarsal_3"], None, 273, "left third metatarsal", ["left"], "third metatarsal (left)", GRAY),
        ("gray1918-fig287", 287, ["metatarsal_4"], None, 273, "left fourth metatarsal", ["left"], "fourth metatarsal (left)", GRAY),
        ("gray1918-fig288", 288, ["metatarsal_5"], None, 274, "left fifth metatarsal", ["left"], "fifth metatarsal (left)", GRAY),
        ("gray1918-fig354", 354, ["talus", "calcaneus", "navicular", "first", "metatarsal_1", "tibia_distal"], None, 349, "medial, articulated ankle and foot with ligaments", None, "ankle and foot, medial view with ligaments", GRAYQ),
        ("gray1918-fig355", 355, ["talus", "calcaneus", "cuboid"] + MT + ["fibula_distal"], None, 350, "lateral, articulated ankle and foot with ligaments", None, "ankle and foot, lateral view with ligaments", GRAYQ),
        ("gray1918-fig356", 356, ["talus", "calcaneus", "tibia_distal", "fibula_distal"], None, 351, "lateral, ankle joint with distended capsule", None, "ankle joint, lateral view with distended capsule", GRAY),
        ("gray1918-fig357", 357, ["talus", "calcaneus", "tibia_distal", "fibula_distal"], None, None, "coronal section through the ankle", None, "coronal section through the ankle", GRAY),
        ("gray1918-fig358", 358, TARS + MT, None, 355, "plantar, articulated tarsus and metatarsals with ligaments", None, "plantar view of the tarsus and metatarsals with ligaments", GRAYQ),
        ("gray1918-fig359", 359, ["calcaneus", "navicular"], None, 356, "superior, talus removed", None, "calcaneus and navicular from above (talus removed)", GRAY),
        ("gray1918-fig360", 360, ["navicular", "first", "second", "third", "cuboid"] + MT, None, 357, "oblique section", None, "oblique section through the tarsus and metatarsal bases", GRAY),
    ]
    UPLOAD = {261: "3/37", 283: "2/22", 285: "d/d0", 286: "6/60", 287: "e/ed", 288: "4/4f", 354: "4/46", 355: "8/8e",
              357: "3/3d"}

    # the scan itself (reference row)
    ROWS.append(dict(id=GRAY_SCAN, kind="reference", cls="gray", bones=[], donor="gray1918:book", donors=None, status=ADM,
                     fetch={"kind": "reference", "address": AT, "note": "credited and checked against the traces; never fetched by a build"},
                     licence="PD", upstream=NONE, modality="drawing", merged=[], reason="reference only: the plates' traces are committed, so no build fetches the scan; the archive item's own metadata states no licence (the checker's reading of the text row), so the public-domain status rests on the 1918 US publication as read on each plate's Commons page ({{PD-scan|PD-old-100-1923}}); sha256 and size are those of the local copy the traces were made from",
                     title="Anatomy of the Human Body, H. Gray, 20th ed. (W. H. Lewis, ed.), Lea & Febiger, Philadelphia, 1918 (scan, Internet Archive item anatomyofhumanbo1918gray)",
                     creators="Henry Gray; Warren Harmon Lewis (editor); drawings H. V. Carter and others",
                     url="https://archive.org/details/anatomyofhumanbo1918gray", sex=None, age=None, sides=None, posture=None,
                     res=None, units=None, view=None, gives="the book the plate rows derive from; no shape of its own", derived=None, member=None,
                     trace=None, figure=None, page=None, sha=SCAN_SHA, bytes=SCAN_BYTES))

    for (id, fig, bones, tfile, page, view, sides, words, up) in GRAYROWS:
        key = "Gray%d" % fig
        if tfile:
            keys = trace_keys(tfile, key)
            assert keys, (id, tfile)
            fetch = {"kind": "trace", "file": "traces/" + tfile, "key": key}
            trace = {"file": "traces/" + tfile, "keys": keys}
            status = ADM
            reason = "committed trace of this plate (" + tfile + ", key " + key + "); no file is fetched"
        else:
            if fig in UPLOAD:
                addr = "https://upload.wikimedia.org/wikipedia/commons/%s/Gray%d.png" % (UPLOAD[fig], fig)
            else:
                addr = "https://commons.wikimedia.org/wiki/Special:FilePath/Gray%d.png" % fig
            fetch = {"kind": "url", "address": addr}
            trace = None
            status = PROBE
            reason = "checker-admitted; file not yet fetched and hashed on a runner; no committed trace"
        add(id, "gray", bones, "gray1918:fig%d" % fig, 1, status, fetch, "PD", up, "drawing", reason=reason,
            title="Gray 1918, Fig. %d: %s" % (fig, words), creators="Henry Gray; drawing H. V. Carter (Fig. %d)" % fig,
            url="https://commons.wikimedia.org/wiki/File:Gray%d.png" % fig, sides=sides, units=False, view=view,
            gives="outline of %s in one 2D view, no physical scale" % words, derived=GRAY_SCAN, trace=trace,
            figure=str(fig), page=page)

    # refused Gray text row
    add("gray1918-text-measures", "gray", [], "gray1918:text", None, REF, {"kind": "url", "address": "https://archive.org/download/anatomyofhumanbo1918gray/anatomyofhumanbo1918gray_djvu.txt"},
        "PD", UNCLEAR, "drawing", title="Gray 1918, OCR text of the foot-bone chapters", creators="Henry Gray; Warren Harmon Lewis",
        url="https://archive.org/details/anatomyofhumanbo1918gray", gives="verbal description only; no geometry", derived=GRAY_SCAN)

    # ------------------------------------------------------------------------------------------------------------------ CT
    add("ssm-tarsal-spharm-pmc5282805", "ct", ["calcaneus", "cuboid", "navicular", "talus"], "melinska2016:30men", 30, PROBE,
        {"kind": "url", "address": "https://static-content.springer.com/esm/art%3A10.1186%2Fs13047-016-0178-x/MediaObjects/13047_2016_178_MOESM1_ESM.xls", "format": "xls", "size_stated": 130048},
        "CC0", ups("stated", "retrospective hospital CT, Wroclaw Medical University (not redistributed; only the coefficients are released)"), "ct",
        title="Spherical-harmonic coefficients of calcaneus, cuboid, navicular and talus, 30 men (Additional file 1)",
        creators="Melinska AU, Romaszkiewicz P, Wagel J, et al.", url="https://pmc.ncbi.nlm.nih.gov/articles/PMC5282805/",
        sex="m", sides=["left", "right"], gives="four tarsal bones as spherical-harmonic surfaces; size kept per the paper but units and alignment not verified")
    add("zenodo-talocrural-ssm-4274217", "ct", ["talus", "tibia_distal", "fibula_distal"], "lenz-talocrural-ssm:cohort", None, PROBE,
        {"kind": "zip", "record": "https://zenodo.org/api/records/4274217", "file": "Lenz-Lab/TalocruralShapeModeling-v1.0.zip", "size_stated": 311557474, "members": "the .ply surfaces only; never read or store the sample DICOM's header fields"},
        "CC0", NONE, "ct", title="Talocrural shape modeling: tibia, fibula and talus surfaces from weight-bearing CT",
        creators="Lenz AL, Krahenbuhl N, Peterson AC, Lisonbee RJ, Hintermann B, Saltzman CL, Barg A, Anderson AE", url="https://zenodo.org/records/4274217",
        posture="weight-bearing", gives="talus, tibia and fibula surfaces of a cohort (27 asymptomatic not verified), physical scale; tibia and fibula may be cropped near the ankle")
    add("dryad-arch-recoil-866t1g1vt", "ct", ["tibia_distal", "talus", "calcaneus", "navicular", "first", "metatarsal_1", "phalanges"], "dryad-866t1g1vt:7subjects", 7, PROBE,
        {"kind": "url", "address": "https://datadryad.org/api/v2/files/2235063/download", "format": "mat", "size_stated": 7897832, "note": "answered 403 to the checker; /downloads/file_stream/2235063 also 403; the probe tries another way"},
        "CC0", ups("stated", "doi:10.5281/zenodo.7819645 (the MATLAB code, MIT)"), "ct", title="Arch recoil data: CT bone meshes of 7 adults (arch_recoil_data.mat)",
        creators="Welte L, Holowka N, Kelly L, Arndt A, Rainbow M", url="https://datadryad.org/dataset/doi:10.5061/dryad.866t1g1vt",
        gives="tibia, talus, calcaneus, navicular, medial cuneiform, first metatarsal and hallux proximal phalanx for 7 adults, physical scale; no cuboid, other cuneiforms, lesser metatarsals or fibula; the same lab as the Borealis foot: check the subjects are not the same person")
    add("borealis-autoscoper-js7703", "ct", ["calcaneus", "talus", "tibia_distal"], "borealis-js7703:SOL001A", 1, PROBE,
        {"kind": "zip_member", "record": "https://borealisdata.ca/api/datasets/:persistentId/?persistentId=doi:10.5683/SP3/JS7703", "file": "AutoscoperTrainingPackages - Data.zip", "size_stated": 698869762, "members": "Foot/Data/SOL001A/Models/IV/*.iv", "note": "ranged GET works; HEAD on the signed redirect gives 403"},
        "BY4", ups("stated", "Welte et al., JoVE 2022 (cited by the methods as the origin of the data)"), "ct",
        title="Autoscoper tutorial for foot, knee and shoulder tracking: foot SOL001A models", creators="Rainbow MJ, Welte L, Lee E, Brandes N, Mihic A",
        url="https://borealisdata.ca/dataset.xhtml?persistentId=doi:10.5683/SP3/JS7703", units=True,
        gives="one adult foot: calcaneus, talus and tibia CT surfaces in physical units; may be one of the Dryad seven (count once)")
    add("ct-totalseg-v3", "ct", [], "totalseg3:archive", None, REF, {"kind": "zip", "address": "https://zenodo.org/records/22688904"},
        "BY4", UNCLEAR, "ct", title="TotalSegmentator dataset v3.0.0", creators="Wasserthal J., University Hospital Basel",
        url="https://zenodo.org/records/22688904", gives="no foot labels at all")
    add("ct-vhp-male", "ct", [], "vhp:male", 1, ADM,
        {"kind": "collection", "address": "https://data.lhncbc.nlm.nih.gov/public/Visible-Human/Male-Images/radiological/normalCT/", "members": "522 GE-format slices c_vm1012 to c_vm2893 (each slice hashed when fetched)"},
        "GOV", NONE, "ct", title="Visible Human Project, male normal CT", creators="U.S. National Library of Medicine (made under contract by the University of Colorado Health Sciences Center and NCAR)",
        url="https://data.lhncbc.nlm.nih.gov/public/Visible-Human/Male-Images/radiological/normalCT/", sex="m",
        reason="admitted by ruling 2 of CONSENSUS-PILOT.md on this repository's standing decision (docs/sciences/sources.md ships it under the NLM Terms and Conditions of July 2019, credit 'Courtesy of the U.S. National Library of Medicine'); the licence checker refused it as custom terms and the doubt is with the owner: the terms are custom (download implies acceptance, a fixed credit phrase, a currency or disclaimer duty on redistribution), the work was made by contractors, and 'public domain' sits only in descriptive text; not needed for the foot pilot",
        gives="whole-body CT of one cadaver; foot coverage not checked and the bones would need our own segmentation, so no foot structure is claimed", units=True)
    add("ct-vhp-female", "ct", [], "vhp:female", 1, ADM,
        {"kind": "collection", "address": "https://data.lhncbc.nlm.nih.gov/public/Visible-Human/Female-Images/radiological/normalCT/", "members": "1734 GE-format slices c_vf1001 to c_vf2734 (each slice hashed when fetched)"},
        "GOV", NONE, "ct", title="Visible Human Project, female normal CT", creators="U.S. National Library of Medicine (made under contract by the University of Colorado Health Sciences Center and NCAR)",
        url="https://data.lhncbc.nlm.nih.gov/public/Visible-Human/Female-Images/radiological/normalCT/", sex="f",
        reason="admitted by ruling 2 of CONSENSUS-PILOT.md on this repository's standing decision (NLM Terms and Conditions of July 2019, credit 'Courtesy of the U.S. National Library of Medicine'); the licence checker refused it as custom or unclear terms and the doubt is with the owner: this folder's own README still refers to a 'written license agreement' whose terms are not published there, the work was contractor-made, and the README has copy errors ('normal CT male images', 'c_vm' names); not needed for the foot pilot",
        gives="whole-body CT of one cadaver; foot coverage not checked and the bones would need our own segmentation, so no foot structure is claimed", units=True)
    add("zenodo-tmt-microct-7555974", "ct", ["first", "second", "metatarsal_1", "metatarsal_2"], "requist-lenz-tmt:12specimens", 12, REF,
        {"kind": "record_files", "record": "https://zenodo.org/api/records/7555974", "note": "42 .mxp files"}, "BY4", NONE, "ct",
        title="Micro-CT surface models of medial and intermediate cuneiforms and first and second metatarsals, 12 specimens", creators="Requist M, Lenz A",
        url="https://zenodo.org/records/7555974", gives="nothing as delivered: Materialise project files only")
    add("ct-jain-foot-skeleton-paper", "ct", [], "jain-foot-paper:1volunteer", 1, REF, {"kind": "url", "address": "https://zenodo.org/records/1309247"}, "BY4",
        UNCLEAR, "ct", title="Foot skeleton CT segmentation (paper only)", creators="Jain", url="https://zenodo.org/records/1309247",
        gives="nothing: a PDF with pictures")
    add("simtk-ankle-foot-opensim-iitd", "ct", [], "simtk-2506:1subject", 1, HELD, {"kind": "login", "address": "https://simtk.org/frs/?group_id=2506", "note": "download_confirm.php redirects to /account/login.php"},
        "MIT", NONE, "ct", title="Ankle-foot OpenSim model (bone and cartilage models segmented from CT)", creators="Kalyanasundaram D, Sikidar A, Indian Institute of Technology, Delhi",
        url="https://simtk.org/projects/ankle-foot-model", reason=LOGIN + ": the download needs an account; the admission is conditional on the downloader confirming that bone geometry files are present and carry no separate notice (the package could not be opened, so which bones it holds is unverified); held for a reading",
        gives="probably bone geometry of one ankle-foot complex; bones unverified")

    # ----------------------------------------------------------------------------------------------------------------- mesh
    add("ct-franciosa-cad-foot", "mesh", ["tibia_distal", "fibula_distal", "talus", "calcaneus", "cuboid", "navicular", "first", "second", "third"] + MT,
        "franciosa-cad-foot:29m", 1, PROBE,
        {"kind": "zip_member", "record": "https://zenodo.org/records/5192130", "file": "Human foot model.zip", "size_stated": 166672066, "members": "STEP/foot+footwear+ground.STEP (76.8 MB) or SAT; bones to be separated from footwear, ground and skin"},
        "BY4", ups("stated", "the author's own CT scan of a 29-year-old male volunteer (Toshiba Aquilion 4, 345 slices), per the record description"), "cad",
        merged=["zenodo-5192130-cad-foot"], title="Parametric 3D CAD model of human foot", creators="Pasquale Franciosa; Stanislao Gerbino",
        url="https://zenodo.org/records/5192130", sex="m", age=29,
        gives="one foot's bones as CAD solids (smoothed or idealised): tibia and fibula ends, talus, calcaneus, cuboid, navicular, three cuneiforms, five metatarsals; toe phalanges are fused per toe so give no per-phalanx shape; units presumed mm, not checked")
    NIHNOTE = "upstream unclear: the CT scan the surfaces were segmented from is not stated (only 'Modality: Computed Tomography', MySegmenter.com), and 13.2 held this source for that reading; merge-probe will not admit it until the supervisor rules"
    add("nih3d-3dpx-016821-foot-bones", "mesh", ["calcaneus", "navicular", "cuboid", "first", "second", "third"] + MT + ["phalanges"], "nih3d-mysegmenter:series", 1, PROBE,
        {"kind": "nih3d", "entry_api": "https://3d.nih.gov/api/entries/3DPX-016821", "files_base": "https://3d.nih.gov/api/submissions/44101/files/input/", "note": "published version 3; the per-bone STL file ids are listed by the entry API; the claimed /entries/download/16821/2 is an HTML page"},
        "BY4", UNCLEAR, "unstated", title="Foot Bones_Human Skeleton (NIH 3D 3DPX-016821)", creators="MySegmenter.com", url="https://3d.nih.gov/entries/3DPX-016821",
        reason="checker-admitted; file not yet fetched and hashed on a runner; " + NIHNOTE, units=True,
        gives="left and right calcaneus, navicular, cuboid, cuneiforms, metatarsals 1-5 and phalanges as CT-segmented meshes in mm (calcaneus extent 49x70x45 mm); no separate talus file; one individual; lumpy segmentation")
    add("nih3d-3dpx-016824-016827-tibia-fibula", "mesh", ["tibia_distal", "fibula_distal"], "nih3d-mysegmenter:series", 1, PROBE,
        {"kind": "nih3d", "entry_api": "https://3d.nih.gov/api/entries/3DPX-016824", "files_base": "https://3d.nih.gov/api/submissions/44104/files/input/", "file_example": "https://3d.nih.gov/api/submissions/44104/files/input/2142207", "note": "also entries 3DPX-016825, 016826, 016827; do not fetch the 109 MB 'Lower Extremity' CT zip"},
        "BY4", UNCLEAR, "unstated", title="Tibia and fibula, right and left, Human Skeleton (NIH 3D 3DPX-016824 to 016827)", creators="MySegmenter.com",
        url="https://3d.nih.gov/entries/3DPX-016824", reason="checker-admitted; file not yet fetched and hashed on a runner; " + NIHNOTE, units=True,
        gives="whole right and left tibia and fibula meshes in mm, same subject series as 3DPX-016821; only the distal ends matter")
    add("nih3d-3dpx-009391-talus", "mesh", ["talus"], "nih3d-009391:gore-swai", 1, PROBE,
        {"kind": "url", "address": "https://3d.nih.gov/api/submissions/33536/files/input/1030446", "size_stated": 192484, "note": "talus.stl; the texture talus.jpg is not needed"},
        "PD", NONE, "surface_scan", title="Talus (NIH 3D 3DPX-009391)", creators="Dr. Sharad Gore and Dr. Santosh Swai", url="https://3d.nih.gov/entries/3DPX-009391",
        units=False, reason="checker-admitted; file not yet fetched and hashed on a runner; shape only: the scale must be normalised, not trusted (extent 45.5 x 64.9 x 59.9 with no units)",
        gives="one talus (3,848 triangles) from a photogrammetry scan of a real bone; shape only")
    add("nih3d-3dpx-008616-calcaneus", "mesh", ["calcaneus"], "nih3d-008616:unknown", 1, REF,
        {"kind": "url", "address": "https://3d.nih.gov/api/submissions/33523/files/input/1029899"}, "PD", UNCLEAR, "unstated",
        title="Calcaneus (NIH 3D 3DPX-008616)", creators="uploader-declared", url="https://3d.nih.gov/entries/3DPX-008616", gives="one coarse unprovenanced calcaneus; not usable")
    SKNOTE = "download needs a Sketchfab login (the download API answers 401)"
    add("sketchfab-uncgimaginglab-foot", "mesh", ["talus", "calcaneus", "cuboid"], "sketchfab-uncg:specimens", None, HELD,
        {"kind": "login", "address": "https://api.sketchfab.com/v3/models/bcedaf58cb6d414198e6866d305dd705", "other_models": ["36d4b4c768ec40ba9192c4d75bbbcfc6", "1346de9a1882470d954b42678b50a693", "066ad4168fe64d41a46b9c0f9b82cfab"], "mirror": "https://zenodo.org/records/10217206 (third-party Objaverse mirror of the left calcaneus only)"},
        "BY4", NONE, "surface_scan", title="UNCG Imaging Lab foot bones: left and right talus, left calcaneus, left cuboid", creators="UNCG Imaging Lab (Cory Henderson, Emma Burn, Diamond Grey, Alexandria Salisbury)",
        url="https://sketchfab.com/uncgimaginglab", reason=LOGIN + ": " + SKNOTE + "; only the left calcaneus answers anonymously, through a third-party Zenodo mirror; held until an anonymous address exists",
        gives="dry-bone laser scans (right talus is photogrammetry, scale unverified)")
    add("sketchfab-usf-idex-access3d-foot", "mesh", ["talus", "calcaneus", "navicular", "cuboid", "first", "second", "third", "metatarsal_1", "metatarsal_2", "metatarsal_4", "metatarsal_5"],
        "sketchfab-usf:specimens", None, HELD, {"kind": "login", "address": "https://api.sketchfab.com/v3/models?user=usf-idex-access3d"}, "BY4", ups("stated", "Haáz Rezső Múzeum (scanned with permission)"), "surface_scan",
        title="USF IDEx Access 3D Lab foot bones (58 items confirmed)", creators="USF IDEx Access 3D Lab, University of South Florida", url="https://sketchfab.com/usf-idex-access3d",
        reason=LOGIN + ": " + SKNOTE + "; held until an anonymous address exists",
        gives="FaroArm scans of many archaeological foot bones (14 metatarsal, 10 cuboid, 10 cuneiform, 10 calcaneus, 8 talus, 6 navicular); scale probably mm but unverified")
    add("sketchfab-andreas-kontny-varna", "mesh", ["talus", "calcaneus", "navicular", "cuboid", "first", "second", "third", "tibia_distal", "fibula_distal"], "sketchfab-kontny:varna", None, HELD,
        {"kind": "login", "address": "https://api.sketchfab.com/v3/models/fde243c2c6cf430f9b3cff8521f63d1b"}, "BY4", NONE, "surface_scan",
        title="Varna 3D-scan collection of human bones: foot bones, tibia and fibula", creators="Andreas Kontny, Department of Anatomy and Cell Biology, Medical University of Varna",
        url="https://sketchfab.com/andreas.kontny", reason=LOGIN + ": " + SKNOTE + "; 'Calcaneus' and 'Calcaneus 2' are the same bone and count once; held until an anonymous address exists",
        gives="scans of teaching-collection bones; scale not stated; specimens may be from different individuals")
    add("sketchfab-ebauer4-elon", "mesh", ["calcaneus", "tibia_distal", "fibula_distal"], "sketchfab-bauer:elon", None, HELD,
        {"kind": "login", "address": "https://api.sketchfab.com/v3/models/37837866eb284845896c797715862dfb"}, "BY4", NONE, "surface_scan",
        title="Elon University Human Anatomy Lab: calcaneus, tibia, fibula", creators="Eric Bauer and students, Human Anatomy Lab, Elon University",
        url="https://sketchfab.com/ebauer4", reason=LOGIN + ": " + SKNOTE + "; the tibia and fibula carry annotation geometry; held until an anonymous address exists",
        gives="EinScan scans of a real calcaneus and a whole tibia and fibula, very dense, scale not stated")

    # ------------------------------------------------------------------------------------------------------------- radiology
    add("mri-foot-ssm-grant-zenodo-3464747", "radiology", ["talus", "calcaneus", "metatarsal_1"], "grant2019:mri-foot-ssm", None, PROBE,
        {"kind": "record_files", "record": "https://zenodo.org/api/records/3464747", "file_pattern": "https://zenodo.org/api/records/3464747/files/<name>/content", "example": "A17_R_Talus.stl", "note": "files-archive answers 403; about 125 STL files"},
        "BY4", NONE, "mri", merged=["zenodo-3464747-foot-ssm-mri"], title="Foot shape models: MRI-segmented talus, calcaneus, first metatarsal and midfoot (STL)",
        creators="Grant T, Diamond L, Pizzolato C, Killen B, Devaprakash D, Kelly L, Maharaj J, Saxby D", url="https://zenodo.org/records/3464747", sides=["left", "right"],
        gives="about 34 adults' talus, calcaneus and first metatarsal in mm (talus extents 56x45x43 and 67x49x47 mm); the midfoot is one fused piece, unusable per bone; subject groups A and M unexplained")
    add("mri-tibia-fibula-imperial-zenodo-167808", "radiology", ["tibia_distal", "fibula_distal"], "imperial-nolte2016:35volunteers", 35, PROBE,
        {"kind": "zip", "record": "https://zenodo.org/api/records/167808", "file": "tibia_3D_surface_meshes.zip", "size_stated": 101069933, "members": "70 STL, C01LTF.stl to C35RTF.stl"},
        "BY4", NONE, "mri", title="Imperial College femur and tibia surface mesh set (tibia and fibula from MRI)", creators="Tsang CK, Zhang KY, Nolte D, Kedgley AE, Bull AMJ",
        url="https://zenodo.org/records/167808", sides=["left", "right"], units=True,
        gives="whole tibia and fibula of 35 healthy adults in mm, one STL per leg (split by connected component); only the distal ends matter")
    add("mri-ankle-wolfram-zenodo-4939556", "radiology", ["talus", "calcaneus", "tibia_distal"], "wolfram2017:11adults", 11, HELD,
        {"kind": "zip", "record": "https://zenodo.org/api/records/4939556", "file": "DICOM.zip", "size_stated": 122411785},
        "CC0", ups("stated", "Dryad origin of the same data (per the record's README)"), "mri", title="Achilles tendon moment arm data: sagittal MRI of the rearfoot, 11 adults in 9 positions", creators="Wolfram S, Morse CI, Winwood KL, Hodson-Tole E, McEwan IM",
        url="https://zenodo.org/records/4939556", sides=["left"], reason="held for a reading, not for a login: raw MRI volumes need our own surfaces, so the source waits with the volumes (CONSENSUS-PILOT.md section 1)",
        gives="raw sagittal MRI (15 slices per series) of the left rearfoot, DICOM pixel spacing; coarse 3D only after segmentation")
    XNOTE = "checker-admitted; file not yet fetched and hashed on a runner (the upload host answered 429 to the checker)"
    add("xray-foot-haggstrom-commons-cc0", "radiology", ALLFOOT + ["tibia_distal", "fibula_distal"], "haggstrom:foot-31m", 1, PROBE,
        {"kind": "url", "address": "https://commons.wikimedia.org/wiki/Special:FilePath/X-ray_of_normal_right_foot_by_lateral_projection.jpg", "size_stated": 678121},
        "CC0", NONE, "xray", title="X-ray of normal right foot by lateral projection (weight-bearing)", creators="Mikael Häggström",
        url="https://commons.wikimedia.org/wiki/File:X-ray_of_normal_right_foot_by_lateral_projection.jpg", sex="m", age=31, sides=["right"], posture="weight-bearing", units=False, view="lateral",
        reason="checker-admitted; file not yet fetched and hashed on a runner; the same radiograph as one view of commons-haggstrom-foot-31m (same donor key: counted once)",
        gives="one lateral radiograph of a normal adult foot: outlines of all tarsals, metatarsals, phalanges and distal tibia and fibula in projection; no scale marker")
    add("commons-haggstrom-foot-31m", "radiology", ALLFOOT, "haggstrom:foot-31m", 1, PROBE,
        {"kind": "commons_files", "titles": ["File:X-ray_of_normal_right_foot_by_dorsoplantar_projection.jpg", "File:X-ray_of_normal_right_foot_by_lateral_projection.jpg"], "unnamed": "the oblique view's file title is not in the verdict"},
        "CC0", NONE, "xray", title="X-ray of a normal right foot: dorsoplantar, oblique and lateral views", creators="Mikael Häggström",
        url="https://commons.wikimedia.org/wiki/File:X-ray_of_normal_right_foot_by_dorsoplantar_projection.jpg", sex="m", age=31, sides=["right"], units=False,
        reason=XNOTE, gives="three radiographs of one normal adult right foot; overlapping tarsal bones in projection; magnification unknown; distal tibia and fibula only partly in the field")
    add("commons-haggstrom-ankle-24m", "radiology", ["talus", "calcaneus", "tibia_distal", "fibula_distal"], "haggstrom:ankle-24m", 1, PROBE,
        {"kind": "commons_files", "titles": ["File:X-ray_of_normal_ankle_-_frontal.jpg"], "unnamed": "the 15 degrees internal rotation, lateral and lateral oblique file titles are not in the verdict"},
        "CC0", NONE, "xray", title="X-ray of a normal ankle: frontal, 15 degrees internal rotation, lateral and lateral oblique", creators="Mikael Häggström",
        url="https://commons.wikimedia.org/wiki/File:X-ray_of_normal_ankle_-_frontal.jpg", units=False,
        reason=XNOTE, gives="four radiographs of one adult ankle (taken for pain 3 weeks after a sprain; 'no injuries are seen'); midfoot and forefoot largely absent; magnification unknown")
    add("simtk-forefootfea-petre", "radiology", [], "simtk-1645:1subject", 1, REF, {"kind": "login", "address": "https://simtk.org/frs/?group_id=1645"}, "BY4", NONE, "mri",
        title="Forefoot finite-element model (SimTK 1645)", creators="Petre MT et al.", url="https://simtk.org/projects/forefootfea", gives="no confirmed bone shape")
    add("xray-orthofrac-xr-figshare-32021085", "radiology", [], "orthofrac:mixed", None, REF, {"kind": "zip", "address": "https://api.figshare.com/v2/articles/32021085"}, "BY4", UNCLEAR, "xray",
        title="OrthoFrac-XR fracture radiographs", creators="Tabib MA, Liza SS, Bijoy MHI, Hasan MZ, Khan MRI", url="https://doi.org/10.6084/m9.figshare.32021085.v2", gives="no foot images confirmed")

    # ---------------------------------------------------------------------------------------------------------------- images
    WC = "https://api.wellcomecollection.org/catalogue/v2/"
    IM = "https://wellcomecollection.org/works/"


    def wimg(id, bones, donor, work, image, title, creators, up, modality, gives, merged=(), **kw):
        add(id, "images", bones, donor, 1, PROBE, {"kind": "wellcome_image", "image_record": WC + "images/" + image, "work_record": WC + "works/" + work + "?include=items"},
            "PD", up, modality, title=title, creators=creators, url=IM + work, units=False, merged=merged,
            reason="checker-admitted; file not yet fetched and hashed on a runner", gives=gives, **kw)


    CHES = ups("stated", "W. Cheselden, Osteographia (1733)")
    wimg("wellcome-cheselden-foot-wc", ALLFOOT, "cheselden-osteographia:1733", "wm38pu54", "rthv4kqe", "Bones of the foot (watercolour copy after Cheselden, 1830/1835?)", "anonymous copyist after W. Cheselden",
         CHES, "drawing", "dorsal, plantar and medial or lateral views of the whole foot skeleton, each bone outlined; no scale", merged=["wellcome-cheselden-feet"])
    wimg("wellcome-cheselden-legfoot-wc", ["tibia_distal", "fibula_distal"], "cheselden-osteographia:1733", "k9tyxzds", "tpw64fxj", "Bones of the leg and foot (watercolour copy after Cheselden)", "anonymous copyist after W. Cheselden",
         CHES, "drawing", "two lower limbs femur to foot; the ankle and foot are about 1/6 of the sheet height, so the foot is low resolution; no scale")
    wimg("wellcome-squanquerillo-1840", ["talus", "calcaneus", "navicular", "cuboid", "first", "second", "third"] + MT + ["phalanges", "tibia_distal", "fibula_distal"], "wellcome-squanquerillo:1840", "pxw96h4g", "cvmfpx3s",
         "Bones of the foot and lower leg, two figures (Tav. XLV)", "lithograph by Battistelli after C. Squanquerillo, 1840", ups("stated", "drawing by C. Squanquerillo"), "print",
         "tibia and fibula with an articulated foot in lateral and medial views at moderate size; no scale")
    wimg("wellcome-pencil-1811-six", ALLFOOT + ["tibia_distal", "fibula_distal"], "wellcome-pencil-1811:six", "txdw6mja", "mu9z2kr4", "Bones of the foot: six figures (pencil, ca. 1811)", "anonymous", NONE, "drawing",
         "six views of the articulated foot with the ankle, Latin labels; sketchy student-style drawing")
    wimg("wellcome-pencil-1811-eight", ["talus", "navicular", "first", "second", "third", "cuboid"] + MT, "wellcome-pencil-1811:eight", "cbv85udz", "tf75b7dj", "Bones of the foot, ankle and knee joint: eight figures (pencil, ca. 1811)", "anonymous", NONE, "drawing",
         "one labelled dorsal view of the foot and ankle; the other seven figures are knee studies")
    wimg("wellcome-bell-engraving", ALLFOOT, "wellcome-bell:1771", "wepudm58", "yxegvb2r", "Bones of the hand, foot and knee etc: fifteen figures (Plate XIV, line engraving, 1771/1783)", "A. Bell", NONE, "print",
         "figs 9 and 11: the articulated foot skeleton, dorsal and plantar, bones lettered; the rest is hand, knee and others")
    wimg("wellcome-gsmith-crayon", ALLFOOT + ["tibia_distal", "fibula_distal"], "wellcome-gsmith:18c", "nkqxq35v", "qqzmd675", "Bones of the foot, forearm and hand (crayon-manner print, 18th century)", "G. Smith", NONE, "print",
         "one lateral view of the articulated foot with the distal tibia and fibula; the rest is forearm and hand")
    wimg("wellcome-mongredien-1880", ALLFOOT + ["tibia_distal", "fibula_distal"], "wellcome-mongredien:1880", "fkt5hhmq", "raur66pe", "Bones of the arm, leg, hand, foot and knee: thirteen figures (watercolour, ca. 1880)", "A. Mongrédien", NONE, "drawing",
         "the foot from above and one medial view of the foot with the ankle, beside tibia and fibula; amateur-style watercolour of modest accuracy")
    wimg("wellcome-zeller-1833", ALLFOOT + ["tibia_distal", "fibula_distal"], "wellcome-zeller:1833", "xy2c6hpg", "e77ucc4d", "Bones of the hand and foot (pencil, ca. 1833?)", "J. C. Zeller", NONE, "drawing",
         "six views of the articulated foot and ankle (lateral, medial, dorsal, posterior oblique); the image shows only feet")
    wimg("wellcome-stipple-1817", ALLFOOT + ["tibia_distal", "fibula_distal"], "wellcome-stipple:1817", "fvqmhbd8", "w4yvc7ch", "The Anatomy of the Human Bones, Plate 3 (coloured stipple engraving, 1817/1823)", "published by W. Darton; artist and engraver not named", NONE, "print",
         "leg and foot in internal and external views, labelled tarsals, metatarsals and phalanges")
    wimg("wellcome-woodengraving-foot", ALLFOOT, "wellcome-woodengraving:1860", "p8pchepr", "agjrwa6t", "Bones of the foot, Plate 20 (colour wood engraving, 1860/1900?)", "not named", NONE, "print",
         "plantar view of the whole foot skeleton with muscle attachments coloured; the source book is unidentified")
    wimg("wellcome-ladmiraal-foot", ALLFOOT + ["tibia_distal", "fibula_distal"], "wellcome-ladmiraal:1700s", "pggs7gqd", "", "Articulated foot skeleton, oblique perspective painting after Jan L'Admiraal", "after Jan L'Admiraal (1699-1773); photograph Wellcome Collection", ups("stated", "painting after Jan L'Admiraal"), "painting",
         "one oblique perspective view; limited use for measurement")
    # the L'Admiraal row is CC BY 4.0, not a public-domain mark: fixed below
    for r in ROWS:
        if r["id"] == "wellcome-ladmiraal-foot":
            r["licence"] = "CC-BY-4.0"
            r["fetch"] = {"kind": "wellcome_image", "work_record": WC + "works/pggs7gqd?include=items", "image_item": "M0006912"}
            r["gives"] = "one oblique perspective view of an articulated foot skeleton (black-and-white photograph of a painting); CC BY 4.0 requires the credit 'Wellcome Collection'"
            r["url"] = IM + "pggs7gqd"
            r["units"] = False
    add("wellcome-glass-foot-model", "images", [], "wellcome-glass:model", 1, REF, {"kind": "wellcome_image", "work_record": WC + "works/bh7kp44y?include=items"}, "BY4", UNCLEAR, "photograph",
        title="Photograph of a glass model of the foot", creators="Adrien Wressell, Heart of England NHS FT", url=IM + "bh7kp44y", gives="no usable bone outlines")
    add("wellcome-albinus-1747", "images", [], "wellcome-albinus:1747", 1, REF, {"kind": "wellcome_image", "work_record": WC + "works/khw6acjg?include=items"}, "PD", NONE, "print",
        title="Albinus muscle tables", creators="B. S. Albinus", url=IM + "khw6acjg", gives="muscle tables; no clean bone shape")


    def wman(id, bones, donor, work, manifest, title, creators, gives):
        add(id, "images", bones, donor, 1, PROBE, {"kind": "iiif_manifest", "manifest": manifest, "work_record": WC + "works/" + work + "?include=items", "note": "the foot plates are not pinned; the probe lists the canvases and a later task pins the plate"},
            "PD", NONE, "print", title=title, creators=creators, url=IM + work, units=False, reason="checker-admitted; file not yet fetched and hashed on a runner; the foot plate is not pinned", gives=gives)


    wman("wellcome-cheselden-osteographia", ALLFOOT, "cheselden-osteographia:1733", "jfkydvqm", "https://iiif.wellcomecollection.org/presentation/v2/b33542594", "Osteographia, or the anatomy of the bones (1733)", "William Cheselden", "290 canvases of engraved plates of the whole skeleton; the foot plates are not located")
    wman("wellcome-henle-knochenlehre", TARS + MT, "wellcome-henle:1855", "e5pwrbf9", "https://iiif.wellcomecollection.org/presentation/v2/b20421540", "Handbuch der Knochenlehre des Menschen (1855)", "J. Henle", "small in-text wood engravings of bones; tarsal figures near the end; pages not pinned")
    wman("wellcome-bourgery-jacob", [], "wellcome-bourgery:1831", "p747b7vs", "https://iiif.wellcomecollection.org/presentation/v2/b33545182", "Traité complet de l'anatomie de l'homme (1831-1854)", "Bourgery; Jacob", "osteology plates in volume 1 should include the foot but were not located; the shape content is assumed from the work's scope")
    wman("wellcome-sappey", [], "wellcome-sappey:1852", "drf88mes", "https://iiif.wellcomecollection.org/presentation/v2/b20417573", "Traité d'anatomie descriptive (1852-1864; a second edition 1876-1879 is work xqpc728h)", "Ph. C. Sappey", "in-text wood engravings of bones; the foot figures were not located; the shape content is assumed from the work's scope")
    add("nlm-spalteholz-hand-atlas-1903", "images", ["talus", "calcaneus", "navicular", "cuboid", "first", "second", "third"] + MT + ["phalanges", "tibia_distal", "fibula_distal"], "nlm-spalteholz:1903", 1, PROBE,
        {"kind": "url", "address": "https://collections.nlm.nih.gov/pdf/nlm:nlmuid-06430480RX1-mvpart", "size_stated": 36106733, "note": "36 MB PDF; single pages only; the foot plates are not pinned"},
        "PD", NONE, "drawing", title="Hand atlas of human anatomy, vol. 1 (Spalteholz; transl. Barker), Lippincott, 1903", creators="Werner Spalteholz; Lewellys F. Barker (translator)",
        url="https://collections.nlm.nih.gov/catalog/nlm:nlmuid-06430480RX1-mvpart", units=False, reason="checker-admitted; file not yet fetched and hashed on a runner; the foot plates were not viewed or pinned",
        gives="detailed drawings of the individual tarsal bones, metatarsals, phalanges and the distal tibia and fibula in several views; the plates were not viewed by the checker")
    add("nlm-henke-surgical-anatomy", "images", ["talus", "calcaneus", "tibia_distal", "fibula_distal"], "nlm-henke:1880s", 1, REF, {"kind": "url", "address": "https://collections.nlm.nih.gov/pdf/nlm:nlmuid-61040300R-bk", "size_stated": 140946364},
        "PD", NONE, "drawing", title="Henke's atlas of surgical anatomy", creators="W. Henke; W. A. Rothacker (translator)", url="https://collections.nlm.nih.gov/catalog/nlm:nlmuid-61040300R-bk", gives="topographic plates, bones in situ among soft tissue")
    LEI = "https://digitalcollections.universiteitleiden.nl/"
    add("leiden-tab-ix-foot-bones", "images", ["talus", "calcaneus", "navicular", "cuboid", "first", "second", "third"] + MT, "leiden-tab-ix:bpl1915", 1, PROBE,
        {"kind": "iiif_manifest", "manifest": LEI + "iiif_manifest/item%3A3460637/manifest", "size_stated": 662312}, "PD", NONE, "drawing",
        title="Bones of the foot (design for a publication), Tab. IX, BPL 1915-1.479", creators="not named (between 1700 and 1850)", url=LEI + "view/item/3460637", units=False,
        reason="checker-admitted; file not yet fetched and hashed on a runner",
        gives="outline key drawing in black chalk: individual tarsal bones in several views plus the articulated forefoot and single rays, lettered; no drawn scale")
    add("leiden-wandelaar-lowerleg", "images", ["tibia_distal", "fibula_distal"], "leiden-wandelaar:bpl1913", 1, PROBE,
        {"kind": "iiif_manifest", "manifest": LEI + "iiif_manifest/item%3A1276512/manifest", "size_stated": 2648863}, "PD", NONE, "drawing",
        title="Anatomical drawings: bones of the lower leg, frontal and dorsal view, BPL 1913 I: 31", creators="Jan Wandelaar for B. S. Albinus", url=LEI + "view/item/1276512", units=False,
        reason="checker-admitted; file not yet fetched and hashed on a runner", gives="ink outline of the tibia and fibula in frontal and dorsal views with well-drawn distal ends; the foot below is only a faint sketch and is not used")


    def commons(id, bones, donor, title_file, work, creators, gives, extra=None, ups_=NONE, up_note=None, **kw):
        fetch = {"kind": "commons_file", "address": "https://commons.wikimedia.org/wiki/Special:FilePath/" + title_file}
        if extra:
            fetch.update(extra)
        add(id, "images", bones, donor, 1, PROBE, fetch, "PD", ups_, kw.pop("modality", "drawing"), title=work, creators=creators,
            url="https://commons.wikimedia.org/wiki/File:" + title_file, units=False,
            reason="checker-admitted; file not yet fetched and hashed on a runner (the upload host answered 429 to the checker)" + ((": " + up_note) if up_note else ""), gives=gives, **kw)


    add("wc-ossa-pedis-cc0", "images", TARS + MT, "wc-ossa-pedis:maky-orel", 1, PROBE,
        {"kind": "commons_file", "address": "https://commons.wikimedia.org/wiki/Special:FilePath/Ossa_pedis_(sin)_-_lateral_view.jpg", "size_stated": 4834189, "note": "8 sibling 'Ossa pedis (sin)' files each need their own licence check before use"},
        "CC0", NONE, "photograph", title="Ossa pedis (sin) - lateral view (photograph of a dry adult left foot skeleton)", creators="MAKY.OREL, Charles University, Faculty of Education, anthropological collections",
        url="https://commons.wikimedia.org/wiki/File:Ossa_pedis_(sin)_-_lateral_view.jpg", sides=["left"], units=False, view="lateral",
        reason="checker-admitted; file not yet fetched and hashed on a runner (the upload host answered 429 to the checker); only the lateral file's licence was read",
        gives="photographs of a real dry adult left foot skeleton (articulated tarsus, metatarsals) in lateral, medial and superior views; no scale bar")
    add("wc-testut-talus-calcaneus", "images", ["talus"], "wc-testut:talus1887", 1, REF,
        {"kind": "commons_file", "address": "https://commons.wikimedia.org/wiki/Special:FilePath/UpperAspectOfTalus.jpg"}, "PD", UNCLEAR, "drawing",
        title="Upper aspect of talus (Testut)", creators="Leo Testut", url="https://commons.wikimedia.org/wiki/File:UpperAspectOfTalus.jpg", gives="one superior view of a right talus")
    commons("wc-testut-cuboid-1911", ["cuboid"], "wc-testut:fig389", "Testut's_Treatise_on_Human_Anatomy_(1911)_-_Vol_1_-_Fig_389.png", "Testut, Traité d'anatomie humaine (1911), vol. 1, fig. 389: right cuboid, inferior view",
            "Léo Testut", "one inferior view of a right cuboid with muscle-attachment marks; no scale", extra={"size_stated": 551660}, sides=["right"], view="inferior")
    commons("ia-dixon-osteology-1912", TARS + MT, "ia-dixon:1912", "Dixon's_Manual_of_human_osteology_(1912)_-_Fig_083.png", "Dixon, Manual of Human Osteology (1912), Fig. 83: left tarsus and metatarsus, dorsal view",
            "A. F. Dixon", "textbook drawing of the left tarsus and metatarsus in dorsal view (Fig. 83 only); no scale", extra={"size_stated": 776537, "book": "https://archive.org/details/b21932384", "note": "the Internet Archive rights field is 'not evaluated', so cite the Commons file and its age basis"}, sides=["left"], view="dorsal")
    add("ia-holden-osteology-1887", "images", ["talus", "calcaneus", "navicular", "cuboid", "first", "second", "third"], "ia-holden:1887", 1, PROBE,
        {"kind": "ia_item", "metadata": "https://archive.org/metadata/b21910959/metadata", "size_stated": 24794766, "note": "PDF over 20 MB: fetch single pages only; the plate is not pinned"},
        "PD", NONE, "drawing", title="Holden's Human Osteology, 7th ed. (1887)", creators="L. Holden; ed. C. Stewart and R. W. Reid; scan Royal College of Physicians of Edinburgh / Wellcome",
        url="https://archive.org/details/b21910959", units=False, reason="checker-admitted; file not yet fetched and hashed on a runner; the plate is not pinned",
        gives="plates of the individual tarsal bones in several views with muscle attachments; no scale stated")
    commons("ia-cunningham-textbook-1914", TARS + MT, "ia-cunningham:1914", "Cunningham’s_Text-book_of_Anatomy_(1914)_-_Fig_256.png", "Cunningham's Text-book of Anatomy (1914), Fig. 256: left tarsus and metatarsus, plantar view",
            "D. J. Cunningham; ed. A. Robinson", "plantar view of the left tarsus and metatarsus with muscle-attachment areas overlaid; no scale", extra={"size_stated": 2314007, "book": "https://archive.org/details/cunninghamstextb00cunn"}, sides=["left"], view="plantar")
    commons("ia-gerrish-1902", ALLFOOT, "ia-gerrish:1902", "Gerrish's_Text-book_of_Anatomy_(1902)_-_Fig._198.png", "Gerrish, A Text-book of Anatomy (1902), Fig. 198: right foot skeleton, dorsal view",
            "F. H. Gerrish (ed.)", "dorsal view of the whole right foot skeleton; no scale", extra={"size_stated": 2052742}, sides=["right"], view="dorsal")
    commons("ia-morris-1898", ALLFOOT, "ia-morris:1898", "Morris's_Treatise_on_Human_Anatomy_(1898)_-_Fig_166.png", "Morris, A Treatise on Human Anatomy, 2nd ed. (1898), Fig. 166: left foot skeleton, dorsal view",
            "Henry Morris", "dorsal view of the left foot skeleton with muscle-attachment marks; no scale", extra={"size_stated": 2032234, "metadata": "https://archive.org/metadata/b20417962/metadata", "title_note": "the Commons file title is not in the verdict; the probe confirms it from the Internet Archive item"}, sides=["left"], view="dorsal")
    commons("wc-sobotta-1909", TARS, "wc-sobotta:1909", "Tars,_dorsal_surface.jpg", "Sobotta, Atlas and Text-book of Human Anatomy (1909): tarsus, dorsal surface",
            "J. Sobotta", "dorsal view of the tarsus (one small image); no scale", extra={"size_stated": 75947}, view="dorsal")
    commons("wc-braus-1921", TARS, "wc-braus:1921", "Braus_1921_305.png", "Braus, Anatomie des Menschen (1921), Fig. 305: the tarsus",
            "Hermann Braus", "drawing of the human tarsus; the view is not stated; no scale", extra={"size_stated": 6733788})
    add("wc-poirier-charpy-1894", "images", ["calcaneus"], "wc-poirier:1894", 1, REF,
        {"kind": "commons_file", "address": "https://commons.wikimedia.org/wiki/Special:FilePath/LowerAspectOfFootSkeleton.png"}, "PD", UNCLEAR, "drawing",
        title="Lower aspect of foot skeleton and inferior view of heel bone (Poirier and Charpy)", creators="Adrien Charpy", url="https://commons.wikimedia.org/wiki/File:LowerAspectOfFootSkeleton.png",
        gives="plantar views of a calcaneus and of the foot skeleton")

    # ---------------------------------------------------------------------------------------------------------------------
    return ROWS


def foot_rows():
    rows = foot_table()
    tmap = {"first": "cuneiform_medial", "second": "cuneiform_intermediate", "third": "cuneiform_lateral",
            "tibia_distal": "tibia", "fibula_distal": "fibula", "phalanges": FOOTP}
    out = []
    drop = {"ct-vhp-male", "ct-vhp-female", "ct-totalseg-v3", "gray1918-scan"}
    for r in rows:
        if r["id"] in drop:
            continue
        shapes = []
        for b in r["bones"]:
            if b in tmap:
                shapes += tmap[b] if isinstance(tmap[b], list) else [tmap[b]]
            elif b.startswith("metatarsal_"):
                shapes.append("mt" + b.split("_")[1])
            else:
                shapes.append(b)
        r = dict(r)
        r["shapes"] = sorted(set(shapes), key=lambda s: (ALL120.index(s) if s in ALL120 else 999, s))
        if r["id"] == "nih3d-3dpx-016821-foot-bones" or r["id"] == "nih3d-3dpx-016824-016827-tibia-fibula":
            r["cls"] = "ct"
            r["status"] = "held"
            r["reason"] = ("upstream unclear: the CT the surfaces were cut from is not stated (MySegmenter, 13.2 and "
                           "CONSENSUS-PILOT.md section 13.2); held until the supervisor rules")
        out.append(r)
    hw_shapes = {h[0]: h[2] for h in HW}
    for r in out:
        if r["id"] in hw_shapes:
            r["shapes"] = sorted(set(r["shapes"]) | set(hw_shapes[r["id"]]), key=lambda s: ALL120.index(s))
    return out


# ----------------------------------------------------------------------------------- head and whole decisions
# (id, class, shapes, donor, donors, status override or None, merged ids, derived_from id or None, reason)
HW = [
    # ---- head, ct
    ("mug500plus-healthy-skulls", "ct", SK + MAND, "mug500plus:cohort", 500, None, ["mug500plus-figshare-9616319"], None, ""),
    ("vhp-nlm-ct-male-female", "ct", ALL120, "vhp:male+vhp:female", 2, "probe",
     ["ct-vhp-male", "ct-vhp-female", "ct-vhp-male-female", "ct-vhp-nlm-ct"], None,
     "ruling 2 of CONSENSUS-PILOT.md: the Visible Human is admitted on this repository's standing decision (NLM Terms and Conditions, 2019; credit 'Courtesy of the U.S. National Library of Medicine'); the licence checker refused the terms as custom and the doubt is with the owner"),
    ("bonehub-vh-skull-meshes", "ct", SK + MAND, "vhp:male+vhp:female", 2, "held", [], "vhp-nlm-ct-male-female",
     "8.3 one donor one vote: the same two Visible Human cadavers vote as the direct ct row; this derived mesh waits"),
    ("halle-microct-skull", "ct", ["frontal", "occipital", "sphenoid", "ethmoid", "parietal", "temporal"], "halle:1", 1, None, [], None, ""),
    ("psi-head-ct-collection", "ct", SK, "psi-graz:24", 24, None, [], None, "possible overlap of donors with the MUG500+ group (same Graz group): not counted twice until the probe reads the cases"),
    ("mandibular-ct-collection-graz", "ct", MAND, "graz-mandible:10", 10, None, [], None, ""),
    ("dentvoxel-cbct", "ct", ["maxilla", "mandible"], "dentvoxel:100", 100, None, [], None, ""),
    ("margo-mandible-atlas", "ct", MAND, "margo:115", 115, None, ["margo-mandible-zenodo-10170185"], None, ""),
    ("paired-cbct-oral-scan-26965903", "ct", ["maxilla", "mandible"], "paired-cbct:289", 289, None, [], None, ""),
    ("sts-tooth-cbct", "ct", [], "sts-tooth:unknown", None, None, [], None, ""),
    ("mmdental-cbct", "ct", ["maxilla", "mandible"], "mmdental:660", 660, None, [], None, ""),
    ("human-head-ct-hunold", "ct", ["frontal", "occipital", "sphenoid", "ethmoid", "parietal", "temporal", "maxilla", "zygomatic", "nasal", "palatine"], "hunold:1", 1, None, [], None, ""),
    ("openear-temporal-bones", "ct", ["temporal", "malleus", "incus", "stapes"], "openear:8", 8, None, [], None, ""),
    ("skull-atlas-pellerin", "ct", [], "pellerin:19", None, None, [], None, ""),
    ("nasalseg-ct", "ct", [], "nasalseg:unknown", None, None, [], None, ""),
    ("microct-exvivo-skull-samples", "ct", [], "microct-fragments:21", 21, None, [], None, ""),
    ("dry-skulls-ct-stl-github", "ct", SK + MAND, "yamashita:2", 2, None, [], None, ""),
    ("open-full-jaw", "ct", ["maxilla", "mandible"], "open-full-jaw:17", 17, None, [], None, ""),
    ("sketchfab-jagake-full-skull", "ct", SK + MAND, "jagake:living1", 1, None, [], None, ""),
    ("sketchfab-jagake-mandible", "ct", MAND, "jagake:living1", 1, None, [], None, ""),
    ("sketchfab-chair-digital-anatomy-mandible-ct", "ct", MAND, "chair:unknown", None, None, [], None, ""),
    ("sketchfab-memento-rojo-hs-1", "ct", SK + MAND, "memento-rojo:1", 1, None, [], None, ""),
    ("sketchfab-memento-rojo-hs-2", "ct", SK + MAND, "memento-rojo:2", 1, None, [], None, ""),
    ("sketchfab-make3d-skull-male-30", "ct", SK + MAND, "make3d:m30", 1, None, [], None, ""),
    ("sketchfab-make3d-skull-male-40", "ct", SK + MAND, "make3d:m40", 1, None, [], None, ""),
    ("sketchfab-make3d-skull-female-28", "ct", SK + MAND, "make3d:f28", 1, None, [], None, ""),
    ("sketchfab-ramon-gonzalez-human-hyoid", "ct", ["hyoid"], "ramon-gonzalez:hyoid", 1, None, [], None, ""),
    ("sketchfab-dundee-lateral-pterygoids", "mesh", [], "dundee:artist", None, None, [], None, ""),
    ("sketchfab-susanelainejones-su39", "ct", SK + MAND, "su39:unknown", 1, None, [], None, ""),
    ("sketchfab-ritasodontology-skull-3095", "ct", SK, "ritasodontology:3095", 1, None, [], None, ""),
    # ---- head, mesh and radiology
    ("zenodo-20325949-mandible", "mesh", MAND, "zenodo-20325949:1", 1, None, [], None, ""),
    ("margo-mandible-zenodo-10170185", "ct", MAND, "margo:115", 115, None, [], None, ""),
    ("nih3d-3dpx-016801-skull", "ct", SK + MAND, "nih3d-016799:subject", 1, None, ["nih3d-3dpx-016800-mandible", "nih3d-3dpx-016799-maxilla", "nih3d-016799-016801-skull"], None, ""),
    ("nih3d-3dpx-020591-vh-skull-eyes", "ct", [], "vhm:skull-remesh", None, "refused", [], None, ""),
    ("nih3d-3dpx-012260-vhm-skull", "ct", SK + MAND, "vhp:male", 1, "held", ["nih3d-020591-012260-vhm-skull"], "vhp-nlm-ct-male-female",
     "8.3 one donor one vote: the Visible Human male votes as the direct ct row"),
    ("mendeley-mandibles-vb9ggffgdp", "ct", [], "mendeley:unknown", None, None, [], None, ""),
    ("usc-speech-mri-75", "radiology", ["mandible", "maxilla"], "usc-speech:75", 75, None, [], None, ""),
    ("french-speech-mri-10", "radiology", ["mandible", "maxilla"], "french-speech:10", 10, None, [], None, ""),
    ("french-airway-seg-mit", "radiology", [], "french-speech:10", None, None, [], None, ""),
    ("zenodo-rtmri-5subj-seg", "radiology", ["mandible", "maxilla"], "rtmri-5:5", 5, None, [], None, ""),
    ("zenodo-speechcoil-055t", "radiology", ["mandible", "maxilla"], "speechcoil:4", 4, None, [], None, ""),
    ("figshare-singers-rtmri-12", "radiology", [], "singers:unknown", None, None, [], None, ""),
    ("figshare-tmj-pano-sancar", "radiology", [], "sancar:unknown", None, None, [], None, ""),
    ("figshare-ufba425", "radiology", ["mandible", "maxilla"], "ufba425:unknown", None, None, [], None, ""),
    ("figshare-pano3000", "radiology", [], "pano3000:unknown", None, None, [], None, ""),
    ("zenodo-pano-paraguay598", "radiology", ["mandible", "maxilla"], "paraguay:598", 598, None, [], None, ""),
    ("zenodo-molar48-opg", "radiology", ["mandible"], "molar48:unknown", None, None, [], None, ""),
    ("zenodo-pano-muresanu", "radiology", ["mandible", "maxilla"], "muresanu:unknown", None, None, [], None, ""),
    ("commons-idealpano", "radiology", ["mandible", "maxilla"], "idealpano:1", 1, None, [], None, ""),
    ("commons-opg-2015", "radiology", ["mandible", "maxilla"], "opg-2015:1", 1, None, [], None, ""),
    ("commons-opg-bild", "radiology", [], "opg-bild:1", None, None, [], None, ""),
    ("commons-lateral-face", "radiology", ["mandible", "maxilla", "nasal"], "lateral-face:1", 1, None, [], None, ""),
    ("commons-orthopantomogram-pd", "radiology", ["mandible", "maxilla"], "opg-pd:1", 1, None, [], None, ""),
    ("commons-dental-panorama-amini", "radiology", ["mandible", "maxilla"], "amini:1", 1, None, [], None, ""),
    ("fig-aariz-ceph", "radiology", ["mandible", "maxilla", "frontal", "sphenoid", "temporal", "nasal"], "aariz:1000", 1000, None, [], None, ""),
    ("fig-tmj-subluxation-ceph", "radiology", [], "tmj-ceph:unknown", None, None, [], None, ""),
    ("fig-children-adult-opg", "radiology", [], "opg-mixed:unknown", None, None, [], None, ""),
    ("fig-dental-imaging-10class", "radiology", [], "dental10:unknown", None, None, [], None, ""),
    ("fig-ufba425-opg", "radiology", ["mandible", "maxilla"], "ufba425:unknown", None, None, [], None, ""),
    ("fig-opg-3000", "radiology", [], "opg3000:unknown", None, None, [], None, ""),
    ("fig-opg-india-1488", "radiology", [], "opg-india:unknown", None, None, [], None, ""),
    ("osf-tongue-mri", "radiology", [], "osf-tongue:unknown", None, None, [], None, ""),
    # ---- head, gray plates (class gray; shapes from the view each plate shows)
    ("gray1918-fig382", "gray", ["frontal", "parietal", "temporal", "zygomatic", "maxilla", "mandible"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig383", "gray", ["sphenoid", "temporal", "mandible"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig378", "gray", ["zygomatic", "mandible"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig309", "gray", ["temporal", "mandible"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig310", "gray", ["temporal", "mandible"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig311", "gray", ["temporal", "mandible"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig186", "gray", ["hyoid"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig134-135", "gray", ["frontal"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig132-133", "gray", ["parietal"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig129-130", "gray", ["occipital"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig137-138-141", "gray", ["temporal"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig145-146-147", "gray", ["sphenoid"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig149-151-152", "gray", ["ethmoid"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig155-156", "gray", ["nasal"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig157-158", "gray", ["maxilla"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig163", "gray", ["lacrimal"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig165-166", "gray", ["zygomatic"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig168-169", "gray", ["palatine"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig171-172", "gray", ["inferior_concha"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-fig173-174", "gray", ["vomer"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-skull-whole", "gray", SK + MAND, None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-occipital-parietal-frontal", "gray", ["occipital", "parietal", "frontal"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-temporal", "gray", ["temporal"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-sphenoid-ethmoid", "gray", ["sphenoid"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-maxilla-palate", "gray", ["maxilla"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-nasal-lacrimal-zygomatic-palatine", "gray", ["nasal"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-concha-vomer", "gray", ["inferior_concha"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-mandible-hyoid", "gray", ["mandible", "hyoid"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-tmj", "gray", ["temporal", "mandible"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-muscles-mastication", "gray", ["mandible"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-teeth", "gray", ["maxilla", "mandible"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-ia-fulltext", "gray", [], None, None, None, [], "gray1918-scan", ""),
    ("gray1918-text-archive", "gray", [], None, None, None, [], "gray1918-scan", ""),
    # ---- head, images
    ("toldt-1903-sec2-arthrology", "images", ["temporal", "mandible", "parietal", "occipital", "frontal", "sphenoid"], "toldt:1903-sec2", None, None, [], None, ""),
    ("toldt-1903-sec3-myology", "images", ["mandible", "temporal", "hyoid"], "toldt:1903-sec3", None, None, [], None, ""),
    ("toldt-1903-sec4-splanchnology-teeth", "images", ["maxilla", "mandible", "hyoid"], "toldt:1903-sec4", None, None, [], None, ""),
    ("toldt-1919-v12-osteology-arthrology", "images", SK + MAND + ["hyoid"], "toldt:1919-v12", None, None, [], None, ""),
    ("sobotta-v1-bones-joints-muscles", "images", SK + MAND, "sobotta:v1", None, None, [], None, ""),
    ("sobotta-v2-viscera-teeth", "images", ["maxilla", "mandible"], "sobotta:v2", None, None, [], None, ""),
    ("spalteholz-v1-bones-joints", "images", SK + MAND + ["hyoid"], "spalteholz:v1", None, None, [], None, ""),
    ("spalteholz-v2-regions-muscles", "images", ["mandible", "hyoid"], "spalteholz:v2", None, None, [], None, ""),
    ("commons-charles-univ-cc0-cranium-photos", "images", ["frontal", "occipital", "temporal", "mandible"], "charles-univ:cranium", None, None, [], None, ""),
    ("commons-blausen-0393-facial-bones", "images", ["maxilla", "zygomatic", "nasal", "lacrimal", "mandible", "palatine"], "blausen:0393", 1, None, [], None, ""),
    ("wellcome-microct-medieval-mandible-maxilla", "images", ["mandible", "maxilla"], "wellcome-medieval:1", 1, None, [], None, ""),
    ("wellcome-whishaw-skull-drawings-1852-54", "images", ["sphenoid"], "whishaw:skull", 1, None, [], None, ""),
    ("wellcome-bell-1798-sue-bidloo-engravings", "images", ["frontal", "parietal", "occipital", "temporal", "zygomatic", "maxilla", "mandible"], "bidloo:1798", 1, None, [], None, ""),
    ("wellcome-albinus-wandelaar-1745-head-muscles", "images", ["sphenoid", "mandible"], "albinus:head-muscles", None, None, [], None, ""),
    ("wellcome-traite-complet-plate-28-mandibles", "images", ["mandible"], "bourgery:plate28", 1, None, [], None, ""),
    ("ia-sobotta-atlas-1906-1914", "images", SK + MAND + ["hyoid"], "sobotta:1906-1914", None, None, [], None, ""),
    ("ia-toldt-atlas-1919", "images", SK + MAND + ["hyoid"], "toldt:1919-first", None, None, [], None, ""),
    # ---- whole, ct
    ("ct-totalseg-v3", "ct", TS3, "totalseg:v2-v3-cohort", None, None,
     ["totalsegmentator-v3-skull", "totalsegmentator-ct-v3", "ts-ct-v2-zenodo-10047292"], None,
     "the checker refused the foot review for shape (no foot labels) and admitted the whole-body review: the row votes only on the shapes its labels cover; conditions of the whole-body verdict: adults only (the v3 release adds 291 paediatric CTs, which are left out), and cases with a pathology are left out (the record says the scans show 'a wide range of different pathologies'); labels partly model-assisted"),
    ("nih3d-016835", "ct", CERV + THOR + LUMB + RIBS, "nih3d-016835:subject", 1, None, [], None, ""),
    ("nih3d-016838", "ct", ALL120, "nih3d-016838:subject", 1, None, [], None, ""),
    ("nih3d-002307", "ct", ["c1", "c2", "c3", "c4"], "nih3d-002307:subject", 1, None, ["mesh-nih3d-3dpx-002307-c1c4"], None, ""),
    ("nih3d-000380", "ct", CERV, "nih3d-000380:unknown", 1, None, [], None, ""),
    ("nih3d-000825", "ct", CERV, "nih3d-000825:unknown", 1, None, [], None, ""),
    ("nih3d-000850", "ct", CERV, "nih3d-000850:unknown", 1, None, [], None, ""),
    ("nih3d-000528", "ct", THOR + LUMB, "vhp:male", 1, "held", [], "vhp-nlm-ct-male-female",
     "8.3 one donor one vote: the Visible Human male votes as the direct ct row"),
    ("nih3d-012628", "ct", ["humerus", "radius", "ulna"] + HAND, "vhp:male", 1, "held", ["nih3d-012628-012629-vhm-arm-muscles"], "vhp-nlm-ct-male-female",
     "8.3 one donor one vote: the Visible Human male votes as the direct ct row"),
    ("mesh-figshare-ka25-vertebrae", "mesh", CERV + THOR + LUMB + ["sacrum", "coccyx"], "ka25:1", 1, None, [], None, ""),
    ("mesh-zenodo-uncg-10228741", "mesh", ["c1"], "uncg-atlas:1", 1, None, [], None, ""),
    ("mesh-zenodo-uncg-10237713", "mesh", ["c2"], "uncg-axis:1", 1, None, [], None, ""),
    ("mesh-zenodo-uncg-10304227", "mesh", ["c4"], "uncg-c4:1", 1, None, [], None, ""),
    ("ct-tcia-ct-org", "ct", [], "ct-org:unknown", None, None, [], None, ""),
    ("ct-zenodo-bonedat", "ct", ["hip_bone", "sacrum", "l4", "l5"], "bonedat:278", 278, None, ["ct-bonedat-lumbopelvic"], None, ""),
    ("mesh-nih3d-3dpx-002307-c1c4", "ct", ["c1", "c2", "c3", "c4"], "nih3d-002307:subject", 1, None, [], None, ""),
    ("mesh-nih3d-3dpx-000905-vertebral-column", "mesh", [], "nih3d-000905:artist", None, None, [], None, ""),
    ("ct-vhp-nlm-ct", "ct", ALL120, "vhp:male+vhp:female", 2, None, [], None, ""),
    ("ct-vhp-male-female", "ct", ALL120, "vhp:male+vhp:female", 2, None, [], None, ""),
    ("ct-tcia-healthy-total-body-seg", "ct", [], "tcia-total-body:30", None, None, [], None, ""),
    ("ct-bonedat-lumbopelvic", "ct", ["hip_bone", "sacrum", "l4", "l5"], "bonedat:278", 278, None, [], None, ""),
    ("nih3d-016836-016837-ribcage", "ct", RIBS + ["sternum"] + THOR, "nih3d-016836:subject", 1, "held", [], None,
     "upstream unclear: the CT the surfaces were cut from is not stated (MySegmenter-type entry, 13.2)"),
    ("nih3d-016807-016815-upper-limb", "ct", ARM + CARP + ["mc%d" % i for i in range(1, 6)] + HANDP, "nih3d-016807:subject", 1, "held", [], None,
     "upstream unclear: the CT the surfaces were cut from is not stated (13.2)"),
    ("nih3d-016819-016830-lower-limb-pelvis", "ct", LEG + ["sacrum", "coccyx"] + FOOT, "nih3d-016819:subject", 1, "held", [], None,
     "upstream unclear: the CT the surfaces were cut from is not stated (13.2)"),
    ("nih3d-016799-016801-skull", "ct", SK + MAND + ["maxilla"], "nih3d-016799:subject", 1, "held", [], None,
     "upstream unclear: the CT the surfaces were cut from is not stated (13.2)"),
    ("nih3d-020591-012260-vhm-skull", "ct", SK + MAND, "vhp:male", 1, "held", [], "vhp-nlm-ct-male-female",
     "8.3 one donor one vote: the Visible Human male votes as the direct ct row"),
    ("nih3d-012628-012629-vhm-arm-muscles", "ct", ["humerus", "radius", "ulna"] + HAND, "vhp:male", 1, "held", [], "vhp-nlm-ct-male-female",
     "8.3 one donor one vote: the Visible Human male votes as the direct ct row"),
    ("du-visible-human-lower-extremity", "images", LEG + FOOT, "vhp:male+vhp:female", 2, "held", [], "vhp-nlm-ct-male-female",
     "8.3 one donor one vote: the Visible Human donors vote as the direct ct row; these are cryosection surfaces"),
    ("nih3d-016838-skeleton", "ct", ALL120, "nih3d-016838:subject", 1, "held", [], None,
     "upstream unclear: the CT the surfaces were cut from is not stated (13.2)"),
    ("nih3d-016835-spine-c1-c7", "ct", CERV + THOR + LUMB, "nih3d-016835:subject", 1, "held", [], None,
     "upstream unclear: the CT the surfaces were cut from is not stated (13.2)"),
    ("nlm-visible-human", "images", ALL120, "vhp:male+vhp:female", 2, "held", [], "vhp-nlm-ct-male-female",
     "8.3 one donor one vote: the Visible Human votes as its most direct class (ct); these cryosection photographs wait"),
    ("vhp-nlm-mri", "radiology", CERV + ["mandible", "maxilla"], "vhp:male+vhp:female", 2, "held", [], "vhp-nlm-ct-male-female",
     "8.3 one donor one vote: the Visible Human votes as its most direct class (ct)"),
    ("commons-elon-3d-bones-cc-by", "mesh", ["c1", "c2"], "elon-3d:bones", None, None, [], None,
     "the third cervical bone of this file (Sketchfab 'Human Cervical Vertebra (C3 or C4)') is of unknown level, C3 or C4, so it is not listed and does not vote; the atlas (C1) and the axis (C2) are listed"),
    ("bodyparts3d-2025-cc-by", "mesh", ALL120, "bodyparts3d:male-model", 1, "probe", [], None,
     "ruling of CONSENSUS-SKELETON.md section 3: the archive's licence page (dbarchive.biosciencedbc.jp, last updated 2025/02/27) says CC Attribution 4.0 International; the older page on lifesciencedb.jp gives CC BY-SA 2.1 Japan for that site's content and sends the reader to the archive, so the share-alike wording is recorded here and the owner is told; a copy from any other host or an earlier release stays refused"),
    ("gray1918-cervical-plates", "gray", ["c1", "c2", "c7"], None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-thorax-spalteholz-112-114", "gray", ["sternum"] + RIBS + THOR, None, 1, None, [], "gray1918-scan", ""),
    ("gray1918-myology-plates", "gray", [], None, 1, None, [], "gray1918-scan", "muscles only"),
    ("gray1918-archive-scan", "gray", [], None, None, None, [], "gray1918-scan", ""),
    ("gray1918-bartleby-107", "gray", [], None, None, None, [], "gray1918-scan", ""),
    ("commons-charles-univ-anthro-cc0", "images", CERV, "charles-univ:anthro", None, "refused", [], None,
     "refused: mixed licences, 16 of 186 files are CC BY-SA-4.0, which the allow-set refuses; the CC0 files would need their own rows"),
    ("wellcome-albinus-1747-plates", "images", [], "albinus:1747", 1, None, [], None, ""),
    ("wellcome-albinus-tabulae-book", "images", ALL120, "albinus:1747", 1, None, [], None, ""),
    ("wellcome-cheselden-osteographia", "images", ALL120, "cheselden-osteographia:1733", 1, None, [], None, ""),
    ("wellcome-whishaw-c1-c2", "images", ["c1", "c2"], "whishaw:c1c2", 1, None, [], None, ""),
    ("commons-sobotta-1906-1911", "images", ["c1", "c2"], "sobotta:1906-1911", 1, None, [], None, ""),
    ("commons-braus-1921", "images", CERV, "braus:1921-fig47", 1, None, [], None, ""),
    ("commons-holden-osteology", "images", ["occipital", "c1", "c2"], "holden:plt45", 1, None, [], None, ""),
    ("servier-medical-art", "images", [], "servier:pictograms", None, None, [], None, ""),
    ("zenodo-5002822-hominoid-cervical-calipers", "images", [], "hominoid-5002822:calipers", None, None, [], None, ""),
    ("zenodo-10884609-hominoid-column-homo", "images", [], "hominoid-10884609:calipers", None, None, [], None, ""),
    ("mit-nako-ribcage-ssm", "radiology", RIBS, "nako:ribcage-mean", None, None, [], None, ""),
    ("commons-cspine-20m", "radiology", CERV, "bonepit:20m", 1, None, [], None, ""),
    ("commons-haggstrom-chest", "radiology", ["clavicle", "sternum"] + RIBS + THOR, "haggstrom:chest-1", 1, None, [], None, ""),
    ("figshare-fracatlas", "radiology", [], "fracatlas:unknown", None, None, [], None, ""),
    ("figshare-mimic-muscles-donors", "ct", ["frontal", "occipital", "parietal", "temporal", "sphenoid", "ethmoid", "maxilla", "zygomatic", "nasal", "lacrimal", "palatine", "vomer", "inferior_concha", "mandible"], "mimic:14", 14, None, [], None, ""),
    ("totalseg-mri-v3", "radiology", [], "totalseg3-mri:unknown", None, None, [], None, ""),
    ("csxa-sciencedb-v3", "radiology", ["c2", "c3", "c4", "c5", "c6", "c7"], "csxa:4963", None, None, [], None, ""),
    ("cervspinenet-csxa500", "radiology", ["c1", "c2", "c3", "c4", "c5", "c6", "c7"], "csxa:500", 500, None, [], None, ""),
    ("spine-generic-multi-subject", "radiology", CERV, "spine-generic:multi", None, None, [], None, ""),
    ("openneuro-ds004507-spinal-cord-head-positions", "radiology", CERV, "ds004507:10", 10, None, [], None, ""),
    ("openneuro-ds004386-spinalcord-fc-reliability", "radiology", CERV, "ds004386:48", 48, None, [], None, ""),
    ("openneuro-ds004906-rf-shimming-cervical-7t", "radiology", CERV, "ds004906:5", 5, None, [], None, ""),
    ("sf-uncg-cervical-c1-c2-c4", "mesh", ["c1", "c2", "c4"], "uncg-cervical:dry", None, None, [], None, ""),
    ("sf-kontny-varna-cervical", "mesh", ["c1", "c2"], "kontny-varna:dry", None, None, [], None, ""),
    ("sf-jagake-ct-cervical", "ct", ["c1", "c2", "c3", "c4"], "jagake:living1", 1, None, [], None, ""),
    ("sf-valchanov-atlas-axis", "ct", ["c1", "c2"], "valchanov:unknown", None, None, [], None, ""),
    ("sf-bauer-c3c4", "mesh", None, "bauer:c3c4", 1, None, [], None,
     "its level is unknown, 'likely either C3 or C4' in its verdict, so it lists no shape and does not vote"),
    ("sf-cramer-cervical-c1-c7", "ct", CERV, "cramer:young", 1, None, [], None, ""),
    ("sf-medulla-human-thorax", "ct", RIBS + THOR, "medulla:male", 1, None, [], None, ""),
    ("sf-iu-thorax-ct", "ct", RIBS + THOR, "iu-thorax:unknown", None, None, [], None, ""),
    ("sf-gadzhiev-muscular-system", "mesh", [], "gadzhiev:sculpt", None, None, [], None, ""),
    ("sf-edler-zygomatic-microct", "ct", ["zygomatic"], "edler:zygomatic", None, None, [], None, ""),
    ("sf-eaziza-temporal-1", "ct", ["temporal"], "eaziza:1", None, None, [], None, ""),
    ("sf-eaziza-temporal-2", "ct", ["temporal"], "eaziza:2", None, None, [], None, ""),
    ("sf-natton-jaw-cbct", "ct", ["maxilla", "mandible"], "natton:unknown", None, None, [], None, ""),
    ("sf-sbcvl-ucsf-sphenoid", "mesh", ["sphenoid"], "sbcvl:sphenoid", None, None, [], None, ""),
]

# these shapes come from the view a plate or photograph shows, and the verdict's own words; the mapping is in HW above

GRAY_SCAN_ID = "gray1918-scan"


def verdict_for(id):
    vs = list(VER.get(id, []))
    return vs


def credit_of(vs):
    for v in vs:
        if v.get("credit"):
            return v["credit"]
    return None


def make_source(id, cls, shapes, donor, donors, status, reason, merged, derived, regions, vs, extra=None):
    v0 = vs[0] if vs else {}
    row = {
        "kind": "source", "id": id, "class": cls, "shapes": shapes, "donor": donor, "donors": donors,
        "derived_from": derived, "member_of": None, "status": status, "status_reason": reason or "",
        "title": credit_of(vs) or id, "creators": None, "url": v0.get("evidence_url"),
        "fetch": {"kind": "url", "address": v0.get("evidence_url")} if v0.get("evidence_url") else None,
        "sha256": None, "bytes": None, "licence": None, "licence_url": None,
        "licence_evidence": v0.get("evidence_url"), "licence_read": READ,
        "upstream": {"status": "none", "ids": []}, "sex": None, "age": None, "sides_in_view": None, "posture": None,
        "modality": None, "resolution_mm": None, "units_stated": None, "view": None, "calibrated_mm_per_px": None,
        "trace": None, "erase": [], "credit": credit_of(vs), "region": regions, "merged": merged,
        "gives": v0.get("useful_for_shape", "")[:400],
    }
    if extra:
        row.update(extra)
    return row


def unversioned_by(vs):
    """True when a verdict names a Creative Commons BY licence and gives no version of it (13.2: held, not refused)."""
    return any(re.search(r"CC[ -]BY(?![ -]?(NC|SA|ND))(?![ -]?\d)", v.get("licence_read", "") or "") for v in vs)


def lic_of(vs):
    """The licence of the first verdict that states one; an unversioned CC BY takes its version only from the
    verdict's own words (a creativecommons.org/licenses/by/X.Y address or a stated X.Y), else it stays unread."""
    for v in vs:
        L = read_licence(v.get("licence_read", ""))
        if L:
            return L
    for v in vs:
        t = v.get("licence_read", "")
        if re.search(r"CC[ -]BY(?![ -]?(NC|SA|ND))", t):
            text = " ".join([t, v.get("evidence_quote", "") or "", v.get("problems", "") or ""])
            m = re.search(r"creativecommons\.org/licenses/by/(\d\.\d)", text)
            if m:
                return "CC-BY-" + m.group(1)
            m = re.search(r"CC[ -]BY[ -]?(\d\.\d)", text)
            if m and m.group(1) in ("3.0", "4.0"):
                return "CC-BY-" + m.group(1)
    return None


# ----------------------------------------------------------------------------------- hand, spine and ossicles: the rows
def src(id, cls, shapes, donor, donors, status=None, reason="", merged=(), derived=None, lic=None, look=None, view=None,
        addr=None, upstream=None, fig=None):
    """One source of the decisions table above (see BIG)."""
    return dict(id=id, cls=cls, shapes=shapes, donor=donor, donors=donors, status=status, reason=reason,
                merged=list(merged), derived=derived, lic=lic, look=look, view=view, addr=addr, upstream=upstream, fig=fig)


# ----------------------------------------------------------------------------------- hand, spine and ossicles rows
# The decisions of the three regions (T1e2): one entry per source, written as src(...). A source is one row;
# copies that two searches found (same record, same file, same item) are merged into one row with the other ids in
# merged. The verdict's own words decide the status unless the entry names one: admitted with a licence is probe
# (nothing is fetched by a build), a refusal for download alone (403, 429, an HTML or login page) is held with
# "download: <what came back>; re-probe", a refusal for licence, terms or shape stays refused with the checker's words.
# The Gray 1918 plates take their donor per figure; the draughtsman's death year decides their licence (PD).
MCS = ["mc%d" % i for i in range(1, 6)]
MAL_INC_STA = ["malleus", "incus", "stapes"]
HAND_PHAL = HANDP
CARP_RA = CARP + ["radius", "ulna"]
PD_LIC = "PD"
CC0 = "CC0-1.0"
BY4 = "CC-BY-4.0"
UPSTREAM_VH = {"status": "stated", "ids": ["Visible Human Project (U.S. National Library of Medicine)"]}
UNCLEAR = {"status": "unclear", "ids": []}
VH_HELD = "one donor one vote: the Visible Human votes as its CT row"
NOANON = "no anonymous fetch: the Sketchfab download needs an account token (the API answers 401 without one)"
GRAY_HELD_CLASS = "filed under Gray; to be judged in its class"
BIG = [
    # ---- hand
    src("ct-mayo-wrist-4dct-stl", "ct", CARP + MCS + ["radius", "ulna"], "andreassen-wrist:p1+andreassen-wrist:p2", 2,
        reason="two participants on one record (Participant_1_R and Participant_2_R); the phalanx labels Fp, Sp and Tp are not explained, so no phalanx is listed", lic=BY4),
    src("ct-morphosource-kuleuven-hand-project", "ct", None, "kuleuven-morphosource:project", None, status="held",
        reason="download: an anti-bot proof-of-work page (HTTP 200, HTML) instead of the project; re-probe"),
    src("ct-brown-carpal-db-simtk", "ct", CARP_RA, "brown-carpal:90wrists", 90, status="held",
        reason="custom licence; the owner decides"),
    src("ct-tani-2025-cbct-hand-fig2", "ct", None, "tani-cbct:2volunteers", 2, status="refused",
        reason="no shape: one 2D coronal image of two volunteers, carpal bones not labelled, no scale"),
    src("gray-219-hand-volar", "gray", HAND, "gray1918:fig219", 1, merged=["gray1918-pl219-hand-palmar"], view="palmar",
        fig=219, lic=PD_LIC, status="held",
        reason="download: HTTP 429 on three attempts for the image of the merged copy (gray1918-pl219-hand-palmar); the image was not viewed; re-probe; one plate (fig 219): the fifth-metacarpal copy is merged here, the same plate highlighted"),
    src("gray-213-forearm-anterior", "gray", ["radius", "ulna"], "gray1918:fig213", 1, view="anterior", fig=213, lic=PD_LIC),
    src("gray-214-forearm-posterior", "gray", ["radius", "ulna"], "gray1918:fig214", 1, view="posterior", fig=214, lic=PD_LIC),
    src("gray-221-navicular-carpal", "gray", ["scaphoid"], "gray1918:fig221", 1, view="standard views", fig=221, lic=PD_LIC,
        reason="the id says navicular; the verdict's description says scaphoid, so the shape follows the description"),
    src("gray-222-lunate", "gray", ["lunate"], "gray1918:fig222", 1, view="standard views", fig=222, lic=PD_LIC),
    src("gray-223-triangular", "gray", ["triquetral"], "gray1918:fig223", 1, view="standard views", fig=223, lic=PD_LIC),
    src("gray-224-pisiform", "gray", ["pisiform"], "gray1918:fig224", 1, view="standard views", fig=224, lic=PD_LIC),
    src("gray-225-greater-multangular", "gray", ["trapezium"], "gray1918:fig225", 1, view="standard views", fig=225, lic=PD_LIC),
    src("gray-226-lesser-multangular", "gray", ["trapezoid"], "gray1918:fig226", 1, view="standard views", fig=226, lic=PD_LIC),
    src("gray-227-capitate", "gray", ["capitate"], "gray1918:fig227", 1, view="standard views", fig=227, lic=PD_LIC),
    src("gray-228-hamate", "gray", ["hamate"], "gray1918:fig228", 1, view="standard views", fig=228, lic=PD_LIC),
    src("gray-229-first-metacarpal", "gray", ["mc1"], "gray1918:fig229", 1, view="standard views", fig=229, lic=PD_LIC),
    src("gray-230-second-metacarpal", "gray", ["mc2"], "gray1918:fig230", 1, view="standard views", fig=230, lic=PD_LIC),
    src("gray-231-third-metacarpal", "gray", ["mc3"], "gray1918:fig231", 1, view="standard views", fig=231, lic=PD_LIC),
    src("gray-232-fourth-metacarpal", "gray", ["mc4"], "gray1918:fig232", 1, view="standard views", fig=232, lic=PD_LIC,
        status="held", reason="download: HTTP 429 on three HEAD attempts; re-probe"),
    src("gray-233-fifth-metacarpal", "gray", ["mc5"], "gray1918:fig233", 1, view="standard views", fig=233, lic=PD_LIC),
    src("gray-218-radius-epiphyses", "gray", ["radius"], "gray1918:fig218", 1, view="anterior", fig=218, lic=PD_LIC),
    src("gray-220-hand-dorsal", "gray", HAND, "gray1918:fig220", 1, merged=["gray1918-pl220-hand-volar"], view="dorsal",
        fig=220, lic=PD_LIC, reason="one plate (fig 220): the Commons caption says volar; the labels show dorsal"),
    src("usc-hand-mri-4subjects", "radiology", None, "usc-hand-mri:4subjects", 4,
        merged=["usc-hand-mri-4-subjects", "usc-hand-mri-dataset", "rad-usc-hand-mri-multipose"], status="refused",
        reason="All rights reserved (the site footer), against the CC BY 4.0 statement on the download page; the four copies are one row; voxel MRI with no segmentation, so no shape"),
    src("gray1918-pl422-wrist-transverse", "gray", None, "gray1918:fig422", None, view="transverse section", status="held",
        reason="download: HTTP 429 on repeated attempts, so the image could not be read; re-probe; checker: Refused on shape: the claimed structures (wrist carpal bones and distal radius and ulna in section) could not be verified from the image, the Commons category says 'plates of muscles', and the image could not be fetched (429). Licence is not the problem."),
    src("gray1918-text-hand-skeleton", "gray", None, "gray1918:text-hand", None, status="refused",
        reason="no shape: prose only (measures and names); no licence on the item"),
    src("nih-3dpx-017249-hand-wrist-gpl", "mesh", None, "nih3d-017249:hand-template", None, status="held",
        reason=GRAY_HELD_CLASS + "; the entry is GPLv3 (copyleft) and derived from a template"),
    src("commons-Wrist-dorsal", "images", None, "wrist-dorsal-illu:uploader", None, status="held",
        reason="download: HTTP 429 on four tries; re-probe"),
    src("commons-Carpals", "images", None, "carpals-jpg:uploader", None),
    src("commons-Pisiform", "images", None, "pisiform-jpg:uploader", None),
    src("wellcome-f66t4dd4", "images", None, "wellcome:f66t4dd4", 1),
    src("wellcome-amfjvg2v", "images", HAND, "wellcome:amfjvg2v", 1, merged=["wellcome-lairesse-1739-hand-plate"],
        lic=PD_LIC, reason="engraver credited as G. de Lairesse (1739); the radiology-search copy of the same item is merged here"),
    src("wellcome-jw68bhcf", "images", CARP_RA, "wellcome:jw68bhcf", 1, lic=PD_LIC),
    src("wellcome-rfk9n678", "images", HAND, "wellcome:rfk9n678", 1, lic=PD_LIC),
    src("wellcome-u4262c5h", "images", HAND, "wellcome:u4262c5h", 1, lic=PD_LIC),
    src("wellcome-rcgfhc24", "images", ARM + HAND, "wellcome:rcgfhc24", 1, lic=PD_LIC),
    src("wellcome-akvk9az3", "images", None, "wellcome:akvk9az3", None),
    src("wellcome-kmmdm6f6", "images", None, "wellcome:kmmdm6f6", None),
    src("wellcome-txa5xa7u", "images", None, "wellcome:txa5xa7u", None),
    src("wellcome-aeny9eze", "images", None, "wellcome:aeny9eze", None),
    src("wellcome-agrby9sy", "images", None, "wellcome:agrby9sy", None),
    src("wellcome-ufupwpny", "images", None, "wellcome:ufupwpny", None),
    src("wellcome-kjt6sgvx", "images", None, "wellcome:kjt6sgvx", None),
    src("zenodo-6614647-athens-long-bones", "mesh", ["ulna"], "athens-6614647:ulna", 1, lic=BY4),
    src("zenodo-3728255-forearm-mesh", "mesh", CARP_RA, "hamze-forearm:3728255", 1,
        merged=["zenodo-3728255-forearm-set", "zenodo-3728255-forearm-meshes"], lic=BY4,
        reason="one record (3728255): the set and the radiology-search copy are merged here; the metacarpal in the set is not named, so none is listed"),
    src("zenodo-5607291-febio-proximal-carpal-row", "mesh", ["scaphoid", "lunate", "capitate", "radius"], "febio-carpal:unknown", None,
        status="held", lic=BY4, upstream=UNCLEAR,
        reason="upstream unclear: the record does not say whose medical images the bones came from"),
    src("sketchfab-b1458050-wrist-anatomy-mdct", "mesh", None, "sketchfab-b1458050:wrist", None, status="refused",
        reason="no shape: the carpal bones are not named (the API gives no per-bone names); the model page returned 202 twice"),
    src("nih-3dpx-008089-third-metacarpal-capitate", "mesh", ["mc3", "capitate"], "nih3d-008089:rgventer", 1, status="held",
        lic=CC0, reason="download: 403 or HTML through this proxy; re-probe from a GitHub machine"),
    src("nih-3dpx-017237-healthy-adult-hand-template", "mesh", None, "hegde-template:27mri", None,
        merged=["nih-3dpx-017237-hand-template-mri"], reason=""),
    src("nih-3dpx-000456-hand-anatomy-print-kit", "mesh", None, "nih3d-000456:construct", None,
        merged=["nih-3dpx-000456-hand-print-kit"], reason=""),
    src("sketchfab-333266-bones-of-the-hand", "mesh", None, "sketchfab-333266:uploader", None),
    src("commons-accessory-bones-wrist-schematic", "radiology", None, "haggstrom:schematic-overlay", None),
    src("commons-sesamoid-fingers-schematic", "radiology", None, "haggstrom:schematic-overlay", None),
    src("commons-hand-dorsoplantar-31m", "radiology", MCS + HANDP + ["radius", "ulna"], "haggstrom:foot-31m", 1,
        merged=["commons-hand-lateral-31m", "commons-hand-oblique-31m", "commons-wrist-lateral-31m-uncropped",
                "commons-wrist-dorsoplantar-31m", "rad-commons-wrist-lateral-cc0"], lic=CC0, status="held",
        reason="download: the Commons page answered 429 on the first attempt; re-probe; one donor (the same 31-year-old man's radiographs): five views of the hand and wrist are one row; the carpal bones overlap in projection and are not listed"),
    src("mendeley-9kx5xp7h6d-v2-dynamic-wrist-mri", "radiology", CARP_RA, "sharafi-wrist-mri:cohort", None, lic=BY4,
        reason="admitted on the item-level CC BY 4.0 licence; the site footer reserves text-and-data-mining rights, the item licence governs"),
    src("commons-RightHumanAnteriorDistalRadiusUlnaCarpals", "images", CARP_RA, "goss-wrist-photo:1", 1, lic=PD_LIC,
        reason="the uploader's own release into the public domain; no contrary evidence on the page"),
    # ---- spine
    src("ct-lumbar-lumbarsr-zenodo-30", "ct", LUMB, "lumbarsr:30-dry-specimens", 30, lic=BY4),
    src("lumase-zenodo-7181338", "ct", LUMB, "lumase:one-hospital", None, merged=["ct-lumbar-lumase-zenodo-663"], lic=BY4,
        reason="L1 to L5 crops from one hospital's clinical CT; cases with fractures, implants or tumours are excluded"),
    src("medpelvis3d-zenodo-23290740", "ct", ["hip_bone", "sacrum"], "medpelvis3d:cohort", None, lic=BY4,
        reason="no normality statement: the record does not say the subjects are normal"),
    src("bonehub-vh-skeleton-ct", "ct", CERV + THOR + LUMB + ["sacrum"], "vhp:male+vhp:female", 2, status="held",
        derived="vhp-nlm-ct-male-female", upstream=UPSTREAM_VH, lic=BY4,
        reason="one donor one vote: the same two Visible Human cadavers vote as the direct ct row"),
    src("zenodo-8378504-thoracic-ct", "ct", None, "zenodo-8378504:thoracic", None,
        merged=["ct-thoracic-piorkowski-zenodo-8378504"], reason=""),
    src("lumvbcanseg-zenodo-8181250", "ct", LUMB, "lumvbcanseg:unknown", None, status="refused",
        reason="no shape: cancellous interior of L1 to L5 only; no cortical outline"),
    src("ctpelvic1k-zenodo-4588403", "ct", ["sacrum"], "ctpelvic1k:unknown", None, reason=""),
    src("dv-t12-landmarks-doi-10.7910-DVN-AJ3LGL", "ct", None, "dataverse-t12:landmarks", None, status="refused",
        reason="no shape: sparse Procrustes-aligned landmarks, not a surface or volume"),
    src("dv-l1-landmarks-doi-10.7910-DVN-TESZMN", "ct", None, "dataverse-l1:summary", None, status="refused",
        reason="no shape: summary statistics only, no per-specimen surfaces or landmark sets"),
    src("zenodo-8108354-thoracolumbar-meshes", "mesh", THOR + LUMB + ["sacrum", "hip_bone", "femur"], "rasouligandomani:42", 42,
        merged=["sci-data-2024-thoracolumbar-fe-10.1038-s41597-024-03351-8"], status="held", lic=BY4,
        reason="ethics and data-availability statement of the Sci Data 2024 article unread"),
    src("hra-pelvis-vh-v1.3", "mesh", ["hip_bone", "sacrum", "coccyx"], "vhp:male", 1, status="held", derived="vhp-nlm-ct-male-female",
        reason=VH_HELD + "; the purl answers 404 through this proxy"),
    src("hra-intervertebral-disk-vh-v1.0", "mesh", None, "vhp:male", 1, status="held", derived="vhp-nlm-ct-male-female",
        reason=VH_HELD + "; the purl answers 404 through this proxy; disks only"),
    src("nih3d-000307-vh-l1", "mesh", ["l1"], "vhp:male", 1, status="held", derived="vhp-nlm-ct-male-female", lic=BY4,
        reason=VH_HELD + "; the file is not located (the download route answers HTML)"),
    src("osu-sketchfab-spine-set", "mesh", CERV + THOR + LUMB + ["sacrum", "coccyx"], "osu-ecampus:column", None,
        reason=""),
    src("uncg-l5", "mesh", ["l5"], "sketchfab-uncg:specimens", 1, status="held", lic=BY4,
        reason=NOANON + "; specimen not stated: one key for the UNCG Imaging Lab"),
    src("uncg-lumbar", "mesh", None, "sketchfab-uncg:specimens", 1, status="held", lic=BY4,
        reason=NOANON + "; the level is not stated; specimen not stated: one key for the UNCG Imaging Lab"),
    src("uncg-sacrum", "mesh", ["sacrum"], "sketchfab-uncg:specimens", 1, merged=["img-sacrum-stl-uncg"], status="held", lic=BY4,
        reason=NOANON + "; specimen not stated: one key for the UNCG Imaging Lab"),
    src("ebauer-sacrum", "mesh", ["sacrum"], "sketchfab-bauer:elon", 1, status="held", lic=BY4,
        reason=NOANON + "; specimen not stated"),
    src("ebauer-t5t6", "mesh", None, "sketchfab-bauer:elon", 1, status="held", lic=BY4,
        reason=NOANON + "; the level is uncertain (T5 or T6); specimen not stated"),
    src("img-thoracic-stl-bauer", "mesh", None, "sketchfab-bauer:elon", 1, status="held", lic=BY4,
        reason="no anonymous fetch: the source profile answers 202 and the upload host 429; the level is not stated; specimen not stated"),
    src("img-lumbar-stl-bauer", "mesh", None, "sketchfab-bauer:elon", 1, status="held", lic=BY4,
        reason="no anonymous fetch: the source profile answers 202 and the upload host 429; the level is not stated; specimen not stated"),
    src("sketchfab-kontny-t11", "mesh", ["t11"], "sketchfab-kontny:varna", None, lic=BY4,
        reason="the licence is read from the item API; the file download needs an account token (401)"),
    src("sketchfab-kontny-t12", "mesh", ["t12"], "sketchfab-kontny:varna", None, lic=BY4,
        reason="the licence is read from the item API; the file download needs an account token (401)"),
    src("sketchfab-kontny-thoracica", "mesh", None, "sketchfab-kontny:varna", None, lic=BY4,
        reason="the licence is read from the item API; the level is not stated; the file download needs an account token (401)"),
    src("sketchfab-kontny-sacrum", "mesh", ["sacrum"], "sketchfab-kontny:varna", None, lic=BY4,
        reason="the licence is read from the item API; the file download needs an account token (401)"),
    src("sketchfab-pelvis-lumbar-dicom", "mesh", LUMB + ["sacrum", "coccyx"], "ramon-gonzalez:pelvis-dicom", None, reason=""),
    src("sketchfab-mri-pelvis-25f", "mesh", ["hip_bone", "sacrum", "coccyx"], "audreybyrd:25f", 1, lic=BY4,
        reason="one subject, MRI; the lumbar vertebrae are not level-labelled, so none is listed"),
    src("leeds-730-lumbar-input-stl", "mesh", LUMB, "leeds-730:14-lumbar", 14, lic=BY4,
        merged=["ct-lumbar-leeds-microct-14"],
        reason="donor terms not stated: the micro-CT donor terms are not on the record; the levels are not stated; the micro-CT copy (ct-lumbar-leeds-microct-14) is the same Zenodo record and donor, merged here"),
    src("figshare-3493643-dried-lumbar-vertebrae-models", "mesh", LUMB, "bennani-dried-lumbar:86", None, lic=BY4, status="held",
        addr="https://ndownloader.figshare.com/files/9438925",
        reason="download: HEAD on the file answered 403, a ranged GET of bytes 0-1023 answered 206; re-probe; dried bones, lumbar only; the levels are not stated per file"),
    src("zen-nhanes2-spine-xray-labels-10223910", "radiology", CERV + LUMB, "nhanes2:radiographs", None, reason=""),
    src("ds005616-whole-spine-t1", "radiology", None, "ds005616:60", 60, reason=""),
    src("gray-fig97-sacrum-coccyx-lateral", "gray", ["sacrum", "coccyx"], "gray1918:fig97", 1, view="lateral", fig=97, lic=PD_LIC,
        status="held", reason="download: the Commons imageinfo API answered 429, so the licence was read from the file page HTML; re-probe"),
    src("gray-fig95-sacrum-pelvic", "gray", ["sacrum"], "gray1918:fig95", 1, view="pelvic (anterior)", fig=95, lic=PD_LIC,
        status="held",
        reason="download: the Commons imageinfo API answered 429 (rate limited), so the licence was read from the file page; re-probe; the shape is read from the Commons title only, the image body not viewed"),
    src("gray-fig96-sacrum-dorsal", "gray", ["sacrum"], "gray1918:fig96", 1, view="dorsal", fig=96, lic=PD_LIC),
    src("gray-fig98-sacrum-base", "gray", ["sacrum"], "gray1918:fig98", 1, view="base", fig=98, lic=PD_LIC),
    src("gray-fig100-coccyx", "gray", ["coccyx"], "gray1918:fig100", 1, view="standard views", fig=100, lic=PD_LIC),
    src("gray-fig99-sacrum-median-section", "gray", ["sacrum"], "gray1918:fig99", 1, view="median section", fig=99, lic=PD_LIC,
        status="held", reason="download: HTTP 429 on three attempts; re-probe"),
    src("gray-fig111-vertebral-column-lateral", "gray", None, "gray1918:fig111", 1, view="lateral", fig=111, lic=PD_LIC,
        status="probe",
        reason="passes on its age (G5): no artist is named, so the plate's age decides; the checker refused it on the editor W. H. Lewis's death year, which G5 does not count (checker: 'The 1918 edition's editor, Warren Harmon Lewis (1870-1964, per Wikipedia), died 62 years ago, which fails the owner's 70-year test for authors')"),
    src("gray-fig113-thorax-back", "gray", None, "gray1918:fig113", 1, view="back", fig=113, lic=PD_LIC,
        status="held", reason="download: HTTP 429 on three attempts; re-probe; not viewed: its verdict does not confirm the vertebrae from the image (G6), so shapes are null"),
    src("gray-text-vertebral-column-measures", "gray", None, "gray1918:text-vertebral", None, status="refused",
        reason="no shape: text measures of lengths and curves, not a shape; no licence on the item"),
    src("gray-text-sacrum-coccyx-sex", "gray", None, "gray1918:text-sacrum", None, status="refused",
        reason="no shape: text on the sex differences of the sacrum and coccyx; no licence on the item"),
    src("sketchfab-tcia-sacrum-unverified", "mesh", None, "tcia-sacrum:unverified", None, status="held",
        reason=GRAY_HELD_CLASS + "; the model page answers 202 with an empty body"),
    src("img-thor-lateral-cuni", "images", None, "cuni-collection:specimens", 1, merged=["img-thor-below-cuni", "img-thor-top-cuni"], lic=CC0,
        status="held", reason="download: HTTP 429 on the file (blocked, not confirmed); re-probe; three views of one collection vertebra are one row; the level is not stated; specimen not stated: one key for the Charles University collection"),
    src("img-lumb-superior-cuni", "images", None, "cuni-collection:specimens", 1, merged=["img-lumb-lateral-cuni"], lic=CC0,
        status="held", reason="download: HTTP 429 on the file (blocked, not confirmed); re-probe; two views of one collection vertebra are one row; the level is not stated; specimen not stated: one key for the Charles University collection"),
    src("img-sacrum-ant-cuni", "images", ["sacrum"], "cuni-collection:specimens", 1,
        merged=["img-sacrum-caudal-cuni", "img-sacrum-lateral-cuni", "img-sacrum-post-cuni"], lic=CC0, status="held",
        reason="download: HTTP 429 on the file (blocked, not confirmed); re-probe; four views of one collection sacrum are one row; specimen not stated: one key for the Charles University collection"),
    src("img-gerrish-1902-137", "images", None, "gerrish-1902:fig137", 1, view="upper surface", lic=PD_LIC, status="held",
        reason="download: HTTP 429 on the file (blocked, not confirmed); re-probe; the level of the thoracic vertebra is not stated"),
    src("img-dixon-1912-008", "images", None, "dixon-1912:fig008", 1, view="above and side", lic=PD_LIC, status="held",
        reason="download: HTTP 429 on the file (blocked, not confirmed); re-probe; the level of the thoracic vertebra is not stated"),
    src("img-dixon-1912-002", "images", None, "dixon-1912:fig002", 1, view="above and side", lic=PD_LIC, status="held",
        reason="download: HTTP 429 on the file (blocked, not confirmed); re-probe; the level of the lumbar vertebra is not stated"),
    src("img-dixon-1912-011", "images", None, "dixon-1912:fig011", 1, view="above and side", lic=PD_LIC, status="held",
        reason="download: HTTP 429 on the file (blocked, not confirmed); re-probe; the level of the lumbar vertebra is not stated"),
    src("img-gerrish-1902-140", "images", None, "gerrish-1902:fig140", 1, view="above", lic=PD_LIC, status="held",
        reason="download: HTTP 429 on the file (blocked, not confirmed); re-probe; the level of the lumbar vertebra is not stated"),
    src("img-braus-1921-45", "images", None, "braus-1921:fig45", None, status="held",
        reason="download: HTTP 429 on the file, so the image could not be read; re-probe; checker: Licence is public domain and would pass; refused because the structure claim could not be verified and the download was blocked by 429."),
    src("img-720-sacrum-coccyx", "images", ["sacrum", "coccyx"], "openstax-720:sacrum", None, reason=""),
    src("img-blausen-0618-lumbar", "images", None, "blausen-0618:lumbar", None, reason=""),
    # ---- ossicles
    src("ct-nlm-vhp-female-ct", "ct", ALL120, "vhp:female", 1, status="held", derived="vhp-nlm-ct-male-female",
        reason=VH_HELD + " (the female is one of the two donors of vhp-nlm-ct-male-female, which votes); written agreement unread: the female README points to a written licence agreement, not to the NLM terms"),
    src("openear-zenodo-1473724-mesh", "mesh", MAL_INC_STA, "openear:8", 8, derived="openear-temporal-bones",
        look="openear-zenodo-1473724", status="held", lic=BY4,
        reason="one donor one vote: the eight temporal bones of this record vote as openear-temporal-bones (head), the row it is derived from"),
    src("figshare-22211893-microct-oct-cadaver", "ct", MAL_INC_STA, "farrell-oct:cadaver", 1, lic=BY4,
        reason="one cadaveric middle ear; the ossicle segmentations are asserted by the item, not seen"),
    src("figshare-26866924-oct-ct-fusion-scenes", "ct", ["malleus", "incus", "stapes"], "wang-oct-ct:case-I", 1, lic=BY4,
        reason="case I (the healthy control) only; cases II and III are excluded"),
    src("figshare-28800872-incus-landmarks", "ct", None, "millard-incus:53", 53, merged=["figshare28800872-incus-landmarks"],
        status="refused", reason="no shape: landmark coordinates only (Slicer markups); no surface or volume"),
    src("thiel-microct-jorl-2021-figures", "ct", None, "thiel-jorl:figures", None, status="refused",
        reason="no shape: 2D figures only; no volume, mesh or scale"),
    src("plos-one-2024-elephant-human-microct-fig2", "ct", None, "plos-elephant:fig2", None, status="refused",
        reason="no shape: one 2D figure, and the elephant content is a species mix"),
    src("mdpi-osteology-2023-microct-middle-ear", "ct", None, "mdpi-osteology:figs", None, status="refused",
        reason="no shape: 2D figures only (renders), with no volume or mesh data"),
    src("gray1918-p916-malleus", "gray", ["malleus"], "gray1918:fig916", 1, view="left malleus", fig=916, lic=PD_LIC),
    src("gray1918-p917-incus", "gray", ["incus"], "gray1918:fig917", 1, view="left incus", fig=917, lic=PD_LIC,
        status="held", reason="download: HEAD 429 (rate limit, text/html) on the Commons upload host, though a ranged GET of bytes 0-1023 returned 206; re-probe"),
    src("gray1918-p918-stapes", "gray", ["stapes"], "gray1918:fig918", 1, view="left stapes", fig=918, lic=PD_LIC),
    src("spalteholz-handatlas-1923-v3", "images", MAL_INC_STA, "spalteholz:1923-v3", None, lic=PD_LIC,
        reason="the editor and translator (Barker) has no death year in the source: stated as unknown; Spalteholz d. 1940"),
    src("sobotta-atlas-1914-ossicles-793-799", "images", MAL_INC_STA, "sobotta-1914:fig793-799", None, reason=""),
    src("sobotta-1909-sobo-793", "images", ["malleus"], "sobotta-1909:fig793", 1, status="held", lic=PD_LIC,
        reason="download: HTTP 429 on the Commons file; re-probe; the illustrator is not named, so the plate's 1909 date decides"),
    src("sobotta-1909-sobo-794", "images", ["malleus"], "sobotta-1909:fig794", 1, status="held", lic=PD_LIC,
        reason="download: HTTP 429 on the Commons file; re-probe; the illustrator is not named, so the plate's 1909 date decides"),
    src("sobotta-1909-sobo-795", "images", ["malleus"], "sobotta-1909:fig795", 1, status="held", lic=PD_LIC,
        reason="download: HTTP 429 on the Commons file; re-probe; the illustrator is not named, so the plate's 1909 date decides"),
    src("sobotta-1909-sobo-796", "images", ["incus"], "sobotta-1909:fig796", 1, status="held", lic=PD_LIC,
        reason="download: HTTP 429 on the Commons file; re-probe; the plate's 1909 date decides"),
    src("sobotta-1909-sobo-797", "images", ["incus"], "sobotta-1909:fig797", 1, status="held", lic=PD_LIC,
        reason="download: HTTP 429 on the Commons file; re-probe; the illustrator is not named, so the plate's 1909 date decides"),
    src("sobotta-1909-sobo-798", "images", ["stapes"], "sobotta-1909:fig798", 1, merged=["sobotta-1909-commons-798-799"],
        status="held", lic=PD_LIC,
        reason="download: HTTP 429 on the Commons file; re-probe; the illustrator is not named, so the plate's 1909 date decides"),
    src("sobotta-1909-sobo-799", "images", ["stapes"], "sobotta-1909:fig799", 1, status="held", lic=PD_LIC,
        reason="download: HTTP 429 on the Commons file; re-probe; the illustrator is not named, so the plate's 1909 date decides"),
    src("sobotta-1909-sobo-800", "images", MAL_INC_STA, "sobotta-1909:fig800", 1, status="held", lic=PD_LIC,
        reason="download: HTTP 429 on the Commons file; re-probe; the illustrator is not named, so the plate's 1909 date decides"),
    src("ingrassia-ingrassia-3", "images", MAL_INC_STA, "ingrassia:fig3", 1, merged=["commons-ingrassia-3"], status="held", lic=PD_LIC,
        reason="download: Commons 429; re-probe"),
    src("ingrassia-stapes", "images", ["stapes"], "ingrassia:stapes", 1, status="held", lic=PD_LIC,
        reason="download: Commons 429; re-probe"),
    src("illu-seer-ossicles-jpg", "images", MAL_INC_STA, "seer-illu:auditory", 1,
        merged=["illu-seer-ossicles-svg", "commons-illu-auditory-ossicles"], reason="one Commons file (File:Illu_auditory_ossicles.jpg) and one donor: the SEER copy and the Commons copy are one row"),
    src("blausen-0330-middle-ear", "images", None, "blausen-0330:middle-ear", None, status="refused",
        reason="no shape: a stylised cartoon with no reliable 3D proportions; the site terms are unread"),
    src("liverpool-malleus-flickr", "images", None, "liverpool-hls:malleus", None, reason=""),
    src("sketchfab-jeb246-ossicles", "mesh", None, "sketchfab-jeb246:ossicles", None, reason=""),
]


ALLOWED_PROBE = {"PD", "CC0-1.0", "CC-BY-3.0", "CC-BY-4.0", "US-Gov-PD", "MIT"}
MODALITY = {"gray": "drawing", "images": "picture", "radiology": "radiograph or MRI", "ct": "CT", "mesh": "surface mesh"}


def hso_rows():
    """Rows of the three regions. The status is the entry's own, else probe for an admitted licence and refused
    otherwise; a refusal's reason is the checker's words; a probe is never admitted (no trace is committed)."""
    out = []
    for s in BIG:
        vs = []
        for i in [s["look"] or s["id"]] + s["merged"]:
            vs += VER.get(i, [])
        if not vs:
            raise SystemExit("no verdict for " + s["id"])
        regions = sorted({v["_reg"] for v in vs})
        licence = s["lic"] or lic_of(vs)
        adm = any(v.get("admitted") for v in vs)
        status = s["status"] or ("probe" if adm and licence in ALLOWED_PROBE else "refused")
        if status == "held" and not s["reason"]:
            raise SystemExit("held without a reason: " + s["id"])
        parts = []
        if status == "probe":
            parts.append("checker-admitted; file not yet fetched and hashed on a runner")
        if s["reason"]:
            parts.append(s["reason"])
        if status == "refused" and not s["reason"]:
            parts.append("checker: " + (vs[0].get("problems") or "refused")[:300])
        addr = s["addr"] or (vs[0].get("evidence_url") or "").split(" ; ")[0].split(" (")[0].strip() or None
        if addr and "commons.wikimedia.org/wiki/File:" in addr:
            addr = "https://commons.wikimedia.org/wiki/Special:FilePath/" + addr.split("File:", 1)[1]
        if status == "probe" and not addr:
            status = "held"
            parts.append("no address")
        shapes = s["shapes"]
        if shapes is not None:
            shapes = sorted(set(shapes), key=lambda x: ALL120.index(x))
        extra = {"licence": licence, "licence_url": LIC_URL.get(licence),
                 "upstream": s["upstream"] or {"status": "none", "ids": []},
                 "fetch": {"kind": "url", "address": addr} if addr else None,
                 "view": s["view"], "modality": MODALITY[s["cls"]]}
        if s["fig"] is not None:
            extra["figure"] = str(s["fig"])
        # every Gray 1918 plate and text is derived from the book's scan row, as the base's gray rows are (G3)
        derived = s["derived"] or (GRAY_SCAN_ID if s["cls"] == "gray" else None)
        out.append(make_source(s["id"], s["cls"], shapes, s["donor"], s["donors"], status, "; ".join(parts),
                               list(s["merged"]), derived, regions, vs, extra))
    return out


# FOURTH CUT (G2, G3): a Sketchfab download needs an account token, so a source whose fetch address is on Sketchfab
# is held with NOANON at the head of its reason (or refused). A probe or admitted row becomes held here.
SKETCHFAB_FETCH = re.compile(r"^https?://(?:[\w-]+\.)?(?:sketchfab\.com|skfb\.ly)/", re.I)
PROBE_NOTE = "checker-admitted; file not yet fetched and hashed on a runner"


def sketchfab_holds(rows):
    for r in rows:
        if r["kind"] != "source" or not SKETCHFAB_FETCH.match(str((r.get("fetch") or {}).get("address") or "")):
            continue
        if r["status"] == "refused" or (r["status"] == "held" and "no anonymous fetch" in r["status_reason"]):
            continue
        reason = r["status_reason"].replace(PROBE_NOTE, "").strip("; ")
        r["status"] = "held"
        r["status_reason"] = NOANON + ("; " + reason if reason else "")
    return rows


# FOURTH CUT (G3, one source, one row): each pair is (the row that leaves the list, its host, what the two share).
# The host keeps its id, status, class, donor key, fetch and derived_from; it gains the other id and that row's merged
# list, its regions and its shapes (a Gray plate keeps its own shapes: its verdict viewed the plate). Its status_reason
# is appended, and a held or refused other row's reason is quoted after the merge note.
ONE_SOURCE = [
    ("gray1918-occipital-parietal-frontal", "gray1918-fig129-130", "the Commons file Gray129.png"),
    ("gray1918-temporal", "gray1918-fig137-138-141", "the Commons file Gray137.png"),
    ("gray1918-sphenoid-ethmoid", "gray1918-fig145-146-147", "the Commons file Gray145.png"),
    ("gray1918-nasal-lacrimal-zygomatic-palatine", "gray1918-fig155-156", "the Commons file Gray155.png"),
    ("gray1918-maxilla-palate", "gray1918-fig157-158", "the Commons file Gray157.png"),
    ("gray1918-tmj", "gray1918-fig309", "the Commons file Gray309.png"),
    ("gray1918-muscles-mastication", "gray1918-fig382", "the Commons file Gray382.png"),
    ("fig-tmj-subluxation-ceph", "figshare-tmj-pano-sancar", "the figshare record 28665539"),
    ("fig-opg-3000", "figshare-pano3000", "the figshare record 32812913"),
    ("fig-ufba425-opg", "figshare-ufba425", "one repository, the GitHub project IvisionLab/dental-image"),
    ("sketchfab-jagake-full-skull", "sf-jagake-ct-cervical", "the Sketchfab model a69cb39385ae4cbbad7962a816fd8c06, one of the three the cervical row lists"),
    ("nih3d-016835-spine-c1-c7", "nih3d-016835", "the NIH 3D entry 3DPX-016835"),
    ("nih3d-016838-skeleton", "nih3d-016838", "the NIH 3D entry 3DPX-016838"),
    ("gray1918-ia-fulltext", "gray1918-archive-scan", "the one archive.org item anatomyofhumanbo1918gray (its metadata)"),
    ("gray1918-text-archive", "gray1918-archive-scan", "the one archive.org item anatomyofhumanbo1918gray (its metadata)"),
    ("bonehub-vh-skeleton-ct", "bonehub-vh-skull-meshes", "one Hugging Face dataset, BoneHub/visible-human-3d-models"),
]


def united(a, b):
    """The union of two shape lists, in the bones' order; null stays null when both are null."""
    if a is None and b is None:
        return None
    return sorted(set(a or []) | set(b or []), key=lambda x: ALL120.index(x) if x in ALL120 else len(ALL120))


def one_source_merges(rows):
    idx = {r["id"]: r for r in rows}
    for other, host, shared in ONE_SOURCE:
        o, h = idx[other], idx[host]
        h["merged"] = sorted(set(h.get("merged", []) + [other] + list(o.get("merged") or [])))
        h["region"] = sorted(set(h.get("region") or []) | set(o.get("region") or []))
        if not host.startswith("gray1918-fig"):
            h["shapes"] = united(h["shapes"], o["shapes"])
        note = "merged %s: one source (%s)" % (other, shared)
        if o["status"] in ("held", "refused"):
            note += "; " + (o["status_reason"] or "").rstrip(".")
        base = (h["status_reason"] or "").rstrip(".")
        h["status_reason"] = (base + "; " + note).strip("; ")
    rows[:] = [r for r in rows if r["id"] not in {o for o, _, _ in ONE_SOURCE}]
    return rows


def hso_repairs(rows):
    """Copies of earlier rows: the verdicts of the three regions that name a source already in the base ledger are
    merged into that row (its id stays; merged, region and status_reason only grow)."""
    idx = {r["id"]: r for r in rows}

    def merge_into(host, ids):
        r = idx[host]
        r["merged"] = sorted(set(r.get("merged", []) + list(ids)))
        regs = set(r.get("region") or [])
        for i in ids:
            regs |= {v["_reg"] for v in VER.get(i, [])}
        r["region"] = sorted(regs)

    merge_into("vhp-nlm-ct-male-female", ["ct-nlm-vhp-male-head-ct", "nlm-visible-human-ct-male-female"])
    v = idx["vhp-nlm-ct-male-female"]
    v["status_reason"] += ("; the checker's copyright doubt on nlm-visible-human-ct-male-female: 'Copyright status not "
                           "confirmed as public domain for this item (NLM disclaims it)'; the ossicle and spine copies of "
                           "the NLM CT are merged here")
    # G3: the hand copy of the Gray 1918 archive (same archive.org item, same donor key) is one row with the base row
    merge_into("gray1918-archive-scan", ["gray-1918-scan-archive"])
    idx["gray1918-archive-scan"]["status_reason"] += ("; the hand copy gray-1918-scan-archive (same archive.org item, same "
                                                      "donor key gray1918:archive-scan) is merged here")
    # G3: the spine copy is the same Zenodo record (4299140) and donor as the base row
    merge_into("spine-generic-multi-subject", ["spine-generic-multi-subject-mri"])
    idx["spine-generic-multi-subject"]["status_reason"] += ("; the spine copy spine-generic-multi-subject-mri (the same Zenodo "
                                                            "record 4299140, donor spine-generic:multi) is merged here; its verdict "
                                                            "refused the zip for no usable shape, so this row's fetch is re-read")
    # G3 (second cut): the ossicle copy is the same Zenodo record (1473724) and donor (openear:8) as the head row
    merge_into("openear-temporal-bones", ["openear-zenodo-1473724"])
    idx["openear-temporal-bones"]["status_reason"] += ("; the ossicle copy openear-zenodo-1473724 (the same Zenodo record "
                                                       "1473724, donor openear:8) is merged here, so the eight temporal bones vote once")
    # G3 (second cut): the hand search's NIH 3DPX files are files of the base row's address (016807 to 016815)
    merge_into("nih3d-016807-016815-upper-limb", ["nih-3dpx-016807-upper-left-extremity", "nih-3dpx-016810-ulna-right",
                                                  "nih-3dpx-016811-radius-right", "nih-3dpx-016814-hand-bone-files",
                                                  "nih-3dpx-016815-wrist-bones-full-hand"])
    idx["nih3d-016807-016815-upper-limb"]["status_reason"] += ("; the hand search's copies 3DPX-016807, -016810, -016811, "
                                                               "-016814 and -016815 are files of this row's address (016807 "
                                                               "to 016815) and are merged here; download: 403 AccessDenied "
                                                               "through the proxy on those files; re-probe from a GitHub machine")
    # G3 (third repair): one Wellcome work, one row. The hand search's copies of the same works are merged into the
    # foot rows they share a work with (same works id, same donor); their hand shapes are added to the host row, and the
    # verdict that refused a copy is quoted in the host's status_reason, never dropped.
    def absorb(host, ids, shapes=()):
        merge_into(host, ids)
        r = idx[host]
        if shapes:
            r["shapes"] = sorted(set((r["shapes"] or []) + list(shapes)), key=lambda x: ALL120.index(x))
    absorb("wellcome-bell-engraving", ["wellcome-wepudm58"], HAND)
    idx["wellcome-bell-engraving"]["status_reason"] += ("; the hand search's copy wellcome-wepudm58 (the same Wellcome work, "
                                                        "works/wepudm58, donor wellcome:wepudm58) is merged here: its hand "
                                                        "shapes are added, one donor")
    absorb("wellcome-zeller-1833", ["wellcome-xy2c6hpg"], HAND)
    idx["wellcome-zeller-1833"]["status_reason"] += ("; the hand search's copy wellcome-xy2c6hpg (the same Wellcome work, "
                                                     "works/xy2c6hpg, donor wellcome:xy2c6hpg) is merged here: its hand "
                                                     "shapes are added, one donor")
    absorb("wellcome-mongredien-1880", ["wellcome-fkt5hhmq"])
    idx["wellcome-mongredien-1880"]["status_reason"] += ("; the hand search's copy wellcome-fkt5hhmq (the same Wellcome work, "
                                                         "works/fkt5hhmq) is merged here; its verdict refused it, and the "
                                                         "refusal stands quoted: 'checker: Refused. Date ca. 1880 is too recent "
                                                         "for the term to be safe by the age argument, and the author's death "
                                                         "year was not checked.' The admission above is the foot search's")
    absorb("gray1918-thorax-spalteholz-112-114", ["gray-fig112-thorax-front"])
    idx["gray1918-thorax-spalteholz-112-114"]["status_reason"] += ("; the spine search's copy gray-fig112-thorax-front (the same "
                                                                   "Commons file Gray112.png, donor gray1918:fig112) is merged "
                                                                   "here; its verdict refused it, quoted: 'checker: Refused: no "
                                                                   "usable spine shape from the front. Licence and download are "
                                                                   "otherwise fine. Image body not viewed.' Spine shapes are not "
                                                                   "added to this row")
    merge_into("ct-totalseg-v3", ["totalsegmentator-v3-zenodo22688904"])
    merge_into("halle-microct-skull", ["zenodo-6108435-halle-skull-microct", "zenodo6108435-microct-skull"])
    # FOURTH CUT: the Sketchfab holds first (the merges quote the reasons they hold), then one source, one row
    sketchfab_holds(rows)
    one_source_merges(rows)
    return rows


def mend(rows):
    """Drops the full stop of '.;' and collapses ';;' in every status_reason (the two base rows that hold them)."""
    for r in rows:
        s = r.get("status_reason") or ""
        while ".;" in s or ";;" in s:
            s = s.replace(".;", ";").replace(";;", ";")
        r["status_reason"] = s
    return rows




def build():
    rows = []
    used = set()
    # ---- foot rows (earlier table): keep its fields
    for r in foot_rows():
        vs = []
        for i in [r["id"]] + list(r.get("merged", [])):
            vs += VER.get(i, [])
        used.add(r["id"])
        for m in r.get("merged", []):
            used.add(m)
        row = {
            "kind": r.get("kind", "source"), "id": r["id"], "class": r["cls"], "shapes": r["shapes"],
            "donor": r["donor"], "donors": r.get("donors"), "derived_from": r.get("derived"), "member_of": r.get("member"),
            "status": r["status"], "status_reason": r.get("reason") or "", "title": r.get("title"),
            "creators": r.get("creators") or None, "url": r.get("url") or None,
            "fetch": r.get("fetch"), "sha256": r.get("sha256"), "bytes": r.get("bytes"),
            "licence": r.get("licence"), "licence_url": LIC_URL.get(r.get("licence")),
            "licence_evidence": (vs[0].get("evidence_url") if vs else None) or r.get("url"),
            "licence_read": READ, "upstream": r.get("upstream"),
            "sex": r.get("sex"), "age": r.get("age"), "sides_in_view": r.get("sides"), "posture": r.get("posture"),
            "modality": r.get("modality"), "resolution_mm": r.get("res"), "units_stated": r.get("units"),
            "view": r.get("view"), "calibrated_mm_per_px": None, "trace": r.get("trace"), "erase": [],
            "credit": credit_of(vs) or r.get("credit"), "region": sorted({v["_reg"] for v in vs}) or ["foot"],
            "merged": list(r.get("merged", [])), "gives": r.get("gives", ""),
        }
        if r.get("sha"):
            row["sha256"] = r["sha"]
            row["bytes"] = r["bytes"]
        rows.append(row)
    # ---- head and whole rows
    for (id, cls, shapes, donor, donors, ov, merged, derived, reason) in HW:
        if id in used:
            continue
        vs = []
        for i in [id] + list(merged):
            vs += VER.get(i, [])
        if not vs:
            raise SystemExit("no verdict for " + id)
        used.add(id)
        for m in merged:
            used.add(m)
        donor = donor or ("gray1918:" + id[len("gray1918-"):])
        regions = sorted({v["_reg"] for v in vs})
        if id.startswith("gray1918-") and id != GRAY_SCAN_ID:
            n = re.search(r"fig(\d+)", id)
            plate = int(n.group(1)) if n else None
        else:
            plate = None
        licence = lic_of(vs)
        if id in ("gray1918-cervical-plates",):
            plate = 84
        if id == "gray1918-thorax-spalteholz-112-114":
            plate = 112
        if id == "gray1918-myology-plates":
            plate = 409
        if cls == "gray" and id.startswith("gray1918-") and id not in ("gray1918-ia-fulltext", "gray1918-text-archive", "gray1918-archive-scan", "gray1918-bartleby-107"):
            licence = "PD"
            if id == "gray1918-teeth":
                licence = "PD"
        # verdict-level status
        adm = any(v.get("admitted") for v in vs)
        if ov:
            status = ov
        elif not adm:
            status = "refused"
        elif licence is None and unversioned_by(vs):
            status = "held"
            reason = "licence version unread"
        elif licence is None or licence not in ("PD", "CC0-1.0", "CC-BY-3.0", "CC-BY-4.0", "US-Gov-PD", "MIT"):
            status = "refused"
        else:
            status = "probe"
        reason_parts = []
        if status == "refused":
            reason_parts.append("checker: " + (vs[0].get("problems", "")[:300] if vs else "no verdict"))
            if adm and licence is None:
                reason_parts = ["licence not read: the verdict does not state the version of its CC BY licence (13.2 allows only versioned allow-set names)"]
            if licence is None or licence not in ("PD", "CC0-1.0", "CC-BY-3.0", "CC-BY-4.0", "US-Gov-PD", "MIT"):
                reason_parts.append("licence not read as an allowed licence (%s)" % licence)
        if status == "held" and reason:
            reason_parts.append(reason)
        if status == "admitted" and reason:
            reason_parts.append(reason)
        if status == "probe":
            reason_parts.append("checker-admitted; file not yet fetched and hashed on a runner")
            if reason:
                reason_parts.append(reason)
        if status == "refused" and not adm and not reason_parts:
            reason_parts.append("checker refused")
        if status == "held" and not reason:
            reason_parts.append(reason or "")
        if status in ("held",) and reason and reason not in reason_parts:
            reason_parts.append(reason)
        # fetch
        addr = vs[0].get("evidence_url") if vs else None
        if addr:
            addr = addr.split(" ; ")[0].split(" (")[0].strip()
        if id == "bodyparts3d-2025-cc-by":
            addr = "https://dbarchive.biosciencedbc.jp/data/bodyparts3d/LATEST/isa_BP3D_4.0_obj_99.zip"
        if cls == "gray" and plate is not None and id.startswith("gray1918-") and id != GRAY_SCAN_ID:
            addr = "https://commons.wikimedia.org/wiki/Special:FilePath/Gray%d.png" % plate
        if ("nih3d" in id or any("nih3d" in m for m in merged)) and not donor.startswith("vhp") and status in ("probe", "admitted"):
            status = "held"
            reason_parts.append("upstream unclear: the CT the surfaces were cut from is not stated on the NIH 3D entry (13.2; CONSENSUS-PILOT.md section 1)")
        if addr and "sketchfab.com" in addr and adm and not ov:
            status = "held"
            reason_parts = ["no anonymous fetch: the licence checker admitted this item (" + str(licence) + "); the Sketchfab download API answers 401 without a login" + ("; " + reason if reason else "")]
        if addr and "sketchfab.com" in addr and not adm:
            reason_parts = ["refused by the licence checker: " + ((vs[0].get("problems") or "")[:300] if vs else "no verdict")]
        if status == "held" and "no anonymous fetch" not in " ".join(reason_parts) and "upstream" not in " ".join(reason_parts) and "8.3" not in " ".join(reason_parts) and "licence" not in " ".join(reason_parts) and "Visible" not in " ".join(reason_parts):
            pass
        if status == "probe" and addr is None:
            status = "held"
            reason_parts.append("no address")
        fetch = {"kind": "url", "address": addr} if addr else None
        if cls == "gray" and plate is not None and status != "refused" and id != GRAY_SCAN_ID:
            fetch = {"kind": "url", "address": addr}
        upstream = {"status": "none", "ids": []}
        if derived == "vhp-nlm-ct-male-female":
            upstream = {"status": "stated", "ids": ["Visible Human Project (U.S. National Library of Medicine)"]}
        if id.startswith("gray1918-") and id != GRAY_SCAN_ID and cls == "gray":
            upstream = {"status": "stated", "ids": ["gray1918-scan"]}
        if "nih3d" in id and status == "held" and ("upstream unclear" in " ".join(reason_parts) or reason == "licence version unread"):
            upstream = {"status": "unclear", "ids": []}
        extra = {"derived_from": derived, "licence": licence, "licence_url": LIC_URL.get(licence), "upstream": upstream,
                 "fetch": fetch}
        # the NLM Terms are read on the CT row itself; other Visible Human surfaces take the licence their own
        # verdict states (CC BY 4.0 where it gives 4.0, else unversioned and held)
        if id == "vhp-nlm-ct-male-female":
            extra["licence"] = "US-Gov-PD"
            extra["licence_url"] = LIC_URL["US-Gov-PD"]
        row = make_source(id, cls, shapes, donor, donors, status, "; ".join(p for p in reason_parts if p), merged, derived,
                          regions, vs, extra)
        if row["status"] == "held" and row["licence"] is None and unversioned_by(vs) and "licence version unread" not in row["status_reason"]:
            row["status_reason"] = (row["status_reason"] + "; licence version unread").strip("; ")
        if plate is not None and cls == "gray":
            row["figure"] = str(plate)
        if id == "bodyparts3d-2025-cc-by":
            row["gives"] = ("the whole skeleton, C1 to C7 and every bone the model segments, from one adult male model; "
                            "both 4.0 OBJ archives of the ruling: isa_BP3D_4.0_obj_99.zip (the address) and "
                            "partof_BP3D_4.0_obj_99.zip")
        if status == "refused" and "upstream" in row and row["upstream"]["status"] == "unclear":
            pass
        rows.append(row)
    # ---- hand, spine and ossicles rows (the decisions table BIG)
    rows.extend(hso_rows())
    # ---- reference row: the Gray 1918 scan
    rows.append({
        "kind": "reference", "id": GRAY_SCAN_ID, "class": "gray", "shapes": [], "concerns": "the book the Gray plates derive from; no shape of its own",
        "donor": "gray1918:book", "donors": None, "derived_from": None, "member_of": None, "status": "admitted",
        "status_reason": "reference only: the plates' traces are committed, so no build fetches the scan",
        "title": "Anatomy of the Human Body, H. Gray, 20th ed. (W. H. Lewis, ed.), Lea & Febiger, Philadelphia, 1918",
        "creators": "Henry Gray; Warren Harmon Lewis (editor)", "url": "https://archive.org/details/anatomyofhumanbo1918gray",
        "fetch": {"kind": "reference", "address": "https://archive.org/download/anatomyofhumanbo1918gray/anatomyofhumanbo1918gray.pdf"},
        "sha256": "845fc365d23451d9f8c5a676035855e11948efcdfb1c5acd5744396ffcf3254c", "bytes": 139273607,
        "licence": "PD", "licence_url": LIC_URL["PD"], "licence_evidence": "https://commons.wikimedia.org/wiki/File:Gray382.png",
        "licence_read": READ, "upstream": {"status": "none", "ids": []}, "sex": None, "age": None, "sides_in_view": None,
        "posture": None, "modality": "drawing", "resolution_mm": None, "units_stated": None, "view": None,
        "calibrated_mm_per_px": None, "trace": None, "erase": [], "credit": "Henry Gray; Warren Harmon Lewis (1918)",
        "region": ["foot", "head", "whole"], "merged": [], "gives": "the book the plate rows derive from; no shape of its own",
    })
    for r in rows:
        if r["kind"] == "source" and r["status"] != "probe":
            r["status_reason"] = r["status_reason"].replace("checker-admitted; file not yet fetched and hashed on a runner", "").strip("; ")
        if r["kind"] == "source" and r["shapes"] == [] and not r.get("concerns"):
            r["concerns"] = r.get("gives") or "concerns no bone: " + (r.get("status_reason") or "see the verdict")
        if r["kind"] == "source" and r["status"] == "refused" and not r["status_reason"]:
            v = (VER.get(r["id"]) or [{}])[0]
            r["status_reason"] = "checker: " + (v.get("problems") or "refused")[:300]
        if r["id"] in ("wellcome-bourgery-jacob", "wellcome-sappey"):
            r["shapes"] = None
            r["concerns"] = None
            r["status_reason"] = (r["status_reason"] + "; the verdict does not say which bones the plates hold, so shapes stay null and the row waits for a probe").strip("; ")
    return rows



# ----------------------------------------------------------------------------------- repairs found at the attempt-2 check
# Repairs found at the attempt-2 check, applied here so that the ledger is rebuilt from the verdicts and this table
# alone. Each one names the check it answers.
def repairs(rows):
    idx = {r["id"]: r for r in rows}

    def drop(rid):
        rows[:] = [r for r in rows if r["id"] != rid]

    # STATUS-1: the Gray plate of fig 382 has a committed trace (skull outline); admitted with fetch kind trace
    g = idx["gray1918-fig382"]
    g["status"] = "admitted"
    g["status_reason"] = ("committed trace of this plate: traces/muscle_fig382_temporalis.json, key skull_outline_px "
                          "(the vault, brow and occiput outline); the file's outline_px is the temporalis muscle and "
                          "is not used for any shape")
    g["fetch"] = {"kind": "trace", "file": "traces/muscle_fig382_temporalis.json", "key": "skull_outline_px"}
    g["trace"] = {"file": "traces/muscle_fig382_temporalis.json", "keys": ["skull_outline_px"]}
    # SHAPES-1: dryad verdict names tibia, talus, calcaneus, navicular, medial cuneiform, mt1, hallux proximal phalanx
    idx["dryad-arch-recoil-866t1g1vt"]["shapes"] = ["tibia", "talus", "calcaneus", "navicular", "cuneiform_medial", "mt1", "foot_pp1"]
    # SHAPES-2: the du verdict is pelvis-to-ankle; no bone beyond the ankle
    idx["du-visible-human-lower-extremity"]["shapes"] = ["hip_bone", "femur", "patella", "tibia", "fibula", "calcaneus", "talus"]
    # SHAPES-3: the nih3d foot set has no talus, no middle phalanges and no proximal phalanx 5
    n = idx["nih3d-3dpx-016821-foot-bones"]
    n["shapes"] = [s for s in n["shapes"] if s not in ("foot_pp5", "foot_mp2", "foot_mp3", "foot_mp4", "foot_mp5")]
    # SHAPES-4: the whole-body verdict does not say which levels the mesh holds
    idx["nih3d-000528"]["shapes"] = None
    idx["nih3d-000528"]["status_reason"] += ("; levels unverified (verdict: incomplete), so shapes are null and the row waits for a probe")
    # CLASS-1a: the same Haggstrom radiograph (lateral view) is in both rows: one row, union of the views' shapes
    x = idx["xray-foot-haggstrom-commons-cc0"]
    c = idx["commons-haggstrom-foot-31m"]
    merged_shapes = list(c["shapes"])
    for s in x["shapes"]:
        if s not in merged_shapes:
            merged_shapes.append(s)
    c["shapes"] = merged_shapes
    c["merged"] = sorted(set(c.get("merged", []) + ["xray-foot-haggstrom-commons-cc0"]))
    # the address of each merged copy is kept, so that a probe can try the copy when the first address fails
    c["merged_fetch"] = [{"id": "xray-foot-haggstrom-commons-cc0", "fetch": x["fetch"]}]
    c["status_reason"] = ("checker-admitted; file not yet fetched and hashed on a runner (the upload host answered 429 to "
                          "the checker); merged with xray-foot-haggstrom-commons-cc0 (its lateral view, same radiograph, "
                          "same donor: one row, shapes united)")
    drop("xray-foot-haggstrom-commons-cc0")
    # CLASS-1b: the Wellcome watercolour copies of the foot and leg-and-foot plates are the Cheselden 1733 donor: one row
    w = idx["wellcome-cheselden-foot-wc"]
    o = idx["wellcome-cheselden-osteographia"]
    lf = idx["wellcome-cheselden-legfoot-wc"]
    o["merged"] = sorted(set(o.get("merged", []) + ["wellcome-cheselden-foot-wc", "wellcome-cheselden-legfoot-wc"]
                             + w.get("merged", []) + lf.get("merged", [])))
    o["merged_fetch"] = [{"id": "wellcome-cheselden-foot-wc", "fetch": w["fetch"]},
                         {"id": "wellcome-cheselden-legfoot-wc", "fetch": lf["fetch"]}]
    o["status_reason"] = ("checker-admitted; file not yet fetched and hashed on a runner; the foot plates are not pinned; "
                          "the watercolour copies of the foot and leg-and-foot sheets (wellcome-cheselden-foot-wc, "
                          "wellcome-cheselden-legfoot-wc) are merged here: same donor, same class, one vote per shape")
    drop("wellcome-cheselden-foot-wc")
    drop("wellcome-cheselden-legfoot-wc")
    # GATE-b / STATUS-a: the Gray plate of fig 176 (mandible) has a committed trace; admitted with fetch kind trace.
    # The verdict says the hyoid is not in this file, so the hyoid is removed from its shapes.
    m = idx["gray1918-mandible-hyoid"]
    m["shapes"] = ["mandible"]
    m["status"] = "admitted"
    m["status_reason"] = ("committed trace of this plate: traces/mandible_fig176_outline.json, key outline_px (the mandible "
                          "outline, Gray 1918 Fig. 176); the hyoid is not in this figure, so it is not listed")
    m["fetch"] = {"kind": "trace", "file": "traces/mandible_fig176_outline.json", "key": "outline_px"}
    m["trace"] = {"file": "traces/mandible_fig176_outline.json", "keys": ["outline_px"]}
    m["sha256"] = None
    m["bytes"] = None
    # SHAPES-5: one rule for one-piece skull rows. The skull (or cranium) comes as one mesh or one label whose verdict
    # names no separate bone, so the row lists no shape: shapes null, and the row waits for a probe (or stays held).
    # A whole skeleton lists all its bones; a mandible-only row lists the mandible.
    one_piece_skulls = [
        "mug500plus-healthy-skulls", "psi-head-ct-collection", "halle-microct-skull", "human-head-ct-hunold",
        "nih3d-3dpx-016801-skull", "nih3d-3dpx-012260-vhm-skull", "bonehub-vh-skull-meshes", "dry-skulls-ct-stl-github",
        "sketchfab-jagake-full-skull", "sketchfab-memento-rojo-hs-1", "sketchfab-memento-rojo-hs-2",
        "sketchfab-make3d-skull-male-30", "sketchfab-make3d-skull-male-40", "sketchfab-make3d-skull-female-28",
        "sketchfab-susanelainejones-su39", "sketchfab-ritasodontology-skull-3095",
    ]
    for rid in one_piece_skulls:
        r = idx[rid]
        r["shapes"] = None
        if r["status"] in ("probe", "admitted"):
            r["status"] = "probe"
            r["status_reason"] = (r["status_reason"].replace("checker-admitted; file not yet fetched and hashed on a runner", "").strip("; ")
                                  + "; the verdict gives the skull as one piece with no bone labels: shapes null until a probe reads the labels").strip("; ")
    # SHAPES-6: the aariz cephalogram verdict names the cranial base, maxilla, mandible and incisors in profile outline only
    a = idx["fig-aariz-ceph"]
    a["shapes"] = ["maxilla", "mandible"]
    # LICENCE-1 (STATUS-b, one rule for the three NIH 3D rows): the licence version comes from the merged verdict, which
    # gives CC BY 4.0 for each of the three entries (the arm-muscles verdict for 012628, the 016799-016801 verdict for
    # 016801, the 020591 verdict for 012260). Each row names that verdict in licence_evidence. Their own verdicts say
    # "CC-BY" with a per-entry field and no version, and that is not read as the version. The donor rule still holds
    # these rows (vhp:male votes as the direct ct row), so 012628 and 012260 stay held.
    nih_rule = [
        ("nih3d-012628", "nih3d-012628-012629-vhm-arm-muscles", "https://3d.nih.gov/api/entries/3DPX-012628 ; https://3d.nih.gov/api/entries/3DPX-012629"),
        ("nih3d-3dpx-016801-skull", "nih3d-016799-016801-skull", "https://3d.nih.gov/api/entries/3DPX-016801 ; https://3d.nih.gov/api/entries/3DPX-016799"),
        ("nih3d-3dpx-012260-vhm-skull", "nih3d-020591-012260-vhm-skull", "https://3d.nih.gov/api/entries/3DPX-020591 ; https://3d.nih.gov/api/entries/3DPX-012260"),
    ]
    for rid, verdict_id, ev in nih_rule:
        r = idx[rid]
        r["licence"] = "CC-BY-4.0"
        r["licence_url"] = LIC_URL["CC-BY-4.0"]
        r["licence_evidence"] = ev + " (verdict " + verdict_id + ": CC BY 4.0)"
        r["status_reason"] = r["status_reason"].replace("; licence version unread", "").replace("licence version unread", "").strip("; ")
        if r["status"] == "held" and r["status_reason"] == "":
            r["status_reason"] = "licence version unread"
    # CLASS-2: the Borealis foot may be one of the Dryad seven (verdict and CONSENSUS-PILOT.md section 1): one vote is
    # not yet settled, so the row is held and does not vote until the identity is resolved
    b = idx["borealis-autoscoper-js7703"]
    b["status"] = "held"
    b["status_reason"] = ("8.3 one donor one vote, identity unresolved: the verdict says this may be the same subject as the "
                          "Dryad arch-recoil set (dryad-arch-recoil-866t1g1vt, donor dryad-866t1g1vt:7subjects); "
                          "excluded from the vote until that is resolved (count once, or keep out)")
    hso_repairs(rows)
    return rows


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: python3 avg_ledger_build.py <output path>")
    OUT = sys.argv[1]
    rows = mend(repairs(build()))
    # every verdict id is one row, or merged into one
    ids = set(VER)
    covered = set()
    assert len({r["id"] for r in rows}) == len(rows), "duplicate row ids"
    for r in rows:
        covered.add(r["id"])
        covered.update(r.get("merged", []))
    missing = sorted(i for i in ids if i not in covered)
    print("verdict ids", len(ids), "rows", len(rows), "missing", missing)
    doc = {"v": 1, "about": "Source ledger of the all-sources average (regions foot, head, whole, hand, spine, ossicles). Built by dev/avg_ledger_build.py from dev/consensus/inventory/<region>/*.verify.json and the decisions tables in that file; licence, evidence and credit are read from the verdicts. Gray plate rows are derived from the Gray 1918 scan reference row.", "rows": rows}
    with open(OUT, "w") as f:
        f.write(json.dumps(doc, indent=1, ensure_ascii=False) + "\n")
    print("wrote", OUT, len(rows))
