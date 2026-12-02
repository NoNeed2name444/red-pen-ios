# The whole skeleton at once: the supervisor's rulings

Written 2 Dec, after the owner answered the two-bone pilot plan with: **"no start the entire 206 bones at once"**.

Read `CONSENSUS.md` (the method) and `CONSENSUS-PILOT.md` (the earlier rulings) first. **Where this file differs from
either, this file wins.** Nothing here is accepted work: it says what is being built and how it will be judged.

What changes: there is no pilot that runs first. Every bone is in work from now, side by side. The rulings of
`CONSENSUS-PILOT.md` stand (what a class is, the licence rule, partial sources, the pictures' gentle vote, the
converters, the rules for every task). Its task list (section 6) becomes the tarsus's share of the tracks below.

---

## 1. The 206 bones and their names

`skeleton/bones.json` is the list, and its ids are the contract between every task: the 200 bones Gray counts in the
adult skeleton and the six ossicles of the ear.

| Region | Bones | What it holds |
|---|---|---|
| `cranium` | 8 | frontal, occipital, sphenoid, ethmoid, parietal and temporal of each side |
| `ear` | 6 | malleus, incus, stapes of each side |
| `face` | 15 | mandible, vomer, hyoid; maxilla, zygomatic, nasal, lacrimal, palatine, inferior concha of each side |
| `spine` | 26 | `c1` to `c7`, `t1` to `t12`, `l1` to `l5`, sacrum, coccyx |
| `thorax` | 25 | sternum; `rib1` to `rib12` of each side |
| `arm` | 10 | clavicle, scapula, humerus, radius, ulna of each side |
| `hand` | 54 | eight carpals, `mc1` to `mc5`, fourteen phalanges (`hand_pp1..5`, `hand_mp2..5`, `hand_dp1..5`) of each side |
| `leg` | 10 | hip bone, femur, patella, tibia, fibula of each side |
| `foot` | 52 | seven tarsals, `mt1` to `mt5`, fourteen phalanges (`foot_pp1..5`, `foot_mp2..5`, `foot_dp1..5`) of each side |

- A paired bone's id ends in `_l` or `_r`. Its **shape** (the unit that is averaged) has no suffix: 120 shapes make the
  206 bones.
- **A paired bone is one shape.** It is built as the left; the right is its mirror image. A source's left and right
  bones are both used: the right is mirrored, and the two are averaged into that donor's one vote. An average of many
  people has no reason to differ from side to side, and this doubles what each donor tells us.
- **A midline bone is not made symmetric** (ruling 10 of the pilot stands).
- **Every level of a series is its own shape**: each rib, each vertebra, each phalanx. Nothing is pooled across levels.
- Modern names are used for ids. Gray's 1918 names differ in places (greater and lesser multangular, os coxae, first
  to third cuneiform); the Gray tables of section 5 record his name beside each id. `tarsus.py`'s `first`, `second`,
  `third` are `cuneiform_medial`, `cuneiform_intermediate`, `cuneiform_lateral`.

---

## 2. Where each shape starts from

The method moves a starting shape (the template) to where the sources say the surface is.

- **Built from Gray where that model exists**: the bones of the skull, the lower jaw, the seven tarsal bones. They
  carry their named details already.
- **Everywhere else, a borrowed start.** No bone below the head (other than the tarsus) has a from-scratch model. Its
  template is the same bone of one 3D source, made into a signed-distance field in the bone's own frame and smoothed
  to what that source resolves. First choice: the one-subject whole skeleton on NIH 3D (every bone a separate surface,
  in millimetres, CC BY 4.0), because it has all of them.
- **A borrowed start must not show in the result.** After the first round the template is replaced by that round's
  mean and the rounds go on. A shape is accepted only when a second run that starts from a different subject ends on
  the same mean, within a printed tolerance (a new check, **A20, start bias**). Until then it is progress.
- **Named details on a borrowed start.** It carries none. Gray's named parts (section 5, track G) are found on the
  averaged shape by detectors, and "every structure Gray names" is judged there (A6). A named part the average does
  not show is listed for the owner with its Gray page; it is never sculpted in silently and never dropped silently.

How the frame of a long, a flat and an irregular bone is set, what grid step each size of bone gets (the tarsus's
0.4 mm is not assumed for a femur or a hip bone), how a rib or a vertebra of a source is matched to the right level,
and how the bones are put together into one skeleton are the design track's questions (section 5, track D). No worker
decides them alone.

---

## 3. Who can speak for which bones (from the verdicts so far)

`dev/consensus/inventory/whole`, `head` and `foot` hold the licence verdicts already read twice. By class:

- `ct`: the large clinical CT archive with label masks (CC BY 4.0; about 1,200 scans). Its labels cover every vertebra
  `c1` to `l5`, the sacrum, each rib, the sternum, clavicles, scapulae, humeri, femora and hip bones, and the skull as
  one piece. **It has no label for the radius, ulna, hand, patella, tibia, fibula or foot.** Children and diseased
  scans must be filtered out before anyone votes. Also `ct`: the lumbar and pelvic set of 278 adults (hip bones,
  sacrum, `l4`, `l5`), the 500 skull CTs, and the one-subject whole skeleton (surfaces its author cut from CT, so by
  the class rule it is `ct`, one donor).
- `radiology`, `mesh`, `gray`, `images`: as the regional searches find them (track S).
- A class with no admissible source for a bone says nothing there, and the report names it. A result with fewer than
  five classes is **progress, not accepted**, unless the report shows that a class cannot speak for that bone at all.
- One donor is counted once however many archives carry them. The Visible Human appears in four classes of the
  search; it votes once per bone, in its most direct class.

### Rulings on single sources (2 Dec, evening)

- **The Visible Human.** The male and female appear in eight ledger rows: the CT, the MRI, the cryosection
  photographs and five sets of surfaces others cut from them. Only the CT row (`vhp-nlm-ct-male-female`) may vote.
  The seven others are `held` with "8.3 one donor one vote". A held row may later stand in for the CT row for a named
  bone by a written ruling (where its surface is finer, say), never beside it. Like every row not yet fetched and
  hashed on a runner, the CT row is `probe`, and its `status_reason` keeps the doubt that ruling 2 of the pilot records.
- **BodyParts3D 4.0.** The archive's licence page (dbarchive.biosciencedbc.jp, "Last updated : 2025/02/27") says:
  "The license for this database is specified in the Creative Commons Attribution 4.0 International", with the credit
  "BodyParts3D, © The Database Center for Life Science licensed under CC Attribution 4.0 International". The older
  page on lifesciencedb.jp gives CC BY-SA 2.1 Japan for that site's content and sends the reader to the archive's
  page for details. So the two 4.0 OBJ archives as served by the archive
  (`https://dbarchive.biosciencedbc.jp/data/bodyparts3d/LATEST/isa_BP3D_4.0_obj_99.zip` and
  `.../partof_BP3D_4.0_obj_99.zip`) are `probe`, class `mesh`, one donor; a copy from any other host or an earlier
  version stays refused. The older page's share-alike wording is written in `status_reason`, and the owner is told.
- **A licence named without its version** ("CC-BY" alone) is `held` with reason "licence version unread", not
  refused: not knowing is not a failure. A later reading of the source's own page can admit it.
  That later reading may be another checker's verdict on the same entry (the same entry number on the same host),
  read from the entry's own page with the version printed there; the row then names that verdict in
  `licence_evidence`. A verdict on a different entry, even a sibling of the same set, never supplies the version.
  (Ruled 2 Dec, 23:12 Cairo, for three NIH 3D rows; they stay held for their other reasons.)
- **The Gray class's members are its plates.** Each plate or figure is one view with its own donor key, so two
  views of one bone do not collide; the class still counts as one book (CONSENSUS-PILOT.md section 1).
- **The 1918 Gray: whose death year counts.** The checkers' test for an old atlas (printed before 1929, its makers
  dead more than 70 years) is applied to the maker of the thing used. For a plate that is its draughtsman: H. V.
  Carter (died 1897) for most plates, or the artist a borrowed figure's credit names. The 1918 edition's editor, W. H.
  Lewis (died 1964), drew none of them, so his death year does not decide a plate. A plate whose artist is not named
  passes on its age (published 1918). From the text only facts are taken (names, pages, measures), and facts carry no
  copyright. A host that answers 403 or 429 is a download problem, not a licence doubt: the plate is `held` until it
  answers. (Ruled 2 Dec, 23:33 Cairo: the arm and spine checkers refused plates on Lewis's death year while the leg's
  admitted the same kind of plate; this settles them alike.)

---

## 4. What the owner is told plainly

- Most bones start from a borrowed shape, not from a Gray-built one; Gray's plates vote on them as outlines, like the
  other pictures.
- For the forearm, hand, lower leg and foot the large CT archive is silent, so those bones rest on fewer people until
  the regional searches bring more.
- The first whole-skeleton picture will be labelled progress: it shows what has voted so far.

---

## 5. The tracks, all started together

| Track | What | Output |
|---|---|---|
| S, sources | Six more regional searches (hand; arm and forearm; spine; thorax; pelvis and leg; ossicles), each licence read twice | `dev/consensus/inventory/<region>/*.verify.json` |
| G, Gray | For all 206 bones: Gray's name, pages, figures and every named part, each with a page and his words, checked against the scan by script | `skeleton/gray_<unit>.json` (ten units) |
| C, core | T0 harness, T1 ledger (every region, not the foot alone), T2 frame and named details (tarsus, with a hook other groups plug into), T3 the B-spline, T5 fetch and probe. T2 and T5 are cut smaller (section 7) | the `avg_*` files of `CONSENSUS.md` 13.1 |
| P, probe | T9: a GitHub machine fetches the whole-skeleton sources and reports, in numbers only, what each really holds | `dev/avg_skel_probe.py` and its result |
| D, design | The method stretched to the whole skeleton: starts, frames, grid steps, the CT masks, level matching, assembly, jobs at scale | sections added to this file after review |

After C, P and D: T4 (combine), T6 (registration), then the rounds for every region as side-by-side GitHub jobs, the
pictures' vote, and the assembly into one skeleton. The first whole-skeleton picture comes from there.

### What a Gray table holds (ruling, after the first pass of track G)

The tables exist so that "every structure Gray names" can be looked for on the averaged adult bone (A6), and so that
his sizes and sex differences can be compared with the average. So:

- **`parts` holds only structures of the adult bone**: a surface, border, process, tubercle, ridge, line, groove,
  notch, fossa, facet, foramen, canal, angle. One entry per structure, at the place Gray gives it. A groove or foramen
  made by a nerve or vessel is a bone part; the nerve or vessel is named in its words, and gets no entry of its own.
- **`measures`** holds what Gray says of the adult bone's form, size, proportion, direction and count. **`sex`** holds
  every difference he states. **`attachments`** holds each muscle, ligament and membrane with where on the bone.
- **`other`** (name, page, words, and `why`: `variant`, `deformity`, `soft tissue`, `relation` or `inner structure`)
  holds what Gray names that is not a part of the adult bone's surface: an accessory or occasional bone (os centrale,
  a cervical rib, the thumb's sesamoids), a deformity (pigeon breast), soft tissue that is not attached to the bone (a
  pouch of mucous membrane), a nerve or vessel that merely lies against it, a system of trabeculae. Nothing here is
  looked for by A6.
- **Not required**: an attachment Gray gives only in his chapter on the joints and not in his description of the
  bone. Those are gathered when the ligaments are built.
- **Left out on purpose**: ossification (centres, dates, when epiphyses join, the fetal and newborn bone) and the
  bone's inner structure (cancellous and compact tissue). They say nothing of the adult surface. A table is not
  incomplete for lacking them; where a transcriber has already written some under `measures` they may stay.
- A figure of a typical member of a series (a "central rib", a typical thoracic vertebra) `shows` the shapes its
  entry applies to. A typical entry `applies_to` only the members Gray does not set apart as peculiar in a way that
  contradicts it.
- A page number is the page the quoted words are printed on. The quote test allows a neighbouring page, so a checker
  reads for this.

---

## 6. Working under the account's usage limit

On 2 Dec every worker was stopped at once when the account's five-hour usage limit ran out. So:

- A builder appends two or three lines to `PROGRESS.md` in its scratch directory after each milestone (what is done,
  what is next, the commands that show it).
- A builder that finds files already in its scope, or a `PROGRESS.md`, was preceded by one that was cut off. It reads
  them first, keeps what is sound, finishes what is missing, and does not start over.
- Searches and tables are run as many small steps, so a restart repeats only the step that was cut off.

---

## 7. Who does the work

The owner, 2 Dec: every worker runs on the smallest model tier, none on a larger one: builders, checkers, searchers,
transcribers, designers. The supervisor writes no bone code and is the only one who accepts, commits and pushes.

The owner asked again that evening to make sure of it. So every worker call names that tier itself; none is left to
inherit the supervisor's model, which can be a larger one. Before a run starts, a check reads its script and refuses
it if a single call does not name the small tier (shown first on three planted faults: a call with no model, a larger
model written in, and a larger model hidden in the task packet). Afterwards the workers' own records are read for the
model that actually served them: on 2 Dec every one of more than 8,800 recorded calls since the owner's first word was
the small tier.

A smaller model holds less at once, so:

- **Tasks are cut smaller, one file each.** T2 is four tasks: T2a `avg_frame.py` (frames, the `register_group` hook,
  `shape_id`), T2b `avg_encode.py` (A10ab), T2c `avg_features.py` (the named details of the talus and calcaneus and
  their detectors), T2d `avg_role_template.py`. T5 is two: T5a `avg_fetch.py` (readers, safety, ranged reads), T5b
  `avg_role_probe.py`. A task that fails two repairs is cut again, not retried a third time.
- **The supervisor reads more itself**: every licence admission before a source may vote, every checker's verdict with
  its evidence (a checker's "pass" is a claim, re-run where a command can show it), and the whole-skeleton design,
  whose final sections it writes from the workers' notes and the probe's numbers.
- **Nothing is accepted on a worker's word.** A file in the tree that `plan.md` does not tick is not accepted, whoever
  wrote it and whatever its checker said.

The design track's sections follow from section 8.
