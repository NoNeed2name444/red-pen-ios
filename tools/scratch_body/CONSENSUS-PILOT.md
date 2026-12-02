# The average of all sources: the supervisor's rulings and the pilot's profile

Written 2 Dec, after the source search for the foot and the method in `CONSENSUS.md` came back. Read `CONSENSUS.md`
first. **Where this file and `CONSENSUS.md` differ, this file wins.** Nothing here is accepted work: it says what is
to be built and how it will be judged.

The owner's instruction (2 Dec): "combine all models and all sources in one based on average. the output should be the
average of all thier sums.i mean all sources : grey - images - radiology- ct - 3d models".

The licence verdicts behind every source named here are in `dev/consensus/inventory/<region>/*.verify.json` (each
licence re-read by a second worker, with the page and the words it was read from).

---

## 1. What the source search changed

`CONSENSUS.md` sized the foot's CT class on the TotalSegmentator archive. The search found that its released labels
have **no foot bones at all** (no talus, calcaneus, tarsal, metatarsal, tibia or fibula class), so it is not a foot
source. What the search found instead is better for a first build: every 3D source for the talus and calcaneus is
delivered as **surfaces already cut out by its authors**. So, for the foot:

- no CT or MRI volume is fetched, split or surfaced by us;
- `avg_ct.py`, the census, the CT shards made from volumes and the census merge (T5b, A18) are **not built now**. They
  wait for the skull, where volumes are the source;
- open questions 5 and 6 of `CONSENSUS.md` do not block the pilot.

The pilot's sources, by class (ids as in the verdict files):

| Class | Source | Gives | Donors | Licence |
|---|---|---|---|---|
| ct | `ssm-tarsal-spharm-pmc5282805` | calcaneus, cuboid, navicular, talus as spherical-harmonic coefficients | 30 men | CC0 (data), CC BY 4.0 (article) |
| ct | `zenodo-talocrural-ssm-4274217` | talus, tibia, fibula, standing CT | a cohort (count to be read) | CC0 |
| ct | `dryad-arch-recoil-866t1g1vt` | tibia, talus, calcaneus, navicular, medial cuneiform, first metatarsal, hallux proximal phalanx | 7 | CC0 |
| ct | `borealis-autoscoper-js7703` | calcaneus, talus, tibia | 1 (may be one of the Dryad seven: check, count once) | CC BY 4.0 |
| radiology | `mri-foot-ssm-grant-zenodo-3464747` | talus, calcaneus, first metatarsal (and a fused midfoot, not usable per bone) from MRI | about 34 | CC BY 4.0 |
| radiology | `mri-tibia-fibula-imperial-zenodo-167808` | whole tibia and fibula from MRI | 35 | CC BY 4.0 |
| radiology | `xray-foot-haggstrom-commons-cc0`, `commons-haggstrom-foot-31m`, `commons-haggstrom-ankle-24m` | plain radiographs (pictures) | 2 | CC0 |
| mesh | `ct-franciosa-cad-foot` (= `zenodo-5192130-cad-foot`) | a CAD foot, all bones | 1 | CC BY 4.0 |
| mesh | `nih3d-3dpx-016821-foot-bones`, `nih3d-3dpx-016824-016827-tibia-fibula` | calcaneus and the small bones (no talus), tibia, fibula | 1 | CC BY 4.0 |
| mesh | `nih3d-3dpx-009391-talus` | one talus, scale unreliable (shape only) | 1 | public domain |
| gray | the plate rows of `gray*.verify.json` | outlines, through the committed traces | 1 book | public domain |
| images | `wc-ossa-pedis-cc0` and the public-domain atlas plates of `images*.verify.json` | outlines | several | CC0, public domain |

Held, not refused: the dry-bone scans on Sketchfab (UNCG, USF, Kontny, Bauer; CC BY 4.0). They need a logged-in
account to download, so a public runner cannot rebuild from them. They vote the day there is an anonymous address.
Held for a reading: `simtk-ankle-foot-opensim-iitd` (the archive could not be opened), `mri-ankle-wolfram-zenodo-4939556`
(raw MRI: it needs our own surfaces, so it waits with the volumes).

---

## 2. Which class a source belongs to (R1 made precise)

A source's class is **how the anatomy was observed**, not the file it arrives in:

- `ct`: a CT volume, or surfaces or shape coefficients that the dataset's authors segmented from CT;
- `radiology`: an MRI volume, surfaces segmented from MRI, a plain radiograph;
- `mesh` (the owner's "3d models"): a surface scan of a real bone (laser, structured light, photogrammetry), a CAD or
  sculpted model, and any model whose imaging origin is not stated;
- `gray`: Gray 1918, plates and text;
- `images`: every other drawing, engraving or photograph.

A donor votes once per structure, in its most direct class (8.3). So the CAD foot votes as `mesh` (a remodelled CAD
solid, not a segmentation) and not as `ct`; the MRI foot shapes vote as `radiology` and not as `mesh`.

Inside a class each independent donor is one vote and the class is their mean. A structure's shape is the equal-weight
mean of the classes that show it. A class with one member still weighs as a class (the owner was told this reading on
2 Dec). Its tighter gates and the "needs eyes" list of 8.1 stand.

---

## 3. Rulings on `CONSENSUS.md`'s open questions (section 18)

1. **Traced outlines of other pictures.** Yes. An outline we trace is our own annotation, committed in
   `traces/avg2d/<id>.json` with the source credited, as Gray's traces are. No pixel of a source is committed.
2. **The Visible Human CT.** Admitted, on this repository's standing decision: `docs/sciences/sources.md` already
   ships it under the NLM Terms and Conditions (July 2019) with the credit "Courtesy of the U.S. National Library of
   Medicine". The licence checker would refuse it as custom terms; that doubt has been put to the owner, and the row
   carries it in `status_reason`. It is not needed for the foot pilot.
3. **The template's unnamed creases.** They may be eased. A sharp edge of the template that no source shows and that
   is not a named feature is not anatomy. Order of means: the 4 mm level first; the fine normal layer once phantom row
   m passes; and, if neither removes them, the template may be eased outside the feature masks before averaging, as a
   declared step printed in the report.
4. **Classes of one.** R1 stands, as section 2 above says.
5. **Pooled sums on result branches.** Allowed. A pooled sum of five or more donors is a number derived from sources
   whose licences all allow derivatives, and it carries no header and no single donor's shape. Anything from fewer
   than five donors stays inside the job that reads the source. Not needed for the pilot's first build.
6. **Reading single subjects from a large archive.** Not a foot question any more. It is answered by a probe when the
   skull starts.
7. **A foot section in LEDGER.md.** Not now. `avg_features.py`'s table is the foot's list of named details, each with
   its Gray page. `dev/ledger.py` gains foot rows in a later task.
8. **Sex-specific shape.** The threshold stands (two classes, each with five donors of each sex). Until it is met, shape
   is pooled and only size differs between the man and the woman.
9. **Empty classes.** None is empty for the pilot (section 1). A first result with fewer than five classes voting is
   shown as **progress, not accepted**; the pilot is accepted only when all five have voted or the report names why a
   class could say nothing.
10. **A symmetric skull.** Not built.
11. **Plates thinner than the grid.** The declared limit is accepted for now (built at 3h, listed).
12. **Pictures' smooth vote.** Accepted. A drawing shows only an outline; letting it move the surface at full weight
    on that thin band draws a belt along every silhouette, which "nothing jagged" forbids. So a picture votes through
    its own smooth field (5.4). The owner is told in plain words.
13. **The skull template's helper.** The Visible Human is admitted (ruling 2), so the thinning in `inner.py` stays and
    the Visible Human is credited as a helper in the skull's provenance manifest.

---

## 4. Sources that show only some bones

Most foot sources are single bones or a few bones, not a whole foot.

- A source is registered **bone by bone** where it does not show the group: stage R-a is a similarity fit of each bone
  it shows, stage R-b is skipped, and the bones it does not show abstain.
- Its **size vote** is the scale of the bones it shows (mean of their log scales). The report marks it "partial".
- It does **not** vote on posture or on joint spaces unless at least two neighbouring bones come in one file in their
  scanned positions.
- A source whose units are unstated or implausible (the fitted scale outside 0.80 to 1.25 of the template) votes on
  shape only.
- Spherical-harmonic coefficients are turned into a surface in the job (a sphere sampling of at least 10,000 points)
  and then treated as a mesh of the `ct` class. If the probe shows their scale or left/right sense cannot be trusted,
  they vote on shape only and the side test (g5) decides the side.

---

## 5. Converters at fetch time

Three source formats need a library that `requirements.txt` does not have: legacy `.xls` (the coefficients), `.mat`
(MATLAB, possibly HDF5) and CAD solids (STEP). They are read by `avg_fetch.py` with libraries listed in a new
`requirements-fetch.txt` (pinned versions; candidates `xlrd`, `h5py`, `gmsh`), installed by the job's `run.sh` and
imported only inside the reader that needs them. `requirements.txt` itself is not changed, so the existing builds are
untouched. A format that cannot be read with a pinned open library is reported by the probe and its row is held.

---

## 6. The pilot's tasks

The task list of `CONSENSUS.md` section 14 stands, with these changes.

- **T0, T2, T3, T4**: as written.
- **T1 (ledger)**: the rows come from `dev/consensus/inventory/foot/*.verify.json`, not from the older lists. A row
  whose file has not yet been fetched and hashed on a runner has status `probe`. `avg_ledger.py` gains
  `merge-probe <probe.json>`, which writes the sha256, the byte size and the anonymous address the probe confirmed,
  and moves the row to `admitted` (this replaces T5b). Rows held or refused carry the checker's reason.
- **T5 (fetch and probe)**: scope `avg_fetch.py`, `avg_role_probe.py`, `requirements-fetch.txt`. No `avg_ct.py`, no
  census. Readers: STL, OBJ, PLY, Open Inventor `.iv`, `.mat`, the `.xls` coefficients, STEP. The probe job fetches
  every pilot row from a public runner and returns numbers only, per source and per bone: the address that answered,
  bytes, sha256, the names of the members, point and face counts, the extent in the source's units (three numbers,
  0.1 precision), median edge length, whether the surface is closed, the side and sex where the source states them,
  and the count of donors. No geometry and no picture of a source leaves the job.
- **T6 (registration)**: as written, plus section 4 above. The "one real subject" is one real source of each 3D class.
  `avg_role_shard.py` registers a class's sources (one shard per large source set).
- **T7 (first real rounds)**: sources are the 3D rows of section 1. Its result is progress, not accepted.
- **T8 (pictures)**: Gray's plates from the committed traces, then the `images` and radiograph rows.

Order: T0, T1, T2, T3 and T5 together; T4 after T2 and T3; T6 after T2, T3 and T5; T7 after T4 and T6; T8 after T7.

Rules for every task:

- One owner per file. A worker writes only the files in its scope and never commits; the supervisor commits.
- Quick trials run here (four cores shared by every worker: keep each under about five minutes and under
  `ulimit -v 9000000`). **Every full build and every download of a source runs on the GitHub runner**
  (`.github/workflows/scratch-build.yml`), dispatched with
  `gh api repos/NoNeed2name444/red-pen-ios/actions/workflows/scratch-build.yml/dispatches` (the `gh workflow run`
  form is refused here), jobs of at most 45 minutes, run side by side. The paid "Opus job" workflow is never used.
- The repository is public. Nothing private goes into a job. Nothing raw from a source is committed or published: no
  mesh, no volume, no header, no picture other than Gray's plates.
- A job name is never reused.
- Two repair attempts per task; then a new task with a different method, or a stop.
- "Done" rests on printed numbers and on pictures a person has looked at.
