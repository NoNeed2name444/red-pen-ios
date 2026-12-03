# The average of all sources: the build specification (revised)

Status: revised after two critics' reviews ("is it the average", "will it run"). It is the one specification the
build follows. Section 19 maps each critic's problem to the section that now answers it. Section 20 lists the points
that were not taken, and why. Every blocker is either fixed or listed as an open question (section 18) that says what
it would take to settle it.

The owner's instruction (2 Dec): "combine all models and all sources in one based on average. the output should be the
average of all thier sums.i mean all sources : grey - images - radiology- ct - 3d models". The supervisor's rulings
R1 to R9 are fixed. Where a ruling can be met only with a declared limit, section 11 says so plainly.

Read with this file: `tools/scratch_body/README.md`, `sdf.py` (`Grid`, `finish`, `sample_field`), `tarsus.py`
(`bones`, `separate`, `JointSurface`, `ARTIC`, `JOINT_REACH`, `RIM_K`, `check_a2`, `_true_distance`, `REG_HI`,
`OUTLINE_FILE`), `foot_frame.py` (`PLATES`, `STAND_DEG`, `LANDMARKS`, `pose`), `platematch.py` (`basis`, `cast`, `fit`,
`no_text`, `leader_lines`, `silhouette`), `check_mesh.py` (`pieces`, `self_cuts`, `inside`),
`.github/workflows/scratch-build.yml`, `tools/scratch_ci.py`, `docs/sciences/sources.md`. The experiments behind the
numbers are committed under `dev/consensus/`: `exp1.py`, `exp2.py`, `blur_exp.py`, `stair_exp.py`,
`simplest/exp_*.py`, the critics' `attack/e_*.py` and `attack_build/*.py`, and this revision's `rev/*.py`.

---

## 0. The method in one paragraph

The Gray-traced model, already built, is the **template**. It carries every named detail. Each source is brought to
the template's frame and says **how far the template's surface points should move**. A 3D source (CT, MRI, a mesh)
says it in every direction. A picture (a Gray plate, a photograph, a radiograph) says it only through its outline: its
rim gaps are fitted by one smooth displacement of its own, and it votes that smooth field, only in the directions it
sees, with a weight that comes from how much its outline actually fixes. Every displacement is split into the same
three levels of detail (8, 4 and 2 mm). At each level, a class's vote is the mean of its sources that speak there, and
the level's result is the equal-weight mean of the classes that speak there, direction by direction. The levels then
add up. A class that says nothing at a point and level is left out there; it is not counted as "no change". The
averaged displacement is turned into one smooth, invertible warp of the whole group (the whole foot), and the template's
field is pulled through it. After the warp, the sizes of named details (crest heights, foramen radii, plate
thicknesses) are measured on the warped template and corrected by small local edits to their averaged values. Size is
one number per sex. The bones are split at the end by a carve that sets every joint to its averaged width and keeps
every other pair of bones apart. What is committed is code, the source ledger and one small JSON file of B-spline
coefficients per group.

Why displacements and not shapes: averaging signed-distance fields shut a foramen that every donor had open and cut
crest height by 17%, even with exact alignment (exp1). Averaging the template's displacements kept both and came out
three times closer to the true mean (0.11 against 0.32 mm). `blur_exp.py` showed the same thing for 20 jittered crests:
0.77 of their height kept at 1.8 mm jitter, 0.46 at 3.6 mm, and 1.00 when correspondence is held by the crest.

---

## 1. Groups, frames and templates

| Group (code) | Frame | Template entry | Bones (labels) |
|---|---|---|---|
| Foot tarsus (`tar`), pilot | `foot_frame.py`: right foot, x medial, y up, z forward, mm, origin at the navicular's middle | `tarsus.bones(h=0.4)`: per-bone `Grid` fields and the assembled field | `tarsus.BONES` (7); pairs `tarsus.ARTIC`; near pairs (7.2) |
| Skull (`sku`) | head frame (README): origin midway between the porions, Frankfurt plane y = 0, x left, y up, z forward | `dev/save_field.py 0.5` (the skull field), split by `bones.py` | cranium and face as one group |
| Lower jaw (`man`) | the jaw's own frame for shape (origin midway between the condyle heads, x left, z forward along the bisector of the body); its place on the skull is fixed by contact (7.4) | `dev/save_field.py 0.5 --jaw` | one bone, the teeth carried |

All groups are listed in one table, `avg_frame.GROUPS`. Each row gives: the code, the template entry point, grid step
h, bones, articulating pairs, joints whose posture follows load (`POSTURE_JOINTS`; for the foot: talus-calcaneus,
talus-navicular, calcaneus-cuboid), the frame's anchor landmarks (foot: `foot_frame.LANDMARKS`; head: porions and
left orbitale), and the **template provenance manifest**: every helper source the template's code took a number from,
each with its ledger id (section 13.2). The tarsus manifest is empty: a grep of `tarsus.py`, `foot*.py`, `talus.py`,
`midfoot.py` and `cuneiforms.py` finds no CT source. The skull manifest is not empty: `inner.py` thins the middle-fossa
floor to a thickness measured on the Visible Human male's CT (`inner.py`, around line 275), and `mandible4.py` names
a "CT helper" (`jawlib` neck10; there the plate was followed). See 15 and A1.

**Template fingerprint (not an exact hash).** A float32 field built on two machines can differ in its last bits:
numpy's SIMD paths (AVX512 here, unknown on a runner) change `exp`, `sin` and sums. An exact sha256 of the quantised
field then changes (measured: 5,000,000 band values moved by one ulp changed 140 int16 codes and the sha,
`attack_build/h.py`). So `avg_frame.fingerprint(group)` stores h, the code commit, and 2,000 fixed band samples per
bone (points fixed by a seeded draw in the frame's box, kept where |D| < 3 mm on the reference build; their values in
float32). A job accepts a template when the largest difference from the reference values is <= 0.01 mm, and refuses it
above that. The largest difference is printed by every job. A sha256 of the int16-quantised band is printed too, for
information only. Decoding the committed shape refuses a template that fails the fingerprint (A10). The reference
fingerprint is the one the template job (13.4) publishes. A10(e) builds the template on the runner and locally and
compares fingerprints.

**Sample points p_v.** Farthest-point sampling (seed 0) of the template's fine mesh (`sdf.finish` fine output) at
1.5 mm spacing, 0.75 mm inside feature masks (section 3.3). Each point keeps its bone label, its normal n_v (the
field's gradient) and its feature tags. Estimated 11,000 to 14,000 points for the 7 tarsals; the skull uses 2 mm
spacing. A spacing here is the sampling's radius: no two points of one zone lie closer than it, and every vertex of the
fine mesh lies within it of a point. The median distance to the nearest point comes out about 1.15 to 1.2 times the
radius (0.88 mm inside the talus's masks at 0.75), and is not the test. A discrete sampling is not stable under last-bit differences either, so the points are **computed once**, by
the build's template job, and published with it as `points.json` (int16 at 0.01 mm, normals as int8 x 3, labels and
tags; about 120 KB for the tarsus; it is our own model's data, not a source's). Every later job of the build reads the
points from that pinned result. The committed shape (B-spline coefficients) does not depend on them.

**Lattices.** Cubic B-spline displacement lattices at L = 8, 4 and 2 mm over the group's box padded by 12 mm. A
lattice's *active* control points are those whose support (a cube of 4L) meets the template's 6 mm surface band. The
active set is stored as a bitmask in the committed file, so a rebuild does not depend on recomputing it. The 2 mm level
is off until a runner timing (T6) shows it fits a 45-minute shard. The pilot starts with 8 and 4 mm.

---

## 2. How each kind of source gets into the frame

### 2.1 Side

Every left structure is mirrored before anything else (x to -x in its own coordinates; faces' winding flipped). The
side is **tested, not trusted**, for 3D sources and pictures alike:
- a 3D source: stage R-a (3) runs on the source as labelled and mirrored;
- a picture: its camera fit (5.3) runs on the picture and on its mirror image.

If the mirrored fit's residual median is better by 0.3 mm or more, the source is excluded as mislabelled (gate g5). A
foot source with no stated side is refused. When one CT shows both feet, each side is registered on its own, and the
two displacements are averaged into one donor vote (one donor, one vote).

The skull is **not** made symmetric. Donors are averaged as they are: left and right halves average separately, and any
left-right asymmetry the population shares is kept. Making each donor symmetric would need a mirror correspondence of
the template's points that does not exist (the template keeps its own asymmetries), and it would remove the
population's asymmetry from the average. If a symmetric skull is wanted, it is a separate, declared output (open
question 10).

### 2.2 CT (and later MRI): from the volume to oriented surface points

1. **Crop.** The group's box is found by registering the template group's bone mask, at 2 mm, to the CT's bone (HU >
   200, holes filled). It starts from principal axes with the 4 proper sign flips. The crop is the box plus 20 mm.
2. **Split into bones (watershed).** The template is registered to the unlabelled bone mask (stages R-a and R-b with
   one label "bone"). Each warped template bone, eroded by 2 mm, is a marker. `skimage.segmentation.watershed` runs on
   the HU image smoothed at sigma 0.5 mm, inside the bone mask, so the dark joint lines become the borders. If a split
   fails gate g7, `skimage.segmentation.random_walker` (mode `cg_j`, no pyamg) is tried once on the crop at 1 mm.
3. **Surfaces from intensities, not masks.** Marching cubes runs on the HU crop at 300 HU. Each vertex is then moved
   along the HU gradient to the local half-maximum between the highest HU on a 3 mm inward profile and the lowest on a
   3 mm outward profile (sub-voxel; linear interpolation on the profile). Its bone label is the watershed label at its
   inward point. Measured (`stair_exp.py`): masks give 0.19, 0.35 and 0.72 mm rms at 0.8 mm voxels, 1.5 mm slices and
   3 mm slices; intensities give 0.04, 0.07 and 0.15 mm. The output is an oriented point cloud per bone, resampled to
   0.5 mm spacing.
4. **Gates read here (g6, g7).**
   - Metal (HU > 2500 inside the crop) excludes the foot.
   - A growth plate (a band below 150 HU crossing at least 60% of a bone's cross-section, inside the cortex) excludes
     it.
   - A bone label in more than one piece over 50 mm³ (a fracture) excludes that bone.
   - Bone volumes outside ±35% of the template's ratios fail the split (g7).

A CT's header (affine, spacing, description) is read in memory only. Nothing from it is printed except voxel spacing
rounded to 0.1 mm and the in-view verdicts (13.4, logging rule).

**MRI** (radiology class, 3D) follows the same path, with the surface at the half-way crossing between cortex (dark)
and the surrounding tissue. It is not built in the pilot. It abstains until a reader and a phantom row pass.

### 2.3 Ready-made meshes

STL, OBJ and PLY are read with small numpy readers in `avg_fetch.py`. Surface points are sampled by area at 0.5 mm,
with face normals. One file is one bone, or one labelled group (the CAD foot). Where the units are not stated, the scale
is fitted and the source does not vote on size. A mesh with holes votes only where it has surface (3.4).
Every value a reader returns passes one shared finite check on the finished points, which names the item it refuses.
A reader tests values itself only where the shared check cannot see them: an OBJ vertex no face uses (dropped by the
picking, so refused by its record number), an Inventor Coordinate3 node (refused by its node number), and the choice
of which MATLAB variable is the surface: an (n,3) array whose every value is NaN is an unrelated variable and is
skipped, which selects the data and does not validate it, so any inf or finite value keeps an array a candidate.
`scipy.io.loadmat` can crash the process on a malformed file; a read of a downloaded file runs inside a job's role,
which is a child process (13.4), so such a crash fails that job and nothing else.

### 2.4 Pictures

A picture never enters the 3D frame. A camera from the frame to the picture is fitted (section 5), and the picture
votes through its own smooth field (5.4).

### 2.5 Gray's text measures

A length or angle stated in units in Gray's text, with its page, goes into the size channel (6) or, where it names a
feature, into the feature parameters (4.3). None is assumed for the foot.

---

## 3. Registration of a 3D source (template to source), step by step

All in mm. Every term is **label-matched**: a template point of bone b reads only the source's bone b, and a source
point of bone b reads only the template's bone b, so bones cannot borrow each other's surfaces. The data term is
**two-sided** (template points land on the source; source points land on the warped template), which keeps long
processes from coming out under-filled. Nearest points come from `scipy.spatial.cKDTree`; template fields are sampled
with `ndimage.map_coordinates`.

| Stage | Unknowns | Data term | Start, solver, stop |
|---|---|---|---|
| R-a similarity | rotation, shift, log scale (7) for the whole group | point-to-plane, both ways; worst 10% trimmed after the first solve | principal axes, 4 proper sign flips (and 4 mirrored ones for the side test); the best 2 refined by `least_squares` (method trf, loss soft_l1, f_scale 1.0); at most 50 iterations each |
| R-b articulated | per bone: rotation and shift against the group (6 each) | the same, per bone | from R-a; `least_squares` soft_l1; 20 iterations. A bone with less than 50% of its points within 3 mm of the source's surface is out of view: it abstains everywhere and its motion is held to the group's |
| R-c non-rigid | B-spline coefficients at L = 8, then 4, (then 2) mm | point-to-plane both ways, Huber at 1.0 mm; feature terms from level 4 (3.3); membrane penalty lambda_L (below) | 4 Gauss-Newton rounds per level; each round one sparse solve by `scipy.sparse.linalg.cg` with a Jacobi preconditioner (`rtol=1e-6, atol=0, maxiter=400`; the pinned scipy 1.18.1 has no `tol` argument); the design matrix has 64 non-zeros per row |

The membrane penalty is lambda_L = 0.3, 0.5 and 1.0 at 8, 4 and 2 mm, multiplied by (number of data points / number
of active coefficients at L), so its strength does not depend on the sampling density. It is halved in each groupwise
round after the first, down to a quarter of its starting value (3.1).

**The B-spline.** u(x) = sum over levels L of sum_j c_j^L beta3(x/L - j), cubic, C2. Grids are evaluated with
`ndimage.map_coordinates(c, ..., order=3, prefilter=False)`, which treats the array as B-spline coefficients and agrees
with the explicit basis to 3e-16 (measured); points are evaluated with the sparse matrix. Displacement is linear in the
coefficients, so the mean of displacements equals the displacement of the mean coefficients exactly, level by level.

**Posture is taken out before shape.** R-b's per-bone rigid motions (R_b, t_b) are the source's posture. The source's
bone b is brought back into the template's posture by (R_b, t_b)^-1 before R-c. So R-c's displacement u_i is pure shape
in the template's posture, and posture is voted on its own (6.3).

**Outputs per source** (they stay in the job's memory):
- the displacement at every sample point, split by level: u_i^L(p_v), each level the source's own hierarchical part
  (level 8 fitted first, level 4 fitted to what level 8 left, and so on);
- a vote weight a_i^L(v) in [0, 1] per point and level (3.4);
- the similarity scale s_i, the per-bone posture (R_b, t_b), the side verdict;
- the feature hits and feature parameters divided by s_i (4.3), the joint spaces (7.3);
- the gate numbers g1 to g7 (8.1).

### 3.1 Groupwise rounds

Round 0 registers to the template. Round r (r >= 1) registers to the round r-1 consensus: the template points are
first moved by the consensus displacement u_{r-1}, a new displacement delta_i is fitted from there, and u_i =
u_{r-1}(p_v) + delta_i(p_v + u_{r-1}(p_v)). Points keep their identity, so every average stays defined at p_v.

After each round the similarity part of the consensus (least-squares rotation, shift and scale of p_v + u against p_v)
is removed and printed. Its drift must stay within 0.2 mm and 0.3 degrees (A10(d)).

**Stop rule: the residual, not the movement.** Each round's update is shrunk toward the previous consensus by the
membrane penalty, so the rounds approach the true mean geometrically from the template's shape. A stop on small movement
would leave a hidden pull toward the template (Gray's shape) at fine scale, against R1. So the build stops when the
**combined update** is small: the 4.2 combine applied to the delta_i in place of the u_i must have p95 < 0.05 mm over
voting points at every level. The value is printed per round and level. The penalty is halved in each round after the
first (to a floor of a quarter), so that the remaining pull shrinks too. At most 6 rounds. A build that has not met the
rule by round 6 is not accepted, and its per-level residual is the evidence for a repair. In phantom row a, the error
against the true mean is printed per level and round, so any template bias shows (A0).

### 3.2 Resolution: who may vote at which level

A lattice of step L carries wavelengths of about 2L and longer. A source votes at level L only if it samples that
finely:
- surfaces from CT or MRI intensities: largest voxel spacing (slice spacing included) <= L/2;
- surfaces from masks or labels (a dataset's ready segmentation, a mesh made from one): spacing <= L/3;
- meshes: median edge length <= L/3;
- pictures: 8 mm only, by default (5.4). The 4 mm level for a picture with pixel size <= 4/3 mm is built and off,
  until phantom row n passes with it on.

Where the template is thinner than two of the source's voxels (thin plates), the source votes only at 8 mm there for
the surface displacement. Plate thickness itself is a feature parameter ("sheet", 3.3 and 4.3), measured only by sources
that resolve it.

Examples: TotalSegmentator CT at 1.5 mm votes at 8 and 4 mm, not 2 mm. A 1 mm CT votes at all three.

Choice: L/2 for intensity surfaces (from `stair_exp` numbers) instead of L/3, because L/3 would have barred the 1.5 mm
TotalSegmentator scans from the 4 mm level, which is the level that fixes the boxy faces.

### 3.3 Named features held in correspondence

Each named feature of the group has a tag on the template (`avg_features.py`, computed from the template build, not
typed in). There are five kinds:
- `point`: a tubercle or a process tip;
- `curve`: a crest, a groove's floor, a facet's rim;
- `ring`: a foramen or canal mouth, with its axis;
- `region`: a fossa or an articular facet;
- `sheet`: a thin plate (the lamina papyracea, the pterygoid plates, a sinus wall), with its medial surface and its
  thickness.

**Search window.** Each feature's search radius and its Euler-number ball are set per feature by `avg_features.py` to
less than half the distance from the feature to its nearest neighbour of the same kind in the template, with a ceiling
of 6 mm (radius) and 10 mm (ball). They are not fixed numbers: on the skull base the built foramina lie 4 to 6 mm apart
(from `foramina.py`'s page points: the tympanic canaliculus 4.6 mm from the jugular fossa's centre, 5.1 from the
carotid, 5.3 from the cochlear aqueduct; the mastoid canaliculus 4.1 from the jugular fossa; the spinosum 4.2 from the
rim of the oval foramen; computed by the critic, to be reprinted by `avg_features.py`). The neighbour is taken on the
surface the detector searches: the same bone, or one region of the fused skull. A talar facet 0.9 mm across the joint
from its calcaneal partner lies on another bone and does not narrow the window.

**Tags and masks.** A feature's tag is the set of template vertices it names; its mask is the vertices within
`FEATURE_NEAR_STEPS` grid steps of the tag, on the same bone. Two different parts' tags share no vertex, unless they are
the same Gray part (a facet and its own rim) or Gray says one lies on the other. Masks may overlap along a shared
border: both uses of a mask (closer sampling, a missing feature's abstention) only grow a zone, so an overlap there
costs nothing. Each overlap is printed with its vertex count.

**What a detector may read** (ruled on 3 December 2026 after five rounds of critique, each checked against the template
by the supervisor's own probes). Numbers in brackets in points 1 to 12 refer to these points unless a section is named;
9a to 9h are the tests of point 9. On this template at most 12 of section 14's 28 named features can pass, whatever the
detectors do, and 9 if the trochlea fails (section 18, question 14).

1. **The source, in its own bone frame.** A source's bone frame is the registration's rotation and shift (R, t) for that
   bone, passed to the detectors as `frames=`. `_Bone` has no default frame on the detect path: a surface without its
   frame is an error (the present code falls back to the build's frame, line 211). A bone that comes without its frame
   has every feature missing with the reason "no frame", printed; detect_all skips no bone in silence (it does now, line
   1755). A run on a source calls neither template_frames() nor the build's `_frame()`, nor imports a build module (the
   trochlea's and the head's rules do now, through `_talus_build`). Rules written as directions in that frame (a
   normal's component on an axis), as shares of the source's own extent along an axis, as statistics of the source's own
   vertices (a median), or as the source's own gap to a partner bone, read the source and are allowed.

2. **The template, only to bound and to choose.** A position or shape measured on the template, in any component, is a
   template position: talus.HEAD_C, HEAD_AX, HEAD_R, foot.CALC_FACETS, foot.CALC_SULCUS, a window centre, a curve's
   template curve. A detector may use one in these roles only:
   - to bound where it looks: a point's candidates, the lines a curve chooses among, and a region's seed lie inside the
     window (its centre and radius);
   - to choose, in two cases: a region's seed is the rule's vertex nearest the window centre, and if the rule holds on
     two or more patches of at least 10 mm2 that meet the window (hold a vertex within its radius), the region is
     missing with the reason "more than one patch in the window"; a curve's line is the ridge or valley line, among
     those that enter the window, with the least mean distance to the template curve.

   A hit is the source's own whole object: a region's whole patch, a curve's whole line (not cut at the window's edge),
   a point's own vertex. Nothing in a hit is measured against a template position. Everything else is removed from the
   detectors: HEAD_C, HEAD_AX, HEAD_R (the head's ellipsoid and the trochlea's front cut at HEAD_C[2]), CALC_FACETS,
   CALC_SULCUS (the sulcus calcanei's line), the window centre as the base of a point's prominence ring, CURVE_BAND_MM,
   the point-by-point matching of a curve to its template curve, and a point's cost against its window centre with the
   joint assignment built on it. Every curve's and every point's output changes and is run again. A rule's constant (a
   share, a normal's component) is not a template position, but one set from a template position is named so in
   CONST_KINDS with the value it was set from, and 9c steps it like any constant of its kind: TROCHLEA_FRONT_SHARE is
   set from the build's front cut (7). **Tags may read the build**: a tag is the template's own named part, made from
   the template build (3.3), so a tag rule may keep these values. The tag test (9e) then compares a detector that reads
   only the source with a tag that says what the part is on the template.

3. **Points and rings.** A point's measure is its prominence over the ring of surface at RING_MM = 2.5 to 3.5 mm about
   the candidate itself (3.3), read on the source alone; the window centre is not its base. Its candidates are the
   window's vertices whose measure exceeds every neighbour's over the mesh's one-ring (a tie goes to the lower vertex
   index), taken in order of measure and merged by greedy suppression: the strongest is kept and every candidate within
   NMS_MM = 2.25 mm of it (the foot's least resolvable scale) is dropped, and so on down the list. The hit is the
   strongest candidate left. The ratio test is per point: the hit's measure is at least RATIO_MIN = 1.5 times the second
   candidate's, or the point abstains; a window with one candidate passes it, printed "one candidate". It runs on every
   run, the template's included; the zero-cost guard is removed. A point's window radius is at most 0.45 times the
   distance to its nearest neighbour of the same kind, so two points' windows never share a candidate, and the joint
   assignment is removed from points and rings. A point that abstains on the unmoved template is missing there.

4. **The window's centre is on the surface**: the tag vertex nearest the tag's centroid. The radii and nearest-neighbour
   distances are recomputed from the new centres; `--table` prints the old and new value of each. A point's tag is one
   vertex, so its window is centred on it; with point 3 the point's search reads the centre only as a bound, so its tag
   test (9e) counts.

5. **A region is the whole connected patch of its rule that holds the seed**, whatever its size: the window bounds the
   seed only. On the template a region's patch may hold, of another region's tag, the vertices its own tag shares with
   that tag (the head's and the navicular surface's share 3,207: Gray puts the navicular surface on the head) and at
   most as many more as its own boundary has vertices: one border row where two patches meet (the malleolar facets hold
   38 and 47 of the trochlea's, against boundaries of 361 and 337). A patch that holds more is missing with that reason
   and the counts: the trochlea without its front cut holds 1,115. Region tags only: a curve's tag lies on its region's
   outline, and a point's is one vertex. A patch that covers more than half its bone, at the rule's thresholds or at any
   step of 9c, fails 9c.

6. **Contact facets.** A contact facet is the patch of a bone within the contact distance of its partner bone in the
   same source; the contact distance is max(CONTACT_FLOOR_MM = 1 mm, 1.5 times the CONTACT_PCTL = 1st percentile of the
   pair's gap), recomputed on that source and printed per pair (on the template: talus-calcaneus 1.35 mm,
   talus-navicular 1.37 mm, calcaneus-cuboid 1.94 mm). A partner absent from a source, or an empty patch, makes the
   facet missing in that source with that reason; there is no fallback. The talus's navicular surface and the
   calcaneus's cuboid surface are found this way. The talus-calcaneus facets (three on each bone) are missing on the
   template because the two bones' contact is one patch (15,501 talus vertices, 1,859.3 mm2, 24.3% of the talus) that
   holds the seeds of all three facet windows: each facet's patch is that one patch, and it fails each facet's tag test
   (9e: area and Jaccard). No split rule is ruled: none can be tested on this template (section 18). The sulcus tali's
   rule reads its bone's posterior and middle calcaneal facets; the sulcus calcanei's rule is written the same way, a
   valley line between its bone's posterior and middle talar facets chosen as in point 2, and foot.CALC_SULCUS is
   removed. Both sulci are missing through those parents (11).

7. **The head, the neck and the trochlea.** The head and the neck are missing on the template (11). The trochlea's rule
   reads the source only: the up-facing vertices (TROCHLEA_NORMAL) behind the front share of the talus's own length
   along the foot's long axis, z < z_max - TROCHLEA_FRONT_SHARE x (z_max - z_min), the head and neck taking the front
   share. TROCHLEA_FRONT_SHARE = 0.34 is the smallest share at two decimals whose line falls behind the build's cut on
   the template, z read in the talus's own bone frame (talus z -5.87 to 57.22, cut 36.00, line 35.77): the patch is the
   tag less a strip 0.23 mm deep and holds no vertex of the neck's or the head's tag. An earlier draft's 0.3363, the cut
   rounded to four places, falls 0.0006 mm in front of it and takes in one vertex of the neck's. It is a constant set
   from a template position (2). 9c steps it by 20% (the line moves 4.3 mm; the trochlea's centroid 2.03 and 2.16 mm
   against the 2.25 bar). The tag keeps the build's cut. The share is a proportion, not an edge the surface shows: the
   template has no neck sulcus, so this front limit is recorded as a proportion in section 17. If the trochlea fails a
   test of 9, it is missing with that test and its numbers, and so is every feature whose rule reads its hit: its two
   edges and the two malleolar facets (and the rough depression of the medial surface, one of the six of point 12).

8. **Curves.** A curve is either a ridge or valley line chosen as in point 2, or an arc of a region's outline. A ridge
   (valley) line's candidates are the connected components, over mesh edges, of the bone's vertices whose ridge (valley)
   measure is above the RIDGE_PCTL (GROOVE_PCTL) percentile of that measure over the window's vertices; a component
   enters the window when one of its vertices lies within the radius, and the count of components that enter is printed.
   A line is its component's vertices ordered along the component's first principal axis. The trochlea's medial and
   lateral edges are arcs: the trochlea patch's boundary must be one closed loop (else both are missing with the loop
   count), its vertices ordered by angle about the loop's own centre (a walk along the mesh's boundary edges stops at
   branch points: at 137 of 312 vertices on the template), with every step under 1 mm, else both edges are missing with
   the largest step. Each end is the loop vertex nearest the mean of the loop's vertices within TROCHLEA_END_MM = 1 mm
   of its least z (the back) or its greatest z (the front), so one vertex on a flat row cannot move an end (argmin and
   argmax of z can: one vertex moves the front end 24 mm along the seam). The two paths around the loop between the
   ends, less their vertices within TROCHLEA_END_MM of either z (the back row and the front seam, which border the
   posterior surface and the neck, not a malleolar facet), are the edges; the one with the larger mean x is the medial
   edge (x medial in the talus's frame). Each edge's tag is cut from the trochlea's tag by the same rule. On this
   template the edges fail 9c at the share's step (the lateral moves 0.94 mm against 0.75), so they are expected
   missing; the builder's run decides. The groove under the sustentaculum (calcaneus, p. 266) is a valley line chosen as
   in 2. The groove for the flexor hallucis longus is missing with its parent's reason (its rule reads the second
   tubercle, which Gray places medial to the groove). The sulci are missing through their facets (6). Two curves are
   compared, in every test, by resampling both at CURVE_SAMPLE_MM = 0.5 mm along their length and taking the mean
   distance from one's samples to the other's polyline, both ways; the larger is compared and both are printed.

**Search.** After level 8, the candidates for each feature are found within its window, with a detector for its kind:
- `point`: the strongest of its own candidates by prominence, with a ratio test per point and no joint assignment
  (point 3 above);
- `curve`: a ridge or valley line inside the window that the template curve chooses, as a whole line, or an arc of a
  region's outline (point 8);
- `ring`: a tunnel by Euler-number change in the feature's ball, and for CT a dark canal path;
- `region`: the whole connected patch of its rule (a contact patch for a facet) that holds the seed (points 5 and 6);
- `sheet`: the medial surface of the bone between two facing surfaces less than 4 mm apart.

**The template tests, confidence, missing features and the count** (points 9 to 12, numbered on from points 1 to 8
above).

9. **The template tests.** Every feature that counts passes these, run by program on the template and printed per
   feature, per test and per direction, phase or step. Comparisons are by position: the moved mesh's vertices and faces
   are renumbered by a seeded random permutation (the seed printed), and a moved hit is mapped back through the
   permutation and the inverse motion before it is compared with the unmoved hit. Distances along the surface run along
   the mesh edges. A region is compared by its centroid and its area (within 25% of the unmoved area), with its Jaccard
   overlap and diameter printed; a curve as in point 8; a point by its distance along the surface.
   - **a. Shift.** The group's surfaces are shifted along each of the six axis directions of the foot frame by 1.5 mm
     (gate g2's p95 bound, 8.1) and by 3 mm, with the bone frames and the windows held where they were (as a source
     arrives with a registration error). A rule that reads only the source follows a rigid shift exactly (the seven
     passing features print 0.00 mm), and a hit held by a template position stays behind by much of it (0.7 to 1.9 mm in
     its worst direction at 1.5 mm in the probe). The bar is a quarter of the shift, between the two: at 1.5 mm every
     hit lies within 0.375 mm of the unmoved hit moved and none is missing or abstains; at 3 mm every hit lies within
     0.75 mm, or a point abstains because a candidate left or entered its window (reported by name; it does not fail).
     Any other missing hit fails.
   - **b. Turn and bend.** The whole group is turned by 5 degrees about each axis of the foot frame through the group's
     own centre (the vertex mean of all its bones, printed), so its joints stay closed; frames and windows held. The
     bend is the field u = A sin(2 pi (z - z0) / lambda + phi) along the foot frame's y axis, z the foot's long axis, z0
     the group's centroid, A = 3 mm, lambda = 100 mm, at eight phases 45 degrees apart, applied to every bone alike;
     frames and windows held. Both tilt the surface against its held frame (the bend by up to 10.7 degrees, its slope up
     to 0.19), and a rule written as a direction then moves with its surface's curvature, about R x the tilt in radians,
     whatever its detector does. So every feature's movement is printed with the tilt it saw, and the 2.25 mm bar gates
     now only the contact facets, whose rule reads no direction (each facet's gap change printed); it gates every
     feature once T6 has measured the registration's rotation residual and the turn and bend are sized from it (section
     17).
   - **c. Rule stability and limit.** Every numeric value a detector uses (f lists them) is moved in both directions by
     the step of its kind: a normal's component t by the angle of 9b's turn, to cos(arccos t - 5 degrees) and cos(arccos
     t + 5 degrees) (0.849 and 0.745 at 0.8), resized with the turn from T6; a share, a length in mm, an area floor, a
     ratio, a weight and a fraction by 20% of its value (a fraction kept within 0 and 1); a percentile by 10 points
     (kept within 1 and 99); a count by 1; a threshold of 0 by sin 5 degrees (0.087) on a normal and 0.02 on a share.
     Among them: CONF_MIN, the region boundary tolerance (0.75 mm), the patch floor (10 mm2), the area floors,
     CONTACT_FLOOR_MM, CONTACT_PCTL, NMS_MM, RATIO_MIN, TROCHLEA_FRONT_SHARE, TROCHLEA_END_MM and the 9 mm ball's
     radius. Pass: a region's area changes by at most 25% and its centroid by at most 2.25 mm; a point's position by at
     most 2.25 mm and its measure by at most 25%; a curve by at most 0.75 mm. A feature that is missing or abstains at a
     step fails that step. A patch that covers more than half its bone at any step fails. A region's spill into other
     region tags (5) is printed at each step beside its area and centroid.
   - **d. Joint space** (contact facets). The partner's surface is offset along its own outward normals by 0.5 mm
     (narrowing the joint) and by -1 mm (widening it); the contact distance is recomputed on the offset source, and the
     1st-percentile gap is printed before and after. Each facet's area changes by at most 25% and its centroid by at
     most 2.25 mm.
   - **e. The tag** (3.3's template test, kept): each detector finds its own tag on the template: a curve within 1 mm
     (the larger of the two means of point 8's comparison) and within 2.25 mm, straight-line, at every sample; a region
     with its centroid within 2.25 mm, its area within 25% and its Jaccard overlap, by vertex, at least TAG_JACCARD_MIN
     = 0.75 of the tag's, holding no vertex of another region's tag (5); a point within 2.25 mm of its tag vertex, along
     the surface.
   - **f. Reach.** Every numeric literal in a function detect_all reaches is a named constant with its kind and unit in
     one table (CONST_KINDS; kinds: normal, share, mm, area, ratio, fraction, percentile, weight, count), which the
     supervisor reads in the diff. The only literals left unnamed are 0, 1 and -1 written as integers in a subscript, a
     range() argument or an axis= or k= keyword, and 2 as an exponent (x ** 2) or a halving divisor (/ 2): 1.0, or 1
     passed as a value (np.percentile(d, 1)), needs a name, as do 0.3 and 0.5 wherever they stand (the present detect
     reach has 363 unnamed literals). CONST_KINDS lists every module-level constant of avg_features that detect_all
     reaches, with its kind, unit and value; a tuple's elements each carry the kind (RING_MM is two lengths); a constant
     set from a template position carries the position it was set from. A walk of the syntax tree of every function
     detect_all reaches (function-local imports, default arguments and closures included) prints every constant read,
     every name read from another build module, every attribute read on what a build-module call returns, every read of
     the window record (W['centre'], W['r'], W['prior']) and every file read, and names every importlib, getattr,
     __import__, globals and vars call. A read of a template position outside the roles of point 2 fails rule 2 by
     itself. Each curve's template curve is moved by 3 mm along each axis in turn: the chosen line keeps the same vertex
     set.
   - **g. Frames wired.** One run moves the template by a known rotation and shift and passes the frames that motion
     gives: every hit equals the unmoved hit moved, within 0.01 mm, and a counter shows that neither template_frames()
     nor _frame() nor importlib.import_module nor a getattr on a build module was called on that path (the present code
     fails it through _talus_build). check_A6 and sense_test, which call template_frames(), are template-only: the walk
     of f shows detect_all does not reach them. This checks the wiring only; the old rigid test, which can fail nothing,
     is removed.
   - **h. Poison.** After the tags are made, every number held at module level in the build modules (talus, foot, and
     any other the walk of f names), inside tuples and lists as well (HEAD_C, CALC_FACETS), is offset by 10 (a position
     by 10 mm along x), and the detectors run again on the template: every feature that counts gives the same hit,
     within 0.01 mm. A changed hit fails the feature and the offset value that changed it is named. A canary proves the
     poison reaches: the present head rule, which reads HEAD_C, run under it must change its hit, or the test fails. The
     window record is not poisoned: 9a moves the surface against it. avg_features's own constants are rule constants,
     stepped by 9c. This catches a read the walk cannot name.

   The tests are deterministic. They are set for the foot: on the skull base, where foramina lie 4.1 to 6 mm apart,
   windows come out at 1.8 to 2.7 mm and would fail a 3 mm shift by construction, so section 15 sets its own sizes.

10. **Region confidence**, measured on the source alone: min(1, area / 10 mm2) times the share of the region's boundary
    vertices (at the rule's own thresholds) that lie within 0.75 mm along the surface of the boundary the rule gives at
    each step of 9c, the worst step taken; the reverse share is printed beside it. A patch with no boundary on its bone,
    or covering more than half of it, has confidence 0. The area factor binds on no kept region on the template (the
    smallest kept, the calcaneus's cuboid surface, is 201.3 mm2), so the boundary share carries the measure; each kept
    region's worst-step share is printed beside the 0.5 bar (CONF_MIN). Three rows must each print confidence under 0.5
    and fail a test of 9: a 9 mm ball about a window centre (its radius a named constant), a rule that holds on the
    whole bone, and a rule with a threshold of 0. A run with every confidence set to 1 must change the kept list; it is
    printed as a second check only. Points and curves keep their CONF_TEXT measures.

11. **Missing features.** A feature's parent is a feature whose hit its rule reads (the walk of 9f prints each read).
    Gray's "on:" says where a part lies, not what finds it: the navicular surface lies on the head but is found by
    contact, so it does not go with the head. A feature whose parent is missing is missing with its parent's reason. A
    feature that fails a test of 9 is missing with the test and its numbers. A reason is printed by the rule or test
    that made the feature missing, never typed; a reason that is a ruling prints as "ruled (section N)" with the
    ruling's words. The head's rule reads the template's ellipsoid (HEAD_C, HEAD_AX, HEAD_R), which point 2 removes, and
    no rule that reads the source alone is ruled, so the head is missing with the reason "no source-only rule" (section
    18); the neck's rule reads the trochlea and the head, so the neck is missing with the head's reason, and the absence
    of a constriction is printed beside it. Of the six of 12, the neck's upper and medial surfaces read the neck, the
    talus's rough depression reads the trochlea and the calcaneus's posterior surface reads the tuberosity; each goes
    with its parent. The claim rule (a later feature does not take a vertex an earlier feature of its bone holds) reads
    every earlier feature that was found. A claim read is not a parent: a missing earlier feature claims nothing. The
    walk of 9f prints each feature's claim reads, and the report marks a hit "claim open" in a source where a feature it
    claims from is missing. A feature missing on the template is not a feature of the build: it keeps its tag for the
    report only, with no mask (so no closer sampling), no landmark term and no abstention zone. This narrows the
    abstention rule at the end of 3.3, which makes a source abstain around a feature not found in it. That rule stays
    for a feature that passes 9 and is not found in one source. But a feature no detector finds on the template would
    make every source abstain there, and 4.1 leaves a hole that size unfilled, so the class would fall back to the
    template's own fine shape: the pull toward the template that 3.1 forbids under R1. The cost: correspondence there
    rests on the surface fit alone, so the average may be blurred at those tags. Phantom row a prints the amplitude
    error at each such tag, as information that cannot fail a build. REPLACED_BY is removed from the code path; each
    missing feature keeps its reason only.

12. **The count.** Each entry of FEATURES carries named=True for the 28 parts section 14 names and named=False
    otherwise; the count is of named entries that pass 9 and 10, and adding an entry cannot change it without the flag.
    It is printed twice: of section 14's 28 and of the 26 Gray names (section 14's two trochlea edges are curves of
    Gray's one trochlea). The six other entries a builder chose (the upper and medial surfaces of the neck; the
    calcaneus's posterior, lateral and medial surfaces; the talus's posterior surface and the rough depression of its
    medial surface) stay in the table with named=False, are detected, tested by 9 and printed as "reported, not
    counted", with no landmark term and no abstention zone; one added later needs the owner's word. The count prints the
    keys it counts, not only their number. The ceiling is an upper bound: a point may still abstain under point 3's
    ratio test, and the builder's run sets the count. Section 14's line "at least 25 named features" stays as written.
    The task that builds these detectors reports the count with each missing feature's measured reason and is accepted
    on its own tests whatever the count. On this template the count is at most 12 (section 18, question 14), and 9 if
    the trochlea fails; the builder's run sets it. T2 as a whole is not accepted below 25 until the owner decides
    (section 18), and his decision is recorded in section 14 with the shortfall and every reason; A6 is re-baselined to
    the passing count in the same edit. No builder chooses a replacement.

**No joint assignment.** A point's or a ring's window radius is at most 0.45 times the distance to its nearest neighbour
of the same kind, so two windows of one kind share no candidate. Each feature takes the strongest of its own candidates
by its kind's measure (a point's prominence, point 3; a ring's is set with the skull, section 15) and keeps it only if
it passes its own ratio test; otherwise it abstains in that source. Phantom row p (two rings 4 mm apart, jittered 3 mm)
must show no swap.

A kept hit with confidence >= 0.5 becomes a landmark term (sigma 1 mm) or a curve term (sigma 1 mm) at levels 4 and 2. A
feature not found in a source makes that source abstain inside the feature's region (mask plus 3 mm) at every level
finer than 8 mm. It still votes at 8 mm there. How that hole is filled in the class's mean is said in 4.1. A feature
missing on the template itself is not a feature of the build: it makes no source abstain (point 11).

### 3.4 The vote weight a_i^L(v)

a_i^L(v) = 1 when all of these hold, else 0:
- the source has surface of the same label within 1.5 mm along n_v of p_v + u_i(p_v);
- the point lies inside the source's field of view by at least 3 mm;
- level L is allowed for this source (3.2), and the feature rule allows it (3.3);
- the point is not in a local-outlier patch (8.2).

The 0/1 mask is then eroded by 1 mm on the surface (kNN graph of p_v) and smoothed with a 1 mm Gaussian, so a vote
fades in and out instead of switching. A weight of 0 is R1's "does not vote there", source by source.

**Ruled with T6b (3 Dec).** Every level is fitted for every source; 3.2 limits only the vote (the weight at a level
the source may not vote at is 0). The source points of a bone that is out of view (R-b) are dropped before R-c. "Within
1.5 mm along n_v" is read as a cylinder: a source point of the same bone within 1.5 mm along n_v and within 1.0 mm
across it. The erosion radius is, per bone, the larger of 1 mm and the median spacing of the template's sample points
(about 1.7 mm in the pilot), so it removes at least one ring; a point keeps 1 only if every sample point of its bone
within that radius is 1. The Gaussian runs over the same bone's sample points within 3 mm, its weights normalised. In
g2's two-way residual a template point counts where the nearest source point of its bone is within 3 mm (a part the
source does not show is not counted), and every source point counts; both are point-to-plane, the template side on the
source's normal and the source side on the warped template's normal.

**Ruled on T6b's stop (3 Dec).** The weight fades across a hole's rim and the field of view's edge by design: the
cylinder, the erosion and the 3 mm Gaussian above leave weight at the rim (up to 0.93 in the pilot's fixture, a 6 mm
hole) and none from about 2.6 mm inside it. So "the points in the hole" and "the points outside the field of view" that
must have weight 0 are the points 4 mm or more inside the rim (within 2 mm of a 6 mm hole's centre) and those more than
1 mm past the edge, which is what the check samples; a point nearer the border may keep a weight. The method and the
check stay as they are; only the pass line is restated (lesson L13).

**Ruled after T6a (3 Dec).** Every length R-a and R-b judge by is in the template's mm, not the source's: the fitted
scale s carries a source in other units (2.3: where the units are not stated the scale is fitted), so g1's rms is the
trimmed rms divided by s and its coverage counts a template point covered when the source's bone is within 2 s source
units; g5 compares the two fits' medians each divided by its own s; R-b's view coverage counts within 3 s. So a source
in metres is judged as the same source in mm, and a source collapsed to one point fails g1 (its residuals shrink with s
but divided by s they are the template's own spread). R-a also refuses, with a ValueError that names it, a source whose
points or normals hold a value that is not finite, a bone the source shares with the template that has fewer than 3
points, and a fitted s that is not finite or below 1e-6. Found by T6a's hostile checker: a one-point source passed g1
at s 0, and a one-point bone raised numpy's own error.

---

## 4. What is averaged, with which weights

Everything below runs level by level. At each level L and point v, each class c that has anything to say gives two
things:
- a **speak tensor** S_c^L(v): a symmetric 3x3 matrix with eigenvalues in [0, 1]. Its eigenvectors are the directions
  the class speaks in; its eigenvalues are how fully it speaks there (1 = a full vote, 0 = silent);
- a **detail value** v_c^L(v), a displacement: the class's level-L part, meaningful in the directions S_c^L spans.

### 4.1 Within a class

**3D class (CT, MRI, meshes).** One vote per donor (8.3):

    v_c^L(v) = sum_i omega_i a_i^L(v) u_i^L(v) / sum_i omega_i a_i^L(v)
    n_eff(v) = (sum_i a_i^L)^2 / sum_i (a_i^L)^2
    A_c^L(v) = Gauss_{sigma = L/2} [ min(1, n_eff(v) / min(5, n_c)) ]       (smoothed on the surface)
    S_c^L(v) = A_c^L(v) I

omega_i is the donor's Huber weight from the previous round (8.2); it is 1 in round 0. n_c is the class's number of
voting donors in the build.

The presence A_c is measured against the class's own support. A one-member class keeps weight 1 wherever its member
speaks. A 200-member class whose donors mostly stop at one plane (scans ending at the same level through a bone) fades
where only one or two continue, instead of switching from the mean of hundreds to the mean of a few at full weight
(critic's `e_subset.py`: with the old min(1, sum a), the class mean stepped by median 0.41 mm, p90 1.04 mm, within
3 mm). This is a declared departure from strict R1 at the edge of thin support (11, point 1). n_eff maps are shown in
P4.

**Holes smaller than a level.** Where a class abstains at level L only on a patch smaller than 2L across (a
feature-abstention patch of 3.3, a local-outlier patch of 8.2), its level-L value inside the patch is the harmonic
extension of its value on the patch's border (a Laplace solve on the kNN graph of p_v), and its presence is held at the
border's. That keeps the template's feature (its size is set by 4.3, not by this fill) without a terrace around it. A
larger hole is not filled: the class abstains there and fades as above.

**Picture class (Gray plates, photographs, radiographs).** Each picture i gives, per level it votes at (8 mm by default),
its own smooth field f_i^L and an information tensor J_i^L(v) (5.4). With each picture's tensor scaled so that its own
peak is 1, Jhat_i = J_i / max_v ||J_i(v)||:

    J_c = sum_i Jhat_i                                   (eigen: J_c = Q diag(lambda_k) Q^T)
    S_c^L = Q diag( smootherstep((lambda_k - 0.02) / 0.98) ) Q^T
    v_c^L = J_c^+ sum_i Jhat_i f_i^L                     (pseudo-inverse over eigenvalues >= 0.02)

Within a direction, pictures that speak equally fully weigh equally (one picture, one vote). smootherstep is
t^3(6t^2 - 15t + 10) clipped to [0, 1], which is C2, so presence never steps.

### 4.2 Across classes, level by level, then the levels add

At each level L and point v:

    M^L(v)  = sum_c S_c^L(v)                                   (eigen: M = Q diag(mu_k) Q^T)
    u^L(v)  = Q diag( 1 / max(1, mu_k) ) Q^T  sum_c S_c^L(v) v_c^L(v)
    u_final(v) = sum_L u^L(v)

- **Equal weight where classes speak fully.** In a direction where k classes speak with full presence, u^L is the
  plain mean of their k level-L values. All 3D classes and one picture direction commute with each other, so there it
  is exact. With pictures from several directions at one point it is the least-squares fusion (11, point 2).
- **Abstention.** A class that is silent at level L (S_c^L = 0) drops out of that level's mean; it is not filled from
  the other classes. A class that votes only at 8 mm (a coarse mesh, a 3 mm CT) therefore says the coarse shape and
  nothing about the fine detail, and the fine detail is the mean of the classes that resolve it. (The draft "completed"
  such a class with the others' mean, which counted the one fine voter again for every coarse-only class: 67%, 75%,
  80% and 83% of the fine vote with 1 to 4 coarse-only classes, critic's `e_levels.py`.)
- **Fade at the edge of everyone's coverage.** Where the total presence in a direction is below 1 (mu_k < 1), the
  level's value is blended toward zero detail at that level, which leaves the coarser levels' consensus and the
  template's own detail at that level. Equivalently, "nobody" is a pseudo-voter of zero detail with weight 1 - mu_k.
  With the presence smoothed at sigma = L/2, a level-4 vote of +0.8 mm next to a 12 mm hole now changes by at most
  0.009 mm between samples 0.05 mm apart and rings by under 0.02 mm after the refit (`rev/fade2.py`; the draft's
  normalised mean jumped 0.76 mm there, `e_fade.py`). This is declared (11, point 1).
- **Unvoted.** A direction with mu_k < 0.02 at every level is unvoted at v and is reported (A9).

This is the owner's "average of their sums": each class's displacement is the sum of its level parts, and when every
class speaks at every level, the sum over levels of the per-level means is the mean of the classes' sums.

### 4.3 Feature sizes (crest height, foramen radius, plate thickness)

Moving a feature is not enough for R2: its size must not be blurred, and it must not be invented.

**Measured per source** that resolves the feature (feature scale >= 3 x its sampling; for a sheet, spacing <= half
its thickness), on the source's own surface, around the assigned hit, and **divided by the source's similarity scale
s_i**, so that size is not counted twice (s_sex is applied once, in 4.5):

| Kind | Parameter |
|---|---|
| point (process, tubercle) | prominence: tip height over the plane fitted to the ring at the base radius |
| curve (crest) | mean ridge height across a 6 mm strip |
| curve (groove) | mean depth across a 6 mm strip |
| ring | least radius along the canal |
| sheet | thickness: the distance between the two faces along the medial surface's normal, from CT intensities with the half-maximum corrected for blur (the profile's full width at half maximum, less the scanner blur estimated on a thick cortex of the same scan) |
| region | area (checked only, never written) |

**Averaged**: per class (mean of its members), then across the classes that measured it, with equal weight. Gray votes
here only through a measure in his text. A class that did not resolve the feature abstains. If none resolved it, the
template's value stands and the report says "template only".

**Written back after the warp, as a residual.** The warp (4.5 step 2) already carries each source's feature size
wherever the 4 mm and 2 mm levels resolve it, because correspondence is held there by the landmark terms. Writing the
whole averaged change before the warp counted it twice (critic's `e_crest.py`: true mean prominence 1.75 mm; warp only
1.63 at [8, 4] and 1.76 at [8, 4, 2]; the draft's edit plus warp 2.13 and 2.26). So:
1. After the warp, the same detector measures each feature on the warped template: p_W.
2. The edit is the residual pbar - p_W, applied with a 3 mm falloff phi (smoothstep of the distance to the tag):
   - raise or deepen: D^E = D^W - (pbar - p_W) phi for a process or crest; the sign is reversed for a groove;
   - widen a ring: D^E = D^W + (rbar - r_W) phi_canal;
   - thicken or thin a sheet: both faces offset by (tbar - t_W)/2 along the medial surface's normal, inside the sheet's
     mask, faded over 3 mm at its edge.
3. The residual is capped at min(1.5 mm, 0.5 x p_W). A capped feature goes on the "needs eyes" list.

Measured (`rev/crest2.py`, same 1D case as the critic's): the result is 1.748 at [8, 4] (residual edit +0.115 mm) and
1.748 at [8, 4, 2] (residual -0.008 mm) against the true 1.748. At level 8 only, the residual hits the cap (+0.5 mm, to
1.693), and the feature is listed. Every feature's residual is printed (A6): a large residual means the warp did not
carry the feature, which R9 wants to see.

**Sheets thinner than the grid can hold.** The template grid cannot hold a sheet thinner than three cells (README:
"a sheet cannot be thinner than three cells of the grid"): 1.2 mm at h = 0.4, 1.5 mm at h = 0.5. One shared smooth
displacement field cannot thin a 1 mm plate to 0.5 mm at the allowed levels either (critic's `e_plate.py`: 0.98 to
0.80 mm at level 8 only; Jacobian at A7's floor before it gets to 0.5 at [8, 4, 2]). So a sheet's averaged thickness is
written back down to 3h and no thinner. Where tbar < 3h, the sheet is built at 3h and the report lists it as
"grid-limited: averaged t = ..., built 3h" (11, point 9). The lateral pterygoid plate, the lamina papyracea, the
perpendicular plate and the sinus walls are the expected entries. Building such plates on a finer local grid is open
question 11.

### 4.4 The fine normal layer (built, off by default)

A smooth warp cannot remove a crease: it maps a crease to a crease. The template's unnamed sharp edges (the boxy
talus) are therefore softened only by the 4 mm level's bulging of the faces between them. A scalar normal-offset layer
at 2 mm (D' = D - n(x) in the surface band, outside feature masks plus 3 mm) is averaged like a level. It is voted only
by sources at <= 1 mm (intensity) or by meshes. It is switched on for a real build only when phantom row m and the real
leave-one-out (A11) both show that it lowers the error. simplest's quick version made the error worse (0.32 to 0.42 mm)
on 1 mm masks, so it is not trusted by default (open question 3).

### 4.5 From points to the solid

1. **Refit.** u_final(p_v) is fitted to the lattices hierarchically (8, then the residual to 4, then to 2) with a small
   membrane penalty (lambda = 0.05), each point weighted by trace(M^L(v))/3 of the level being fitted (one lattice at a
   time; for 3D classes that is the level's presence mu^L). This gives the committed coefficients. A4 bounds what the
   refit costs against the average.
2. **Shape warp.** D_b^W(x) = D_b^T(W^-1(x)), with W(x) = x + u(x), for every template bone b with the same W. The
   inverse W^-1(y) is found by fixed-point steps x_{k+1} = y - u(x_k), which converge where the largest singular value
   of grad u is below 1, with error shrinking by that value per step. So:
   - A7 bounds the largest singular value of grad u to < 0.7 on the band (in addition to the Jacobian determinant in
     [0.5, 2], >= 0.6 within 3 mm of a facet). A shear can have determinant 1 and a large gradient;
   - 8 fixed-point steps are run, then the residual |W(x) - y| is computed at every grid point of the band. Where it is
     above 0.005 mm, up to 4 Newton steps (x <- x - (I + grad u(x))^-1 (W(x) - y)) follow;
   - the largest residual after that is printed and must be <= 0.01 mm (A7).
   It runs in z-slabs of 64 planes, so the skull at 0.5 mm stays within memory. The result is redistanced exactly: each
   grid point within 6 mm (JOINT_REACH + 1, the band the carve reads) gets its signed distance to the warped field's
   own marching-cubes zero surface, point to triangle; the rest is the warped field clipped to 6 mm. (Ruled 3 Dec in
   place of `tarsus._true_distance`, a voxel distance eased by a blur: at h = 1 mm it moved the warped surface 0.4 to
   0.5 mm at p95 on the phantom, and the template's own surface 0.3 to 0.4 mm; the exact distance leaves 0.10 to 0.13
   mm at the warped template points, the warp's own error included.) A map that breaks A7 is reported, never warped.
3. **Feature edits** (4.3), as residuals on the warped bones, giving D_b^E.
4. **Posture** per bone, then the placement solve (7.2).
5. **Size**: everything is scaled by s_sex about the frame's origin (6.1).
6. **Split and carve** (7.2 step 3): every pair of bones within reach is carved to its gap.
7. **Mesh** by the existing `sdf.finish` (marching cubes, crumbs dropped, Taubin, simplify) at the template's h. No new
   stair-step can come in, because the grid and the smoothing are the template's own.

The inside (`structure.py`), the sinuses and the joint surfaces move with the bone. Surface grain (`surface.roughen`)
is added after the warp, as now. It is not averaged.

---

## 5. How a picture votes (Gray's plates, photographs, radiographs)

### 5.1 What a picture can say

An outline fixes the surface only along its rim (the contour generator), and only in one direction: the outline's
normal in the picture. Lines drawn inside the outline (joint lines, crests, borders; `traces/tarsus_lines.json`) fix
their feature curves in the same way. Shading never votes (`platematch.shading_relief` stays a check). A picture never
says anything along its view direction.

### 5.2 The outline of each picture

| Kind | How the outline is obtained |
|---|---|
| Gray plates | the committed traces: `traces/tarsus_outlines.npz` (Figs. 268, 269, 290, 291), `traces/talus_plates.npz`, `traces/calcaneus_plates.npz`, and the drawn lines in `traces/tarsus_lines.json`. They were made by `platematch.silhouette` after `no_text` and `leader_lines` |
| Other drawings, photographs | Otsu threshold, then the largest component, then the ledger's `erase` polygons. A person checks the outline; if it is wrong, it is traced by hand. The polyline is kept in `traces/avg2d/<id>.json` (open question 1) |
| Plain radiographs | only edge segments a person marks as one bone's and not overlapped by another bone. Nothing automatic: the bones overlap in every view |

The picture's pixels never leave the job, except Gray's public-domain plates (A2).

### 5.3 The camera, fitted for each picture

| Kind | Model | Free | Bounds |
|---|---|---|---|
| Gray plate, atlas drawing | scaled orthographic | in-plane turn, scale, shift; tilt (two angles) | tilt within ±5° of the nominal view. The nominal views are the committed poses (`foot_frame.pose`, `tarsus.REG_HI` with `view`, `platematch.CALCANEUS`, the `_pose` entries of the plate traces) |
| Photograph | weak perspective; pinhole when the object fills more than 1/10 of the distance (EXIF focal length if present) | the same, plus the focal length for a pinhole | tilt ±8° if a person has marked at least 4 feature points in the picture, else ±5° |
| Plain radiograph | weak perspective (assumption: 1 m or more from source to detector) | the same | the nominal view is set by the projection's name (lateral, dorsoplantar, Harris axial) |

- **Landmarks first.** Where a person has marked at least 4 named feature points in the picture, the tilt is first
  fitted to them (a least-squares fit of the camera to the template's tags at the round r-1 consensus). The outline
  then refines it.
- **Objective.** A robust chamfer (Huber 0.5 mm) between the consensus's predicted rim (`platematch.cast` on the round
  r-1 consensus field at h = 0.4) and the picture's outline, plus the drawn-line chamfer. It is minimised by
  Nelder-Mead, as `platematch.fit` does, but on the chamfer.
- **Starts.** 24, from a fixed Halton sequence inside the tilt bounds.
- **Mirror.** The whole fit also runs on the picture's mirror image. If the mirror's final cost is better by the g5
  margin (its outline gap median lower by >= 0.3 mm), the picture is excluded as mislabelled (2.1).
- **Identifiability and correctness gates.** The picture abstains entirely if any of these holds:
  - fewer than 3 of the 24 starts reach within 1% of the best cost (the agreement test needs a population);
  - among those starts, the tilt angles spread more than 3° or the scale more than 2%;
  - any fitted angle lies within 1° of its bound (a fit that stops at the bound is not a fitted angle; the critic's
    `e_camera.py`: a 10° nominal-view error fits at 5.00° with every rim gap under the 3 mm cut);
  - the outline gap at the fit has p95 > 1.0 mm.

exp2 measured why tilt is bounded: a free tilt soaked up 3.9 to 8.4 degrees and 6 to 13% of size.

### 5.4 The vote: a picture's own smooth field

A per-point vote on the rim band would be a hard step: the band is about 2.7 mm wide (a 12 mm radius across the rim),
and wherever the picture disagrees with the 3D classes, an exact per-point mean is a belt that follows the silhouette.
Measured (critic's `e_band.py`, CT says 0, one plate +1 mm): a belt 0.31 to 0.47 mm high with a FWHM of 2.4 to 4.2 mm
even with the taper honoured; nothing in a bone has that shape. So a picture does not vote per point. It votes through
**the smooth change of the bone that best explains its outline**:

1. **Rim data.** At each sample point v on the picture's rim (visible, |n_v . e_view| < 0.15, within one pixel of the
   cast silhouette's edge, or under a drawn line):
   - the direction d_v is the in-picture outline normal, lifted to 3D;
   - the value r_v is the displacement along d_v that the picture asks for, in template terms: u_{r-1}(v) . d_v plus
     the signed gap in mm (at the fitted scale, divided by the picture's own similarity scale, so size does not enter),
     from v's projection to the outline along d_v;
   - the weight w_v tapers from 1 at |n . e| = 0 to 0 at 0.15. It is 0 in lettering and leader zones. In a radiograph
     it is 0 wherever another projected bone of the group lies within 2 mm of the rim. It is 0 where |gap| > 3 mm.
2. **The picture's field.** A vector B-spline field f_i on the 8 mm lattice (and on the 4 mm lattice for the residual,
   when that level is on) is fitted to sum_v w_v (d_v . f_i(v) - r_v)^2 plus a membrane penalty (lambda 0.05). The
   membrane makes the field continue smoothly away from the rim; it never says anything along e_view.
3. **Its information.** J_i(v) = sum_j beta_j(v) sum_{v'} w_{v'} beta_j(v')^2 d_{v'} d_{v'}^T (the diagonal blocks of
   the fit's normal matrix, carried to v through the basis). It is large on and near the rim, and falls smoothly to 0
   over the basis functions' support (about 2L from the rim at level L).
4. The picture class's S_c and v_c are formed from the Jhat_i and f_i as in 4.1.

Measured (`rev/pic_field3.py`; CT votes 0, one plate +1 mm on its rim, 8 mm level): the result is a swell 0.45 mm high
on the rim (an equal-weight mean would be 0.50), FWHM 11 mm, largest slope 4.7°, largest added curvature 0.027 per mm
(radius >= 38 mm; the talus's own surfaces curve at 0.05 to 0.08 per mm). It reaches 14.6 mm from the rim. At the 4 mm
level the same case adds curvature 0.10 per mm and a 9° slope over 6 mm, which is why a picture votes at 4 mm only once
phantom row n passes with it on.

A picture therefore votes a little beyond the band it sees (its smooth field, with fading weight), and at slightly less
than full weight on its own rim. That is how R1 and R2 are reconciled. It is declared (11, point 2) and put to the
supervisor (open question 12).

A picture's vote is never a size (6.1). Pictures alone cannot build a structure: each picture covers about 15% of the
surface, the view direction is never voted, and A9 requires an unvoted share <= 2%. A structure needs at least one 3D
class with members (11, point 10).

### 5.5 Gray's class

- **Plates.** Each plate is one vote (R1: "one plate is one vote"). Each is fitted with a camera and measured against
  the consensus like any other picture. It is not declared right. The pilot's plate votes come from the committed
  traces (5.2), so they do not depend on re-reading the scan. The scan still has its ledger row (13.2), for credit and
  so that the traces can be checked against it.
- **Text measures**: size, and feature parameters.
- **The template** is R3's Gray entry and the carrier of every detail. It is not counted a second time as a vote on the
  surfaces between the plates' views: our code interpolated those, Gray did not draw them.

Choice: plates as votes measured each round, not "zero on the outline band", because the latter asserts the template
instead of measuring the plates. plan.md shows the template does not match them exactly (`foot_frame.RESID_RMS_MM` 1.0
to 1.3 mm).

### 5.6 Copies

Two pictures whose silhouettes agree at IoU >= 0.97 after camera alignment are one vote (one donor key). A drawing
copied from a Gray plate joins the Gray plate's donor key and is dropped as a duplicate.

---

## 6. Size, sex and posture

### 6.1 Size

Size is the scale s_i of the source's similarity fit: the centroid size of the corresponding sample points over the
whole group, against the template's. Bone-to-bone proportions are shape, so one scale serves the whole group.

| Class | Votes on size? |
|---|---|
| CT, MRI | yes |
| Meshes | only where the units are stated |
| Gray | only through a measure in units in his text, as a ratio against the template's same measure, in log |
| Pictures | only with a calibration: a ruler or scale bar, a radiograph marker, a stated real size |

Per class, the mean of log s_i over its sexed members, per sex. The final value is the equal-weight mean over the
classes that have size votes of that sex: s_sex = exp(mean_c mean_i log s_i). Unsexed sources vote on a pooled size,
which is used for a sex only when no class has a source of that sex (the report says so). The template is a man ("one
adult man"); s is relative to it. Shape displacements and feature parameters are scale-free (3, 4.3), so size enters
once.

### 6.2 Sex and shape

Shape is pooled across the sexes. A sex-specific shape is built only when at least two classes each have at least 5
sexed donors of each sex. Then the difference (u_c,male - u_c,female)/2, averaged over those classes, is added at the
8 and 4 mm levels only. The female build is the pooled (or female) shape at the female size.

### 6.3 Posture

- The posture joints (`POSTURE_JOINTS`) are voted only by sources in a stated standing or weight-bearing posture:
  - Gray's side plates, which are drawn standing (`foot_frame.STAND_DEG`); Gray's posture vote is the template's own,
    because the template was built from them;
  - weight-bearing lateral radiographs: calcaneal pitch and talar declination, from lines a person marks;
  - standing CT, if any.
- The other bones' relative rigid motions are voted by every class.
- Per joint, the vote is the relative rotation (a rotation vector) and shift of the child bone against its parent.
  They are averaged per class, then across classes, by the Karcher mean on SO(3) (a few iterations of the log-mean)
  and the arithmetic mean of shifts. A 2D angle votes only about its own axis.
- With only Gray voting, the template's posture stands, and that is declared (A12).

---

## 7. The group: one warp, posture, placement, split (R4)

### 7.1 One warp for the whole group

The whole tarsus (all 7 bones and the spaces between them) is registered, averaged and warped by one W. Only the
talus and calcaneus are accepted in the pilot. W is invertible on the band (A7: determinant, largest singular value
and the inverse's residual). An invertible map keeps disjoint solids disjoint, so after the warp no bone passes through
another. Posture (7.2 step 1) comes after W, so W's invertibility does not cover it: the carve of step 3 does.

### 7.2 Posture, then placement, then the carve

The order is pose after shape: x = Pose_b(W(p)). Shape was measured in the template's posture (3, R-b), so it is
applied first.

**Near pairs.** `avg_frame.GROUPS` lists, besides the articulating pairs (`tarsus.ARTIC`, 9), every other pair of
bones whose template fields come within `tarsus.JOINT_REACH` (5 mm) of each other: for the foot at least
cuboid-navicular (they "articulate only occasionally (a non-articular gap)", `tarsus.py` beside `ARTIC`),
calcaneus-navicular ("joined by ligament only") and talus-cuboid if they come within reach. The list is computed from
the template, not typed. Each near pair's clearance is c_ab = min(0.5 mm, the template's own least gap between them).

1. Each bone's warped field is moved by its averaged rigid posture correction Pose_b (6.3), about the centre of its
   joint with its parent (the `JointSurface` fit's centre). Each bone's own field is resampled, so a rigid motion
   cannot fold.
2. **Placement solve.** Small per-bone shifts (and turns of at most 1°) are solved together by `least_squares`, so that
   each articulating pair's median facet gap equals its averaged joint space g_ab. Every facet point of an articulating
   pair stays >= 0.3 mm from the neighbour, every near point of a near pair stays >= min(0.3 mm, c_ab), and the posture
   of step 1 is kept within 1°.
3. **Carve**, per articulating pair (a, b) inside the pair's facet zone (both bones within `tarsus.JOINT_REACH`), and
   per near pair wherever both are within `JOINT_REACH`, on redistanced fields:

       m = (D_a - D_b) / 2
       D_a' = max(D_a, m + g/2),   D_b' = max(D_b, -m + g/2)

   with g = g_ab for an articulating pair and g = c_ab for a near pair. It is a soft max with radius `tarsus.RIM_K`
   (0.6 mm), so the rims stay rounded. Each bone keeps only the points that lie at least g nearer to it than to its
   neighbour. So no two bones within reach can overlap, by construction. Two bones farther apart than `JOINT_REACH`
   before posture could meet only if posture and placement moved them by more than 5 mm; the placement solve's
   constraints and A8 check that this did not happen. The carve's depth (how much each bone loses) is printed, for
   articulating and near pairs separately. More than 0.5 mm anywhere fails A8: averaging has broken the joint, and
   that is investigated, not hidden.
4. Each bone is kept in one piece with no closed voids (as `tarsus.separate` does).

Without standing sources other than Gray, step 1 is the identity and steps 2 and 3 still run.

Proof on a phantom (row b): ±10° of random subtalar and talonavicular posture on supine phantoms must not move the shape
mean by more than 0.2 mm (p95).

### 7.3 The averaged joint space

Per articulating pair, each source with both bones in view and a slice spacing <= 1.0 mm measures the median gap over
the facet zone. The facet zone is the template's facet region carried through u_i; the gap is measured between the two
bones' intensity surfaces along the joint's normal. Meshes of assembled feet also measure it; drawings and dry-bone
single meshes abstain. The values are divided by s_i, averaged per class, then across classes, per sex where sexed, and
scaled with the bone. Where no source qualifies, the template's own gap is kept and reported as unvoted.

### 7.4 Skull and jaw

The skull is one group, split later by `bones.py`. The jaw's place is fixed by contact, not averaged: the teeth in the
template's occlusion and the condyle in the fossa with the averaged joint space. The TMJ clearance is checked against
the README's aim of about 2 mm. CT mouths are open by varying amounts, so jaw posture is not averaged.

---

## 8. Robustness

### 8.1 Gates on each source (printed for every source; A3)

| Gate | Test | On failure |
|---|---|---|
| g1 similarity | trimmed rms <= 3 mm and >= 70% of template points within 2 mm | excluded |
| g2 non-rigid | two-way residual median <= 0.5 mm and p95 <= 1.5 mm (sampling <= 1 mm; 2.0 mm otherwise); least Jacobian >= 0.3 | excluded |
| g3 features | >= 60% of the group's features found and assigned (3.3) | votes at 8 mm only |
| g4 outlier (round >= 1) | p95 of |u_i - c_prev| <= 4 mm | Huber weight omega_i = min(1, 2 mm / p95); above 8 mm, excluded |
| g5 side | the mirrored fit (3D: R-a; picture: camera, 5.3) is not better by >= 0.3 mm | excluded as mislabelled |
| g6 specimen | no metal; no growth plate; no fracture; age >= 18 where stated | excluded (a fracture excludes only that bone) |
| g7 split (CT) | every in-view bone labelled; volumes within ±35% of the template's ratios | random walker once, then excluded |
| g8 camera (pictures) | the four abstention tests of 5.3 | abstains |

**A class with one or two members** keeps its full weight (R1). Its members must pass tighter limits (g2 median <=
0.4 mm, p95 <= 1.2 mm). Its residual picture is marked "needs eyes", and a person must look at it before acceptance.
The report puts its region of influence (where it moves the final by more than 1 mm) first in the disagreement list.
Choice: not "admit only if inside the CT class's spread", because that rule makes CT the judge of every other class,
which R1 forbids.

Age: no upper limit. Most clinical CT is from older patients, and a cut would remove most of the class without evidence
that it biases bone shape. Osteophytes are handled by local abstention (8.2). The age spread is printed.

### 8.2 Outliers that leave shards additive

omega_i is computed against the previous round's class centre, which is fixed within a round. So each shard's sums add
up across shards.

**Local patch abstention** (fracture lip, osteophyte, label leak), round >= 1: where |n_v . (u_i - c_prev(v))| >
max(3.5 sigma_prev(v), 1.5 mm) over a patch of at least 3 mm, a_i = 0 on that patch at every level. sigma_prev is the
class's rms spread from the previous round's sums. This is abstention (R1), not a weight. A patch smaller than 2L is
filled harmonically in the class mean at level L (4.1).

c_prev and sigma_prev for the CT class come from the previous combine's published CT sums. For classes under 5 donors
they exist only inside the combine job, which processes those classes itself.

**Pooling floor (>= 5) after gates.** A shard publishes a stratum only if at least 5 of its donors pass every gate. Per
point and level, the pooled mean is written only where at least 5 donors have a_i > 0; elsewhere the shard writes mean 0
and weight 0, which the combine reads as abstention. Shards are sized to about 8 subjects, to leave margin (13.4).
Subjects of a shard that published nothing go to a remainder list for a later shard of the same round. To keep the loss
small, subjects are grouped into shards by the census's coverage (subjects whose scans end at similar planes through
the group share a shard). The share of donor-votes lost to the floor is printed per level (A2). This floor exists only
because of open question 5; if pooled sums may not leave a runner at all, it changes with the answer.

### 8.3 One donor, one vote

Each ledger row has a `donor` key and a `derived_from` key. A donor votes in one class per structure: the most direct
one (the CT over a mesh made from that CT). A mesh made from a CT adds that segmentation's error, not independent
information. A derived source whose parent is refused or held is itself refused (licence taint). The same applies to
the template's helper sources (1, provenance manifest).

### 8.4 Influence and stability

- In the combine job, every in-job source is left out in turn (a cheap recompute from the in-memory votes). Its
  movement of the final must stay within 1.5 x the bound |u_i - c| / (n_c k), where n_c is its class's size and k the
  number of classes voting. A larger movement means the bookkeeping is wrong (A11).
- Leave-one-shard-out from the shard sums. Leave-one-class-out maps are printed for information only: R1 fixes the
  weights.

---

## 9. Proof (R9): numbers, pictures, acceptance checks

### 9.1 Numbers (written to `report.json` and `report.txt` by `avg_report.py`)

- **Per source** (computed in the job; numbers only): id, class, donor, sex, side, age, gates g1 to g8 and their
  numbers, omega, the share of the template it voted on per level, and the distance of the final (at the source's size
  and pose) to the source's surface (mean, p95, max). For a picture: the outline gap (mean, p95, max) and IoU at its
  refitted camera, its fitted angles and their distance to the bounds, the mirror test's margin.
  CT distances come from the last round's shards, measured against the round r-1 consensus. The stop rule (3.1) bounds
  the combined update to 0.05 mm p95, and the report prints the actual value beside the distances.
- **Per class**: members used and excluded with reasons; coverage per level; n_eff ranges; the distance of the final
  to the class mean (mean, p95, max); size per sex.
- **Disagreement**: per point, the largest normal distance between any two class means. The 10 largest regions,
  clustered at 5 mm, are listed with the nearest named feature and the classes involved (for example "sustentaculum
  tali, under-surface: CT +1.8 mm, images -0.9 mm").
- **Weights**: per class, the area where it votes at full weight, the area in fade bands, and the unvoted area; per
  picture, the area where its presence exceeds 0.5.
- **Features**: per feature, the averaged parameter, p_W on the warped template, the residual edit, capped or not,
  "template only" or "grid-limited" where so.
- **Rounds**: the combined update's p95 per level and round (3.1); frame drift per round.
- **Joints, sizes per sex, posture angles, mesh checks, carve depths** (articulating and near pairs apart).

### 9.2 Pictures (jpg; every one shows the average, never a source)

| # | Picture |
|---|---|
| P1 | the result, men and women, 6 views each, beside the template in the same views |
| P2 | per class: the result coloured by its signed distance to that class's mean |
| P3 | the disagreement map with the top 10 regions numbered |
| P4 | coverage: which classes vote where, per level; n_eff of each 3D class; fade bands; each picture's presence; unvoted area |
| P5 | Gray's plates with the result's outline drawn over them (public domain). For any other picture: its traced outline beside the result's outline at the fitted camera, without the picture's pixels |
| P6 | every named feature close up: template, then result |
| P7 | the group with joint spaces coloured by gap; sections through the talocalcaneal joints and the sinus tarsi |
| P8 | the A0 phantom sheet: truth against result |

The numbers say it is the average; the pictures say whether it looks like a bone. "Done" needs both, plus a person
having looked at P1, P3, P6 and P7. Until then A9 prints `needs eyes: <list>`, and the list is signed off in the task's
result packet.

**The build is sculpted in passes (the owner, 3 Dec).** The averaged model is built and looked at pass by pass, never
assembled in one run and looked at only at the end. Each pass is the method's own step, so every pass is still the
average of all sources; the passes only fix the order, what is printed and when the builder looks.

| Pass | What it is (the method's step) | Printed | Looked at |
|---|---|---|---|
| clay | round 0 at 8 mm only: every source registered (R-a, R-b, R-c at 8 mm) and combined at 8 mm (4.2) | sources and classes voting, sample points voting, unvoted area | P1 views and a turntable of each bone |
| fill, at most 3 | groupwise rounds at 8 and 4 mm (3.1), each from the last | the combined update's p95 per level, unvoted area, frame drift | turntable; P4 coverage |
| detail, at most 4 | the 2 mm level, then the named features (3.3, 4.3), then the fine normal layer's test (4.4) | features found and assigned, residual edits, capped ones | P6 features close up; turntable |
| paint, 2 | review colours on the average, never a source's texture: disagreement (P3), then coverage by class (P4) | the 10 largest disagreement regions | P3, P4 |
| turn | the finished group and each bone turned through 360 degrees, 24 views 15 degrees apart, in a contact sheet | closed surface, no self-intersection, joint gaps | the whole sheet |

After each pass the builder renders the pictures named, looks at them and writes in one line per bone what it saw
before the next pass starts; a pass that makes a bone look worse (a hole, a fold, a lump the numbers did not flag) is
undone and its cause found. The stop rules stay the method's: a fill or detail pass that meets 3.1's residual rule
ends that stage early, and "at most" never forces a pass.

### 9.3 Acceptance checks

`avg_checks.py --check A<n>[,A<m>...]` prints one line per ID, `A<n> PASS|FAIL|NOT-BUILT <numbers>`, and exits 1 if any
requested ID is not PASS. `avg_checks.py` is only a registry: each ID's code is a function `check_A<n>(ctx)` in the
module that owns it (13.1), imported when asked for. An ID whose module does not exist yet prints NOT-BUILT.

| ID | What (module) | Pass |
|---|---|---|
| A0 | phantom population (`avg_phantom`) | every row of section 10 named in the task's packet within its tolerance; the full form's run names pinned in the result packet; it gates every real round |
| A1 | licences and credits (`avg_ledger`) | applies to the ids in the job's `spec.json` and to the template's provenance manifest (not to every ledger row): each is an `admitted` row, or a member of an `admitted` archive row; licence in the allow-set; licence evidence URL and read date present; `upstream.status` is `stated` with ids, or `none` for an original work; `sha ok <id>` printed for every fetched file or member. The ledger's self-test rejects every bad row of 13.2. `AVG_CREDITS.md` regenerated from `used.json` (the union of sources with weight > 0 in any round of the build, plus the manifest's helpers) is byte-equal to the committed one |
| A2 | nothing raw (R6) (`avg_job`) | committed and published files are only .py .json .md .txt .tsv .jpg .log; no DICOM, NIfTI, NRRD, STL, OBJ, PLY or glTF signature in any (magic-byte scan); `run.log` and every .txt contain none of `pixdim`, `srow_`, `descrip`, `qoffset`, `quatern_`, `sform`, `qform`, `aux_file`, and no line with more than 32 numbers; each committed shape file <= 400 KB; every published shard file has `n_donors` >= 5 and, read from the file itself, >= 5 contributing donors at every point and level where its weight is > 0; the share of donor-votes lost to the floor printed; no per-source geometry or source pixels (except Gray's plates); `DROPPED.txt` absent from every result |
| A3 | registration gates (`avg_register`) | g1 to g8 printed for every source; >= 80% of CT sources pass; every exclusion and abstention has its rule; none chosen by hand |
| A4 | it is the average (`avg_combine`) | at >= 95% of voted points, per level and direction voted, |d . (x_final - xbar)| <= 0.15 mm, where xbar is the 4.2 result computed in the job before the refit; and in each named feature's region, 100% of its points within 0.25 mm (the worst region printed with its value); size within 0.5% of the equal-weight class mean, per sex |
| A5 | abstention honoured (R1) (`avg_combine`) | a class's value pushed out by 3 mm where it abstains changes the final there by < 0.01 mm; the same push where it votes alone with full presence moves the final 3 ± 0.05 mm; where it votes with k-1 others, 3/k ± 0.05 mm; a class pushed 3 mm at level 4, at a point where one other class speaks at level 4 and a third class is coarse-only, moves the final 3/2 ± 0.05 mm |
| A6 | named features survive (R2) (`avg_features`) | every feature in the table passes its detector on the result: a ring is open (Euler number) with least radius within ±15% of its averaged value; a point or curve's amplitude within ±15% of its averaged value, same sign; a sheet's thickness within ±15% of its averaged value, or built at 3h and listed "grid-limited"; a region's area within ±25% of the template's carried value; every feature's residual edit printed; every capped feature listed |
| A7 | not jagged, faceted or stepped (`avg_warp`) | `check_mesh`: closed, one piece per bone, 0 self-cuts, no voids. W: Jacobian determinant in [0.5, 2] on the band, >= 0.6 near facets; largest singular value of grad u < 0.7 on the band; inverse residual max |W(W^-1(y)) - y| <= 0.01 mm. Roughness (p99 of each point's offset from its Taubin-smoothed self, away from features) <= 1.15 x the template's. Share of edges with dihedral > 30° outside feature masks <= the template's + 0.1 points. Stair energy (curvature power at the grid's period along sections) <= the template's. The roughness and dihedral tests are run globally and again in a 5 mm strip around each voting picture's projected rim curve and within 5 mm of each abstention hole and coverage edge, each against the template's value in the same strip |
| A8 | the group fits (`avg_warp`) | 0 vertices of a bone inside another, for every pair (`check_mesh.inside` on `surface_points`), and `tarsus.check_a2` overlap 0.0; per articulating joint >= 70% of facet gaps in 0.8 to 2.0 mm; median within ±0.3 mm of g_ab where voted; carve depth <= 0.5 mm, printed for articulating and near pairs apart; every near pair's least gap >= min(0.3 mm, c_ab); sinus tarsi narrowest >= 2.5 mm |
| A9 | report complete (`avg_report`) | the 9.1 tables, the top-10 disagreement list and P1 to P8 present and non-empty; at least one 3D class with members for every accepted bone; unvoted share <= 2% on accepted bones; the `needs eyes` list printed |
| A10 | rebuildable and pinned (`avg_encode`, `avg_role_compare`) | (a) the template at the commit plus the committed file rebuild the job's fields within 0.01 mm in the band; (b) decoding against a template that fails the fingerprint is refused; (c) once per accepted group, a second complete build (a new build id, every step again from the ledger) gives coefficients within 0.05 mm at every p_v; (d) frame drift per round <= 0.2 mm and 0.3°; (e) the template built on the runner and locally have fingerprints within 0.01 mm |
| A11 | stable (`avg_combine`) | leaving out any one CT shard moves the final <= 0.3 mm (p95); each in-job source within 1.5 x its influence bound (8.4); leave-one-class-out maps written |
| A12 | posture (`avg_combine`) | calcaneal pitch, talar declination and the talo-first-metatarsal angle printed with their voting sources; within 1° of the equal-weight mean of the standing classes |
| A13a | side (`avg_register`, `avg_project`) | the side test agrees with every admitted label by >= 0.3 mm, for 3D sources and pictures; the mirrored-left and right subsets' means differ by <= 1.0 mm rms (information only when either has < 5) |
| A13b | sex and size (`avg_combine`) | sexed counts and size per class printed; pooled or sex-specific shape stated |
| A14 | picture votes (`avg_project`) | every picture's g8 tests printed; no voting picture has an angle within 1° of a bound or fewer than 3 agreeing starts; copies merged; outline gap p95 <= 1.0 mm at the final for each voting picture; rows h, n and r passed |
| A15 | resolution (`avg_register`) | a table per source and level: votes only where 3.2 allows; no surface vote finer than 8 mm where the template is thinner than 2 of its voxels |
| A16 | budget (`avg_job`) | each runner job <= 45 min (`meta.json` seconds <= 2700); peak memory <= 12 GB, as the peak of MemTotal - MemAvailable sampled every 2 s from /proc/meminfo by a thread of the job (this counts every child process); every result file < 2 MB; each local task within its stated time under `ulimit -v 4000000` |
| A17 | job harness (`avg_job`, `dev/avg_dispatch`) | a job refuses, with a printed reason and no download, on each of: code commit not `$SRC`'s HEAD; ledger sha differs; template fingerprint off by > 0.01 mm; any `prev` branch head not the commit named, or its `meta.json` exit_code not 0; a name not unique for its build (not carrying the build id). The logger prints only whitelisted keys (13.4) |
| A18 | census merge (`avg_ledger`) | `avg_ledger.py merge` prints the number of subject rows merged, the count per structure and the new ledger sha256; every merged row has a sha256 and the archive row as parent; the self-test still passes |
| A19 | B-spline (`avg_bspline`) | (a) matrix and map_coordinates evaluations agree to 1e-9; (b) on the synthetic set the mean B-spline displacement beats both the template and the field average (p95 error) and keeps the canal >= 0.95 x its true depth; (c) mean-warp Jacobian in [0.5, 2]; (d) a 4 mm level solved by CG within 2 min for one donor; (e) a full run <= 3 min under `ulimit -v 4000000` |

---

## 10. The phantom population (A0): `avg_phantom.py`

Synthetic sources are made from the tarsus template under a known truth: a known mean warp (smooth, about 3 mm), known
feature-size changes, and known per-source deviations. The truth is known, so every check is a number against it. The
small form runs locally at 1 mm on talus and calcaneus only (<= 3 min under `ulimit -v 4000000`). The full form runs
on the runner at the build's settings, split into phantom shards that each fit in 45 minutes (role `phantom`, 13.4).
Each row runs first with known correspondences and cameras (testing the combine, T4), then with them hidden (testing
registration and the camera fit, T6 and T8). The task column says where each row is first accepted.

| Row | Injection | Pass | Task |
|---|---|---|---|
| a | feature place jitter 2 mm; crest heights 1.0 to 2.6 mm across donors | error to the true mean <= 0.3 mm mean, 1.0 mm p99, printed per level and per round beside the field-average baseline; every feature amplitude within 15% of the true mean; every residual edit printed | T4, T6 |
| b | ±10° random subtalar and talonavicular posture on supine phantoms; standing ones at the truth | shape mean moves <= 0.2 mm p95; posture recovered within 1° from the standing ones only | T4, T6 |
| c | male and female scales 1.00 and 0.92 | each sex's size within 1% | T4, T6 |
| d | a third mirrored and labelled left; one mislabelled | mirrored correctly; the mislabel caught by g5 | T6 |
| e | a 4 mm lump on 1 of 20 | the final moves < 0.3 mm there (local abstention) | T4, T6 |
| f | a lone mesh-class member 3 mm off in one region | the final moves 3/k ± 0.05 mm there (R1 held, not excluded); flagged "needs eyes" | T4, T6 |
| g | CT phantoms voxelised at 0.8, 1.5 and 3 mm with blur, surfaced from intensities | each votes only at its allowed levels; A7's stair energy <= the template's | T6 |
| h | pictures made by projecting phantoms through random weak-perspective cameras within the bounds; outlines only | contour-offset recovery median in [0.85, 1.15]; unidentifiable ones abstain | T8 |
| i | two copied drawings | merged into one vote | T8 |
| j | a class covering only the upper half | no ridge at its edge: A7's strip tests within bound; fade area printed | T4, T6 |
| k | the same donor as a CT and as a mesh | counted once | T4, T6 |
| l | A4 and A5 run on the phantom, including A5's mixed-level case | pass | T4, T6 |
| m | the fine normal layer on and off (4.4) | recorded; the layer may be switched on for real builds only if "on" lowers the row-a error | T4 |
| n | one plate disagreeing with the 3D classes by 1 mm along its whole rim | the final on the rim within [0.40, 0.55] mm of the 3D value; A7's strip tests around the rim curve pass; largest added curvature printed (expected <= 0.03 per mm at 8 mm). Run again with the picture's 4 mm level on: recorded, and the level may be switched on only if the strip tests pass | T4 (known camera), T8 (fitted) |
| o | one class alone at level 4 with a 6 mm and a 20 mm abstention hole | no jump > 0.05 mm between neighbouring p_v anywhere; A7's strip tests within 5 mm of each hole | T4 |
| p | two synthetic canals 4 mm apart drilled in the calcaneus phantom, each source's pair jittered by 3 mm | no swapped assignment in any source (abstention allowed); both canals open in the result | T6 |
| q | a sheet built at 3h + 1 cells in the phantom template; sources thicken it by 50%, or thin it below 3h | thickening within 15%; thinning built at 3h and listed "grid-limited" with the averaged value | T4, T6 |
| r | pictures with the nominal view 10° off, and mirrored pictures | every one abstains (angle at its bound) or is excluded (mirror); none votes | T8 |
| s | 200 donors, 197 of which stop at one plane through a bone | no jump > 0.05 mm between neighbouring p_v across the plane; the n_eff fade printed | T4 |

---

## 11. Rulings met only with a declared limit

1. **R1 at the edge of coverage.** A strict equal-weight mean jumps where a class stops voting, and that jump is a
   ridge, which R2 forbids. So presence fades: a 3D class's presence follows its effective donor count (4.1), and where
   the total presence is below 1 the level's value fades toward no detail at that level (4.2). Holes smaller than 2L
   in one class are filled from their borders (4.1). Inside fades the weights are not equal, and "nobody" acts as a
   pseudo-voter of zero detail. The fade area is printed (expected < 15% of the surface).
2. **R1 and pictures.** A picture's outline fixes the surface only on a band about 2.7 mm wide. An exact per-point mean
   there makes a belt along every silhouette, which R2 forbids, so R1 and R2 cannot both be met literally. This spec
   meets R2 and departs from R1 in a declared way: a picture votes through its own smooth field (5.4), which reaches
   up to about 15 mm from its rim at fading weight, and weighs about 0.8 of a full class vote on the rim itself. A
   picture never votes along its view direction. With pictures seen from several directions at one point, the combine
   is the least-squares fusion, not exactly a per-direction mean. Open question 12 puts this to the supervisor.
3. **R1 with one-member classes.** One CAD foot weighs as much as hundreds of CT scans. Only gates and "needs eyes"
   protect against it. A changed rule is the owner's decision (open question 4).
4. **R1 with R3.** The template votes only through Gray's plates and text. The surfaces between the plates' views are
   carried, not voted, which is what lets the other classes remove the boxy surfaces there.
5. **R2 against resolution.** Sub-millimetre details are averaged only among the sources that resolve them, often Gray
   alone. The report names each such feature.
6. **R2 and unnamed template creases.** A smooth warp cannot erase a crease. Unless the fine normal layer passes (4.4),
   the template's unnamed sharp edges are softened only by the 4 mm level (open question 3).
7. **R4 posture** is averaged only over standing sources. Supine CT votes on bone shape, not on joint angles.
8. **R6 and the CT sums.** The design publishes pooled CT sums (>= 5 donors at every point) on public result branches
   between rounds. Whether that is allowed is open question 5.
9. **R2 and thin plates.** The template's grid cannot hold a sheet thinner than 3h (1.2 mm on the foot, 1.5 mm on the
   skull). Averaged thicknesses below that are reported but built at 3h (4.3). The skull's thinnest plates (the
   lateral pterygoid plate, the lamina papyracea, the perpendicular plate, the sinus walls) will stay too thick, as
   README and LEDGER.md already say of the template.
10. **Structures where only pictures exist.** Pictures alone cannot build a structure: they never vote along their view
    direction, and each covers a small share of the surface. A structure is averaged only if at least one 3D class has
    members for it (A9). Otherwise its template stands and the report says so.
11. **R7** depends on reading single subjects out of the TotalSegmentator archive by HTTP range (open question 6).
12. **R5 and the skull template.** The skull template took a number from the Visible Human CT (`inner.py`). Until that
    is settled (open question 2 and 13), the skull phase does not start.

---

## 12. The judges' flaws, and how each is removed

| Flaw (judge) | Removal |
|---|---|
| Posture voted apart but never put back into the one warp W; gap folding (geometry, owner) | 7.2: shape in the template's posture, then rigid posture per bone on its own field, then a placement solve, then the carve over every pair within reach. No rigid motion goes through W. Phantom row b proves it |
| SVF velocities against per-level displacement averages (geometry) | No SVF. A hierarchical cubic B-spline displacement; displacement is linear in the coefficients, so per-level means are exact. Invertibility from A7 (determinant, largest singular value, inverse residual) |
| The combine is exact only for commuting projectors; pseudo-inverse unstable (geometry) | 4.2: level by level, with speak tensors whose eigenvalues fade smoothly, and a denominator max(1, mu) that never divides by a small number; the non-commuting case is declared (11, point 2) |
| Radiograph outlines unspecified; picture 4 published source pixels (all) | 5.2: person-marked edge segments only; P5 draws traced outlines, never source pixels, except Gray's plates |
| Runner cost assumed (all) | T5 times fetch and surfacing; T6 times one real subject end to end; shards are sized from those (13.4); the 2 mm level is off until it fits; A16 |
| Shard sums ~1 MB per stratum, over check-result's 2 MB drop (operations) | 13.3: int16 class means plus uint16 weight, count and spread; about 330 KB base64 per stratum for 11,000 points and 3 levels; A2 fails on any DROPPED.txt |
| `foot_tarsus` breaks NAME_RE (operations) | 13.4: names `avg-tar-b<k>-r<r>-ct<kk>` and the like, [a-z0-9-], <= 40 characters, unique per build |
| nibabel must be in the dispatched ref's requirements (operations) | No new dependency: a numpy NIfTI-1 reader and stdlib zip/gzip over range reads; watershed instead of random_walker with pyamg |
| T2 too wide (operations) | Tasks re-cut (section 14) |
| exp1 never tested the feature write-back (owner) | A0 row a varies crest heights; the write-back is a residual after the warp (4.3); A6 checks ±15% |
| Visible Human admitted without reading NLM's terms (all) | Ledger `held` until the terms are read against R5 (open question 2) |
| Jacobian floor 0.2 lets a 1.5 mm gap close to 0.3 mm (owner) | Floor 0.5, 0.6 near facets; gaps set by the carve, checked by A8 |
| Risk: lone class judged by CT (R1) | Not taken (8.1) |
| Risk: CPD non-rigid ICP O(N·M) | Not taken: kNN point-to-plane with B-splines |
| Risk: "recompute from printed class means" publishes small classes | Not taken: A4 is computed in the job; only numbers leave it |
| Simplest: fine shape below 6 mm stays Gray's | Levels 8, 4 and 2 mm with resolution gating, and feature sizes averaged (4.3) |
| Simplest: Gray's plates as "0 on their band" | Plates measured as votes (5.5) |
| Simplest: per-source P5 outlines and section sheets on the result branch | Dropped (A2) |
| Simplest: per-source distance to the final needs a pass after the final | Last-round shards measure against the round r-1 consensus; the stop rule bounds the difference (9.1) |

---

## 13. Files, formats and runner jobs

### 13.1 New files (all under `tools/scratch_body/`; no existing file is rewritten)

Rule: **one writer at a time, in task order.** Most files have one owner. A file with several owners lists them in
order; a later owner starts only after the earlier one's task is accepted, and a repair packet goes to the file's
current owner only. Each `avg_role_<name>.py` holds one runner role, so that roles have one owner each.

| File | Holds | Owner(s), in order |
|---|---|---|
| `avg_checks.py` | the ID registry (ID to module), `--check` printing PASS, FAIL or NOT-BUILT, exit code | T0 |
| `avg_job.py` | the runner entry: reads `spec.json`, validates it, runs the stale checks, starts the memory sampler, sets up the whitelisted logger, then calls `avg_role_<role>.main`; scans its own results before exit (A2); `check_A2`, `check_A16`, `check_A17` | T0 |
| `dev/avg_dispatch.py` | writes job directories (`run.sh`, `spec.json`) with build ids and names; calls `tools/scratch_ci.py pack`; prints the `gh workflow run` lines; drives a whole build (shards, then combine, round by round) | T0 |
| `avg_ledger.json` | the source ledger (13.2) | T1, then T5b (census merge, by script only) |
| `avg_ledger.py` | load, validate, the allow-set, donor, derived-from and archive rules, the bad-row self-test, `merge <census.tsv...>`, `credits <group> <used.json>` writing `AVG_CREDITS.md`; `check_A1`, `check_A18` | T1 |
| `AVG_CREDITS.md` | generated: every source in each committed average and every template helper, by name, licence, credit line and the change made | written only by `avg_ledger.py credits`; committed by T1 (empty build), then T7 |
| `avg_frame.py` | `GROUPS` with near pairs and provenance manifests; template entry and per-bone fields; sample points; lattices and active sets; mirroring; `fingerprint` | T2 |
| `avg_features.py` | the feature table per group (name, Gray page, kind, tag rule, parameters, least resolvable scale, search window); detectors; joint assignment with the ratio test; parameter measures; residual write-back edits; `check_A6` | T2 |
| `avg_encode.py` | encode and decode the committed shape (13.3); refuses a template failing the fingerprint; `check_A10` (a, b, e) | T2 |
| `avg_role_template.py` | runner role `template`: builds the template, its fingerprint, `points.json`, feature and A6/A7 baselines | T2 |
| `avg_bspline.py` | hierarchical cubic B-spline: sparse design matrix, map_coordinates evaluation, two-sided label-matched Gauss-Newton fit with CG, refit, Jacobian and singular values, slab warp with fixed-point and Newton inverse; `check_A19` | T3 |
| `dev/avg_synth.py` | the synthetic set of A19 | T3 |
| `avg_phantom.py` | the phantom population (section 10), known and hidden correspondences; `check_A0` | T4 |
| `avg_combine.py` | class sums and their file encoding; Huber; local abstention; n_eff presence; harmonic fill; 4.2's level-by-level combine; feature-size, size, sex, posture (Karcher) and joint-space averages; influence; `check_A4`, `A5`, `A11`, `A12`, `A13b` | T4 |
| `avg_warp.py` | 4.5 steps 1 to 7: refit, warp, residual feature edits, posture, placement solve, scale, carve over every pair within reach, split, mesh; `check_A7`, `check_A8` | T4 |
| `avg_fetch.py` | runner-side fetch of admitted rows and admitted archives' members only: whole file, zip member over HTTP range, byte range; sha256 per file or member; numpy NIfTI-1 reader (header kept in memory, never printed); Visible Human PNG-slice reader; STL, OBJ and PLY readers; writes only under `$SCRATCH_OUT/raw`, deletes after use, refuses paths inside `$SRC` | T5 |
| `avg_ct.py` | 2.2: crop, watershed split with template markers, random-walker fallback, intensity surfaces, g6 and g7, census measures | T5 |
| `avg_role_probe.py`, `avg_role_census.py` | runner roles `probe` and `census` | T5 |
| `avg_register.py` | section 3: R-a, R-b, R-c, side test, vote weights, feature hits, gates g1 to g5; `check_A3`, `A13a`, `A15` | T6 |
| `avg_role_shard.py`, `avg_role_phantom.py` | runner roles `shard` and `phantom` | T6 |
| `avg_role_combine.py` | runner role `combine` | T7 |
| `avg_report.py` | report.json and report.txt, pictures P1 to P8 (through `view.py`, `platematch.cast`, `platematch.shade`); `check_A9` | T7 |
| `avg_project.py` | section 5: outlines, landmark-first and multi-start bounded cameras with the mirror run, picture fields and information tensors, copy detection, radiograph overlap masks; on `platematch.py`; `check_A14` (and its part of A13a) | T8 |
| `avg_role_compare.py` | runner role `compare`: A10(c) between two builds | T8 |
| `traces/avg/<group>.json` | the committed average (13.3) | T7, then T8 |
| `traces/avg/<group>_report.json` | numbers only, about 50 KB | T7, then T8 |
| `traces/avg2d/<id>.json` | traced outlines and marked segments of admitted pictures (our annotation, credited) | T8, subject to open question 1 |

`requirements.txt` is not changed. `dev/ledger.py` is not changed (open question 7).

### 13.2 Ledger rows (`avg_ledger.json`)

Three kinds of row. A **source** row:

```json
{"kind": "source", "id": "ts3-s1767", "class": "ct", "structures": ["tar"], "donor": "totalseg3:s1767",
 "derived_from": null, "member_of": "ts3-archive",
 "status": "admitted", "status_reason": "",
 "title": "TotalSegmentator dataset v3.0.0, subject s1767", "creators": "Wasserthal et al.",
 "url": "https://zenodo.org/records/22688904",
 "fetch": {"kind": "zip_member", "member": "s1767/ct.nii.gz"},
 "sha256": "<of the member>", "bytes": 0,
 "licence": "CC-BY-4.0", "licence_url": "https://creativecommons.org/licenses/by/4.0/",
 "licence_evidence": "<page where it is stated>", "licence_read": "2026-12-02",
 "upstream": {"status": "stated", "ids": ["<upstream row id or citation>"]},
 "sex": "m", "age": 56, "sides_in_view": ["left", "right"], "posture": "supine", "modality": "ct",
 "resolution_mm": [0.8, 0.8, 1.5], "units_stated": true, "view": null, "calibrated_mm_per_px": null,
 "trace": null, "erase": [], "credit": "<credit line>"}
```

An **archive** row: `{"kind": "archive", "id": "ts3-archive", "class": "ct", "status": "admitted", "url", "fetch":
{"kind": "zip", "archive": "<file url>"}, licence fields, "upstream", "credit"}`. Its members inherit its licence. A
member may be fetched by a census job without a row of its own (the census needs to open a CT to know whether it shows
the foot); it votes only once it has a source row with its sha256, merged from the census by `avg_ledger.py merge`
(task T5b).

A **reference** row: a source that is credited but never fetched by a build, because what the build uses from it is
already committed. The pilot's one reference row is the Gray 1918 scan, the parent of the plate traces in `traces/`
(5.2). Each Gray plate is a source row (class `gray`, `derived_from` the scan row, `fetch` pointing at its committed
trace file and key).

Rules:
- `class`: one of `gray`, `images`, `radiology`, `ct`, `mesh`.
- `status`: `admitted`, `probe`, `held` or `refused`. `admitted` rows and members of admitted archives may be fetched
  and may vote. A `probe` row may be fetched once, by a probe job, to check its sha256, its anonymous address and (for
  the Gray scan) that its pages match the committed traces; it never votes. `held` and `refused` rows are never
  fetched. A held row becomes `probe` when the one thing it is held for is a fetch question (for example the UNCG
  talus: "does anonymous fetch work"), so it can leave held.
- Allow-set: `PD`, `CC0-1.0`, `CC-BY-3.0`, `CC-BY-4.0`, `US-Gov-PD`, `Apache-2.0`, `MIT`, `BSD-2-Clause`,
  `BSD-3-Clause`. Anything SA, NC, ND, research-only, custom or missing is refused.
- `upstream` is structured: `status` is `stated` (with the upstream ids or citations), `none` (an original work, such
  as a photograph by its author) or `unclear`. `unclear` cannot be admitted.
- A source row needs an anonymous, stable address and a sha256, or a parent archive that has them. A source that needs a
  login (possibly Sketchfab downloads) cannot be rebuilt by a public runner, so it is `held: no anonymous fetch`.
- Pilot rows held until read: the Visible Human CT (NLM Terms and Conditions, July 2019, against "U.S. government"); the
  CAD foot's upstream (Zenodo 5192130); NIH 3D "My Segmenter" (upstream CT unstated). Probe: the UNCG talus (anonymous
  fetch) and the Gray scan (address and checksum of a copy that matches the traces).
- s1764 is not a pilot row: `docs/sciences/sources.md` cites her CT for her hip bones and organs, not her feet. She
  enters only if the census finds her feet in view. s1767 is cited "for his foot".
- Bad rows in the self-test: CC-BY-SA-4.0, CC-BY-NC-4.0, CC-BY-ND-4.0, a missing read date, an `unclear` upstream, a
  derived row of a refused parent, a member of a held archive, and the same donor in two classes.

### 13.3 What is committed and what leaves a runner

**`traces/avg/<group>.json`** (JSON, base64 inside, because `scratch_ci` refuses .npz in requests and results):

```json
{"v": 1, "group": "tar", "frame": "foot_frame", "build": "b1",
 "template": {"entry": "tarsus.bones", "h": 0.4, "code_commit": "<sha>",
              "fingerprint": {"tol_mm": 0.01, "samples_b64": "<zlib float32, 2,000 per bone>", "sha_info": "<sha256>"}},
 "ledger_sha256": "<sha256>", "rounds": 3,
 "classes": {"ct": {"n": 41, "m": 20, "f": 19, "u": 2}, "mesh": {"n": 2}, "gray": {"plates": 8}, "images": {"n": 0}, "radiology": {"n": 0}},
 "lattice": {"lo": [0, 0, 0], "levels": [{"g": 8, "dims": [0, 0, 0], "active_b64": "<zlib bitmask>"}]},
 "shape": {"q_mm": 0.01, "pooled": ["<b64 zlib int16 x3 per active coefficient, level 8>", "<level 4>", "<level 2>"],
           "sex_delta": null},
 "size": {"m": {"s": 1.031, "by_class": {"ct": 1.03}}, "f": {}, "pooled": {}},
 "posture": {"talus": {"rotvec_deg": [0, 0, 0], "t_mm": [0, 0, 0], "voted_by": ["gray"]}},
 "joint_space_mm": {"calcaneus-talus": {"m": 1.6, "f": 1.5, "voted_by": ["ct"]}},
 "features": {"calcaneus/sustentaculum tali": {"param": "prominence", "template": 0, "avg": 0, "residual": 0, "voted_by": ["ct", "mesh"]}},
 "sources": ["<every ledger id with weight > 0 in any round, and every template helper>"], "report_sha256": "<sha256>"}
```

- Size, estimated: about 3,000 (8 mm), 6,000 (4 mm) and 25,000 (2 mm) active coefficients x 3 x 2 bytes, about 200 KB
  raw, under 250 KB in base64 after zlib; the fingerprint adds about 75 KB. The limit is 400 KB per file (A2). The skull
  is split by region if needed (`sku-cranium.json`, `sku-face.json`).
- Sample points are not committed; they are published by the template job of each build (1).
- No class mean is ever committed.

**What may leave a runner** (on `shots/scratch-<name>`, public; subject to open question 5): numbers; pictures of the
average; the template job's `points.json` and fingerprint; the cross-class consensus (`cons.json`, the committed
format); and **shard sums**, one file per stratum:

```json
{"v": 1, "group": "tar", "build": "b1", "round": 1, "class": "ct", "stratum": "pooled",
 "fingerprint_max_mm": 0.0, "n_donors": 8, "levels": [8, 4], "n_points": 11800,
 "mean_q": "<b64 zlib int16, 0.01 mm, (levels x 3) planes x points>",
 "wsum_q": "<b64 zlib uint16, sum omega a x 20>", "count_q": "<b64 zlib uint8, donors with a > 0, per level and point>",
 "spread_q": "<b64 zlib uint16, rms about the shard mean, 0.001 mm>", "lost_share": [0.0, 0.0],
 "size": {"m": {"n": 4, "sum_log_s": 0.1}, "f": {}, "u": {}},
 "features": {}, "joints": {}, "posture": {}}
```

Sums are recovered exactly from mean x weight, so shards add. A point and level with a count under 5 carries mean 0
and weight 0 (8.2). Measured here for 11,000 points and 3 levels: 322 KB raw, about 290 KB base64 without the count
plane (`dev/consensus/spec/sumsize.py`); the uint8 count plane adds at most 33 KB raw. Strata: `pooled`
always; `m` and `f` only when the sex-specific shape is on and the shard holds >= 5 passing donors of that sex.
Per-sex size sums are scalars and may come from fewer donors (per-source numbers are printed anyway).

### 13.4 Runner jobs (`.github/workflows/scratch-build.yml` and `tools/scratch_ci.py`, unchanged)

The code is in the pushed commit and the ledger is committed. A request is `job/run.sh` plus `job/spec.json` (a few
KB, far under 60,000 characters). Trial code may travel as a patch under `tools/scratch_body/` only. The job is public:
nothing private goes in.

`run.sh`:

```bash
#!/bin/bash
set -euo pipefail
SPEC="$(pwd)/job/spec.json"
cd "$SRC/tools/scratch_body"
python3 avg_job.py --spec "$SPEC" --work "$SCRATCH_OUT" --out "$OUT"
```

`spec.json`: `{"role", "group", "build": "b1", "round", "ids": [...], "code_commit", "ledger_sha256",
"template_ref": {"branch", "commit"}, "prev": [{"branch", "commit"}, ...], "levels": [8, 4], "procs": 3}`.
`template_ref` names the build's template job result (its fingerprint and `points.json`); `prev` lists every result
the job reads: for a shard, the previous round's combine; for a combine, every shard of its round and the previous
combine.

**Stale protection** (A17). The job refuses to run, before any download, if: the code commit is not `$SRC`'s HEAD; the
ledger's sha differs; the template it builds differs from `template_ref`'s fingerprint by more than 0.01 mm; any
`prev` branch head is not the commit named; any `prev` result's `meta.json` has an exit_code other than 0; or its own
name does not carry its build id.

**Logging rule** (A2). The workflow writes the job's whole stdout and stderr to `run.log`, which is published. So
`avg_job.py` installs one logger and redirects `print` through it: it prints only whitelisted keys (ids, counts, gate
verdicts, timings, memory, errors' types and messages with numbers rounded) and never a header field, an affine, a
description string or an array. Tracebacks are printed with local values removed. A2 scans `run.log` before exit; a job
whose log fails A2 deletes its other results and exits 1.
A role's line passes only if it is made of whitelisted `key=value` pairs; any other line, free text included, is
withheld and counted by its reason. The harness's own lines (a refusal, a check's verdict, the logger's counts) come
from a fixed set of its own messages, print their reasons in full, and still have their numbers rounded. The logger
stays in place on every way out of a role (an exception, `SystemExit`, `KeyboardInterrupt`), and its counts and the A2
scan are read only after its pipe has been drained to the end.
So the role runs as a child process whose stdout and stderr are pipes to the harness, and it holds no descriptor of
the job's own output. The harness judges every line, drains the pipes, writes `timing.json` and `checks.txt`, runs
the A2 scan and sets the job's exit code from the child's status: a child that ends by `os._exit`, a signal or any
non-zero status makes the job fail, and no job exits 0 without those files and a finished scan. A role that ends
normally (it returns, or calls `sys.exit` with 0 or no number) having printed only lines the judge withholds as free
text ends the job with 0, and the job prints the withheld counts; a header word in any line, from any process the role
started, fails the job, so withholding is how text is kept out and failing is how a leak attempt is reported. Every pattern of the A2
scan runs in time linear in its input (a 2 MB result of whitespace or repeated prefixes is scanned in under a second).

**Downloads** go only to `$SCRATCH_OUT/raw`, never into `$SRC` or the working directory. Results are flat files in
`$OUT` (one directory level at most), names matching `[A-Za-z0-9._-]+`, each < 2 MB.

**The template in every job.** A job builds the template once, in its parent process (measured here: `tarsus.bones(h=0.4)`
takes 217 s and 3.06 GB resident, seven float32 grids of 177 x 250 x 350; `attack_build/t.py`), checks its fingerprint,
then forks its workers (multiprocessing with the `fork` start method), which share the fields read-only. Memory is
budgeted as one template plus `procs` subjects, each measured.

**Shard size.** n = floor((40 - t_tpl - t_cons) x procs / t_subject), capped at 12 and aimed at about 8, so that at
least 5 pass the gates. t_tpl is the measured template time, t_cons the time to fetch and read the previous consensus,
t_subject the per-subject time measured end to end by T6's real-subject job (not by the probe, which runs before
registration exists). If n < 6, the 2 mm level stays off; if it is still < 6, the CT class cannot be sharded within
the floor of 5, and the task stops with that number (repository policy: stop on an unmet bound).

**Names** carry the group, the build and the round: [a-z0-9-], <= 40 characters (`NAME_RE` in `scratch_ci.py`), unique
for ever. The workflow cancels a running job with the same name (`concurrency: group: scratch-build-${{ inputs.name }}`,
`cancel-in-progress: true`), so names are never reused, by a rebuild, a repair attempt or a later round. Every new
dispatch sequence (a first build, a repair, the A10(c) rebuild) takes a new build id.

| Job name | Role | Downloads | Returns | Time |
|---|---|---|---|---|
| `avg-tar-probe-<n>` | range-read the TotalSegmentator archive's central directory and `meta.csv`; fetch, split and surface one subject (no registration yet); anonymous fetch of every pilot mesh row and every `probe` row (the UNCG talus; candidate copies of the Gray scan, rendered and compared with the committed traces); `pdfimages` present (else `sudo apt-get install -y poppler-utils` in the job) | one subject, the small files | `probe.json` (range support, rates, sizes, per-step seconds, peak memory, probe verdicts with sha256), `probe.txt` | <= 45 min |
| `avg-tar-census-<k>` | read `meta.csv`; for each candidate member of the admitted archive: read its NIfTI header in memory, and fetch the volume only if its extent can include the foot (assumption: decidable from the header and the table position; otherwise every candidate is fetched); find whether each side's whole tarsus is in view, voxel spacing, sex, age; sha256 of the member | candidates one at a time, deleted | `census-<k>.tsv` (one line per foot-bearing subject: member, sha256, sides in view, spacing rounded to 0.1 mm, sex, age, coverage planes; no header fields) | <= 45 min |
| `avg-tar-b<k>-tpl` | build the template; fingerprint; sample points; feature baselines; A6 and A7 baselines; A10(e) values | none | `template.json` (fingerprint, counts, baselines), `points.json`, template pictures | <= 30 min |
| `avg-tar-b<k>-ph<j>` (parallel) | the full phantom form, one share of the rows | none | `phantom-<j>.json` (A0 lines with numbers), P8 for its rows | <= 45 min |
| `avg-tar-b<k>-r<r>-ct<kk>` (parallel) | fetch, split, surface, register, gate, accumulate, for a share of the CT subjects; 3 workers | its subjects one at a time, each deleted after use | `sums-ct-pooled.json` (and `-m`, `-f`), `sources.tsv` (numbers), `gates.txt`, `timing.json`, `remainder.txt` (ids of a failed shard's subjects) | <= 45 min; size as above |
| `avg-tar-b<k>-r<r>-cmb` | fetch every shard branch of the round (`git fetch https://github.com/$GITHUB_REPOSITORY.git shots/scratch-...`) and check its head and exit code; process meshes, pictures and Gray's plates in-job (their per-source votes never leave it); combine; warp; build; checks; pictures | meshes, admitted pictures | `cons.json`, `report.json`, `report.txt`, `checks.txt` (A-lines), `used.json` (cumulative over rounds), <= 40 jpg | <= 45 min, <= 12 GB |
| `avg-tar-b<k>-cmp` | A10(c): compare build b<k>'s final coefficients with the reference build's | none | `compare.json` (largest and p95 difference at p_v) | <= 15 min |

A round is N parallel shards and then one combine: about an hour of wall time, whatever the number of subjects. Up to
six rounds make a build (3.1). The free plan's limit on concurrent jobs is taken as 20 (an assumption); at most 12 shards
run at once. A10(c)'s second build is a second complete dispatch sequence driven by `dev/avg_dispatch.py` under a new
build id, followed by one `cmp` job.

---

## 14. The pilot: talus and calcaneus within the whole foot

Order: T0 first. Then T1, T2 and T3 in parallel (local, no data except T2's template job). T4 after T2 and T3; T5 in
parallel with T4 (runner, data); T5b after T5; T6 after T4 and T5b; T7 after T6; T8 after T7. The pilot is accepted
after T8, not T7. Each task changes only the files in its scope; a file shared by tasks follows 13.1's order. Base: the
pushed head of the working branch at dispatch, pinned in the task packet. Every runner job's name and result commit
goes into the result packet.

**T0, the harness (local).**
- Scope: `avg_checks.py`, `avg_job.py`, `dev/avg_dispatch.py`.
- Accept: A17 (each refusal case shown on a dummy role); A2 on a dummy role's output, including a planted NIfTI key
  in its log (caught) and a planted 40-number line (caught); A16's sampler run on a dummy child process tree;
  `avg_checks.py --check A1` prints NOT-BUILT and exits 1.

**T1, the ledger and the licence gate (local).**
- Scope: `avg_ledger.json`, `avg_ledger.py`, `AVG_CREDITS.md`.
- Pilot rows from `docs/sciences/sources.md` and `ios/RedPen/Resources/Anatomy/SOURCES.md`: the TotalSegmentator v3
  archive row (admitted) and s1767 (its member); the Visible Human CT (held); NIH 3D My Segmenter foot bones (held); the
  UNCG talus (probe); the CAD foot (held until its upstream is read); Eric Bauer/Elon CC BY bones on Wikimedia Commons;
  the Gray 1918 scan (reference row, with a probe candidate address if one is found) and one row per plate trace, with
  page and figure.
- Self-test with the bad rows of 13.2.
- Accept: A1 (on the ledger and an empty build); A2 (static: fields and file types); counts per structure and class
  printed.

**T2, frame, features, encoding and the template job (local; one runner job).**
- Scope: `avg_frame.py`, `avg_features.py`, `avg_encode.py`, `avg_role_template.py`.
- At least 25 named features of the talus and calcaneus, each with its Gray page:
  - talus: trochlea (edges as curves), head, neck, lateral process, posterior process with its medial and lateral
    tubercles, groove for the flexor hallucis longus, sulcus tali, the posterior, middle and anterior calcaneal facets,
    the malleolar facets, the navicular surface;
  - calcaneus: tuberosity with its medial and lateral processes, sustentaculum tali and the groove under it, peroneal
    trochlea, sulcus calcanei, the posterior, middle and anterior talar facets, the cuboid surface, the anterior
    tubercle.
- Every detector that counts finds its feature on the template itself (3.3, test 9e); every search window printed
  with its nearest neighbour.
- The detectors read only what 3.3 points 1 to 8 allow and pass its template tests (points 9 and 10); a missing feature
  and the count follow points 11 and 12. On this template at most 12 named features can pass, and 9 if the trochlea
  fails (section 18, question 14). "At least 25" stands until the owner answers that question; his answer is recorded
  here with the shortfall and every reason.
- Near pairs and the (empty) tarsus provenance manifest printed.
- A known coefficient set encodes and decodes within 0.005 mm; a template failing the fingerprint is refused.
- Job: `avg-tar-b0-tpl`.
- Accept: A6 (baseline on the template), A7 (template baselines recorded as the bar), A10(a, b, e), A16.

**T3, the B-spline (local).**
- Scope: `avg_bspline.py`, `dev/avg_synth.py` (exp_bspline ported to the module, at least 5 donors).
- Accept: A19 (a to e).

**T4, combine, warp and split on known correspondences (local; small phantom).**
- Scope: `avg_phantom.py`, `avg_combine.py`, `avg_warp.py`.
- Phantoms with known correspondences and cameras, so this tests averaging, abstention, fades, the level-by-level
  combine, picture fields, feature write-back, sheets, size and sex, local abstention, posture composition, placement
  and the carve, without registration.
- Accept: A0 rows a, b, c, e, f, j, k, l, m, n, o, q, s (known correspondences); A4; A5; A7; A8 on the phantom; A11's
  in-job influence; A13b; A16.

**T5, the runner probe and census (runner).**
- Scope: `avg_fetch.py`, `avg_ct.py`, `avg_role_probe.py`, `avg_role_census.py`.
- Jobs: `avg-tar-probe-1`, then `avg-tar-census-<k>` as the probe's rates allow.
- Accept:
  - A1 (`sha ok` for every fetched row or member; probe verdicts for the UNCG talus and the Gray scan);
  - A2 (nothing raw in any result, `run.log` included; no DROPPED.txt);
  - A16 (per-step seconds and peak memory for fetching and surfacing one subject);
  - the census tables: foot-bearing subjects with sex, age, sides in view, spacing and sha256;
  - a verdict on range reads of the archive, and on anonymous fetch of each mesh row.

**T5b, the census merge (local).**
- Scope: `avg_ledger.json` (written only by `avg_ledger.py merge`).
- Accept: A18; A1's self-test.

**T6, registration on hidden correspondences, then one real subject (local and runner).**
- Scope: `avg_register.py`, `avg_role_shard.py`, `avg_role_phantom.py`.
- Accept: A0 rows a, b, c, d, e, f, g, j, k, l, p, q with correspondences hidden: the small form locally and the full
  form on the runner (`avg-tar-b0-ph<j>`, names pinned); A3; A13a (3D part); A15; one real TotalSegmentator foot
  registered on the runner (`avg-tar-b0-r0-ct01`, a shard of one, published as numbers only, no sums) with its gates,
  side verdict, coverage, and t_subject and peak memory for shard sizing; A16.

**T7, the first real rounds (runner).**
- Scope: `avg_role_combine.py`, `avg_report.py`, `traces/avg/tar.json`, `traces/avg/tar_report.json`, `AVG_CREDITS.md`
  (regenerated by `avg_ledger.py credits`).
- Precondition: open question 5 answered (the shard sums leave runners only if it is). A0's full form passed at the
  same code commit (T6's run, or a new `ph` run if the code changed).
- Sources: CT shards over the census's subjects; the admitted meshes in the combine job; Gray through text measures
  only. Rounds until the stop rule (3.1).
- Accept: A1, A2, A3, A4, A5, A6, A7, A8, A9, A10(a, b, d, e), A11, A13a, A13b, A15, A16.
- The result is kept and marked "not accepted" until T8 (Gray's plates have not voted yet).

**T8, the picture votes, and pilot acceptance (local and runner).**
- Scope: `avg_project.py`, `avg_role_compare.py`, `traces/avg2d/*.json`, the two `traces/avg` files.
- Gray's plates of the talus and calcaneus and the four whole-foot plates vote, from the committed traces. Then any
  admitted photographs and weight-bearing radiographs.
- Accept: A0 rows h, i, n (fitted cameras), r; A12; A13a (picture part); A14; every ID again on a new build; A10(c)
  once (a second build and its `cmp` job); a person's sign-off of P1, P3, P6 and P7.

Repair budget per task: two attempts, as the repository's policy says. A repair runs under a new build id.

---

## 15. Then the skull and the lower jaw

The same files, with new rows. No module is rewritten; that is the test that the method scales.

- **Before the skull phase**, the skull template's provenance manifest must be clean: either the Visible Human CT is
  admitted (open question 2), and it is credited as a template helper and counted once (its donor key: if it also votes
  through the CT class, the helper number is replaced by the class average, so it does not vote twice), or the
  VH-derived thinning in `inner.py` is replaced by a number from Gray's text or the average itself. Which one is
  chosen is stated in the skull's task packet (open question 13).
- `avg_frame.GROUPS` gains `sku` and `man` (section 1). Sample points every 2 mm. The finest level is chosen from a
  runner timing so that each committed file stays <= 400 KB (split by region if needed).
- `avg_features.py` gains a row for every "built" detail of `LEDGER.md` (98 of 144), with detectors, and `sheet` rows
  for its thin plates. Foramina are `ring` features with per-feature search windows and joint assignment (3.3); the
  existing through-tests in `foramina.py` are reused as their A6 probes. A skull-base phantom (two rings 4 mm apart,
  jittered 3 mm, row p's form) runs before any real skull round.
- **CT**: TotalSegmentator heads (many; shards as for the foot), and the Visible Human head CT if its terms are
  admitted.
- **Meshes**: NIH 3D 3DPX-020591 (the Visible Human male, folded into his donor key, so it votes only if his CT does
  not) and 3DPX-012260 (the same donor).
- Pictures and Gray's plates as for the foot.
- **Risks specific to the head**, as gates:
  - dental metal (abstain within 15 mm of HU > 2500, not exclude);
  - edentulous jaws (a socket without its tooth abstains on the alveolar region);
  - plates thinner than two voxels (surface votes at 8 mm only, 3.2; thickness through `sheet`, 4.3);
  - fused sutures (carried, not averaged);
  - the mouth's opening (the jaw's pose is not averaged, 7.4).
- No symmetrising (2.1). The template's own asymmetries are carried, and the population's are averaged.
- The jaw is its own group, fitted in its own frame. Teeth are carried by the template in the first pass; their
  averaging is a later task.

**Muscles (R8)**, after the bones are accepted: each muscle's origin and insertion areas are `region` features on the
averaged bone. Their area and centroid are averaged like feature sizes (4.3). Bulk (volume) and route (line of action
points) are measured on the sources that show them and averaged as numbers. `muscles.py` then builds each muscle from
the averaged attachments, route and fibre directions, as now. A muscle's surface is never averaged.

---

## 16. Where the designs disagreed, and what was chosen

| Question | Chosen | Why (one line) |
|---|---|---|
| What is averaged | template displacements at fixed points | exp1, blur_exp: fields shut foramina and lower crests |
| Warp model | hierarchical cubic B-spline, not SVF or TPS+CPD | linear in coefficients so means are exact; measured basis; no new dependency; timed |
| Levels | 8, 4, 2 mm with resolution gating, 2 mm behind a timing | a 6 mm-only warp leaves the boxy shapes Gray's |
| Resolution rule | L/2 for intensity surfaces, L/3 for masks and meshes, 8 mm for pictures by default | intensity surfaces are 5x more exact than masks (stair_exp); picture fields at 4 mm add visible curvature (`rev/pic_field3.py`) |
| CT surfaces | intensities, sub-voxel | stair_exp numbers |
| CT split | watershed with template markers; random walker as fallback | cheaper, no pyamg |
| Data term | two-sided, label-matched | stops under-filled processes and borrowed surfaces |
| Gray's vote | each plate measured with a bounded camera, from the committed traces | the others assert the template |
| 2D camera | landmarks first, bounded tilt, multi-start agreement, at-bound and mirror tests | exp2: free tilt soaks up shape; the critics' `e_camera`, `e_side` |
| How a picture votes | its own smooth field with information-based presence | per-point rim votes make belts (`e_band`) |
| Combine across classes | level by level, speak tensors, denominator max(1, mu) | equal weight per level; abstainers drop out; fades without steps (`e_levels`, `e_fade`, `rev/fade2.py`) |
| Class presence | effective donor count against min(5, n_c) | a 200-member class thinning to a few fades (`e_subset`) |
| Feature sizes | averaged, scale-free, written back as a residual after the warp | no double count (`e_crest`, `rev/crest2.py`) |
| Thin plates | `sheet` feature, thickness written to 3h at least | one smooth field cannot change a plate's thickness (`e_plate`) |
| Lone class | full weight, tighter gates, needs eyes | a CT-judged gate breaks R1 |
| Posture | standing sources only; pose after shape, placement solve, carve | the judges' required repair |
| Split | carve with the averaged gap over every pair within reach | no overlap by construction for any near pair; depth printed |
| Committed shape | B-spline coefficients with stored lattice and active sets, a tolerant template fingerprint | small, independent of sampling, refuses a stale template without refusing a last-bit difference |
| Shards | additive sums against the previous round's centre, quantised, >= 5 donors per point | outlier gates work across shards under 2 MB |
| Self-test | phantom population A0 | known truth for every risk |
| Licences | ledger with archive, probe and held rows, structured upstream, bad-row self-test | VH terms and the CAD foot's upstream are unread; the census must open archive members |
| Pictures published | the average only; traced outlines, never source pixels | R6 |
| NIfTI | numpy reader, header kept in memory | no change to requirements; R6 |

---

## 17. Assumptions (to be checked, not taken as facts)

- The TotalSegmentator v3 archive is one large zip on Zenodo (a judge cites 37.4 GB). Zenodo serves byte ranges on it,
  and `meta.csv` gives sex and age. T5's probe checks all three.
- A census can decide from a CT's NIfTI header (and the table position) whether the foot may be in view, without
  fetching the whole volume. If not, every candidate is fetched, and the census takes more jobs.
- The free runner's disk (about 14 GB free) and the concurrent-job limit (20).
- `poppler-utils` on ubuntu-latest, or `sudo apt-get` in a job.
- Forked workers share the template's fields copy-on-write without copying them (numpy arrays that are only read).
  T6 measures the peak memory.
- Whether the Visible Human CT covers the feet (the head CT is documented; the rest is not checked here).
- Radiograph geometry: weak perspective is adequate at 1 m or more.
- That admissible photographs and weight-bearing radiographs of the talus and calcaneus exist. If not, the images and
  radiology classes are empty for the pilot, and the report says so.
- Per-subject time on the runner (the designs' 1 to 5 minutes are estimates; T6 measures it).
- That `tarsus.bones` builds within the fingerprint tolerance on every runner (A10(e) checks).
- The skull-base distances of 3.3 (computed by a critic from `foramina.py`'s page points through `mm()`); T2 and the
  skull phase reprint them from the template.
- A copy of the 1918 scan whose pages match the committed traces can be found at an anonymous address. If not, the scan
  stays a reference row (credited, not fetched), and nothing in the pilot depends on it.
- The 1.5 and 3 mm shifts, the 5 degree turn and the 3 mm bend stand in for the registration residual after level 8,
  which T6 measures (phantom rows with hidden correspondences); the turn and the bend gate every feature only once T6
  has measured the rotation residual, and the shift sizes are revisited then. The normal step of 3.3's test 9c is the
  turn's angle (5 degrees) and is resized with it. The trochlea's front limit is a proportion of the talus's length set
  from the build's cut (0.34), not an edge the template shows.

---

## 18. Open questions (for the supervisor or the owner)

1. **Traced outlines of other pictures (R6).** Photographs' and radiographs' outlines must be traced or marked by a
   person, so they cannot be rebuilt from the ledger alone. This spec commits them as our own annotations in
   `traces/avg2d/<id>.json`, as Gray's traces are committed now, with the source credited. Is that within R6? If not,
   pictures other than Gray's plates can only vote through outlines found automatically in the job, which radiographs
   cannot give.
2. **The Visible Human CT (R5).** NLM's Terms and Conditions (July 2019) ask for credit and no endorsement. They are not
   plainly a "U.S. government" public-domain grant. The rows are held until someone reads the terms against R5. If
   they are refused, the meshes made from him (NIH 3D 3DPX-020591, 012260) are refused too, because they are derived,
   and the skull template's VH-derived number must go (question 13).
3. **The template's unnamed creases (R2 with R3).** A smooth warp cannot remove a crease. May the template's sharp
   edges that are not named features (the boxy talus) be eased on the template before averaging? If not, they soften
   only through the 4 mm level, or through the fine normal layer once it passes A0 row m.
4. **Classes of one (R1).** One CAD foot or one photograph weighs as much as the whole CT class, protected only by
   tighter gates and a person's look. Does the owner want that, or another rule? Any other rule changes R1.
5. **CT sums on public branches (R6).** This is the question the CT class at scale rests on, and T7 cannot start
   without an answer. Between rounds, each CT shard publishes its pooled class sums (>= 5 donors at every point) on a
   `shots/scratch-*` branch of the public repository, because the workflow has no other way to pass data between jobs
   (artifacts are deleted by its publish job). R6 lists what may be committed as "code, the source ledger and small
   encoded average shapes". Do pooled intermediate sums of >= 5 donors count as "small encoded average shapes"? A lone
   member's smoothed, quantised displacement could in principle be recovered by subtraction between two pooled files
   that differ by one donor; every source permits derivatives (R5), but this is said plainly. If the answer is no, one
   of these is needed:
   - (a) CT registration runs inside the combine job only: no sums leave a runner, but the CT class is capped at what
     one 45-minute job can register (about 40 / t_subject x 3 subjects, perhaps 20 to 60), and the rounds lose their
     parallelism;
   - (b) the workflow gains a private transfer between jobs (for example artifacts kept for the next run of the same
     build). That is a change to `.github/workflows/scratch-build.yml` and needs its own approval.
6. **Getting CT subjects (R7).** The whole design rests on reading single subjects from the TotalSegmentator archive by
   HTTP range. If Zenodo refuses ranges, or the runner's disk cannot hold what streaming needs, the CT class shrinks to
   what can be fetched one file at a time. T5 answers this before anything is sized.
7. **A foot section in LEDGER.md (R2).** R2 protects "every detail LEDGER.md lists as built", and LEDGER.md has no foot
   rows. This spec treats `avg_features.py`'s table as the foot's list. Should `dev/ledger.py` gain foot rows, so that
   LEDGER.md is the one list? That edits an existing file and needs the book's text to regenerate it.
8. **Sex-specific shape.** It is built only when two classes each have at least 5 donors of each sex; otherwise shape
   is pooled and only size differs. Is that threshold acceptable?
9. **Empty classes in the pilot.** Admissible photographs and weight-bearing radiographs of the talus and calcaneus
   may not exist. Then the pilot's average is Gray (plates and text), CT and meshes only, and the report says so. Is a
   pilot with three of five classes acceptable as "done"?
10. **A symmetric skull.** The average is not made symmetric (2.1). If a symmetric skull is wanted, it is a separate
    output: the average and its mirror, averaged, through a symmetric registration of the template to its own mirror.
    Is it wanted?
11. **Plates thinner than the grid (R2).** Sheets below 3h are built at 3h (11, point 9). Holding them at their
    averaged thickness would need a finer grid locally (a new capability in `sdf.py`'s `Grid`, which this spec does not
    assume exists) or a finer h for the whole skull (memory and time not measured). Is the declared limit acceptable
    for now?
12. **Pictures' smooth vote (R1 against R2).** A picture votes through a smooth field that reaches about 15 mm beyond
    its rim at fading weight and weighs about 0.8 of a class on its rim (5.4, 11 point 2). Strict R1 (no vote beyond
    the rim band, full weight on it) makes a belt along every silhouette, which R2 forbids (`e_band.py`). The
    supervisor is asked to accept the departure. If it is refused, pictures cannot vote on shape without breaking R2,
    and they would vote only on feature parameters, posture angles and size.
13. **The skull template's helper (R1, R5).** Remove the Visible Human-derived thinning from `inner.py`, or admit the VH
    and credit it as a helper? The skull phase needs the answer first (15).
14. **The template's tarsus (3.3; section 14, T2).** The template does not show 16 of the 28 parts section 14 names: the
    head (no rule reads it from the source alone) and the neck's constriction, the three talus-calcaneus facets on each
    bone and the two sulci (its two bones touch over one patch of their cut interface), the talus's lateral process (not
    in Gray), the posterior process's second, medial tubercle and the groove beside it, the calcaneus's anterior
    tubercle, and the trochlea's two edges (their front ends follow a proportion, not an edge the template shows). At
    most 12 named features can pass on it, and 9 if the trochlea fails. Either a template task makes the build show them
    (the template's fingerprint then changes, and everything that baselines on it is run again), or the pilot's count is
    lowered to what the template shows. The supervisor's recommendation: the template task, because the template is what
    every source is registered to and what each tag names; a template whose talus and calcaneus touch over 1,860 mm2 in
    one patch cannot hold Gray's three facets in correspondence in any source.
15. **A head rule that reads the source alone (3.3 point 11).** No rule that reads the head from the source alone is
    ruled; it belongs with the template task, which would give the head a surface the source can show.

---

## 19. The critics' problems, and where each is answered

| Problem (lens, severity) | Answer |
|---|---|
| A picture's vote is a hard step, and per-point abstention leaves a ridge along every rim (average, blocker) | 5.4: pictures vote through their own smooth fields with information-based, C2 presence; 4.1 picture class; A0 row n; A7 strip tests; 11 point 2 and open question 12 declare the R1/R2 departure; 11 point 10 and A9: pictures alone cannot build a structure |
| Completion of an abstaining 3D class counts the fine voter again (average, serious) | 4.2: level by level over all classes; an abstaining class drops out; A5's mixed-level case |
| The fade does not exist when one class votes alone (average, serious) | 4.2 denominator max(1, mu); presence smoothed at L/2; harmonic fill of small holes (4.1); A0 row o |
| Feature sizes counted twice (average, serious) | 4.3: residual edit after the warp, parameters divided by s_i; A6 prints residuals |
| Thin plates and facing surfaces cannot be thinned by one field (average, serious) | `sheet` kind (3.3, 4.3); grid limit declared (11 point 9, open question 11); A4's per-feature-region test; A0 row q. Joint spaces are set by the carve (7.2), not by W |
| Wrong cameras pass the gates; no side test for pictures (average, serious) | 5.3: landmarks first, >= 3 agreeing starts, at-bound abstention, mirror run; g5, g8; A0 row r |
| No rule to assign nearby rings (average, serious) | 3.3: per-feature windows below half the nearest-neighbour distance, joint assignment with a ratio test; A0 row p; 15 |
| Presence saturates within a large class (average, minor) | 4.1: n_eff against min(5, n_c); A0 row s; P4 |
| Fixed-point inverse can fail under shear (average and run, minor; the same point twice) | 4.5 step 2: largest singular value < 0.7, inverse residual <= 0.01 mm, Newton steps; A7 |
| Movement-based stop leaves a template bias (average, minor) | 3.1: stop on the combined update's residual; penalty halved per round; up to 6 rounds; row a prints per-round error |
| Symmetrising skull donors is undefined (average, minor) | 2.1 and 15: no symmetrising; open question 10 |
| Exact template hash breaks across machines (run, blocker) | 1: tolerant fingerprint (0.01 mm); points published once per build; A10(e) |
| CT cannot get into the ledger (run, blocker) | 13.2 archive rows and member fetch for census; T5b merge by script; A18; s1764 dropped from the pilot rows |
| Acceptance IDs no script in scope can print (run, blocker) | T0 harness first; per-module `check_A<n>`; role files per task (13.1); template role in T2; T3 accepts A19 |
| Phantom rows assigned before their code (run, serious) | Rows h and i in T8 only; A13 split into A13a (T6, T8) and A13b (T4); section 10's task column |
| run.log not covered by A2 (run, serious) | A2 includes .log and scans `run.log`; logging rule (13.4); T0 tests it |
| No-overlap only for ARTIC pairs (run, serious) | 7.2: near pairs computed from the template, carved and constrained; A8 for every pair |
| The rebuild is not one job; names collide (run, serious) | 13.4: build ids in every name; A10(c) is a second dispatch sequence plus a `cmp` job |
| Shard sizing ignores the template and child memory (run, serious) | 13.4: template built once and forked; sizing formula with t_tpl and t_cons; t_subject from T6; A16 memory from /proc/meminfo |
| The >= 5 donors rule not held after gates (run, serious) | 8.2 pooling floor per stratum and per point; count plane in the sums; remainder list; A2 reads it from the file |
| Gray scan has no recorded address; held rows can never leave held (run, serious) | Partly taken: reference row and `probe` status (13.2); plate votes from the committed traces (5.2). See 20 |
| Intermediate sums on public branches vs R6 (run, serious) | Open question 5, now asked directly with the alternatives; T7 waits for it |
| Skull template is not purely Gray (run, serious) | 1: provenance manifest; A1 covers helpers; 15 and open question 13 |
| No runner role for the full phantom (run, serious) | `phantom` role (13.4); A0 full form in T6, precondition of T7 |
| One owner per file is false (run, minor) | 13.1: one writer at a time, in order; role files |
| spec.json pins one previous branch (run, minor) | 13.4: `prev` is a list; heads and exit codes checked; A17 |
| scipy's cg has no `tol` (run, minor) | 3: `rtol=1e-6, atol=0, maxiter=400` (checked: scipy 1.18.1's signature) |
| A1 read literally stops every build; free-text upstream (run, minor) | A1 applies to the job's ids and the manifest; structured `upstream` |
| Sources excluded in the last round drop out of the credits (run, minor) | `used.json` is the union over rounds (A1, 13.3) |

---

## 20. Critics' points not taken

- **"T1 must give the Gray scan its own ledger row, and T5's probe must check that `render_plates` reproduces the
  `REG_HI` registration (correlation >= 0.85 per figure)."** Taken in part. The pilot's plate votes do not depend on
  the scan: the plates' outlines, line drawings and poses are committed traces (`traces/tarsus_outlines.npz` with
  Figs. 268, 269, 290 and 291, `traces/talus_plates.npz`, `traces/calcaneus_plates.npz`, `traces/tarsus_lines.json`),
  and the template is built from committed files. So the scan gets a reference row (credited, not fetched), and a
  candidate copy is checked by a probe when one is found. That check is not made a gate on the pilot, because a lost
  scan does not stop a rebuild from the ledger and the repository.
- **"A picture's vote at level L is its value minus the consensus of the coarser levels."** Not taken in that form. A
  class's level-L value is its own hierarchical part (level 8 fitted first, level 4 to what its own level 8 left), the
  same for pictures as for 3D sources. Taking "minus the consensus" for pictures but "minus its own coarse part" for 3D
  classes would mix two references in one mean. The critic's test case (a class pushed 3 mm at level 4 with one
  coarse-only class and one other fine voter moves the final by 3/2) holds with the per-class form and is in A5.
- **"Fill every feature-abstention patch by harmonic extension."** Taken for holes smaller than 2L only (4.1). A
  larger hole is real absence of the class, and filling it would invent a vote; it fades instead (4.2).
- **"Build thin sheets at a finer local h."** Not taken now: `sdf.py`'s `Grid` has one h per field, and a local refinement
  would be a new capability with unmeasured cost. Declared (11 point 9) and asked (open question 11).
- **"Accept the template when the max difference is <= 0.005 mm, refuse at >= 0.02 mm."** Simplified to one threshold
  (0.01 mm), so that no band of differences is left undefined. A 0.01 mm difference in the template changes the result
  by at most about as much, which is below the encoding's quantum.
- **"Make the averaged joint space a feature parameter written by a symmetric offset."** (Part of the thin-plate point,
  for surfaces facing across a joint.) Not needed: joint spaces are not set by W. The placement solve and the carve
  (7.2) set each joint to its averaged gap after the warp, and A8 checks it.
- **The detector rules of 3.3 (ruled 3 December 2026).** The critics' points not taken there, or taken in another form.
  Numbers in brackets are 3.3's points, and 9a to 9h its tests.
  - **"Count only boundary vertices that lie on the rule's threshold"** (for a test and for confidence). Not taken: a
    region bounded by a sharp edge of the bone keeps its boundary when the threshold moves; that is the crispest
    boundary a detector can give, and the test would fail the best regions. Its place is checked by the tag test
    instead, which now asks for a Jaccard overlap of 0.75 as well as the centroid and the area.
  - **"Turn by 8 or 12 degrees, and count a feature the turn does not move as failing."** Not taken: a turn against a
    held frame moves a direction rule by about R x the angle (1.7 mm per 5 degrees at R = 20 mm), so the size of the
    turn, not the detector, would decide. The same holds at 5 degrees, so the turn and the bend gate every feature only
    from T6.
  - **"Move every threshold by 20%."** Taken for shares, lengths, floors, ratios, weights and fractions; for a normal's
    component the step is the turn's angle (5 degrees), the frame error the turn stands for; 20% of 0.8 would be 13 to
    21 degrees.
  - **"Set the normal step from a measurement of the rims"** (fifth critique). Not taken: a step set from what passes
    would pass by construction. Taken from the same point: the earlier draft's 0.1 had no measured basis and is 9.6
    degrees at 0.8 but 5.9 at 0.3; the step is now the turn's angle, the same at every threshold. The change rescues no
    feature: the edges fail at the share's step either way, and at 0.1 they move 1.33 to 1.58 mm.
  - **"Split the talus's contact at the neck and count the head's medial facet as its own part."** Not taken now: the
    template shows neither the neck nor separate facets, so neither rule could be tested; it belongs with the template
    task.
  - **"The trochlea's two edges are not Gray parts."** Taken in part: Gray names the trochlea and not its edges, so the
    count is printed both ways (12). They stay named, because section 14 names them, and they fail 9c on this template.
  - **"Fix one seam rule, a tolerance band or an exact proportion, in tags() and in the detector"** (fifth critique).
    Changed: the share is set behind the build's cut, so the patch holds no vertex of another tag and the tag keeps the
    build's cut; no band is added. An exact proportion at the cut is the knife edge the critique found.
  - **"Write and measure a valley detector for the sulcus calcanei now, bounded by the window and chosen by its template
    curve"** (fifth critique). Changed: its rule reads its bone's two facets, as the sulcus tali's does, so on this
    template it is missing through them; it is measured when the facets can be.
  - **"The head is missing because its patch is larger than its window can seed."** Withdrawn (fifth critique): point 5
    lets the window bound the seed only. The head is missing because no rule reads it from the source alone (11).
  - **"Measure a point's prominence about the window centre, because a ring about the hit moves when the hit moves"**
    (the present code's reason). Not taken: a source's hit is where the source's point is, and its measure must move
    with it; a ring about a template position puts that position into every point's measure, which point 2 forbids.
  - **"Poison the window record in a test of its own"** (fifth critique). Changed: 9a moves the surface against the held
    windows, which is that test; with the prominence read about the candidate, a point's measure no longer reads them.
  - **"The talus-calcaneus facets are missing by a decision, not a test"** (fifth critique). Changed: the contact rule
    gives one patch, and 9e prints each facet's failure with its numbers; that printed failure is the reason. That no
    split rule is ruled is said beside it (section 18).
  - **"A region's patch holds no vertex of another region's tag"** (an earlier draft). Changed: the tags themselves
    share vertices where Gray puts one part on another, and two patches that meet share a border row, so a patch may
    hold what its own tag shares and one border row more (5).
  - **"A bone that comes without its frame stops the run with an error"** (fifth critique). Not taken: one bone without
    its frame would stop the report of every other bone. Each of its features is missing with the reason "no frame",
    printed, and the count shows them (1).
  - **"A step of 9c that takes vertices of another region's tag fails rule 5"** (fifth critique). Not taken: the
    trochlea's front limit is a proportion (section 17), so a step of it moves the limit 4.3 mm into the neck by
    construction (658 vertices of the head's and the neck's tags at x0.8); whether that move is small is what 9c's bars
    say. The spill is printed at each step (9c).
  - **"Remove a missing feature's mask by a counterfactual build."** Changed: a missing feature has no mask at all (11).
  - **"Fail a feature that abstains at 3 mm."** Changed: with the point search of point 3 a rigid shift leaves every
    candidate's measure as it was, so an abstention at 3 mm comes only from a candidate leaving or entering the window;
    it is reported by name. At 1.5 mm (g2's p95) an abstention fails.
- Everything else the critics raised was checked against the draft and the repository and found to hold. Their
  numbers were re-run here where cheap (`e_levels`, `e_fade`, `e_crest`, `e_subset`: same values), and their
  repository facts were confirmed: the workflow's concurrency key and `run.log`, `RESULT_EXT` including `.log`,
  `NAME_RE`, the 2 MB result limit, `ARTIC`'s comment on non-articular pairs, `inner.py`'s Visible Human measurement,
  `sources.md` citing s1767 for his foot and s1764 for her hip bones, the README's three-cell limit and LEDGER.md's
  "thicker than the real one (the grid's limit)", and scipy 1.18.1's `cg` signature.
