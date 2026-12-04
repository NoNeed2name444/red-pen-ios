# What to continue

The running plan for this repo: what is in progress, what comes next, and how
to pick it up. Read it right after CLAUDE.md at the start of every session.

Keep it current. Tick a step when it's done, add new requests and tasks as
they come, and commit this file with the work it describes. When a session's
context runs low, update "State" and "Next steps", commit and push, then start
the next session with: "Read CLAUDE.md and plan.md, then continue from Next
steps."

This is the short, running list. The full roadmap and the app-state handoff
stay in the Chat-me repo (NoNeed2name444/chat-me, branch personal):
docs/architecture/handoff/context.md (wins on app state) and plan.md (its §3d
is the 3D map's hierarchy). Both repos are public, so never put the owner's
files, images or anything private in either.

Last updated: 2026-10-29 (session branch claude/stethoscore-medical-sciences-isw7di).

## 1. Working with the owner

- The owner has only an iPhone and an iPad. Anything that needs a Mac (the app
  build, screenshots, recordings) runs in GitHub Actions.
- Give times in Cairo time: `TZ=Africa/Cairo date '+%I:%M %p'`. When the owner
  asks how long is left, give an ETA, and say early if it slips.
- Post only when something lands or fails. When a "hasn't heard from you"
  reminder comes, answer with a few words of status and keep working.
- Don't idle-wait, and don't ask what you can settle yourself: make the
  sensible choice and say what you chose.
- Keep GitHub's free machines busy (the owner, 14 Oct: "make sure to always
  use the free macs and machines in github so they don't stay free or failed
  in background"): up to 5 macOS runners and the Linux ones at once. While a
  run works, do the next independent step and dispatch independent runs
  together. Read every failure at once and fix it, or re-run once if it died
  before any test ran. Cancel superseded runs so they don't hold a Mac.
- Send screenshots of every visual change with SendUserFile. No zip files.
- Macaly is dropped: never mention it, its connector or its auth notices, and
  don't relay any other connector's auth notices either.

## 2. State

| Branch | Head | What it holds |
|---|---|---|
| wip/3d-neurons-m3 | "Plan: M3 joins personal" | M3, done: the cells, parts and notes, one membrane per cell, links as dendrites from both cells (round D); #20 found no freeze of the app's own, only XCTest unable to end it while the simulator's first boot settled, and the fix (0435184: boot during the build, wait for the Mac's load) was confirmed by run 37862852271, green; this commit is what personal took (section 3, step 7) |
| design/3d-overhaul | the same as wip | M1 (c122abb, Space), M2 (no Circuit, d4cff03) and the M3 code; the App build here is the compile check for the Mac-only files (GraphNeuronLook, GraphRibbons, GraphMotion, GraphThemeScene, GraphDeathScene, GraphHangReporter) |
| preview/3d-overhaul | 66791a5 (run 37879552679, green: the preview of the map lighter, section 3, step 14); the commits after it change only this file and docs/chatgpt-tasks.md | a push here makes screenshots (don't push here while a run is in progress: a push cancels it) |
| shots/3d-overhaul | 04b044e (run 37879552679) | where design-preview.yml commits them |
| personal, claude/new-session-013tes5v | M3 (joined on 9 Oct at about 3:40 AM; before it, 3827785), the port (section 3, step 9; joined at about 4:40 AM; its App build, 37870387509, green), the claim gate's direction check (step 10; joined at about 4:55 AM) and the map lighter with the app's words for the direction finding (step 13; joined at about 6:35 AM; its App build, 37879541559, green) and the Worker's dose rule (step 17; joined at about 8:15 AM), then the loop's tasks 1 and 3 (step 15) and the Worker's swapped-term rule (step 18; joined together at about 10:50 AM; Server tests 37900489984 green on 695ca2f), then step 20's GAP 2, GAP 1, GAP 3, Row 4, Row 18, Row 91 and Row 1 (design/launch-gaps; joined at about 11:05 AM; App build, Server tests and Swift tests green on 512d48d), then step 19's re-pin of the Worker to Chat-me 746a7d7 (design/map-lighter; joined at about 11:37 AM as 809ddac; Server tests 37906094562 green), then step 21's three-letter comparison side (design/map-lighter 4a68424; joined at about 11:57 AM as a2a144f; Server tests 37908408628 green), then step 20's Row 17, library pictures as blob references, and the preview screens signin and account-deleted (design/launch-gaps; joined at about 12:20 PM; App build, Server tests and Swift tests green on e45ebc4), then steps 22 to 24: short swapped terms, the map's cancelled-rebuild race and swapped routes (design/map-lighter 252bbe3; joined at about 3:45 PM with step 26; App build 37913421797 green on 382a950, Server tests 37928627326 on 252bbe3) | personal is the working branch; keep session branches equal to it |
| claude/medical-assistant-orchestration-javb9y | equal to personal (d16846d): personal 537ccc4 plus the neumorphic app (#33, tasks T0018 to T0032) and the #33 follow-ups (no fading, blue control edges, cut lines, the home grid band with its rounded opening, no strip or glow under floating controls); personal fast-forwarded to b74dd06 at about 5:58 PM and to d16846d at about 7:05 PM, each with App build, Swift tests and iOS preview green | keep equal to personal |
| aahp/personal | T0033's cece1a4 on T0032 (4ef98ff) | the design loop's branch (#33, tasks T0018 to T0033); its CI runs read-only and publishes nothing; cece1a4 is kept out of the session branch |
| design/port-prework | 5d0edcd (in personal) | the three fixes found only on design/prework-20261006 (step 9, done) |
| design/claim-direction | c0f61e8 (in personal) | the claim gate's direction check (#24, section 3, step 10) |
| design/launch-gaps | GAP 2, GAP 1, GAP 3, Row 4, Row 18, Row 91 and Row 1 (section 3, step 20), then Row 17 (library pictures as blob references) and the preview screens signin and account-deleted, all in personal; the screenshots of GAP 1, GAP 2 and Row 1 taken in one ios-preview.yml run (37910253540, green, on e45ebc4; sent to the owner at about 12:35 PM): signin light and dark, account-deleted and library-loading light; their dark shots caught the simulator mid-launch (no crash report), worth one more run of just those two if wanted. Step 20 is done | the launch checklist's open gaps and the audit's open rows (#35, section 3, step 20), each merged into personal once preflight and CI are green |
| design/map-lighter | c9c7d7f (in personal): the map lighter (#28, section 3, step 13) and the app's words for the direction finding (step 10); then plan commits and the Worker's dose rule (#33, step 17: server/ and this file, so Server tests only); then the loop's tasks 1 and 3 (8b529c4, 2d35c18: step 15; App build 37891118222, Server tests 37891118204 and Swift tests 37891118199, green) and the Worker's swapped-term rule (#34, step 18: server/, docs/ and this file; Server tests 37900489984 green), all in personal; then the Worker's re-pin to Chat-me 746a7d7 (step 19: server/ and this file; Server tests 37904982081 green on f5ebba9; in personal as 809ddac); then step 21, a three-letter side of a comparison (4a68424: server/ only; Server tests 37907873352 green; in personal); then steps 22 to 24 (e372ec0 and 252bbe3, server/ only; 382a950, ForceLayout3D.swift: App build 37913421797 green; in personal) | the App build here (37878253817, green) is the compile check for the Mac-only files it touches (Graph3DView, IdeasView, GraphLook, GraphNodeShaders, GraphNeuronLook, GraphThemeScene, GraphUniverseScene, GraphMotion) |

- M3 is being continued in the cloud session "M3 Neurons rebuild, continued",
  started 2026-10-08 at about 4 PM Cairo. Check its branch before starting
  the same steps elsewhere.
- wip/3d-neurons-m3 holds:
  - the new planner, roles, states, touch model and legend, with their tests.
    The Linux suites anatomy, labels, linklength, neuronlook, neurons, shaders
    and touch pass.
  - ad91f10: the start of the GraphNeuronLook.swift rewrite (its header and
    the new NeuronCellKind).
  - af94d88, from the new session: "Neurons: grow cells from the soma, open
    containers in place". It finishes GraphNeuronLook and changes the
    shaders, GraphRibbons (a width step, so links taper from a thick base)
    and GraphThemeScene (only the plan's links are drawn, so closed cells
    never show what they hide).
  - 5909600, from the new session: "Neurons: open a cell by flying in, grow
    its insides out of it" (Graph3DView, GraphMotion, GraphDeathScene,
    GraphThemeScene).
  - Whether the app builds is for their App builds to say. Run 37781421602
    (af94d88) was cancelled, superseded by run 37781812785, which builds
    5909600 and so covers both.
  - The preview fly path: `-graphPreviewFly Examples,Inguinal` flies in to
    each folder in turn, waiting for each to appear (a part is only on the
    map once its cell has opened). testNeuronsFlyIn opens Examples (shots
    14, 15); the new testNeuronsOpenInTurn opens Examples, then Inguinal
    inside it (shots 20 to 22). testNeuronsAtRest now checks the summary
    for "cell" (the old "regions" and "glia" are gone).
- Swift tests on design/3d-overhaul (run 37784371979) went red at 4:37 PM
  with all 71 suites passing: the same commit was tested on design/ and
  preview/ at once, and both runs force-pushed their logs to the
  swift-tests branch at the same moment ("cannot lock ref"). The log
  pushes now retry once (swift-tests.yml); b02e48a's run (37786312064)
  passed.
- The owner rejected the 44e42e7 look ("it's completely different from
  what i want from u. i only want what is marked in white", then "i mean
  black") and circled in black the big labelled neuron close-up on their
  board. The cells are redrawn after
  that close-up only (section 4, "The look"): no ringed orbs, no threads,
  no circuits. GraphNeuronLook only compiles on the Mac, so its App build
  on design/ is the check.
- The first close-up redraw (95c4b8d) was shot (preview run 37800861072,
  only=testNeurons). Next to the close-up it was off in four ways: the
  background a bright royal blue (the dome's 16 glows add 0.2 to 0.3 of
  blue to NeuronPalette.deep), the nucleus a ball with a dark gap before a
  teal rim, the dendrites short gold triangles (a linear taper and a gold
  base term drowning the glass edge), the axon a thin gold line. The cell
  body is redone (the mandala, swirling strokes, gold limb lobes, a thin
  white-blue rim: section 4, "The look"); then the dendrites and the
  background (step 6b, 24c0ebc).
- On a screenshot of 24c0ebc the owner marked (8 Oct, 7 PM; section 4,
  verbatim): the purple lights to be a nucleus (done), the links to be the
  cell's own dendrites prolonged, thick and flowing out of the body, with
  no oval ring (done: NeuronShaders.axon, NeuronLook.farHalf 0.38), and a
  cell's subfolders inside its nucleus when it opens, smaller (done:
  GraphNeurons.zones, openNucleus 0.6, partShare 0.1 to 0.22). Round B
  (98f6f18; App build 37815149897 green, preview run 37815161808) was
  shot and sent. On the iPad two tests failed before the map did
  anything: testNeuronsFlyIn ("Failed to terminate") and
  testNeuronsLegend ("Failed to launch"): the simulator, not the map.
  Watch for them in round C; the iPhone shots were all there.
- The owner then asked (8 Oct, 8:35 PM; section 4, verbatim) for a cell's
  dendrites and body to be one surface, not stitched pieces (#14), and for
  links to be dendrites, not axons, extended to join two cells so that
  their surfaces run on into each other (#15). Both are done (section 3,
  step 6c) and are round C.
- The owner's two red lines join Cardiology to Examples, but the sample
  notes had no link between those folders, so the map could not draw one.
  GraphPreview now links Groin hernia to Atrial fibrillation (a hand link;
  both test mirrors follow), so the closed map has a third process, from
  Examples into Cardiology (NeuronHierarchyTests T2).
- The wip App build (run 37781812785, 5909600) ran the whole UI suite on a
  simulator after its compile (design/ branches skip it), then hit its
  60-minute limit (61 minutes, cancelled during clean-up). app-build.yml
  now allows 90, so personal's full run can finish. Two map tests failed:
  - testNeuronsAtRest, on the old "regions" check (fixed in 6847330);
  - testHoldForOptions: in Neurons, "Heart failure" is inside the closed
    Cardiology cell, so there was nothing to hold. The test now flies in to
    Cardiology first and names the theme when it fails. It failed on
    personal's 3827785 too (run 37757846270), perhaps in Space as well.
  - The accessibility tests fail on personal as well ("no example mcq set
    in the library"); that step is continue-on-error and not the map's.
- Shot 13 ("landscape") is portrait on the iPhone because the iPhone app
  is portrait-only (project.yml); only the iPad turns.
- app-build.yml runs on every push to personal and design/**. Keep work in
  progress on wip/3d-neurons-m3 until the app compiles. To compile-check it
  there, dispatch the build:
  `gh workflow run app-build.yml --ref wip/3d-neurons-m3`, then
  `python3 tools/ci_status.py wip/3d-neurons-m3 --wait`.
  SceneKit files can't be type-checked on Linux, so this is the only compile
  check for GraphNeuronLook, GraphThemeScene, Graph3DView and GraphSim.
- Round C (3a21e75): App build 37829324782 and preview run 37829333699,
  both green; the shots were sent (8 Oct, about 10:40 PM). Two things
  still showed: the soma's crisp rim across each tube's mouth (#17, done
  in 91aedd2) and, once a cell is opened, links from its parts and notes
  crossing its membrane to reach other cells (graph-14, 15, 20: #18, done
  in 86791b6). Both are round D.
- Round D (86791b6) compiled on the Mac (App build 37838831104, at
  c8ec409) and was shot (preview run 37838122205, only=testNeurons):
  graph-11, 20, 21 and 22 show #17 and #18 right (the rims open at the
  tube mouths; links from an opened cell leave from its membrane). The run
  went red on a freeze, not on the map's look:
  - iPad testNeuronsLegend: "Failed to get matching snapshots: Timed out
    while evaluating UI query" after 404 s; then testNeuronsLookMenu:
    "Failed to terminate com.cramdown.app";
  - iPhone testNeuronsFlyIn passed, but graph-14 and graph-15 are the same
    picture: the screen stopped changing.
  It comes and goes, and it is older than #17 and #18: round B's iPad
  failed the same way ("Failed to terminate", then "Failed to launch"),
  and round C's iPad testNeuronsAtRest took 285.6 s. Ruled out by reading
  the code: the flown-cell ping-pong, GraphSim's locks (main never holds
  GraphSim.lock while it touches SceneKit), the render thread's label work,
  the frame fence, GraphPerfRenderer and NebulaBaker, the GraphQuality and
  GraphLineStyleLive locks, the shaders' loops (all bounded: 3, 3 or 1,
  and 5), and the style and neuron probes (their snapshots run in the
  detached rebuild tasks, never on main). Left: the app stuck in the
  kernel or the GPU ("Failed to terminate" means even SIGKILL did not end
  it), the simulator's SpringBoard or backboardd hung, or a stalled VM GPU.
  So the next run samples the app's threads while it freezes (step 6d,
  #20).
- That run (37846299540, 2428ffd: AtRest, FlyIn and Legend three times
  each) was red only because of the sampler. `sample` holds the app still
  while it reads it, and the samples crawled (89 s on the iPad and about
  4 minutes on the iPhone, for 2 s asked), so twice the test's SIGTERM
  came while the app was held and the test gave up ("Failed to
  terminate": the iPad's Legend #1 and the iPhone's Legend #3). No freeze
  of the app's own was caught, and XCTest attached no diagnostics. The
  slow samples and AtRest's 68.5 s (against 32.9) point at a Mac short of
  memory. So the next run touches nothing: the app reports where its
  main and render threads are stuck (GraphHangReporter, in its own log),
  and hang_watch.sh only notes thread states and the Mac's memory (step
  6d).
- The next run (37858247053, 5f8eb9f) found no freeze at all. Its one
  failure, the iPad's testNeuronsAtRest #2, was XCTest failing to end a
  healthy app: the app's own report had it drawing about 50 frames a
  second, main's longest step 3 to 4 ms, while XCTest's "Terminate" waited
  68 s. The Mac was the problem. The simulator first boots right after the
  build, and its first boot starts hundreds of its own services at once
  (widgets, News, Health, SpringBoard and more, 200 to 440 MB each) on a
  3-core, 7 GB runner: the load reached 773 on the iPad and 847 on the
  iPhone, free memory sat near 60 MB, swap reached 957 MB, and the app's
  launch added 633 MB of wired GPU memory on top. The tests sped up as it
  settled (the iPhone's AtRest 115.2, 90.7, then 33.0 s). So the simulator
  now boots during the build, and the tests wait (up to 10 minutes) for the
  Mac's load to come down (step 6d).
- The confirming run (37862852271, 0435184; shots 8dc9d3f) was green:
  AtRest, FlyIn and Legend three times each on the iPad and the iPhone, 18
  passes, and every app ended when asked. Booting beside the build slowed
  the build (8.5 to 14 minutes, from about 6), and after it the Mac took 5
  to 10 minutes to bring its 1-minute load under 40. The first AtRest was
  still slow (56.8 s on the iPad and 63.2 s on the iPhone, against 46.2
  and 26.9 s by the third) but well inside its limits. So M3 went to
  personal (step 7).

## 3. Next steps

Steps 1 to 4 are in af94d88 and 5909600: the suites pass (preflight, 4:22
PM) and the app compiles (run 37781812785's Build step, 4:25 PM).

1. [x] Finish GraphNeuronLook.swift (design A in section 4).
2. [x] Do the soma and axon shaders (B, C) and the ribbon writer's width steps
   (D). Run the suites: `--only shaders,neuronlook,neurons,linklength,touch,labels,anatomy,death`.
3. [x] Do GraphThemeScene (E). Commit and push to wip, dispatch app-build
   there, and fix what fails.
4. [x] Open cells from the view (F), and animate openings and closings in
   GraphSim (G). Run the suites and app-build again.
5. [x] Run preflight. Then push to design/3d-overhaul and preview/3d-overhaul
   (both fast-forwards) and watch CI.
6. [x] Fetch shots/3d-overhaul and send the owner the Neurons shots (rounds
   B, C and D were sent; round D is the newest look): at rest,
   a cell opened with its parts and notes inside, and axons growing out of
   the cells. The preview flies into a cell (shots 14, 15) and then a part
   inside it (20 to 22). For a quick look first, dispatch only those:
   `gh workflow run design-preview.yml --ref preview/3d-overhaul -f only=testNeurons`
   (it cancels a running push-started run on the same branch).
7. [x] When CI is green, merge design/3d-overhaul into personal (no
   force-push), and bring the session branches up to personal. Done on 9
   Oct at about 3:40 AM: personal and claude/new-session-013tes5v
   fast-forwarded from 3827785 to this commit.
   - [x] app-build.yml's limit raised from 60 to 90 minutes first: the
     full run (compile, UI suite, accessibility) took 61 on wip.
   - [x] Then personal's App build runs the whole UI suite for the first
     time since M3. Done: run 37866071705 on 67f4714, green (9 Oct, 4:30
     AM). testHoldForOptions passed (20.3 s) and the UI suite said TEST
     SUCCEEDED; the accessibility step failed as it did before M3 (see
     section 2), and it is continue-on-error. What follows is kept for
     the next time a test there cannot end the app.
     testHoldForOptions was the one to watch: fixed in
     8a18676 but not run on the Mac since (the previews ran only=testNeurons).
     Read it with `tools/ci_status.py personal --wait`. Its simulator still
     boots inside `xcodebuild test`, as the preview's did before step 6d's
     fix, so its first tests run while that first boot settles. Left as it
     is: the map's tests come after ArabicUITests, DesignTourUITests and
     ExamplesUITests (about 14 minutes), past the 5 to 10 the Mac took to
     settle, and the suite passed that way before (App builds 37730791613
     and 37725355312). If a test there cannot end the app, give
     app-build.yml the preview's early boot and settle wait
     (design-preview.yml, "Build for testing" and "Take the pictures").
6a. [x] Redraw the cells after the owner's reference: purple-magenta
   somas, golden-amber dendrites, ringed orbs joined by threads. Rejected
   by the owner (8 Oct, 6 PM): they want only the circled close-up.
6b. [x] Redraw the cell after the circled close-up (section 4, "The look"):
   glass soma, deep-violet nucleus with a bright star, golden filament
   light, glass dendrites with golden light, beaded glass axon with a
   golden bouton, far blurred blue neurons and gold and blue bokeh behind.
   - [x] First pass (95c4b8d): compiled, shot, compared (section 2).
   - [x] The cell body redone after the comparison.
   - [x] The dendrites: long, thick glass trunks flowing out of the soma
     (start inside it, a flared taper, up to GraphNeurons.reach), a bright
     white-blue edge the whole way, gold streaks inside near the soma.
     Tried on Linux first with a numpy port of the shaders (looks v1 to
     v10); v9 won: six even planar tubes, no forks (forks cut flat).
   - [x] The background: a dark teal-navy (the close-up's (6,20,30) to
     (41,68,89)): NeuronPalette.deep and NeuronTissue's glow hues.
   - [x] The nucleus instead of the purple lights (the owner: "remove the
     lighting of the purple center and make it an nucleus instead of
     lights"): a solid shaded ball, chromatin, envelope, nucleolus.
   - [x] The links as the cell's own dendrites prolonged (the owner's
     marked screenshot): a thick glass tube (farHalf 0.38, nearHalf 0.23)
     flowing out of the body in a trumpet three times its width, its
     outline hidden over the soma, gold only near the sender, faint beads.
     Tried first in the numpy port (scratch axon_v1.py, look a2).
   - [x] A cell's subfolders inside its nucleus, smaller: opening swells
     the nucleus from 0.435 R to 0.6 R (its chromatin thinned, nucleolus
     gone); the parts float inside it (within 0.54 R), the notes in the
     cytoplasm round it (0.64 R to 0.8 R); partShare 0.1 to 0.22.
   - [x] A link between the two big cells in the sample map, where the
     owner drew two lines: Groin hernia to Atrial fibrillation.
   - [x] App build on design/ (37815149897, green) and round B shots
     (only=testNeurons, run 37815161808), sent.
6c. [x] One surface per cell, and links as dendrites joining two cells (the
   owner, 8 Oct, 8:35 PM; section 4).
   - [x] #14, the soma and its dendrites as one closed mesh
     (GraphNeuronMembrane): the zero set of one distance field (the soma
     smoothly united, k = 0.3, with round cones along each dendrite),
     meshed by surface nets and pulled onto the surface, normals from the
     field's gradient, so the glass edge runs unbroken round the cell.
     NeuronShaders.membrane and membraneSway draw it; the suite
     "membrane" checks it closed, in one piece, on the surface, facing out.
   - [x] #15, a link as one straight dendrite from cell to cell
     (GraphLinkBridge, NeuronShaders.bridge): it flares into both cells
     the same way (the same smooth minimum, seen in the plane square to
     the view: tangent to each disc at the join, its own width past the
     flare), with no myelin, bouton, synapse or sender-only gold; as thick
     as its smaller cell allows (nearBridge 0.09, farBridge 0.12, times
     the width step); impulses run its whole length and light the second
     cell as before. Straight, because an arch would tilt the tube at the
     join. Falls back to the axon and arbor, then the plain link, if a
     shader fails on the device. The suite "bridge" checks the outline.
   - [x] Round C: the App build on design/ (37829324782) and the shots
     (preview run 37829333699, only=testNeurons), green and sent.
   - [x] #17, the soma's rim hidden across each tube's mouth: a cell that
     carries links gets its own copy of the membrane material with up to
     four mouths (rpMouth0 to 3: the direction in the cell's own frame and
     the half width h/r plus the blend), and the rim fades where a mouth
     meets it. GraphLinkMouths picks a cell's widest four; GraphSim calls
     the look's GraphLinkMouthKeeper (NeuronMouths) each frame, which
     writes only values that moved. The suite "bridge" checks the mouths
     (B12, B13). Compiled on the Mac: App build 37835162580.
   - [x] #18, a link that leaves an opened cell starts on the cell, so
     its tube joins the cell's membrane instead of crossing it to a part
     or note inside (GraphNeurons.processes: across cells each end is the
     cell holding it, or the free note itself; inside one cell the deepest
     shown bodies, as before). NeuronHierarchyTests T2 checks it: no
     process crosses a membrane, opened or not, and links inside an
     opened cell still join its notes with their own dyes.
   - [x] Round D (#17 and #18): App build 37838831104 (green) and preview
     run 37838122205 (only=testNeurons): graph-11, 20, 21, 22 show both
     right. The run was red on the freeze (section 2, step 6d).
   - [x] Send the owner round D's shots (graph-11, 20, 21, 22 and the
     OpenInTurn recording, under 30 MiB), saying plainly that the app
     sometimes freezes in the tests and that it is being chased (6d).
6d. [x] #20, the freeze: find and fix what now and then freezes the app in
   the map's UI tests (section 2, round D). It blocks the merge into
   personal (step 7).
   - [x] tools/hang_watch.sh, run by design-preview.yml for the iphone-graph
     and ipad parts, and design-preview.yml's new input `repeat` (each test
     up to that many times, stopping at its first failure). Its first form
     (2428ffd) sampled the app (`sample`, spindump) and so held it still
     (below). It now only looks: every 2 s each app thread's state and CPU
     time (threads.txt: U is stuck in the kernel, T held) and any process
     that samples or reports on others (others.txt); every 10 s the Mac's
     memory, swap, load, busiest processes and SimMetalHost's threads
     (host.txt); when each app process came and went (launches.txt); after
     the tests the simulator's log for the app (sim-log.txt), the Mac's GPU
     lines and any crash or hang reports. They go up as the artifacts
     hang-iphone-graph and hang-ipad (kept 7 days, never pushed to the
     public shots branch).
   - [x] One run of the three tests that froze, three times each (run
     37846299540, 2428ffd; shots 48787e9). Red only on the sampler: the
     iPad's testNeuronsLegend #1 (69 s) and the iPhone's #3 (98.9 s)
     "Failed to terminate", each while `sample` held the app (iPad pid
     27799: SIGTERM at 21:41:26.674, its sample ran 21:39:59 to about
     21:41:28; iPhone pid 28174: SIGTERM at 21:45:26.777, its sample ran
     21:41:36 to 21:45:27). The rest passed: on the iPad AtRest 68.5,
     32.9 and 53.3 s, FlyIn 34.0, 32.4 and 33.5 s.
   - [x] Read it. No freeze of the app's own was caught, and XCTest
     attached no diagnostics (shots-ipad holds only the pictures,
     logs/ipad.log and a recording). An app without a SIGTERM handler
     outlives SIGTERM only while it is held (T) or in an uninterruptible
     kernel wait (U), never in a deadlock of its own. Left to suspect:
     memory (a 7 GB, 3-core runner; the iPad at High quality, msaa 4, HDR,
     bloom, DOF, about 2064×2752; 576 shaders recompiled each launch on the
     iPad and 405 on the iPhone; SimMetalHost's command queues reached 60
     and 30 deep), the probes' offscreen SCNRenderers (NeuronProbe,
     GraphShaderProbe, GraphStyleProbe) and their `static let` runs
     (dispatch_once), SceneKit's lock held through shader compiles,
     NebulaBaker's waitUntilCompleted, and GraphFrameFence's per-frame
     marker buffer (makeCommandBuffer blocks with 64 in flight).
   - [x] GraphHangReporter (the design preview only, `-graphPreview`): the
     app watches its own main thread (through a run-loop observer, so the
     tests' wait for an idle app is untouched) and the map's render thread
     (each frame). When either has been still for 3 s it logs (category
     "hang") each one's state and stack, named, again every 15 s while it
     lasts (at most 12 times), with every other thread the 1st and 4th
     time; while all is well, a line every 30 s with frames drawn, main's
     longest step, memory and paging. Swift names come mangled: demangle
     them with `/opt/swift/usr/bin/swift-demangle`. Its first Mac build
     failed (App build 37856034906, 8ce4459): the iOS 26 SDK hands the
     run-loop observer's block plain CFOptionFlags, so it now takes either
     type.
   - [x] The same three tests three times each again (run 37858247053,
     5f8eb9f; shots f4023db):
     `gh workflow run design-preview.yml --ref preview/3d-overhaul -f only='testNeuronsAtRest|testNeuronsFlyIn|testNeuronsLegend' -f repeat=3`
     Then fetch the artifacts into a new empty directory:
     `gh api repos/noneed2name444/red-pen-ios/actions/runs/<run>/artifacts`
     for the ids, `gh api repos/noneed2name444/red-pen-ios/actions/artifacts/<id>/zip > hang.zip`.
     Red only on the iPad's testNeuronsAtRest #2 (73.7 s, "Failed to
     terminate", GraphPreviewUITests.swift:117). The rest passed: iPad
     AtRest 79.8; FlyIn 51.9, 38.2, 32.3; Legend 45.2, 19.7, 21.2. iPhone
     AtRest 115.2, 90.7, 33.0; FlyIn 46.2, 43.2, 13.8; Legend 31.5, 14.7,
     16.7.
   - [x] Read them: `grep 'com.cramdown.app:hang'` in sim-log.txt for the
     app's own reports (the "alive" lines and, in a freeze, the stuck
     threads' stacks); threads.txt for U or T rows; host.txt for swap and
     memory pressure at the time; others.txt for anything that sampled the
     app; launches.txt for which process ran how long. Found:
     - the app never froze: the iPad app XCTest could not end kept
       drawing (about 48 frames a second, main's longest step 3 to 4 ms)
       right up to its SIGTERM; the iPhone's only "hang" reports were two
       stalls of main at launch (3.4 s each, in the Swift runtime's type
       lookups under an accessibility query, while paging), over in
       seconds;
     - XCTest asked to end it at 23:27:27 (0.24 s into the test's tear
       down) and the request stalled; the app got SIGTERM only at
       23:28:39.85, after the test had given up (68.2 s);
     - the Mac: the simulator booted at 23:21:49, right after the build,
       and its first boot was still settling when the tests began (23:26:07):
       load 291 before the app, 773 on the iPad (23:28:53) and 847 on the
       iPhone (23:28:55), down to 183 by 23:35; free memory near 60 MB,
       5 to 8 GB squeezed into 2 to 2.6 GB of compressor, swap 700 to
       957 MB; the app's launch added 633 MB of wired memory (its GPU
       buffers at High quality). The busiest: the simulator's own services
       (FitnessIntelligenceSnapshotService, healthd, News widgets,
       IntentsExtension, chronod, WidgetRenderer, SpringBoard, each 200 to
       440 MB) and both diagnosticd at 20 to 40% CPU. XCTest's own screen
       recording (VTEncoderXPCService) was light, about 7%.
     - the watch itself added to it: `pgrep -f` and `ps -o command` read
       every process's memory, and it stalled through the whole wait
       (23:26:36 to 23:28:42 on the iPad), so threads.txt has nothing from
       then; elsewhere U shows only around launches (paging in), never T.
   - [x] The fix (no change to the app, so the pictures stay true):
     design-preview.yml boots the simulator in the background as the build
     starts, and before the tests waits, up to 10 minutes, for the Mac's
     1-minute load to drop under 40 (printing it each minute: "load ..."
     lines in the Take the pictures log); hang_watch.sh finds the app and
     the GPU host by name (`pgrep -x`, `ucomm`), never reading the other
     processes' memory.
   - [x] One confirming run of the same three tests three times each (run
     37862852271, 0435184; shots 8dc9d3f): green. iPad AtRest 56.8, 70.2,
     46.2; FlyIn 21.1, 21.3, 31.7; Legend 25.3, 14.9, 18.9. iPhone AtRest
     63.2, 60.9, 26.9; FlyIn 26.9, 17.6, 15.1; Legend 21.9, 14.0, 14.2. The
     "load" lines: the iPad's went from 135 to 39 in 4 min 43 s, the iPhone
     graph part's from 104 to 40 in 7 min 46 s, the iPhone tour part's from
     186 to 34 in 9 min 48 s (nearly the 10-minute cap), so 40 stays. If a
     test ever fails to end the app again, give the simulator's build of
     the map a lighter load (30 frames a second, 2× MSAA under
     `#if targetEnvironment(simulator)`).
8. [x] #33, the neumorphic app, was made on aahp/personal by another
   session (the owner, 8 Oct, 4:16 PM: "anotger session is already making
   the neumorphic part"). The owner's word of 9 Oct ("i give u
   permission") moves it into personal: it is on the session branch
   claude/medical-assistant-orchestration-javb9y, and personal moves up to
   it once its preview run is checked; section 5, #33 and its follow-ups.
   Done: personal reached d16846d on 9 Oct with App build, Swift tests and
   iOS preview green (section 5, #33 follow-ups, item 11).
9. [x] Port the three real fixes the branch sweep (section 5, #7) found
   only on design/prework-20261006, on design/port-prework (from 67f4714):
   - [x] The question bank's check in batches of four (from 696192f02):
     pipeline.mjs sent eight candidates per /accuracy/check, which
     server/accuracy.js refuses past BATCH = 4 (400), so every pilot
     candidate came back "not checked". The bank test now holds it to
     BATCH, with nine candidates (4, 4, 1), and a failed middle batch
     leaves the rest checked.
   - [x] The voice cache (after a0b70fb00, done differently): a line kept
     from MeloTTS used to cost one of the day's lines each time it played,
     and past TTS_DAILY_LIMIT it was refused though it costs nothing. Now
     it gives that line back, and plays after the day's lines run out.
     Aura-2 still comes first (the prework played a kept MeloTTS line
     before trying Aura-2, so a line once read by MeloTTS could never move
     up to Aura-2). server/tests/tts.test.mjs: five of the new checks fail
     on the old code. Live only after a Worker deploy, which needs the
     owner's word.
   - [x] Commute mode's answers into history (from 7b32b0640): an MCQ
     answered by voice in commute mode moved the review schedule but never
     reached Store.recordAnswer, so streaks, weak spots and the stats
     missed it. CommuteSession keeps a weak reference to the store and
     records each answer as the board does.
   - [x] Preflight, push design/port-prework, CI green (the App build
     there only compiles), then fast-forward personal and
     claude/new-session-013tes5v to it once personal's own App build on
     67f4714 (step 7) is done. Done: preflight OK; on 22f16f3, App build
     37867652715 and Server tests 37867652555 green; personal and the
     session branch fast-forwarded to this commit on 9 Oct at about 4:40
     AM, after step 7's run. Personal's own App build on it (37870387509,
     5d0edcd) green at about 5:20 AM: the UI suite said TEST SUCCEEDED,
     28 of 28 (the map's 21 among them); the accessibility step failed as
     before (two tests: no example mcq or anki set in the library, no
     Mixed quiz tile), continue-on-error. Not ported: INT-PREVIEW (the shots
     branches keep only the latest run, by design) and the rest of that
     branch (another agent's prework/medical-assistant scaffold, PARTIAL
     or BLOCKED by its own notes).
10. [x] #24, the claim gate reads which way a sentence goes, on
    design/claim-direction (from 5d0edcd). The Worker's claim gate
    (server/claims.js) caught a flipped negation, dose, frequency or
    percentage, but not a sentence turned around: a card's "Statin therapy
    is associated with a reduced risk of new-onset diabetes", written from
    a lecture's "a modestly increased risk", went through. Chat-me's
    50-claim benchmark
    (tests/test_adversarial_50_benchmark.py on verification-layer-adversarial-50
    and -commercial-accuracy-v1: 40 true claims, each with the passage it
    came from, and 10 false ones, mostly true ones turned around) showed
    it: the gate gave 0 of the 10 a hard finding. C's evidence model
    (evidence_model.py on verification-layer-commercial-accuracy-v1, at
    030ed8c) reads a direction axis and caught 8 of 10; personal's Chat-me
    verifier passes 4 of them (F02 to F05) as SUPPORTED (step 11).
    - [x] turnedAround() in claims.js, after C's direction axis but not a
      port of it: two axes (raises or lowers, higher or lower, above or
      below; high or low, common or rare, minimal), one such word on an
      axis or the sentence says no way on it ("increase the dose to reduce
      side effects"); a part or thing such a word names (the lower limb,
      the greater trochanter, the common bile duct, minimal change disease,
      "see below") is not a way; every other word stays the same, short
      names and numbers too (LDL is not HDL, men are not women), a measure
      being any measure (a higher rate, a lower risk); and what a
      comparison is against does not swap sides. A negated sentence is
      left to the negation check. The finding is hard ("direction"), and
      the sentence turned around never backs the item it contradicts.
      Left out: C's third class, "neutral" (no change, unchanged,
      noninferior, no difference), against a sentence that goes one way.
    - [x] tests/claims.test.mjs: nine sentences turned around and nine
      that are not (one-sided comparisons, swapped sides, hyphenated
      names, "Lower doses" and "Higher doses", upper and lower motor
      neuron); the nine fail on the old gate. The benchmark (run from
      scratch, not committed: it is Chat-me's): 6 of 10 false claims get
      a hard finding (F01, F02, F04, F05, F06, F09), 0 of 40 true ones.
      Out of its reach: F03 (its passage says no way), F07 and F08
      ("unfounded": what the evidence is, not which way), F10
      ("coadministered" against "coadministration": 3 of 7 words). The
      ordinary batch takes no longer (about 2.4 ms warm).
    - [x] Preflight, push, CI green, then personal and the session branch.
      Done: preflight OK; Server tests 37871595207 green on aff3e44;
      personal and claude/new-session-013tes5v fast-forwarded to this
      commit on 9 Oct at about 4:55 AM. Server and plan only, so it
      started no App build and left personal's running one (step 9's
      port, 37870387509) alone.
    - [x] The app's own words for it, with the next batch of ios/ work (it
      starts a Mac run): AccuracyAssessment.holdReason("direction"), "Says
      the other way from its own lecture.", and "direction" in claimHolds'
      doc (AccuracyLedger.swift). Done with step 13's push on
      design/map-lighter; the accuracy suite checks the words.
    - Live only after a Worker deploy, which needs the owner's word.
11. [x] Chat-me (the owner attached it to this session with push on 9 Oct
    at about 7:00 AM, after an earlier refusal): port the 50-claim benchmark
    into personal's evals, so the verifier is held to it, and give
    personal's verifier C's direction axis, so F02 to F05 stop passing as
    SUPPORTED; and correct the verifier README's `app.main:app` to
    `api.main:app`. C itself can't be merged as it stands (section 5, #7).
    Done in Chat-me d17635d (personal, 9 Oct, about 7:20 AM; its Python CI
    green):
    - evals/suites/adversarial_50.py runs the 50 claims through the whole
      pipeline, each with its own passage as two sources from two families;
      tests/unit/test_adversarial_50_benchmark.py holds it: no false claim
      supported, and at least the 15 true ones it supports today.
    - agents/specialists/verification_agent/direction.py, read per atom in
      `_atomic_alignment`: the change axis (increases, lower) and the amount
      axis (high, rare), as in the Worker's turnedAround; part names
      (lower limb, common bile duct, low-dose) and cut-offs ("below 30"
      against "< 30") say no way, and a swapped comparison reads the same
      way. A wrong-way reading abstains (UNKNOWN), never contradicts (22f
      fail-safe brief; ACCEPTANCE_GATES.md), since curriculum and question
      validation take an independent CONTRADICTS outright.
    - F02 also needed the multilingual normaliser to swap whole words:
      Spanish "reduce" turned English "reduced" into "reducesd".
    - Result: 10 of 10 false claims no longer supported (F02 to F05 were
      SUPPORTED); 15 of 40 true ones kept, the same 15; no other verdict
      moved; 184 tests pass.
    - The README's quick start runs from the repository root
      (`api.main:app`), and its commercial-use note points at the NOTICE
      beside it (docs/COMMERCIAL_USE.md never existed).
12. [x] #27, the 3D map's audit findings left from before M3, checked
    against the code after it (Chat-me personal:
    docs/architecture/audit/stethoscore-verified-findings.md, rows 107 to
    115; 108, the aliased wiki link, was fixed before):
    - 107, real in part: the map's signature (Graph3DView) was worked out
      on every redraw of the screen around it, and counted every note's
      words each time. The editor saves half a second after typing
      pauses; a full rebuild came only when a name, folder, link or size
      step changed, as the audit found. Step 13.
    - 109, real: a still map drew at the screen's full rate, and went on
      under the sheets over it. Step 13.
    - 110, real: every rebuild made SceneKit text for every body's name
      on the main thread, though only the hovered, pressed or chosen
      one's ever shows. Step 13.
    - 111, real but small: GraphSim holds its lock while it writes to the
      nodes. Left until a frame trace shows it costs a frame.
    - 112, real: a shader probe that fails once (with the app in the
      background, say) turns the shaders off until the app is quit.
      Step 13.
    - 113, fixed already (41e90a5: the map refits when its size changes).
    - 114, real: a layout the map no longer wanted ran to the end. Step 13.
    - 115, not a fault: a new feature (a card set's source note), left for
      the roadmap.
13. [x] #28, the 3D map lighter, on design/map-lighter (from 84fcf66; the
    owner: the map is "wasting lots pf resources"):
    - [x] 109: the frame rate follows what the map is doing (GraphPace): a
      lively map draws at its full rate while touched and for 3 s after,
      then 60, and 30 after 20 s untouched; a still one at 60 at most while
      touched and for 3 s after, then 20; 20 under a sheet (the map's own,
      and the Ideas screen's over it: Graph3DView's `covered`, which the
      Playgrounds stand-in, tools/playgrounds_stubs/graph3d.swift, takes
      too). Suite graphics, G7a to G7u.
    - [x] 114: a newer change cancels the layout it supersedes (GraphWork,
      the loop's check). Suite forcelayout (new).
    - [x] 107: the notes' part of the signature as one hash, a note's words
      counted again only when its text changes (GraphShapeKey). Suite
      shapekey (new).
    - [x] 110: names made the first time they show (GraphLabelNode, an
      empty holder that GraphSim, in GraphMotion, fills when its name
      first goes up).
    - [x] 112: a shader check's answer is kept only when it can be
      trusted: every shader passed, or the app was in front, in one visit,
      from its start to its end (GraphProbeMemo; suite probememo, 18
      checks; 12 planted bugs, all caught). The main thread builds with the
      answer it has and never waits behind a check; the map checks and
      builds again when the app comes back with an answer not kept, or
      when a build ends in front with one (Graph3DView.recheckShaders). A
      check still running is not "unsure", so the app's arrival at launch,
      mid-check, does not build the map twice.
    - [x] Preflight, push, App build green, then personal and the session
      branch. Done: preflight OK (76 of 76 Swift suites, every server
      test, the four Playgrounds packages); App build 37878253817 and
      Swift tests 37878253831 green on c9c7d7f; personal and
      claude/new-session-013tes5v fast-forwarded on 9 Oct at about
      6:35 AM. That push runs personal's own App build (the whole UI
      suite).
    - Left: 111 (section 3, step 12). NoteStore.allEdges(), which the
      signature asks for on every redraw, is already kept until a note
      changes (its edgeCache), so it needs nothing.
14. [x] #29, one preview run for step 13: preview/3d-overhaul
    fast-forwarded to personal's tip. Check 45-1 and 45-2 (names over
    bright bodies: names are now made the first time they show), that the
    shaders are on, and a cell's opening and closing; send the owner the
    name shots. Done: run 37879552679 on 66791a5 green (45 tests passed,
    none failed; shots on shots/3d-overhaul at 04b044e). The names on 45-1
    and 45-2 read on iPhone and iPad (the iPad's "Heart failure" pill is a
    little lower in contrast, still legible); the shaders are on (the sun's
    corona, the gas giant's bands, the neurons' glass and glow); cells are
    closed at rest and open in turn (Examples, then Inguinal inside it).
    The four name shots went to the owner at about 7:25 AM. personal's own
    App build on the map lighter (37879541559) is green too.
15. [ ] #30, the owner's "give repetitive tasks to chatgpt through the
    loop": docs/chatgpt-tasks.md lists four tasks (two wrong labels, rows
    40 and 34; a re-check of 31 audit rows; the on-device recogniser's
    lupus list, row 74; then fixes from the re-check, one area at a time),
    each clear of the files personal changed and of the neumorphic work.
    - [x] Pick rows still open on aahp/personal (d7da19a); most rows the
      audit lists as open turned out fixed (the doc names them).
    - [x] Queue them, one at a time; this session sends them ("u send the
      packets not me", 9 Oct, about 6:55 AM). The owner attached the loop's
      repository to this session with push at about 7:00 AM. Task 1 (the
      two labels) went in as the loop's turn 55 at 7:02 AM and was approved
      at turn 57 (7:23 AM; aahp/personal 7358ef8): the account header's Pro
      chip shows a real subscription, the personal build hides "Restore
      purchases", and the Mixed tile reads "20 across all your sets". The
      loop's note for the owner: no preview shot shows the Mixed tile or
      the Account page; an Account screen in the preview would show rows
      34 and 40. Task 2 (the re-check, a report only) went in as turn 58
      at 7:26 AM and was approved at turn 60 (7:31 AM): of its 31 rows, 26
      are fixed, 1, 17 and 91 are open, and 4 and 18 partly
      (docs/chatgpt-tasks.md, task 4, has what is left). The packets for
      tasks 1 to 3 are in the session's scratchpad and went to the owner,
      kept out of this repository (the loop's format is private); a new
      session rebuilds them from docs/chatgpt-tasks.md in the format of the
      loop's last task commit.
    - The loop is shared: another session queued its own task at turn 61
      (7:33 AM), and it was still in review at turn 64 (8:02 AM). Never
      overwrite or start another session's task. Task 3 goes in once that
      one is approved, under the next free task number, with the turn
      after the approval, the approving commit as its base and
      aahp/personal's tip as its target base; then run the loop's worker.
      The same for each task after it.
    - Task 3 (the recogniser's words) went in as turn 66 at 8:19 AM, its
      result came back at 8:21 AM, and it was approved at turn 67 (8:43 AM;
      aahp/personal 4ef98ff; Server tests, Swift tests and the iOS preview
      green, 36 shots, none changed beyond capture noise). The loop's note
      for the owner: on book-light, the Back label wraps onto two lines,
      as it did before this change.
    - Task 4's first area (Spotlight's failed index or delete calls, row
      4) went in as turn 68 at 8:49 AM. The loop's reviewer hit its rate
      limit; the task was run again and approved at turn 69 (10:20 AM;
      aahp/personal cece1a4). The launch-gaps session fixed row 4 too
      (design/launch-gaps b0ebd11, in AppIntents.swift, more fully; its
      plan's step 17). So when aahp/personal is merged into personal (the
      design session's merge, which the owner approved), launch-gaps'
      AppIntents.swift stays; take from this task only
      `SpotlightPlan.send` (Shared/Platform/AppLink.swift) and its
      PlatformTests, if they are wired in, never its AppIntents.swift hunk
      over b0ebd11. This session does not bring it over itself.
    - Row 91 is not queued: it no longer applies (launch-gaps' finding:
      the job spec has carried no check since 1 Oct, and a question counts
      as checked only on two or more blind votes from three model families
      with a source proof). So none of this session's tasks is in the loop
      now; its next task is the design session's. New repetitive tasks go
      in the same way.
    - [x] Review each result when it comes back, then bring it into
      personal. Not by merging aahp/personal: it also carries other
      sessions' loop tasks (the neumorphic restyling and frame clearance,
      in Theme.swift, Shared/Ward/* and files personal changed since, such
      as GraphLegend, NoteEditorView and CommuteModeView), which are
      theirs to bring in. So each approved task of this session's comes
      over on its own as one commit with a plain-English message: tasks 1
      and 3 on 9 Oct at about 8:55 AM (from 7358ef8 and 4ef98ff; only
      their own lines, none of the other sessions' edits to the same
      files), as 8b529c4 and 2d35c18 on design/map-lighter (App build
      37891118222, Server tests 37891118204 and Swift tests 37891118199,
      green); they join personal with step 18.
16. [x] #32, Chat-me's verifier.yml swift-test job (macOS,
    clients/ios/MedicalVerifierCore) has been red since at least d504978
    (1 Oct), with the same four failures on 28bdcf3 (7 Oct) and d17635d,
    so they are older than step 11: AdvancedClaimReasoningTests
    testTemporalScopeMustBePreserved; CrossPlatformConformanceTests
    testSharedConformanceVectors (weight_based_arithmetic gives
    SOURCE_UNSUPPORTED where the shared vectors say VALIDATED);
    MedicalVerifierCoreTests testDailyDoseEquivalenceIsSupported
    (sourceUncertain, not validated) and
    testWeightBasedArithmeticIsEquivalentOnlyWithExplicitWeight
    (sourceUnsupported, not validated). Reproduce them on Linux with
    /opt/swift if the package is Foundation-only, fix, push to Chat-me's
    personal. Done in Chat-me 4fe8af6 (9 Oct, about 7:45 AM; Medical
    Verifier CI 37885203716 green, the first green run since at least
    d504978). The cross-platform conformance doc holds a release while
    Python and iOS disagree, and the Task 4 audit puts MedicalVerifierCore
    in the app (recommendation d). Three causes:
    - the question check's dose pattern had lost its backslashes, so
      "500 mg" never matched and a dose answer read as not answering the
      question (Python had its own form of it: it looked for the unit
      among words of four letters or more, so "mg" was never seen);
    - Swift lacked Python's rule that a dose written another way with the
      same daily total ("500 mg twice daily" for "1000 mg daily") is the
      same dose;
    - Swift's relation anchors had no past tense ("increased",
      "reduced"), so a time marker before the verb was missed.
    The package's Linux run (CryptoKit shimmed) passes all 44 Swift tests;
    185 Python tests pass.
17. [x] #33, found in step 16: that same-total rule skipped every other
    check, so "Warfarin 1000 mg is given daily" was validated against
    "Aspirin 500 mg is given twice daily", in Python and in Swift, and an
    answer that added "with food" (or, on Swift, "for 7 days") passed too.
    - [x] Chat-me a4152d5 (9 Oct, about 7:55 AM; Medical Verifier CI
      37885973407 green): the rule now holds only when every other word of
      four letters or more in the claim is in the evidence too; words that
      only say how much, how often or how a dose is given (dose, daily,
      twice, every, hours, given, take and the like) may still change.
      Python's verify and semantic guard and Swift's SemanticGuard share
      the list, and three shared vectors pin it (corpus 1.4): the same drug
      stays VALIDATED; another drug, or an added course, is
      SOURCE_UNSUPPORTED. The five honest rewordings (twice daily, a
      concentration, weight-based, every 8 hours, "should be given") stay
      VALIDATED, and the 50-claim benchmark is unchanged. 191 Python tests
      and 47 Swift tests pass. Known limit: a drug the evidence names, but
      not as the one being dosed, still counts as kept.
    - [x] The Worker (server/claims.js, ported from Chat-me 2f4fd4e, step
      9) had the same rule, and its claim gate skips an item that any near
      lecture sentence supports. So a lecture with "Amoxicillin 500 mg
      three times daily" and "Ibuprofen 500 mg twice daily" let a card's
      "Amoxicillin 1000 mg daily" through: the ibuprofen sentence has the
      same daily total. doseRewordingKeepsTerms is a port of a4152d5's rule
      with its word list, in verify and semanticWarnings. The audit makes
      the shared vectors the Worker's regression corpus (Task 4 audit,
      recommendation e), so tests/claims.test.mjs keeps them at 2f4fd4e and
      lists the one vector this changes on purpose (10 mL of a 5 mg/mL
      solution twice daily against "The daily dose is 100 mg.": "solution"
      is not in the evidence, so the verifier now abstains), with the later
      Python's answers. It also holds four of a4152d5's cases (the same
      drug, another drug, a condition added, a course added) with that
      Python's answers, and two gate cases where another drug's sentence
      with the same daily total used to hide the dose and frequency
      findings. The new checks fail on the old gate; 88 pass on the new
      one. The ordinary batch takes no longer (about 2.5 ms warm).
    - [x] Preflight, push design/map-lighter, Server tests green, then
      personal and the session branch (server and plan only: no App
      build). Live only after a Worker deploy, which needs the owner's
      word. Done: preflight OK; Server tests 37887435889 green on
      a06955a; personal and claude/new-session-013tes5v fast-forwarded to
      it on 9 Oct at about 8:15 AM.
18. [x] #34, a swapped drug name passes: Chat-me's verify and the Worker's
    say SUPPORTS for "Amoxicillin treats otitis media." against
    "Ibuprofen treats otitis media.", for "Amoxicillin is used for otitis
    media." against "Ibuprofen is used for otitis media.", and for
    "Amoxicillin 500 mg twice daily for otitis media." against "Ibuprofen
    500 mg twice daily for otitis media.". Where no relation is
    recognised, the atomic subject check never runs ("Warfarin increases
    bleeding risk." against "Aspirin …" is rightly UNKNOWN,
    atomic_subject_mismatch). In the gate it is the same hole as step 17:
    a near sentence about another drug supports the item and hides what
    its own drug's sentence would find. Fix it in Chat-me first (Python,
    the Swift twin and a shared vector; abstain, never contradict, per the
    22f fail-safe brief), then port it to the Worker like step 17.
    - [x] Chat-me 746a7d7 (9 Oct, about 10:15 AM; Medical Verifier CI
      37897988851 green): once every other check has passed, the verifier
      lines the claim up against its evidence word by word, and if all
      that differs is a run of up to two content words on each side,
      neither another form of the same word nor a known alias, it abstains
      (Python UNKNOWN with atomic_term_substituted; Swift
      SOURCE_UNSUPPORTED). Shared vectors 1.5 pin a swapped drug, a
      swapped outcome and a rewording that must still pass. 199 Python and
      52 Swift tests pass; the 50-claim benchmark is unchanged.
    - [x] The Worker: termSubstituted (server/claims.js) is a port of it,
      in verify just before SUPPORTS. The one shared vector it changes on
      purpose is in DEPARTURES with 746a7d7's answer: "Lithium is
      dangerous in renal failure." against "… harmful …" now abstains (a
      true synonym, which the fail-safe brief accepts). The test adds 15
      pairs with 746a7d7's answers: 7 abstain (another drug, another
      outcome, induces for inhibits, cardiovascular for all-cause
      mortality, whose warfarin was stopped) and 8 still pass (haemorrhage
      and hemorrhage, Crohn's and Crohn, paracetamol and acetaminophen,
      "and requires" for "requiring", an added "in adults", two-sentence
      evidence, an extra clause, the same sentence). And 6 gate cases: a
      lecture sentence about another drug no longer hides an item's dose,
      frequency or negation finding; a card that only swaps the drug is a
      soft finding (atomic_term_substituted, beside the verdict, changing
      nothing); two clean items stay clean. The new checks fail on the
      old gate; 109 pass on the new one. On the probe pairs and the shared
      vectors the port gives 746a7d7's answers but for the two step 19
      re-pins. Timing is within the machine's noise (an ordinary batch
      about 2.6 ms warm before and after; the check is about 0.13 ms of
      it, and the worst batch never reaches it).
    - [x] Preflight, push design/map-lighter, Server tests green, then
      personal and the session branch (with step 15's tasks 1 and 3).
      Live only after a Worker deploy, which needs the owner's word.
      Done: preflight OK; Server tests 37900489984 green on 695ca2f;
      personal and claude/new-session-013tes5v moved to it on 9 Oct at
      about 10:50 AM.
19. [x] Re-pin the Worker's port to Chat-me personal. Measured on 9 Oct:
    besides step 17's vectors, the port still has two behaviours Chat-me
    dropped in d17635d (step 11). Its multilingual replace is not
    whole-word, so Spanish "reduce" turns English "reduces" into
    "reducess" inside its double-negation facts, and it has no direction
    axis, so "Ibuprofen reduces bleeding risk with warfarin." against
    "… increases …" abstains as atomic_object_mismatch, where Chat-me now
    says atomic_relation_mismatch. And "Metoprolol reduces heart rate."
    against "… lowers …" abstains as atomic_object_mismatch, where Chat-me
    746a7d7 says atomic_term_substituted (both abstain): the replace makes
    the claim "reducess heart rate", whose object reads "s heart"; the
    whole-word replace brings it in line. Port both, then regenerate
    tests/claim-vectors.json from Chat-me personal: bench/claim-vectors.py
    needs the module paths d504978 moved (agents/specialists/
    verification_agent/ for app/verification/), and the test's pinned
    commit and counts, the bench's docstring and claims.js's header move
    with it. DEPARTURES then empties.
    - [x] Done on design/map-lighter: Chat-me 746a7d7's whole-word
      multilingual replace and its direction.py are ported (directions(),
      and directionEntailed() at the end of atomPairCheck, so a claim
      whose way differs from its evidence abstains as UNKNOWN,
      atomic_direction_mismatch or atomic_direction_not_entailed). In the
      gate these are soft findings, and a sentence the gate already finds
      turned around is not reported a second time. tests/claim-vectors.json
      is made from 746a7d7 (125 pairs, the 41 shared vectors v1.5, 15
      which-way pairs); DEPARTURES is empty; 122 checks pass. The port
      gives 746a7d7's answers on the 43 probe pairs, the 103 vector pairs
      and Chat-me's 50-case benchmark, where verify alone now passes 19 of
      40 true claims and none of the 10 false ones (before: 3 false
      claims passed, the SGLT2 and statin ones that only reverse the
      way). Timing is within the machine's noise. One quirk shared with
      Python: a comparison's side under four letters ("than in men") is
      not read, so "Gout is less common in women than in men." against
      "... more common in men than in women." abstains as a direction
      mismatch (soft); fix it in Chat-me first, then port.
    - [x] Preflight, push design/map-lighter, Server tests green, then
      merge into personal (merge origin/personal first, keep both sides'
      lines here) and the session branch: personal and the session branch
      at 809ddac, Server tests 37906094562 green. Live only after a Worker
      deploy, which needs the owner's word.
20. [x] #35, the owner's "look for upgrades - unfinished work - half-backed
    features in the stethoscore app for u to make" (9 Oct, about 7:30 AM):
    the launch checklist's open gaps (docs/launch/launch-checklist.md
    section 1.3) and the audit's rows still open, built on
    design/launch-gaps. Clear of step 15's loop tasks (rows 34, 40, 74 and
    the re-check), steps 16 to 19 (another session's), the neumorphic work
    and the map. Order: what Linux and node can check first; the screens
    last, in one preview run.
    - [x] GAP 2: no "Sign in with Google" door in a build without a Google
      client id (AuthRules.googleClientID, GoogleSignIn.isConfigured; the
      cloud blocker then names only Apple). Checked by the account suite
      (macOS CI); its screenshot goes with GAP 1's.
    - [x] GAP 1: after an Apple-linked account is deleted, the sign-in
      screen gives the steps from Apple's support article 102571 (Settings
      > your name > Sign in with Apple > Stethoscore > Delete), in English
      and Arabic (AuthProvider.listedInSettingsAfterDeletion,
      AccountStore.appleStepsDue). Checked by the gates suite; its
      screenshot goes in the preview run with GAP 2's.
    - [x] GAP 3: the server already cleared a deleted account's
      generation jobs (worker.js forgetEverything calls jobs.js /wipe) and
      pruned pair_attempts nightly. What was left was the privacy policy,
      which now says tries are counted against the IP address and kept
      for at most three days (limits.js ATTEMPTS_KEEP_HOURS, checked by
      legal.test.mjs). The policy goes live with the next Worker deploy,
      on the owner's word.
    - [x] Row 4: Spotlight failures are no longer swallowed
      (Shared/AppIntents.swift): a refused batch or removal leaves nothing
      confirmed and is sent again at the next library change or launch; a
      refused clear keeps what Spotlight holds counted, so the next update
      with the toggle off asks again; both are recorded as failure reports
      (app area). Compiled by the mac App build.
    - [x] Row 18: the schedule (Persistence/ReviewStore.swift) is written
      a second after the last rating, encoded off the main thread, and
      flushed when the app leaves the foreground. A schedule that could not
      be read at launch (a prewarm before the first unlock) is never
      written over; it is read again once the app is in front and merged
      with anything taken in meanwhile. Sync waits for the schedule as well
      as the library before any bookmark (SyncEngine.savedHere), and skips
      encoding and hashing a deck whose records the server already holds
      (SyncEngine.packedSchedules; the payload's bytes unchanged, checked
      on Linux against the old packing). The library's write failure now
      reaches the failure reports under a key (library.write_failed) rather
      than "unknown". Compiled by the mac App build.
    - [x] Row 91 no longer applies: there are no cloud generation verdicts
      left to seed the accuracy ledger from. Since the verification layer
      (1 Oct) the app's job spec carries no check (Shared/LLM/CloudJobs.swift,
      Spec); the server runs the checker only for a job that asks for one
      (server/jobs.js), which only builds from before then do, and nothing
      but the citations reads those replies. One checker's reply could not
      count in the ledger anyway: it saw the key, and a question counts as
      checked only on two or more blind votes, from three model families,
      with a source proof (AccuracyLedger.isChecked).
    - [x] Row 1: the library is read off the main thread at launch
      (Store(inBackground:), Persistence/Store.swift). Nothing is written
      before it is in: a flush asked for meanwhile waits for it, and a set or
      folder added meanwhile is kept on top of what was read. A library that
      could not be read (a prewarm before the first unlock) is never written
      over; it is read again once the app is in front. The launch splash
      stays up until the library is read, 2 s at most, then goes (no fade) onto a
      screen saying it is opening (LibraryLoadingView, preview screen
      library-loading); no screen shows the library before it is in, and
      the examples, sync, a notification's answer, the second iPad window
      and Siri's queries wait for it (Siri reads the saved copy meanwhile).
      Checked by the storeload suite (macOS CI); its screenshot goes in the
      preview run with GAP 1's and GAP 2's.
    - [x] Row 17: the library file holds its pictures as blob references
      ("blob:<sha256>"), each picture a file in the picture cache
      (Application Support/RedPenBlobs; a test's or preview's library uses
      a "<stem>-pictures" folder beside it), so a rename or a rating no
      longer rewrites megabytes of base64. In memory a set still holds
      base64 (about 87 call sites read `.images`): Shared/LibraryPictures.swift
      packs as the file is written (on the write queue, the blob confirmed on
      disk before its reference is written; a picture whose blob cannot be
      written stays inline; a picture in two sets is one file) and fills in
      as it is read (a missing blob stays a reference, for sync to fetch).
      The migration: a file with any decodable inline picture is written
      again at launch. The picture folder is now in the phone's backup
      (BlobCache and LibraryPictures set isExcludedFromBackup false), since
      it is the only copy on the device. The sweep moved from SyncEngine (a
      main-actor sweep raced the write queue) into the Store, right after a
      library write lands, at most once a day, only with the library read
      whole; it keeps what the file names, what unread sets and the
      library's recovery copies mention, and anything from the last day.
      DeckExport fills a set's pictures before either export (Siri's
      savedLibrary now returns references). Recovery copies now hold
      references too, so their pictures stay on the device, not in the
      copy. A downgrade is acceptable: references survive as strings and
      sync restores them. BlobRefs and SyncMerge hash with a plain-Swift
      SHA-256 where CryptoKit is missing (FIPS 180 vectors), so the new
      pictures suite and the sync suite run on Linux; storeload (macOS)
      checks the migration, the rename, the failed blob write, the missing
      blob, the data: prefix, the shared picture and the sweep rules.
    - [x] The screenshots: one ios-preview.yml run (37910253540, green, on
      e45ebc4) with the new `screens` input: signin (GAP 2, no Google door),
      account-deleted (GAP 1, Apple's steps) and library-loading (Row 1),
      in light; signin in dark too. The dark account-deleted and
      library-loading shots caught the simulator mid-launch (no crash).
    - [x] No fade at launch either (the owner's "i don't want fading in the
      app", #33; the design session left LaunchSplash to this step): the
      splash is lifted at once after its 0.3 s hold, or as soon as a big
      library is read (2 s at most), with `.transition(.identity)` so no
      animation around it can fade it. Compiled by the mac App build; a
      still screenshot cannot show a transition.
21. [x] Taken by the session that did step 19 (9 Oct, 11:40 AM): the
    "men" quirk from step 19. A comparison's side shorter than four letters
    is not read, so "Gout is less common in women than in men." against
    "... more common in men than in women." abstains as a direction
    mismatch. Fixed first in Chat-me's direction.py (three-letter words
    count as a side unless they are function words like "the"), then
    ported to server/claims.js. Touches Chat-me's direction.py and its
    test, and here server/claims.js, its tests and claim-vectors.json:
    nothing of step 20's. No audit rows or loop tasks are taken; audit
    item 111 (step 12) stays left until a frame trace shows it costs a
    frame.
    - [x] Chat-me ff476bd on personal (its CI 37906556942 green; Python
      200 passed): three-letter words count as a side, except function
      words, so a shared "the" no longer makes two different comparisons
      read as one swapped. The Swift twin has no direction check.
    - [x] Ported on design/map-lighter, 4a68424 (Server tests 37907873352
      green): sideWords() in server/claims.js; the vectors made again
      from ff476bd with three new pairs (128 pairs); the old port fails
      four of their checks, the new one passes all 122. The 50-claim
      benchmark through verify gives Python's answer on every case (19
      of 40 true claims supported, none of the 10 false). Before, "Risk
      is higher in women than in the elderly." was supported by "Risk is
      lower in the young than in women."; now it abstains. Merged into
      personal as a2a144f (Server tests 37908408628 green); live only
      after a Worker deploy, on the owner's word.
22. [x] Taken by the session that did steps 19 and 21 (9 Oct, 12:02 PM): a
    swapped term under four letters still passes. Chat-me ff476bd and the
    Worker both answer SUPPORTS for "Statins lower LDL cholesterol."
    against "Statins lower HDL cholesterol.", "Tenofovir treats HIV
    infection." against "... HBV infection." and "Aspirin is used after
    MI." against "... after PE.": the swapped-term rule (746a7d7's known
    limit) and the overlap checks read only words of four letters or
    more. Fix it in Chat-me first (Python, and the Swift twin in
    MedicalVerifierCore, with a shared conformance vector, as 746a7d7
    did), keeping the 50-claim benchmark's answers; then port it to
    server/claims.js and make the vectors again. Touches Chat-me's
    verification_agent and MedicalVerifierCore, and here server/ only:
    nothing of step 20's.
    - [x] Chat-me 3df53cd (its CI 37909547536 green; Python 202 passed,
      Swift 54 on Linux, conformance 1.6): a word of three letters or
      fewer is a term unless it is a joining word or a short way of
      writing a dose; one route's two names (PO, orally), a short name
      and the two words it stands for (AF, atrial fibrillation) and a
      clotting factor and its activated form (Xa, activated factor X)
      are not swaps. The 50-claim benchmark is unchanged.
    - [x] Ported on design/map-lighter, e372ec0 (Server tests 37913421490
      green): 137 vector pairs, no earlier pair's answer changed, the old
      port fails six checks; the benchmark gives Python's answer on every
      case.
    - [x] Merged into personal with steps 23 and 24 (9 Oct, about 3:45
      PM), after the App build on 382a950 (37913421797) came back green.
      Live only after a Worker deploy, on the owner's word.
23. [x] Found by step 22's preflight: the forcelayout suite's F4f ("a
    rebuild cancelled before its job starts cancels it too") failed under
    load, twice in three runs. A real race in GraphWork.offMain
    (Features/Notes/ForceLayout3D.swift, step 13's audit row 114): the
    detached job could start and look before the cancel handler reached
    it; a stress run missed the cancel 187 times in 20,000. Fixed on
    design/map-lighter, 382a950: a rebuild already cancelled starts its
    job cancelled (none missed in 20,000; preflight 76 of 76 suites).
    Its App build (37913421797) and Server tests (37913421490) green;
    merged into personal with steps 22 and 24.
24. [x] Taken by the same session (9 Oct, 12:49 PM): a joining word next to a
    swapped route still hides it, so "Adrenaline 0.5 mg IV for
    anaphylaxis in adults." is backed by "Adrenaline 0.5 mg IM is given
    for anaphylaxis in adults." in Chat-me and in the Worker's gate (no
    finding at all). Dropping joining words from every swap costs four
    true claims of the 50-claim benchmark, so only routes: a claim and
    evidence that name different routes, and no route in common, are a
    swap whatever words stand around them. Chat-me first (Python, Swift,
    conformance 1.7), then server/claims.js.
    - [x] Chat-me cda5d2c (its CI 37913865434 green; Python 203 passed,
      Swift 55 on Linux, conformance 1.7): a claim and its evidence that
      each name a route, and no route in common, are a swap (Python
      UNKNOWN with atomic_term_substituted, Swift SOURCE_UNSUPPORTED).
      The route names also cover intrathecal, sublingual, rectal,
      topical, inhaled, intranasal and intradermal, each with its adverb.
      The 50-claim benchmark is unchanged.
    - [x] Ported on design/map-lighter, 252bbe3 (Server tests 37928627326
      green): 139 vector pairs; only the adrenaline pair's answer moves,
      in Python and in the port alike; the old port fails two of the new
      checks; the benchmark gives Python's answer on every case. Merged
      into personal with steps 22 and 23; live only after a Worker
      deploy, on the owner's word. Known limit, as in Chat-me: a claim
      naming two routes ("IV or IM") against evidence naming one of them
      is not a swap.
25. [x] Taken by the same session (9 Oct, 3:30 PM): no fading in the map
    (the owner's "i don't want fading in the app", #33). The design
    session ended the fades across about 40 screens (its 451713b, on
    claude/medical-assistant-orchestration-javb9y) and relayed that
    Graph3DView.swift is this line of work's; step 20 took LaunchSplash's
    out (ef6b17d). Graph3DView still fades four overlays: the flown
    region's name pill and a body's options menu (.opacity), the Link
    length bar and the peek card (.move(edge: .bottom) with .opacity).
    As in the rest of the app, the pill and the menu will simply appear
    (.identity), and the bar and the card slide without fading. It
    changes how the map looks, so it goes in one Mac run on
    design/map-lighter, whose App build is its compile check. The 3D
    scene's own effects (the black hole's last glow in GraphDeathScene)
    are not interface fades and stay.
    Done in design/map-lighter babed74 (App build 37933396423 green; the
    four transitions only, and the map's animations are already nil under
    Reduce Motion). Merged on top of personal be11a56 on 14 Oct on the
    session branch claude/repo-branch-status-check-4k6js8; the merged
    Graph3DView.swift is byte-for-byte the one that built. personal
    fast-forwards to it on the owner's word.
26. [x] Taken by the same session (9 Oct, 3:30 PM): the server tests'
    CPU budget checks read a wall clock, so a busy machine failed them:
    proof.test.mjs's cold start (one fresh process, 19 to 48 ms alone
    against 50) failed preflight here and for step 20's session, and with
    four cores busy even the best of three reached 57.6 ms;
    claims.test.mjs's warm median reached 8.5 ms against 8. Both now read
    process.cpuUsage() (the per-thread reading is too coarse here, in
    steps of about 4 ms), and the proof test takes the least of three
    fresh runs, as a89349d did for the claim test. With four cores busy
    the readings barely move; a real slowdown (8 ms more in each prove())
    still fails five of the six proof budget checks. design/map-lighter
    9cc61b1 (Server tests 37931566404 green), merged into personal with
    steps 22 to 24.

## 4. M3: the Neurons rebuild

### What the owner asked (verbatim, newest first)

> also the dendrites and the cell surface should be one entity not multiple stitched things
> don't use axons as connections use dendrites and extend them
> make the tube connected both ways so the 2 cell surfaces connected become continuous

(8 Oct, 8:35 PM.) Done in step 6c: GraphNeuronMembrane (#14) and
GraphLinkBridge (#15).

> these should be the connections and the encircled purple lights should turn to a nucleus instead of lights and the nucleus should have the subfolders when the folder opens. the oval encirclement should be removed and replaced by the prolonged dendrites of the cell folder.

With a screenshot of the app (24c0ebc's look) marked up: a thick tube
drawn flowing out of a cell as the connection, the purple lights circled,
an oval round a cell crossed out.

> i mean black
> axons and connections should be part of the gooey cell body just like the image. also subfolders should be smaller parts
> let's remove neurons too it's wasting lots pf resources
> don't remove the neurons yet tell i tell u
> remove the lighting of the purple center and make it an nucleus instead of lights.

Neurons stays until the owner says otherwise; one preview run per round.

> it's completely different from what i want from u. i only want what is marked in white

With a picture of their design board, the big labelled neuron close-up at
the top right circled in black (the owner: "i mean black"; "Neuron cell
body / Dendrites / Axon / Synapse"). Only that close-up is the target now; not the phone screens'
ringed orbs and threads.

> continue also animate the progressive openings and remove circuits entirely

The Circuit theme is gone (d4cff03). The animated openings are step 4 (F, G).

> also make the neuron hierarchy: cells the main folder - subfolders are cell parts - smaller parts are are smaller folders - notes are the smallest things in cells etc.also remove all circuits
> u can start building the cells from scratch using my image as arefrence
> also make links seamless parts of the cells that come out of it rather than separate parts.
> i didn't say around it i meant inside it and they only load when u open the cell folder etc

> the 3d space parts look separated and the glow is separate / also bare in mind that curcuits need an overhaul + neurons don't look even 1% close to what i showed u in images nor the hierarchy

The Space part is done (M1).

### The reference image

The owner's Neurons reference can't be kept in either repo, since both are
public. It shows:
- a big purple-magenta soma with a bright white-violet nucleus;
- golden-amber branching dendrites, thick at the base and tapering;
- one thick, beaded amber axon (about a fifth of the soma's diameter at its
  base, tapering) that leaves the soma and ends in a synapse on a cyan cell;
- phone screenshots of glowing spheres with rings, joined by fine glowing
  lines, on deep blue.

If the owner attaches it again, look at it before judging the screenshots.

The circled close-up (8 Oct, 6 PM), the only target now:
- the soma a glass sphere; inside it a deep-violet nucleus with a bright
  violet-white star at its middle, radial spokes and violet sparkles;
- golden-orange filament light hugging the nucleus, unevenly bright, with
  golden sparkles; then the clear glass envelope, its edge white-blue;
- glass dendrites with golden light inside near their bases;
- the axon a beaded glass tube with golden-white light inside, ending in a
  golden bouton against the next cell's blue glass bulb, golden sparks
  round the synapse;
- behind: dark navy, far blurred blue neuron networks, gold and blue bokeh.

### The hierarchy

- A cell is a main folder. A part is a folder inside it, and smaller parts
  are smaller folders. A cell's parts float inside its nucleus, which
  swells to hold them when the cell opens; its notes float in the
  cytoplasm round it (GraphNeurons.zones). Parts are small (partShare 0.1
  to 0.22 of what holds them), a note smaller than any part beside it.
  Notes are the smallest things: a page is a vesicle, an idea a granule.
  Free notes are receptors (gold) and drifters (pale ice).
- What a container holds is drawn inside it, and only once it is opened. The
  planner emits children only for opened containers; `input.open` lists them.
- Links are dendrites joining two cells (the owner, 8 Oct, 8:35 PM): one
  straight glass tube that flares out of one cell's body and into the
  other's the same way, so the two surfaces run on into each other. Its
  width follows the smaller cell. (Before that they were the sender's
  axon, ending in a synapse; that is now only the fallback.)

### The look (after the circled close-up, 8 Oct, 6 PM)

What the cells are now, and where (each shader's doc says the same):
- Soma (NeuronShaders.soma): a dark violet glass ball
  (NeuronPalette.interior (0.2,0.07,0.46) darkening toward the edge, .heart
  (0.52,0.24,0.98) at the middle, a touch of the dye, tint A); at its
  middle a solid nucleus (shaded from the upper left, no glow: mottled
  chromatin, a lavender envelope with pores, a nucleolus in tint B),
  0.435 R at rest, swelling to 0.6 R when the cell opens to hold its parts
  (chromatin thinned, nucleolus gone); short strokes swirling round it,
  violet near it and gold toward the edge; a few sparkles in depth. At the limb golden filament
  light in lobes that blaze in places, white-hot on their crests, with
  golden glints (tint C, NeuronLook.sparkle (1,0.88,0.6)); then a thin
  white-blue glass rim, a faint violet sheen inside it and a wet highlight.
- Dendrites (NeuronArbor, NeuronShaders.arbor): a cell's crown is six (seven
  on high) thick glass tubes in the plane facing the camera (arborTurn
  spins it about z, tips it up to 0.2 rad), each from 0.75 R inside the
  soma, 0.3 R thick, narrowing only to 0.7 of that, its base flared into a
  trumpet (+0.5·(1-t)^4; the trumpets together the glass body round the
  soma), up to 1.85 R (GraphNeurons.reach 1.9). Shading: an even white-blue
  edge the whole way, a faint violet body, gold streaks running along
  inside (filament noise stretched along the tube, drifting out on the
  clock), gold particles drifting out, tint A (the golden
  (1,0.74,0.36)·0.88 + dye·0.12) at the base, golden sparkles in arbor
  space; faded in over s 0 to 0.12 so the flared start ring (it reaches
  1.1 R) never shows as a flat white wedge past the soma's rim, and out
  over s 0.6 to 1 so a dendrite runs on into the dark; hidden over the
  soma's middle (smoothstep 0.8 to 0.97 R off the view ray).
- Halo (NeuronShaders.halo): one faint, gold-leaning glow ((1,0.74,0.36)·0.7
  + NeuronPalette.glow·0.3), brightest at the membrane, reaching only a
  little way in, fading softly out with no seam.
- Membrane (GraphNeuronMembrane, NeuronShaders.membrane, membraneSway): a
  cell's soma and dendrites are one closed glass mesh, so its white-blue
  edge runs unbroken from the body round every dendrite and back (the
  owner: "one entity not multiple stitched things"). The soma shader
  still draws the inside; the membrane carries the edge, the dendrites'
  gold and particles, and sways with the soma's wobble. Smaller cells and
  the plain fallback keep the sphere and tubes.
- Bridge (GraphLinkBridge, NeuronShaders.bridge): a link as one dendrite
  between two cells, flared into each body by the membrane's own blend
  (k = 0.3 R), worked out in the plane square to the view: tangent to the
  cell's disc at the join, its own width past the flare. Glass like the
  dendrites, a white-blue edge, gold filaments strongest near both cells,
  no myelin, bouton or synapse; impulses amber in a warm orange halo, run
  end to end. nearBridge 0.09, farBridge 0.12 (times the width step of
  the smaller cell). Straight: an arch would tilt it at the join.
- Axon (the fallback, when the bridge shader fails; NeuronShaders.axon): one of the sender's dendrites prolonged (the
  owner's marked screenshot): a thick glass tube (NeuronLook.farHalf 0.38,
  about half a top cell's radius), flowing out of the body in a trumpet
  three times its width from under the membrane (its outline hidden over
  the soma), a white-blue glass edge, dark violet glass inside, golden
  filaments and glow only near the sender, faint myelin beads, golden
  sparks in it; a golden bouton with golden-white vesicles, a cyan cleft and
  transmitter, golden sparks spraying round the synapse. Impulses amber in
  a warm orange halo (NeuronPalette.impulseHalo (1,0.58,0.22)).
- Background (NeuronTissue): dark teal-navy (NeuronPalette.deep
  (0.02,0.05,0.085), the close-up's darkest) under soft teal, blue and
  violet glows peaking near (0.06,0.17,0.25); 28 far neurons blurred out of
  focus in blue, cyan and violet (NeuronBokeh.farCells, NeuronArt.farNeuron:
  six tapering, forking branches, CoreImage-blurred); gold and blue bokeh
  (NeuronBokeh.tones). The orbs, threads and motes are gone.

### Decided design: implement this

Paths: N = ios/RedPen/Features/Notes, T = ios/RedPen/Tests. Line numbers are
approximate.

**A. N/GraphNeuronLook.swift** (finish the rewrite; read the file first)
- Half widths as statics, since init can't read instance properties:
  `static let nearHalf: Float = 0.1`, `static let farHalf: Float = 0.16`,
  `var linkHalfWidth: Float { Self.nearHalf }`,
  `var farHalfWidth: Float { Self.farHalf }`. init passes them as `half:`.
- `let linkTrim: Float = 0.9`, so each axon starts at 0.72 of the cell's size,
  under the membrane.
- arbor = `GraphLinkArbor(membrane: 1.25, share: 0.3)` when
  `support.has("axon")`, and `var farArbor: GraphLinkArbor? { arbor }`.
- Both axon materials are a single fibre (rpBundle 0): change
  `axonMaterial(bundle:…)` to
  `axonMaterial(base: SIMD3<Float>, bold:, lively:, budget:, support:, half:)`.
- Colours:
  - fibre (1.0, 0.62, 0.24) and tract (1.0, 0.55, 0.2), for amber axons as in
    the reference;
  - dendrite (arbor) tint = membrane·0.45 + (1, 0.8, 0.5)·0.55, golden.
- Add `private(set) var openings: [NeuronOpening] = []`,
  `private var holding: Set<Int> = []` and `private func learn(_ plan: ThemePlan)`.
  learn computes slotOf and holding (the indices that are some body's parent)
  when `slotsFor != plan.bodies.count`. slot() and makeBody call it.
- Add `private static var wasOpen: Set<UUID> = []` (removeAll when it passes
  4096). It remembers which containers were open in the last build.
- slot(): a region's slot as now, else
  `body.role == NeuronRole.drifter.rawValue ? 6 : 5`.
- membrane(): just the dye.
- shape(): only receptor and drifter change with state (pacemaker → .bipolar,
  migrating → .receptor, engulfing → .drifter). Every other kind keeps its own.
- makeBody:
  - role defaults to .granule; `idea = kind == .part || kind == .granule`;
    `inner = body.parent >= 0`; `open = kind.holds && holding.contains(index)`.
  - Containers get their own soma: `ownSoma(id:slot:kind:state:idea:open:)`
    makes a per-node copy of the sphere with a makeSoma material.
    - Let `was = wasOpen.contains(id)`, then update wasOpen.
    - If `lively && was != open && support.has("soma")`, set rpOpen to
      `was ? 1 : 0` and append `NeuronOpening(from: was ? 1 : 0, to: open ? 1 : 0)`.
      Otherwise set rpOpen to its target at once.
  - Other kinds use the shared somaGeometry.
  - Make an arbor node only `if kind.branches`.
  - Halo: `standing = (budget.haze && !inner) || state != .resting`. The glow
    is unchanged.
  - `if lively { Self.move(state, inner: inner, soma:, arbor:, size:, random:) }`.
  - `thinnable = body.kind == .note && state == .resting`.
- move():
  - Take up from `arbor?.simdOrientation ?? soma.simdOrientation`.
  - Inner bodies never translate: migrating becomes a gentle pulse to s·1.04
    (rise 1.4 s, fall 2.2 s).
  - Engulfing with no arbor scales the soma 0.9↔1.04.
  - The pacemaker and releasing arbor loops run only when there is an arbor.
- arborTurn: receptor and bipolar point along the axis; others turn at random.
- makeSoma also sets rpOpen 0 and rpFill to kind.fill. makeArbor's key is
  `"m\(slot)-\(idea ? 1 : 0)"`.
- NeuronArbor.branches. Each branch starts at 0.9 of the radius, and the tips
  stay within reach.
  - cell: 8 dendrites (9 if rich) on Fibonacci directions with 0.3 jitter;
    length 0.48+0.07·unit, thick 0.2, 2 side branches (+1 if rich).
  - receptor: a leading process (0,1,0), length 0.42, thick 0.2, with a fan of
    4 twigs 0.12 long from its tip (r0 0.06, r1 0.03); and a back process
    (0,-1,0), 0.3 long, thick 0.14.
  - drifter: 12 Fibonacci processes, length 0.2+0.05·unit, thick 0.09.
  - bipolar: (0,1,0.1), 0.25 long, thick 0.2; (0,-1,-0.1), 0.22 long, thick
    0.18; and two short ones, 0.12 long, thick 0.12.
  - part, vesicle, granule: none.
  - Update the doc comments.
- `nonisolated struct NeuronOpening { let material: SCNMaterial; let from: Float; let to: Float }`.
- NeuronImpulses:
  - Add openings, `openedAt: Float = -1` and `settled` (true when there are no
    openings). The init becomes `init(glows:swaying:openings:rate:bursts:)`,
    and ticker() passes `openings: openings`.
  - In tick, after rpSway and BEFORE the guard
    `last >= 0, time > last, time - last < 1`, call ease(time).
  - ease starts at the first time it sees (and restarts if time < openedAt).
    It sets t = clamp((time − openedAt)/0.9, 0, 1) and k = smoothstep(t), then
    rpOpen = from + (to − from)·k on each opening. It is settled once t ≥ 1.

**B. Soma shader** (N/GraphNeuronShaders.swift, about 48–136). Add `float rpOpen;`
and `float rpFill;` to the soma's surface modifier only, then change four lines to:
```
float3 rp_nc = rp_c + (rp_ax * 0.18 + rp_ay * 0.07) * (1.0 - rpOpen);
float rp_nr = max(rp_R * rpNucleus * (1.0 - 0.45 * rpOpen), 0.0001);
rp_dot = rp_dot * step(0.45, rp_gh) * rpDetail * (1.0 - rpOpen);
rp_col = rp_col + rp_inner * ((0.07 + 0.3 * rp_deep) * rpFill * (1.0 - 0.65 * rpOpen));
```
Keep the strings NeuronLookTests N5 looks for, and document rpOpen and rpFill.

**C. Axon shader** (about 349–558). Replace the decode with:
```
float rp_code = floor(rp_uv.x / 64.0);
float rp_dE = rp_uv.x - rp_code * 64.0 - 1.0;
float rp_wk = floor(rp_code / 32.0);
float rp_seed = rp_code - 32.0 * rp_wk;
float rp_hw = rpHalf * 0.12 * exp(rp_wk * 0.300105);
```
The shader already has `uint rp_h` (a hash), which is why the half width is
`rp_hw`.
- Use rp_hw instead of rpHalf in rp_fw, rp_We, both uses in rp_W, and rp_lane.
- Hillock: `float rp_hill = 1.0 + 1.5 * exp(-rp_along / (3.0 * rp_hw));`.
- Fade: `rp_col = rp_col * smoothstep(0.0, 2.0 * rp_hw, rp_along);`.
- Doc comment: u = (width step * 32 + seed) * 64 + 1 + the distance from the
  END, and a single fibre.

**D. Ribbon writer** (N/GraphRibbons.swift)
- `static let themeSeeds: Int = 32`, and themeSeed is mod 32: 8 width steps
  times 32 seeds, so the code stays under 256.
- Add `static func widthStep(radius r: Float) -> Int`:
  w = clamp(r/0.3, 0.12, 1), then k = round(log(w/0.12)/0.300105), clamped to 0...7.
- Add `static func stepWidth(_ k: Int) -> Float`, which is 0.12·exp(k·0.300105).
- In fill():
  - `let step = seeded ? Self.widthStep(radius: radius[link.a]) : 0`
  - `code = seeded ? step * Self.themeSeeds + Self.themeSeed(link.seed) : styled`
  - `let h: Float = seeded ? halfWidth * Self.stepWidth(step) : halfWidth`
  - `var width: Float = h`, and `arbor.halfWidth(dEnd: along, r: membrane, h: h)`
- The width follows only the sender's radius. Don't plumb ThemeLink.width in.

**E. N/GraphThemeScene.swift**
- Add `var linkTrim: Float { get }` to GraphThemeLook, defaulting to
  GraphShape.linkTrim. With the universe looks (about 231–238), set
  `universe.trims = [Float](repeating: look.linkTrim, count: GraphNodeStyle.allCases.count)`.
- Check that the edges loop (about 199–209) uses the plan's links.
- busiestRelay (about 288–301) picks the depth-0 cell with the most links.
- Fix the comments at about 16 and 34: radius times the look's linkTrim.
- zNear (0.05 now, about 218) becomes adaptive,
  clamp(distance·0.05, 1e-5, 0.05), so flying into a tiny inner note doesn't
  clip it.

**F. N/Graph3DView.swift.** Relevant places: rebuildTheme about 890–917;
universeInput about 931–946 (it sets no anatomy and no open); `.flyIn(id)` at
about 332 and 492, handled about 2139; fly(to:animated:) about 1858;
recentre() about 1734; `case .open(let id)` about 448.
- Fill the input's anatomy.
- Keep an open set. Flying into a container sets it to that container and its
  ancestors; recentring clears it. Rebuild the theme when it changes.

**G. GraphSim: animate the openings and closings**
- Fresh children start at their parent's position and grow out, staggered by
  min(0.05 + order·0.035, 0.7) seconds.
- When a cell closes, bodies still in the store but gone from the plan fold
  back into their parent instead of playing the death animation. Read
  GraphDeath first.

### Code facts

- NeuronRole (N/GraphNeurons.swift, about 40–70): cell 0 (rank 7), part 1 (6),
  home 2 (7), vesicle 3 (5), granule 4 (3), drifter 5 (1), receptor 6 (6).
  - isContainer: cell, part, home. isFree: drifter, receptor.
- The planner:
  - emitContainer's role is `!hasFolders ? .home : (depth == 0 ? .cell : .part)`,
    and its region is the top cell's index.
  - Children are emitted only when `opened[c]`.
    `shown[c] = p < 0 || (shown[p] && opened[p])`;
    `opened[c] = shown[c] && (!hasFolders || wanted.contains(id))`, with
    `wanted = Set(input.open)`.
  - Links: one per pair of shown bodies, kind 5 within a region and 6
    between; `a` is the sender.
- GraphNeurons constants:
  - inner 0.8, openNucleus 0.6, nucleusRoom 0.9, room 0.05, wobble 0.015,
    fill 0.22, cellDrift 0.012, reach 1.9, sheetGap 2.8.
  - zones: in a cell the parts within nucleusRoom·openNucleus·R, the notes
    from openNucleus·R (plus the room) to inner·R, the notes' zone shrunk
    at least as much as the parts'; in a part all within inner·R.
  - cellSphere = clamp(0.34+0.035·log2(1+count), 0.34, 0.6);
    partShare = clamp(0.1+0.03·log2(1+count), 0.1, 0.22).
  - Note share: a page 0.07+0.003·level, an idea 0.05+0.002·level.
  - Free spheres: receptor 0.16, drifter 0.12 (+0.03 for a page).
  - Sheet pitch (2 + sheetGap·spacing)R, 4.8R at spacing 1.
  - Arbor tips stay within reach (1.9 radii) for cells and receptors, and
    about 1.15 for drifters and bipolar cells. LinkLengthTests needs
    0.94·(2 + 0.8·sheetGap) ≥ 2·reach + 0.11.
- ThemeBody: id, kind, role, parent, sphere, depth, region, count, links,
  words, rank, seed, orbit, home, axis, title, label.
  ThemeLink: a, b, kind, centre, tag, width.
  ThemePlan: bodies, links, envelope, systems, regions, summary.
- NeuronState: resting 0, firing 1, releasing 2, pacemaker 3, migrating 4,
  engulfing 5.
  - Containers always rest.
  - A note takes its folder's choice, then the main choice, then its natural
    state (receptor → migrating, drifter → engulfing).
- NeuronPalette:
  - dyes green, cyan, pink, amber, violet; receptor (1,0.84,0.48); drifter
    (0.62,0.8,0.98);
  - interior (0.2,0.07,0.46), heart (0.52,0.24,0.98), nucleus (0.82,0.36,1);
  - impulse (1,0.72,0.30), impulseHalo (1,0.58,0.22).
- Ribbon writer:
  - fill() is about 291–356. `u0 = Float(code*64+1)`; with an arbor,
    `width = arbor.halfWidth(dEnd: along, r: membrane, h: halfWidth)`.
  - path() is about 378–403. trimA = min(radius[a]·trim, length·0.45); with
    an arbor, trimB = min(endTrim(membrane: radius[b]·arbor.membrane), length·0.45).
  - Only GraphThemeScene writes seeded links, and the theme scene now serves
    only Neurons, so the seeded encoding is free to change.
  - GraphDeathScene (about 148) makes a writer with no trims.
- GraphMotion:
  - GraphUniverseLooks (about 100–130) has `trims: [Float] = []`, halfWidth,
    farHalfWidth, seeded, arbor, farArbor and ticker.
  - The writers are set up at about 575–595 with `trims: universeLooks?.trims ?? []`.
- GraphLinkArbor (N/GraphSynapse.swift, about 40–100): membrane 1.25, share 0.3.
  halfWidth(dEnd:r:h:) ramps from h to wide; also endTrim.
- GraphLook: linkHalfWidth 0.18, linkTrim 1.35.
- Node style codes: blackHole 0, rocky 1 (theme bodies), gasGiant 2, comet 3,
  pulsar 4, sun 5.
- Shader arguments:
  - soma: rpClock, rpMotion, rpProbe, rpDetail, rpNucleus, rpState, rpTintA/B/C.
  - axon: rpClock, rpMotion, rpProbe, rpDetail, rpRate, rpBurst, rpBundle,
    rpHalf, rpTintA/B/C.
  - arbor: rpClock, rpMotion, rpProbe, rpDetail, rpTintA (its sway: rpSway,
    rpWobble); its material is clocked and swaying.
- Tests that must keep passing:
  - ShaderSourceTests:
    - brackets balance;
    - rp_ names are declared before use and never twice in a scope;
    - every argument used is declared, and every declared one is used;
    - no GLSL or HLSL spellings, and no vector made from a bare number;
    - the surface ends with `_surface.diffuse` using rpProbe;
    - a material's geometry and surface modifiers never declare the same
      argument.
  - NeuronLookTests N5:
    - soma and halo contain "float rpState;", and the halo "rpState > 0.5" …
      "rpState > 4.5";
    - the soma contains "float3(0.2, 0.07, 0.46)" and "float3(0.52, 0.24, 0.98)";
    - soma and halo contain "rp_t / 1.5";
    - plus the palette tests.
  - NeuronHierarchyTests T10 call the NeuronImpulse functions with raw seeds,
    so the seed change doesn't touch them.
  - No test pins themeSeeds, rpHalf, the hillock or the 0.04 fade.

## 5. After M3

The #n numbers are task numbers carried over from earlier sessions. "Finding
n" is from Chat-me's docs/architecture/audit/stethoscore-unverified-findings.md.

### #33: the neumorphic app (on the session branch; personal next)

> also make the app be neumorphic in every way

> anotger session is already making the neumorphic part

> i give u permission (9 Oct, to move it into the main app)

Another session made it on aahp/personal with an automated review loop
(tasks T0018 to T0028, each checked on CI screenshots), then merged personal
into it: only swift-tests.yml clashed, and the merge keeps aahp's read-only
suites with separate publish jobs (skipped on aahp/ branches) and moves
personal's retry of a log push that loses a race into those jobs. The
session branch took that work up to T0032 (4ef98ff) and merged personal
in; personal moves up to it once a preview run is checked. The look: a retro
console press; soft raised controls that shade into a pressed state at 70%
depth; every button one height, as pills; no glow; ECG paper only in an
outer frame; faces the background colour with no outline. Restyle new
screens the same way. What follows is the brief as it stood.

- Re-skin the shared surfaces and controls as soft extruded and inset
  shapes, in light and dark: backgrounds, cards, buttons, toggles, segmented
  controls, fields, lists, the dock, sheets and progress.
- Keep text contrast. Keep the 3D map's translucent glass tiles (the owner
  asked for glass instead of green).
- Do #17 (V4: every other screen on the Ward language, meaning settings,
  sheets, paywall, onboarding, the Ideas 2D board, empty and error states,
  iPad layouts) in the same pass, so each screen is restyled once.
- Work on a design/ branch. Send screenshots of every changed screen, and
  merge into personal only when CI is green.

### #33 follow-ups: the owner's asks of 9 Oct (in progress)

> some buttons look faded fix that

> i don't want fading in the app

> also the main page should have the grid from upwards till under the
> stethoscore word and under good morning preview

> the buttons are still faded and not visually distinct in borders also some
> ui elements overlap in the entire app. arrange the entire app ui.

The session makes UI changes itself; only heavy non-UI work goes to the
ChatGPT review loop. Work on the session branch, check the screens in an
ios-preview run (light and dark), send the owner marked full screens, then
move personal up.

1. No fading. Done in code; not yet seen in a preview run.
   - Disabled controls are a solid face at `.low`, not see-through.
   - `.opacity` transitions became `.identity`, `.slideIn(edge)` or
     `.growIn(scale, anchor:)` (AccessibilitySupport.swift; both are
     `.identity` under Reduce Motion). The study bar's folded button grows in
     from the bottom right, and its slab slides up.
   - The implicit fades (redone in full): views that come and go under an
     animation carry `.transition(.identity)` (the case ladder panel and the
     explain-back topic bar `.slideIn`), and words and symbols that change in
     place carry `.contentTransition(.identity)`; about 40 screens.
   - iOS 26's soft scroll edge is hidden on every page: WardMasthead puts
     `.scrollEdgeEffectHidden(true, for: .top)` and a solid base over the bar
     area (not `.hard`: it can't take a colour and flashes dark under a
     forced colour scheme).
   - Left alone on purpose: DrawRecallView's compare slider; decorative
     alphas (PhotonRing, StarLayers, AppBackdrop, ExamPlanView's fill tint,
     IdeaBoardView's line ink, MCQExamTools' 0.06 tint);
     `.contentTransition(.numericText())`; the audio volume fade; the case
     complaint's size change (CaseWardView, a type change).
   - Not touched, since other sessions own them: LaunchSplash.swift and
     Graph3DView.swift. Tell those sessions.
2. Clear button edges. Done in code. The owner's newest word overrides the
   brief's "faces the background colour with no outline".
   - A control (buttons, tappable chips, the dock, segmented controls, switch
     tracks, text fields, tappable row tiles) has a 1-pt edge in the ECG
     paper's blue (the owner: "make the line around the buttons match the
     grid color"): 0.85 in light, 0.65 in dark (about 3.3:1 on the base,
     tested in WardReliefTests; the grid's own strength would be about
     2:1), full under Increase Contrast.
   - Cards, slabs, status chips, pills and icon tiles have no edge, so what
     can be pressed stands apart; under Increase Contrast a card takes 0.35.
   - `control:` on wardRaised, wardInset, wardRelief, WardReliefFace and
     WardPressFace picks which. Faces stay matte, with no glow.
3. Overlaps. Done in code for what the last shots showed; check in the
   preview run, light and dark.
   - Where scrolled content is cut by a solid bar, a 1.5-pt line in the paper
     frame's edge ink marks the cut: always along the top of the bottom strip
     (wardBarBase), and at the top of what scrolls once it has scrolled
     (wardScrollTopEdge: wardForm, the folding study bar's host and the study
     screens' scroll views).
   - The open deck's fold chevron is a small pill with a control's edge.
   - Library (A3): Plan's 44-pt target no longer adds height, the header
     row's bottom inset is 0 and its top padding 4, and the strip keeps 8 pt
     above the dock with the New set row (24 without), so Start ward round
     ends above the strip.
   - Screens outside the preview set go into PreviewExtras first, so they
     can be seen. Keep the wording as it is, and keep New set in its thumb
     row.
4. The home page's grid band. Done in code: `WardPaper.lines(_:from:)` (with
   tests), WardPaperBand, HomeBandTrack and the masthead with its line once
   the band has scrolled under it. ECG paper from the top of the screen to
   just under the header, lined up with the frame; no grid under Increase
   Contrast. After CI, check x 12 to 16 pt (about 23 to 31 px) in the band
   rows; if the navigation stack clips there, draw those strips at SkyRoot.
5. T0034's side insets. Done in code; check its A1 to A9 in the same preview
   run. A9's exceptions include the library tiles at about 47 px.
6. First preview run (37913208989, on 114eeba; App build and Swift tests
   green): edges, the band and the library's strip are right, light and
   dark. Two fixes from it:
   - the bottom strip's cut line showed only at the screen's sides, since a
     flat slab from the strip's top covered it; wardBarBase now draws the
     line over the bar;
   - the OSCE station clock was a bare glyph and pill with no edge; it is a
     WardChipButtonStyle chip now (pressed in while it runs), and
     WardTimerPill takes `well: false` inside a button.
7. The owner, 9 Oct: "i don't want that island down that has new set button
   cuz it breaks page continuity". The library's New set and dock have no
   strip under them now; they float on the page's paper, and the list's
   end row is the dock's height plus 24 pt. The selection bar keeps its
   strip, and so do the study screens.
8. The owner, on the marked home screen: "i wanted the upper line removed
   and the lower red line replacing it with the roundedness of it and
   continuity with the rest of the grid line". On home the paper's opening
   now starts just under the header (WardPaperTop, set by HomeMasthead;
   `WardPaper.panel(width:height:top:)`, tested): no frame line at the
   top, no straight line under the band; the opening's top has the
   frame's corners and runs into the side lines, rises with the band as
   the list scrolls and is held at the bar's bottom. Pushed pages and
   search keep the frame's own opening.
9. The owner: keep the rows passing under New set and the dock, "but
   remove the glow around the deck and floating buttons". `.wardUnlit()`
   (WardSurfaces) draws Ward faces with no shade cast round them and no
   softened outline, keeping the face, its blue edge and the hollow when
   held or chosen; set on home's New set and dock (bar and rail), and
   reset inside the dock's sheet.
10. The owner: "turn the glow off in anything that might have text behind
    it at any point so visibility stays good". `.wardUnlit()` now also on
    every face that floats with no strip under it (a sweep of
    safeAreaInset and overlays): the folded study-bar button, the floating
    switcher, the generation card, the Saved to Ideas toasts, the note
    source chip, review Undo, the reader bar, the Ideas bar, board and map
    (set at IdeasView, since Graph3DView is another session's), New set's
    form dock, the selection bar over the map, the ward-round chip and
    panel, Narrate's fix toast, the import slip, Ward pocket's disclaimer
    and score, Study Lens's controls and answer bar, Draw from memory's
    compare panel and sign-in's doors. Bars on a solid strip keep their
    lights; sheets opened from the dock and the switcher reset it.
11. Done: CI green on b74dd06 (App build 37939012193, Swift tests
    37939008288, iOS preview 37939004451) and d16846d (App build
    37947903215, Swift tests 37944900082, iOS preview 37944896228); the
    shots were checked and sent to the owner (strip line, OSCE clock, blue
    edges, home's rounded opening, the unlit floating controls); personal
    is at d16846d.
12. Next: whatever the owner marks on the screens. Not yet seen in a
    preview shot: the unlit faces on screens outside the preview set (the
    map, the board, the reader, Study Lens, sign-in); add them to
    PreviewExtras if the owner asks to see them.

### Other open work

- #4, Tasks 5 to 5d and the §3c migration (Chat-me plan.md): done except
  Task 5 steps 4 and 5, which need a Jev key and Pro money. The 5b pilot
  runs on qbank/run.
- #7, sweep all four repos and every branch for missed work: the extra
  repos are done, and their ports went to design/port-transcription,
  design/port-content-quality, design/port-ocr-sources and
  design/port-asr-bench. red-pen-ios's branches were swept on 9 Oct (the
  GitHub compare API against personal; local counts mislead, because the
  clone is shallow):
  - in personal: every gaps/* and wip/* lane, design/lanes-*,
    merge/lanes-ui and the design/port-* branches;
  - aahp/*: the design loop's (another session's). aahp/personal joined
    personal on 9 Oct (#33); aahp/red-pen is main plus one. Leave them
    alone;
  - main (8 ahead): the 23 Sep workflow_dispatch entries, which run on
    personal; on main by design. claude/new-session-eskvv8 holds only
    those and merges;
  - cursor/neuron-circuit-perf-d39a (6) and cursor/ideas-map-quality-40a2
    (4): Cursor's 3D, dropped (#18). design/codex-fixes (3): never merge;
  - design/prework-20261006 (22): Cursor's 6, 696192f02 and 15
    "pre-work:" commits from another agent's 6 to 7 Oct run, mostly a
    separate scaffold under prework/medical-assistant/. Its three real
    fixes are section 3, step 9.
  Chat-me's branches were swept on 9 Oct too (a read-only clone; push
  access to Chat-me was refused this session):
  - in personal: design/3c-migration, main, both claude/new-session-*
    branches, and medical-verifier-v0.1-commercial-safe (V), whose files
    §3c moved into api/, agents/, orchestration/ and governance/ (d504978);
  - prework/container-20261007 (2): the Dockerfile's entrypoint fix is in
    personal; its README fix is not (docs/architecture/verifier/README.md:26
    said `uvicorn app.main:app`, for `api.main:app`); fixed since (line 27
    now says `api.main:app`);
  - codex/build-native-ios-3d-anatomy-app (3, 26 to 28 Sep): Codex's
    separate AnatomyAtlas thorax app, not Stethoscore's; not ported;
  - verification-layer-adversarial-50 (A) and
    verification-layer-commercial-accuracy-v1 (C): never merged, and never
    runnable as they stand. Both split from V at ef94cb7 (27 Sep) and
    missed V's "Restore runtime foundation" commits of 28 Sep (6bdf4b6
    app/config.py, 60e17d1 app/models/claim.py, 89698f6
    app/retrieval/local.py, cd9c810 app/terminology/normalize.py), so their
    CI ran only test_evidence_model.py and test_reliability.py. What they
    hold that personal lacks is the 50-claim benchmark (both) and C's
    evidence model. Run against it (section 3, step 10):

    | Checker | False claims caught | True claims |
    |---|---|---|
    | personal's verifier | 6 of 10 (F02 to F05 SUPPORTED) | 15 of 40 supported |
    | C's evidence model, one passage each | 8 of 10 | 28 of 40 supported |
    | the Worker's gate before step 10 | 0 of 10 | 0 of 40 flagged |
    | the Worker's gate after step 10 | 6 of 10 | 0 of 40 flagged |

    Taken from them: step 10 here; step 11 is for Chat-me.
- #8, the owner's design targets (docs/design/targets-2026-10-01.md): V1 to
  V3 and V6 are done. V4 is #17 (above), V5 is #18.
- #18, V5, the 3D map from the owner's boards and Chat-me plan §3d: M1 to M3
  are its current part. After M3, take Space toward the photoreal level of
  the owner's first board.
- #21, VT2, the verification layer end to end with real models: blocked.
  GitHub Models was retired on 30 Jul 2026, so it needs AI_API_KEY and the
  owner's word to deploy (the live Worker), or a free provider key
  (BENCH_API_KEY, BENCH_BASE_URL, BENCH_VOTERS). The harness
  (tools/verification-bench/layer.mjs) and verification-bench.yml are ready.
- #23, RR, the clean-up of the four repositories:

  > review and merge the gaps and wip branches and merge cleanups

  The owner keeps Chat-me 28bdcf3 and transcribe 7e2ae3a. design/cleanup-2
  is merged (e094da0). Done for red-pen-ios: every gaps/* and wip/* lane
  is in personal (the 9 Oct sweep, #7). perf-core-backup and
  neuron-circuit-redesign are recorded (5360fb1, ac66667); a11y, l10n and
  audio came through design/lanes-ui; growth-p0-1 and growth-p0-2a through
  design/lanes-growth; wip/3d-neurons-m3, M3's own branch, joined on 9 Oct
  (67f4714).
- #26, VT3, the verification layer to 99.999% on what it commits to:

  > i didn't say 99.999% just by them agreeing i meant they need to be PROVEN 99.999% right

  > force the 99.999% dependency even if it takes a lot of time to make

  - Verified needs three model families solving blind, all on the key, no
    dissent, no voter flag, no sensor hit, and evidence for oath items.
    Flagged needs a severe sensor plus a low p, or three blind families on
    one other answer with none on the key. Everything else is "Check this".
  - server/proof.js proves claims against the evidence (SP1 to SP3 are
    done: a mutation bench of 320k+ cases with no false proof).
  - Measure on the live Worker and report lower bounds honestly: proving
    99.999% takes about 300,000 verdicts with no error.
- Still standing from earlier:

  > make the translucent glass look instead of green

  > cursor redesign doesn't look good make it urself from those images plus the hierarchy changes i gave u in plan

  The 3D map was rebuilt from the owner's boards and Chat-me plan §3d, with
  Cursor's 3D dropped (#18). Check new 3D work against both asks.

### The owner's answers of 2 Oct

> 1- don't want 2- the cases where u ask a question and the patient answers accordingly 3- do it if they are useless to us 4- i give u permission

They answer four questions, in order:
1. The Groq and Cerebras keys (GROQ_API_KEY, CEREBRAS_API_KEY): declined.
   Don't ask for them again. (Chat-me context.md still lists them as
   pending.)
2. Which Cases features were another person's: the cases where you ask a
   question and the patient answers. The clean-room Cases has none of that.
3. Delete the old drop-* branches (about 1.2 GB) and the two .ipa workflows
   if they're useless: the workflows went (c3c50c3). The permission system
   refused deleting remote branches, so that stays undone.
4. Write access for this session to NoNeed2name444/claude-code: the owner
   allowed it; the permission system refused it twice, and the owner then
   attached the repository to this session themselves (9 Oct, about
   7:00 AM).

### The owner's answers of 14 Oct

> 1-wait for marks for now 2-use the api key from claude platform that has
> 100$ worth of api calls for max plan each month 3-what is that? 4-no apple
> de account 5-fix it and give it a human voice and natural tone depending on
> context 6- don't need those files no more

1. The screens: wait for the owner's marks (#33 follow-ups, item 12).
2. Claude as a checker family (#21, #26), on design/voice-claude:
   `claude:claude-opus-5-5` votes on the owner's checks only, within
   CLAUDE_MONTHLY_USD (90; ai.js askClaudeVoter, counted under
   "claude:owner" in ai_cost whatever PRO_PAYS says); students' checks never
   use it (votersFor). The deploy sets the ANTHROPIC_API_KEY secret. Live
   once the owner adds the repository secret ANTHROPIC_API_KEY and says to
   deploy; then run the verification bench (live mode) for the three-family
   numbers.
   - [x] 16 Oct, design/checks-cap: the owner split the key's 90 dollars into
     40 for these checks (CLAUDE_MONTHLY_USD "40", the proof ladder's share
     27) and 50 for Opus jobs. Review S-1016 hardened opus-job.yml: the run
     step ends in exec, so no process the model can read holds the key (R2);
     the push job takes the base from the work job's output, not the
     artifact (R3), checks each commit and its message, not the net diff
     (R4), and a budget with a second line no longer passes (R5).
   - [x] 16 Oct, design/claude-cap: a second way to Claude had no cap. The
     owner key's `use: 'claude:…'` pin on the chat route got an Anthropic
     source with no `paid` flag, and complete() holds money back only for
     Gemini and paid sources. chat() now refuses that pin with 400 before
     any spend or fetch (ai.test.mjs), so askClaudeVoter, under this cap,
     is the only way to Claude outside Pro's paid lane. Live with the next
     Worker deploy the owner has allowed.
   - [x] 16 Oct, design/paid-lane: Claude is in the paid lane only while PRO_PAYS is "on" (GEMINI_BILLING or a seen bill no longer open it for Claude), and the hold covers its thinking room; the Worker deploy waits for the owner's word.
   - [x] 16 Oct, design/paid-lane: the paid writer, Jev and the paid voice open only on PRO_PAYS (closing the wallet opened by GEMINI_BILLING or a seen bill), and an unpriced paid model is never asked; the Worker deploy waits for the owner's word. Review S-1016 (R1): a paid source joins only when GEMINI_PRICES itself names it (pricedIn); priceOf's Opus 5.5 default for an unnamed claude- model stays, for the Claude checks' hold. Once deployed, if a seen bill (gemini:billed) is set in D1, the owner's chats and Pro accounts that reached Claude and Novita on it get Gemini instead, as the rule wants.
3. Explained in chat: a Worker deploy (the server going live) and the
   launch splash colour.
4. No Apple Developer account: no TestFlight or App Store for now; the
   Playgrounds zip stays the route.
   - 16 Oct, the owner: "when u finish give me a .ipa file". The IPA
     workflow (.github/workflows/ipa.yml, by hand: a source branch and
     Release or Debug) builds an unsigned .ipa, which the owner's
     sideloading app signs on install. The session sends it once this
     round's fixes are in personal, then deletes the run's artifact.
   - 16 Oct, the owner: "commit everything to main after this finishes and
     make out of it a new ipa of the full app". After this round, personal
     is merged into main and the .ipa is built from main (ipa.yml takes
     main as a source). Once on main, the three scheduled workflows run on
     their own: the proof ladder and diagnostics triage daily, the accuracy
     model weekly.
5. Finding 79, on design/voice-claude: no HFP (VoiceAccess: A2DP plus iOS
   26's high-quality Bluetooth recording), and VoiceTone: each line said in
   a tone for what it is (asking, listing, praise, correcting, explaining,
   alert, uneasy for a patient in pain or afraid), with verdicts in varied
   words. Needs a device test on AirPods once it reaches the iPad.
6. Groin_Hernia.pdf and owner-claim.txt are no longer needed; never ask
   for them.

### The owner's answers of 14 Oct, second round

> 1-wait more 2-deploy 3- i want the color to be seamless with the other ui
> home screen and if it isn't at least it becomes animated ( the color
> switching i mean) 5-give me an mp4 file i can hear now to see how it
> sounds like

- [x] Deployed (worker-deploy run 38552794025, design/voice-claude at
  89808a08): ANTHROPIC_API_KEY uploaded, Claude votes on the owner's checks.
  App build green on the same commit (the iOS 26 Bluetooth option compiles).
- [x] Launch splash on the home screen's base: LaunchBackground is the Ward
  base (0xE0E5EC / 0x2A2E35), LaunchLogo is drawn on a clear ground in a
  light and a dark version (tools/make_icon.py). Where the app's own light
  or dark differs from the phone's, LaunchSplash moves the colour across in
  0.25 s (a colour shift, not a fade). Check on the Mac build.
- [x] Voice sample: voice-sample.yml reads tools/voice_sample/lines.json in
  the natural cloud voice (live /tts) and the phone's voice with VoiceTone,
  as MP4s on the voice-samples branch.
- [x] Voice sample heard: the audio-only files (.m4a) play perfectly on the
  owner's phone; the MP4s played silent there, so the .m4a is the format to
  send (voice-sample.yml writes both).
- [x] Verification bench, live, with Claude (run 38554454303, 90 questions,
  180 checks): Claude answered 163 at 84.0% right, the best and steadiest
  witness (Gemini Flash Lite 156 at 69.2%, Nemotron 58 at 82.8%, gpt-oss 43
  at 74.4%). Every wrong key caught (90/90), no false Verified, but no right
  item Verified either (0/90) and 85% left as Check this.
- [ ] Next: why nothing reaches Verified. The two Workers AI checkers answer
  under a third of the checks, so three families rarely agree on one item;
  look at what Verified asks for (accuracy.js, accuracy-model.js) against
  this run's results.json before changing a threshold, and cite the brief
  any change follows.

### The owner's answers of 14 Oct, third round

> 1-2-3- continues 4- rebuild the space models from scratch from this image
> 5-ok 6-let the marks be the last task please 7- is there another way to
> have an opensource alt for jev? 8- also what did u do with the dna and
> islamic verification parts?why aren't u using them?and why didn't u
> implement them in the verification layer by how they function?

Google (Antigravity, Jules, Colab) is parked for now (owner, same day).
Order of work: 1 to 3, then 7 and 8 (server, checkable here), then 4 and 5,
with the marks on the screens last.

- [x] 1. Why nothing reaches Verified (the unchecked step above). Done on
  design/verify-mechanisms (merged 14 Oct): docs/verification/why-not-verified.md;
  88 of 90 right keys stop at the verbatim proof, which cannot read
  multi-sentence vignettes; only 36 of 90 got three checkers' answers.
  Nothing loosened. The proof route for vignettes is the owner's call.
- [ ] 2. #26, the 99.999% proof on the live Worker. Plan written
  (docs/verification/proof-plan.md): 99.999% needs 299,572 error-free
  Verified verdicts (about $5,400); staged 99.9% about $55, 99.99% about
  $540. Waits on a deploy, a target and its spend, and labels.
  The owner, 14 Oct (about 7 PM): "1-ok 2-99.999 3-make a deep search
  4-do both 5-do it 6-look for one": deploy ok (run from personal);
  target 99.999% within the existing caps (Claude $90/month, the rest
  free), climbed in stages; a deep search for the vignette proof route;
  a third free family and a wider Workers AI pool; labels from public
  gold sets (commercial licence, never from the checking models); an
  open NLI model as jev-standin's default. Running on
  design/verify-mechanisms; the search reports to this session.
  Vignette route (research: docs/verification/vignette-proof-research.md).
  The owner, 14 Oct (about 7:20 PM): "1-proven means the medical facts
  contained in the text is medically and clinically accurate by proven
  100% open source free for commercial use sources 2-choose the best
  option 3-ok 4-yes but add explanation to make users aware of the
  difference". So:
  - Proven: every medical fact in the item (findings-to-rule steps, each
    rule, each ruled-out option) backed word for word by a source whose
    licence allows commercial use; anything short stays at Check this.
  - Rule review (chosen for the owner): a rule enters only after two
    independent transcriptions agree exactly, its quote re-proves
    verbatim, and the source's worked examples pass as tests; it backs
    Verified only after the owner's one-tap sign-off (quote beside rule);
    until then it can back Checked only.
  - Sources: public-domain US federal guidelines and FDA labels first; a
    society guideline only with a licence recorded that allows commercial
    use; never StatPearls (non-commercial).
  - A Checked tier below Verified, with an in-app explanation of the
    difference.
  Built on design/vignette-proof and merged into personal (cdd74e81):
  checker, CDC rule set (3 admitted, 3 pending), Checked tier, benches B1 and
  B6. The owner turned VIGNETTE_ROUTE on, 14 Oct.
  - [x] Live: deployed on the owner's word ("u deploy the worker"), 15 Oct
    at about 8:12 am Cairo (Deploy the worker run 38685298818, from personal
    at bc611221, green). The same deploy took the keyless voters and the
    proof ladder's day-one fixes live; everything merged into personal up
    to bc611221 is live, including each step above marked "live only after
    a Worker deploy". The day's proof ladder run was started on personal
    right after it.
  Still to do:
  - [ ] Truly independent second transcription of each rule (both passes so
    far came from one session).
  - [ ] One-tap owner sign-off in the app plus an owner-only endpoint in D1.
    Optional and later (the owner, 16 Oct): a fully proven fact chain backs
    Checked without it; only Verified waits on it.
  - [ ] A real proposer, and the app sending proof packets (until then no
    item reaches Checked). This is T2 of the retrieval plan below.
  - [ ] Denial rules so two-step and contraindication can rule out options.
  - [ ] More sources (FDA labels, NIH; USPSTF stays out, the owner, 16 Oct);
    a weekly source-change check (tools/criteria/fetch-sources.mjs).
  - [ ] Benches B2 to B5.
- [ ] 3. Launch logo round 3 (Claude-Code T0036): the swirl back as one
  real, continuous tube.
- [ ] 4. #18, rebuild the Space node models from scratch from the owner's
  "Vignette - Space node styles" sheet (14 Oct; the owner's image, never
  committed: these repos are public). Six bodies, each shown at rest and
  dragged upwards, with its links:
  - Black hole (elevated): photon ring brighter on the approaching side
    (Doppler), lensed arcs, Keplerian streaks, an ISCO line; beams bend in,
    redden and flash on arrival. Dragged: the disc flares (it sheds no
    matter: its spark trail is off, rate 0).
  - Sun: granulation, limb darkening, corona, prominences and a flare;
    links run whiter and pulses leave as ejected plasma.
  - Rocky planet: day/night terminator from the light, city lights on the
    night side, sunlight, Fresnel air rim, a moon; pulses arrive as glints.
  - Gas giant: bands with jets, a storm, a ring with the planet's shadow on
    it and its own on the clouds; links light a bar on the ring.
  - Pulsar: tidy core, two sweeping beams, a wind nebula; its links ring in
    step with the beams.
  - Comet: nucleus, coma, ion and dust tails pointing away from the light;
    icy dust on its links. Dragged: the tails lengthen and shed dust.
  Links everywhere are warm, glowing beams. Today's code: Graph3DView.swift
  and GraphNodeStyles; rebuild the bodies, not the hierarchy (the
  "Decided design" above still holds). App-look work: batch into Mac runs.
  The owner (same day): "i want the models to be the same high quality" -
  the bodies must match the sheet's photoreal look, in real-time shaders
  (procedural granulation, lensing, atmosphere, ring shadows), judged on
  the iPad.
  - Status (21 Oct): the Space bodies merge landed on design/integration
    (2a62a68): Earth from NASA's public maps, a ray-traced black hole, and
    every rocky planet is now Earth (the desert and ice palettes are gone).
    The dragged black hole's spark trail is off (rate 0), so it no longer
    sheds matter as the sheet's wording above had it. Waiting for its Mac run.
- [ ] 4b. The Performance theme to 1,000,000 nodes with their links at 60
  frames a second or more (the owner, 14 Oct: "why didn't u make the
  performance nodes theme that can run 1million nodes and their connections
  at a 60 fps at least"). It exists (GraphPerf*, Metal) but was built to
  the 1 Oct target of 100,000 (targets §4), with demos of 100,000 and
  300,000; the only measurement is the simulator's (about 48 frames a
  second, iPad). Raise the target: GPU-only per-frame work (compute-shader
  layout, instanced points, compact 16-bit positions), links drawn in full
  only near the camera and as aggregated bundles or a density field
  farther out, a 1,000,000-node demo, and the frame readout's numbers from
  the owner's iPad as the proof.
- [ ] 4c. The Performance theme on very low-end phones and tablets,
  iOS and Android (the owner, 14 Oct). Every device keeps 60 frames a
  second by drawing what it can afford: the same 1,000,000-node map, with
  the level of detail (points drawn, links in full, glow) set from a
  measured frame budget; the full million in full detail on capable
  devices only. iOS 26 is the floor (ios/project.yml), so the oldest
  iPhones are the A13 ones.
- [ ] 4e. How 4b and 4c load the map: like Minecraft, only what is near
  you (the owner, 14 Oct: "it only loads what is near u (what shows on ur
  screen) and when u zoom out the texture quality falls down gradually and
  smoothly depending on how far u zoomed out"). The design:
  - Chunks: the map is cut into cubes in an octree; a chunk outside the
    screen (frustum) is neither drawn nor laid out. Chunks stream in and
    out with a per-frame budget, nearest first, so a fast pan never stalls
    a frame; a chunk not loaded yet shows its parent's summary.
  - Level of detail by on-screen size, not a few fixed steps: a node's
    detail (glow, shading, label, then a plain point) follows how many
    pixels it covers. Far away, a chunk becomes one summary point of its
    nodes (brightness = how many, colour = their mix), like distant
    terrain; links between far chunks become one bundle per chunk pair.
  - Smooth with no fading (the owner's rule): detail changes by
    continuous morphing (sizes, glow radius and bundle width
    interpolate with zoom; a summary point grows into its nodes, which
    move out from it), never by cross-fading opacity.
  - The frame budget from 4c sets how far each level reaches, so a slow
    phone switches to summaries sooner and a fast iPad later.
  - The frame rate is the screen's own, not 60 (the owner, 14 Oct: "i want
    it to run same as the monitor refresh rate"): 120 on ProMotion,
    90/120/144 on Android screens that have them (Surface.setFrameRate),
    60 elsewhere. Today GraphPerfMapView starts at 60 and the Smooth budget
    caps at 60 (GraphicsQuality.swift maxFPS); both go to the screen's
    maximum, and a slow device keeps the rate by cutting detail, never the
    rate. The budget is per frame at that rate (8.3 ms at 120 Hz). While
    nothing moves the screen may drop to its idle rate, as ProMotion does;
    any touch brings it back to full at once.
  - No visible loading delay, at almost no cost (the owner, 14 Oct):
    1. Every node's position and its chunk summaries stay in GPU memory
       on every device (a million nodes at 16 bytes is about 16 MB), so
       "loading" is only choosing detail, done on the GPU in the same
       frame: no disk, no waiting.
    2. The coarse level is always there: a chunk entering the screen
       already shows its summary point and refines from it (morphing),
       so nothing is ever empty or pops in.
    3. A guard band: chunks just outside the screen are prepared too,
       wider in the direction the camera is moving (its velocity),
       so a pan arrives at chunks already done.
    4. Recently seen chunks stay cached (least recently used goes first),
       so turning back is instant.
    5. Only the heavy extras (labels, glow textures) stream, on a
       background thread within a fixed slice of each frame.
  - [ ] Space (T0082, code done on design/integration fed0105, waiting
    for its Mac run). The stage is GraphSpaceDepthStage, and it reuses
    GraphPerfFrustum.of and GraphPerfLOD:
    - A body whose look (its disk, tail or beams) is all outside the
      frustum is neither drawn nor animated.
    - Each shader weighs its fine detail by the body's radius on screen,
      smoothstep from 8 to 32 points (rp_lod). This covers granulation,
      the lensed image and stars, clouds and city lights, ring shadows,
      and the moon and gas fbm octaves. It morphs and does not switch, and
      at full size it is bit-exact with the old look.
    - Under 1.5 points (3 when mostly faded) a body becomes an additive
      point in its colour, and it comes back at 2.25 (3.75). The gap is
      hysteresis.
- [ ] 4f. Depth fade in every map theme, like deep-sea footage and cell
  animation (the owner, 15 Oct, about 8:35 am: "u know how deep see videos
  or cell 3d high quality videos have fade for far objects ? that's how i
  want performance mode to be and also all other modes too to run
  smoother"). The spec is docs/design/depth-fade.md: near is crisp, far
  dissolves into the theme's own background along the view depth, the
  band follows the camera's focus, additive light fades to nothing, name
  pills never half-fade, what is fully faded is not drawn, detail drops
  only inside the band, and the Graphics setting sets how far it reaches.
  It is the owner's second exception to "no fading", and applies inside
  the 3D scene only.
  - [ ] Performance, on design/perf-million (with D1 to D5).
  - [ ] Space, on design/space-bodies (after its current step). Code done
    (T0082, on design/integration fed0105), waiting for its Mac run:
    - The band (SpaceDepth.band, GraphSpaceDepth.swift) runs from 1.15x
      to 2.6x the focus's view depth on High, and from 1.1x to 2.0x on
      Smooth, with k 1.25. With Increase Contrast it starts at 1.25x and
      stops at 0.7.
    - Every Space shader gets rpFade. Bodies mix toward the sky's
      near-black in linear light, and glows, coronas, beams, links and the
      disk are multiplied by 1 - f.
    - A body past the end of the band is not drawn, animated or pickable.
      It dissolves its last 15% by node opacity.
    - Names show in the crisp zone only. The chosen body is always kept.
    - Tests: the spacedepth suite (D1 to D12).
    - Left for the Mac:
      - SceneKit compiles the shaders and the probes pass;
      - the link fade (_surface.position) works;
      - the look up close is unchanged and nothing pops;
      - the frame numbers below.
  - [ ] Neurons, on design/neurons-depth (a new stream).
  - [ ] Frame time and draw calls before and after for each theme, at
    each Graphics level, and the independent review, before the owner
    sees it.
- [ ] 4d. A full Android app of Stethoscore (the owner chose it over a web
  map, 14 Oct): a large, separate project, planned after M3 and 4b. The
  owner has no Android device, so it is tested on CI emulators; its
  performance map shares 4b and 4c's design (Vulkan, GLES 3 as the low-end
  floor).
  Progress 14 Oct (android/kotlin 8f7b8ab4, CI green 38593087418): the 3D
  Ideas map on GLES 3 with 4e's chunks, LOD, morphing and refresh-rate
  pacing, a 1M-node demo, FSRS-5 with daily limits, and PDF deck export.
  Left: APKG import/export (needs zstd), Vulkan, widgets; out of scope so
  far: cloud generation, sign-in and sync, recording, billing. Small: on
  the 4-idea map the BNP label overlaps Pulmonary oedema, and the 1M demo
  header reads 0 ideas.
- [x] 5. Merge design/voice-claude into personal (the owner said ok):
  personal fast-forwarded to a6aa7be4 (14 Oct, about 6:05 PM), which holds
  design/voice-claude and this plan.
- Running in parallel from personal a6aa7be4 (the owner, 14 Oct: "run what
  is left of the plan in parallel"), one writer per branch:
  design/verify-mechanisms (1, 8, 7, then 2's proof plan; no deploy),
  design/space-bodies (4), design/perf-million (4b, 4c, 4e on iOS),
  android/kotlin (4d: the same map on Android, then parity gaps). The logo
  stays on Claude-Code (T0037); the marks (6) wait for the owner.
- [x] 3b. Launch logo chosen (the owner, 14 Oct, after rounds 4 and 5 on
  Claude-Code, T0037 and T0038): "use the white in light mode and the grey
  in dark mode": design/launch-logo/candidates-5/02-white-flat.png for
  light and 06-slate-flat-dark.png for dark, both on the flat Ward base.
  The animated opening (design/launch-anim) uses this pair, with a real
  lub-dub (licence recorded, or synthesised) and an ECG drawn under the
  stethoscope in step with it, also when muted.
  - [ ] T0079 (21 Oct): the opening stands on home's own ground (Questions' wash and grid, WardGround), drawn live by WardGroundView with no neutral base until the hand-off, and LaunchPaper redrawn from the same numbers by tools/make_launch_ground.py; waits for the Launch recording.
- [ ] 9. Ward design pass (the owner, 14 Oct: "the iOS design is a bit
  cramped - lacks color difference for each mode and animations when
  switching colors - also when we removed the fade some buttons became too
  flat and lost their neumorphic shaping so u can add fade to the buttons
  but only a very small rim around the buttons enough to make them have
  neumorphism but doesn't affect elements behind them"). On
  design/ward-polish:
  - More room: spacing, padding and line height on a consistent scale.
  - Light and dark each get their own character, not one palette inverted.
  - The owner, 14 Oct (about 7:55 PM): "i also meant by modes not just
    light and dark i meant colors for the grid and the button rims in other
    modes like osce mcq cards ideas etc". Each section (Questions, Cards,
    Cases, OSCE, Audio, Textbook, Ideas) gets its own hue for the grid
    lines and button rims (light and dark versions), from its existing
    icon colour; switching sections shifts the colour, never fades.
  - First round (shots ward-r3): the mode switch was patchy (regions
    changed at different moments, grey films on search, dock and tab bar)
    and card text showed under the dock; the owner: "very bad". Fixing.
  - Switching light/dark animates the colours (a colour shift, no opacity).
  - The first exception to "no fading": a small soft rim on buttons only (a
    light highlight top-left and a shade bottom-right, a few points wide)
    that gives them their neumorphic shape and never darkens or blurs what
    lies behind or beside them. The second, since 15 Oct: the depth fade
    inside the 3D map (4f, docs/design/depth-fade.md).
  - Every control's states (design/ward-states): rest, held, disabled and
    chosen, the same in every section and mode. WardControlStates holds
    them as colour roles, Foundation only, and the wardstates suite checks
    all seven sections, light and dark (words 4.5:1 on their face; disabled
    told apart from enabled, and chosen from unchosen, by more than relief;
    no blue outside Questions). Disabled is Biro Grey, solid; chosen keeps
    a 2 pt accent edge, disabled too; held sinks. WardControls, PopTileStyle
    and its Playgrounds stand-in draw them; WardStatesGallery
    (`-uiPreviewScreen states -uiPreviewSection <section>`) shows every
    control in each state, shot by the Ward preview's states part. Done in
    code (7028b485, 35590f7b, then the gallery's switches without their
    words). The fade gate is fixed (ward-polish merged in, 15 Oct). Left:
    the gallery's pictures from the next Ward preview, then an independent
    review of code and pictures together.
  - The fade rule, loosened (the owner, 15 Oct, 6:25 PM Cairo: "loosen the
    no fade rule a bit"). Still banned: anything that looks washed out at
    rest (faded buttons, text or cards), and a visible fade lasting longer
    than 0.2 s used as a transition. Allowed, besides the buttons' rim and
    the Neurons depth fade (4f): iOS's own brief transitions (the status
    bar, sheet and alert dimming, the keyboard, menus), any change that
    settles within 0.2 s, and crossfades under Reduce Motion. The Ward
    preview's gate (tools/ward_frames_check.py) follows it: the status bar
    is measured and reported but never fails, and the content fails only
    when a faded stretch stays on screen longer than 0.2 s (a shorter one
    is reported as a brief dip, allowed).
  - [x] The Ward preview no longer hangs on a recording: ward-r15's phone
    job waited 80 minutes for simctl's recordVideo to stop and timed out.
    tools/ward_shots.sh stop_rec gives it 20 s after the stop signal, then
    kills it and logs a FAULT line, so a stuck recorder costs 20 s, not
    the run.
  - [x] Recordings start only once the app's screen is up: on a busy Mac,
    ward-states-2's mode-switch-quiz.mp4 (preview 38779814424) was 7 s of
    the system launch screen, so its "no switch" check failed. wait_up()
    in tools/ward_shots.sh asks the same launch-screen check as shoot()
    before record() and system_switch() start recording, every 3 s for
    up to 10 checks, then logs a FAULT line and records anyway.
  - [x] Home's fit faults (the publish gate, ward-r14 on): the Vitals streak
    is one line at its own width beside the ring (a Label drew it narrower than
    ViewThatFits judged); at large text a bed comes off the round when the cut
    would slice Start ward round; the preview waits for a slow first frame
    instead of relaunching it. Check A: HomeFitTests; confirm on a Mac run.
  - Independent review of design/ward-states (15 Oct) rejected it on seven
    blocking defects; fixing them smallest first (the 16 nits are out of
    scope):
    - [x] B6: Start's frame is written to LibraryView only at rest
      (HomeBandTrack.isAtRest), so a scroll step no longer re-runs the
      library's body (WardHome.swift onStartFrame).
    - [x] B1: no sliver under 12 pt of any row or part shows over home's
      cut. Rows and parts report their tops at rest (`wardPart`,
      WardPartBook: Practise tiles, set rows, headings, More rows, the card,
      each bed and its chip) and the cut moves up to any top it would
      sliver (HomeFit.settledCut, LibraryView.pageCutHeight); the probe
      checks them all against where the page really ends (HomeFit.faults
      parts/pageEnd) and faults if nothing was measured. HomeFitTests: the
      iPad at the default size (tiles 8 pt over the cut) and AX1 (the Due
      chip 4 pt over it).
    - [x] B3: a disabled switch's words go Biro Grey like every other
      disabled control (WardToggleFace); the states model's switch now has
      words (WardControlLook.words, wordsFace) and WardStatesTests checks
      them in every state, section and mode.
    - [x] B5: no blue outside Questions: the New chip (CaseKit, the bed chip)
      takes the section's accent (`.blue` tone); WardTone.info and
      Color.wardInfo are gone. tests/ward/accent-blue.test.mjs now asserts
      it (it asserted the opposite).
    - [x] B4: every ink a chip or pill wears clears 4.5:1 on its well, light
      and dark, with and without Increase Contrast (the inner shade
      included, WardRelief.insetGround): Resus ECG red, Discharge Green
      and Caution Amber are a shade darker in the light scheme (0xB6263A,
      0x116D50, 0x8C5200; the green also moved a little towards teal so the
      Textbook accent stays apart from it). WardPaletteTests holds the
      semantic inks, Biro Grey, Chart Ink, Theatre Blue and every section's
      accent on the well; the false promises in WardControls and WardHome
      now point at it.
    - [x] B7: the fade gate takes each mode's end state from frames at rest
      (on screen 0.5 s or more; the highest spread among them), not the
      last frame of a run on one side of brightness 120, which can be
      caught mid-crossfade. tests/ward/frames-check.test.mjs has three
      0.5 s crossfades that must fail (the old gate called them clean, end
      contrast 6.8) and the same switches in one step that must pass. Run on
      a real recording with fades (before2/mode-switch.mp4) the old gate said
      light 3.8 and passed; this one says light 31.3 and fails four fades.
    - [x] B2: the dock, the rail, the Ideas pill, the AX list button and
      FloatingSwitcher follow the states: chosen keeps the pressed-in hollow
      and adds the 2 pt accent edge (wardChosenEdge on the moving hollow),
      unchosen enabled items are in Chart Ink (Biro Grey is disabled's),
      held sinks with the Ward press (WardItemButtonStyle,
      WardPanelButtonStyle, not `.buttonStyle(.plain)`), the collapse
      chevron is in Chart Ink. Rings, shaping and Ideas' magenta stay.
      tests/ward/dock-states.test.mjs reads the sources for it; the pictures
      come from the next Ward preview.
      - [ ] T0079 (21 Oct): the chosen tab's ring is concentric with the dock (radius 24 less the 4 or 5 inset, continuous) and its name keeps clear of the ring's corners (WardDock, WardStatesTests); waits for the Ward preview.
    - [x] B3: AX1 home-fit sliver (run 38820624486): SwiftUI snapped the page
      frame to the 3x grid, up, so the end (682.67) fell below the chip's top
      (682.3). HomeFit.shown now settles the cut onto the pixel grid at or
      above itself (scale from displayScale); gate unchanged; HomeFitTests.
    - Second review (N1-N3):
      - [x] N1: set rows, the examples row and the More rows had lost their
        Ward tile because `.wardPart` wrapped the row after its list-row
        traits, so the List no longer read them. `wardPart` now comes before
        the traits (LibraryRows, LibraryCategory); no other List row had it
        the wrong way round. tests/ward/part-traits.test.mjs fails if a row
        trait sits before a `.wardPart` in a chain (it flags the old order).
      - [x] N3: a part's top is booked floored onto the pixel grid
        (wardBookedTop), not rounded to half a point: 682.78 at 3x books
        682.667, never 683. HomeFitTests.
      - [x] N2: a part whose view goes away leaves the book (onDisappear),
        and the book tells `changed` what it already holds the moment the
        page installs it, so an early publish is kept. The book's logic is
        WardPartLedger (Foundation-only, Shared/Ward/WardPartLedger.swift), tested for drop, clear and
        shared tops in HomeFitTests. The Mac run (ward-states-7) confirmed
        the drop only: nothing in it returned to a page, and the late-install
        replay cannot be told apart from a later publish.
    - Third review (REJECT on N4):
      - [x] N4: a part dropped when its view went away was never booked
        again (set() books only at rest, and onGeometryChange reports only
        changes), so after a page was pushed over home and popped the iPad's
        cut showed 8 pt of the Practise tiles again. The ledger now keeps
        each live part's latest sighting, booked at the next rest; a part
        hands its last frame back on onAppear (kept in a plain object, never
        view state); HomeBandTrack rebooks when the list comes to rest. A
        part that disappears at rest wholly below the cut is hidden by it,
        not gone: it keeps its entry and sighting, so the cut cannot fall
        back, show it and hide it again (a loop at rest). HomeFitTests.
      - [x] N5: a drop while the list moves no longer re-runs the page; the
        next rest publishes.
      - [x] The gate: on the library preview, -uiPreviewPushBack pushes the
        first set and comes back before the fit report, which flags any part
        lost on the way (tools/ward_shots.sh passes it on home's shots).
      - [x] Nit 1: the Practise tiles book their low lift's rim (3 pt).
        Nit 2: part-traits.test.mjs knows the other row traits and a `}.`
        line; server-tests.yml runs on the folders it reads.
      - [x] Confirmed on the next Ward preview, then the fourth review.
        Ward preview 8 (dfb9a921): every fit report says "fits" and "push
        and back: done" on every device and size but AX5 (phone and SE),
        where the push and back gave up at 2.5 s with no set to open; an
        AX5 launch takes about half a minute. The trip now waits up to 30
        s for its parts and a set, the report waits for the trip and the
        rest after its pop, and a trip that never ended says "not
        finished" apart from "no set to open". Preview only; the gate is
        unchanged. Ward preview 9 (53ca8795): all 21 reports say "fits"
        and "push and back: done". The fourth independent review (16 Oct)
        accepted it: N4 and N5 fixed, the gate would have caught N4, no
        new blocking defect.
      - [ ] The fourth review's nits, each with a Ward preview: the loop
        guard compares raw doubles (WardPartLedger.swift:104-105), so on a
        3x screen about 1 in 9 holders is not kept and could loop at rest
        if the cut hides its cell (slack as in onGrid, drop the maxY half,
        a 3x test); clear() leaves the cut nil until pageCut changes; kept
        entries go stale (prune those above the cut at each rebook); a
        self-topped holder ("More ways to practise") flashes once at the
        end of a scroll back; and the gate never proves a real push (FAULT
        unless the book lost parts between push and pop), its lost check
        goes by name, and a slow launch can shoot during the trip.
        16 Oct, design/ward-nits: all five fixed (1e-6 pt slack on the
        guard, entries above the cut pruned at each rebook, a hidden holder
        kept through the drop while moving, the cut kept on clear, and the
        report FAULTs unless home lost parts during the trip; the lost
        check already counted per name, unchanged, and no test pins it;
        ward_shots.sh waits for the trip before the shot). Four new
        homefit tests fail on 0d5a5472 and pass. Independent review (16
        Oct): the code passes (homefit 101 of 101; exactly the four new
        checks fail on 0d5a5472); its only repairs were this note's
        wording. Open for the next review: a row that slides below the cut
        while scrolling is now kept, and in a scratch simulation one later
        held the page's end 3 pt high; with no set to open, ward_shots.sh
        finishes but takes no library pictures. Ward preview 10 (2972ebdf):
        no screen errors, but the new FAULT came up at random (xxl light
        but not xxl dark; SE light and dark; AX5 SE), because the trip
        looked at the book once, 1.5 s after the push, and a busy Mac had
        not always covered home by then. The trip now watches the book up
        to 10 s for a part to leave and pops no sooner than 1.5 s in; the
        FAULT still stands if none leaves. Waits for its Ward preview.
        The check now counts drops (removed and kept below the cut) and
        prints them, waiting for the next Ward preview.
        shots/ward-nits-3: only AX5 SE light FAULTed (removed 0, kept 3,
        every face below the cut). Review U1 (16 Oct) ruled the rule wrong
        there, and its repair N-R1 is in: home counts as covered when a part
        leaves the book, or, when every face booked before the push lies at
        or below home's cut, when one goes away and is kept by it
        (HomeFit.pushCovered, six homefit checks). The integration preview
        (38938158628) FAULTed on AX1, iPad and Pro Max: every part kept, by
        a cut near the page's top (277.75 and 285.83, at rest 1020 and
        768), so home's cut collapses during the push and N-R1 still flags
        it. The report now logs each cut during the trip with the bar, the
        page's frame and the tops behind it, to find what collapses it.
        The preview also re-encodes a recording over 95 MB before
        publishing (shots/ward-island-1 lost every shot to a 134 MB one).
- [ ] 6. Last: the owner's marks on the screens.
- [x] 7. (Done 14 Oct: tools/jev-standin and jev-standin.yml; oath check 30 of
  30, 0 false alarms; NLI model is the TRIAGE_NLI_MODEL repo variable.) An open-source stand-in for Jev (§22a kept only Layer 7, the
  fail-closed oath check, and Layer 6's card/MCQ triage). Plan: Layer 7 from
  our own rules and server/proof.js; Layer 6 as an open cross-encoder or NLI
  model scoring each option, run in batch on GitHub Actions, with its
  thresholds tuned on our own labelled items (§22a: tune on a few hundred
  own labels).
- [x] 8. (Done 14 Oct: server/provenance.js and oath.js; dabt caught 38 of 38
  changed statements; a 3,000-case fuzz found no new false Verified.) The DNA (§16a) and Islamic (§17) briefs as working mechanisms, not
  only cited principles. In use today: independent witnesses (one family is
  one witness), the blind second pass (kinetic proofreading), a sensor per
  error type, retired practice (abrogation), holding back when unsure
  (tawaqquf), explained objections. Missing: each claim's chain (isnad:
  claim, passage, source, retrieval, checker), a source registry (rijal:
  type, date, edition, retraction, funding), shadh and tafarrud flags,
  common-link independence for sources, the conflict-of-interest rule, and
  dabt (numbers, units, population and negation copied faithfully).
- [x] 10. Palette direction 3 (the owner, 16 Oct; task T0055, on
  design/palette-3 from design/ward-states 53ca8795): the owner's neutrals,
  seven section colours, an indigo primary and faded wrong answers, keeping
  the design, every promise and the 0.076 separation gate. An independent
  judge's rulings:
  - Separation: the gate holds accents (words, glyphs, the right-answer
    mark), not fills, and stays whole. The fills are exactly the owner's;
    each section has its own word lightness inside the bands (0.36 to 0.55
    by day, 0.66 to 0.94 by night); OSCE turns -3 degrees (387D4D / 3D8253
    to 3D7C49 / 42814F, about 0.006 in OKLab); no meaning colour moves.
    Least gaps 0.078 by day (textbook/osce, textbook/success) and 0.084 by
    night (questions/danger).
  - tools/ward_accents.py: each row is (name, hue, light L, dark L, fill
    light, fill dark), Questions included; a pinned fill is checked (white
    4.6:1, hue within 2 degrees), never searched; FLOOR (0.07, 0.10), since
    no teal at hue 186 with 0.085 chroma reads 4.6:1 on the paler tiers.
  - Outside any section the look is Cards (WardSection.outside), not
    Questions, or every screen without a section would turn red. The
    default paper ink (5866E5 / A5B6FE) and the control edges follow it, so
    Theatre Blue leaves the app. Questions joins the table at hue 20: its
    ECG grid turns red at the paper's own strengths; the trace keeps the
    ECG red.
  - Two test pins moved: the 12-degree night-hue test is retired (the
    indigo is 8.7 degrees apart in the two modes), and the dark base floor
    goes from 0.015 to 0.010 (#171C24 is 0.0114).
  - Marking follows the owner's rule of 15 Oct ("the wrong should be faded
    and what is right gets the color of the mode used",
    docs/design/identity/routes.md on design/identity): in the quiz's and
    the Lens's option rows, right is in the section's accent, wrong is the
    faded row, struck through, with a small cross, in colours and never
    opacity. The Lens True/False verdict keeps its meaning colours; the
    other success and danger uses (about 30 files) are left as they are.
  - The night relief reads weaker on the darker ground (shade on the base
    1.12, was 1.29; lift-1 highlight against shade 1.28, floor 1.25; rim
    1.55, floor 1.3), and every test passes; the strengths are unchanged.
    If it looks flat in the pictures, that is for the owner.
  - Values, light / dark: background E9EDF2 / 171C24, surface EEF1F5 /
    242B35, raised F1F4F8 / 2E353F, well DDE2E8 / 090E15, hairline CFD7E2 /
    04070B, ink 232C39 / F1F4F8, inkSecondary 536171 / B8C2D0, primary
    5260BC / 5A68C5, primaryInk 4046C2 / A5B6FE, faded DDE2E8 / 353E4A,
    fadedInk 52606F / BEC8D3; AccentColor 5260BC / A5B6FE,
    LaunchBackground E9EDF2 / 171C24. Sections (hue; fill; accent; ink):
    questions 20, C03946 / CB3E4B, 970525 / D98888, C82D40 / F0777A; cards
    274, 5260BC / 5A68C5, 4046C2 / A5B6FE, 5866E5 / A5B6FE; textbook 186,
    227D75 / 258279, 065650 / 0FC8BA, 0E7C74 / 0FC8BA; cases 51, AC5A21 /
    B05C23, 783907 / F48C49, AC5102 / F48C49; osce 149, 3D7C49 / 42814F,
    024B1D / 5DC474, 01712E / 5DC474; audio 307, 8150AD / 8B57B8, 772FAB /
    CD99FE, 9853D0 / CD99FE; ideas 346, B23E86 / BA438E, 9E1071 / E97EBB,
    C74195 / E97EBB.
  - Left outside this task's files: comments naming Theatre Blue in
    WardControls, WardStates and WardSurfaces; tools/make_icon.py, whose
    notes name the old bases (the launch logo is not re-made here);
    LibraryView's `?? .questions` section fallback. The session's Mac run
    takes the pictures.
  - Done (16 Oct): `tools/ward_accents.py --check` up to date (least gaps
    0.078 by day, 0.084 by night); the ward suites and homefit, 7 of 7;
    tests/ward/*.test.mjs, all four; tools/preflight.sh, PREFLIGHT OK.
    design/ward-states had moved to afcbc0b1 (this file only, its step 5
    items), so this step sits after step 8 and the merge stays trivial.
  - Independent review (16 Oct): ACCEPT, no repairs. Ward preview
    38892166844: every device and the states sheets clean, no errors. Its
    pictures could not show the review's item 2 (Questions, C picked and B
    right: B pressed in the accent, C low on the faded face, and by night
    #353E4A reading as stepped back, not lifted), so the Ward preview now
    also shoots quiz-checked. If C reads as lifted, the owner decides.
    Follow-ups: 46 comment lines in 29 files still name Theatre Blue; the
    launch logo still draws "score" in Theatre Blue; the Lens sheet has no
    preview case.
  - Comments (21 Oct, T0070): the comments that named Theatre Blue now
    name the colour each control draws: the section's accent
    (Color.wardPrimaryInk, WardTone.blue, the primary button), a mode's own
    accent where the code draws one (StudySetKind.tint: ModeTile, New
    set's mode tiles, the reading drill's key words in Questions' accent).
    Comments only. Kept, as still true: WardPalette's note that there is no
    Theatre Blue any more and WardLookTests' "when they were Theatre Blue"
    (the past); Brand.mark, which is Theatre Blue (the launch logo is its
    own decision); WardPaletteTests' check label (test code).
  - [ ] The Lens sheet now has a preview screen, "lens" (PreviewExtras,
    LensSheetPreview): a sample nephrology MCQ, answered (A right, the
    rest faded), with its explanation, put straight into the model
    (LensModel.setPreviewAnswer), drawn at full height. The Ward preview
    shoots it on the phone, Pro Max and iPad, light and dark; waiting for
    that run.
  - [ ] Press depth (16 Oct, the owner on the checked quiz, light and dark:
    "the color here doesn't match the mode color", raised and pressed
    buttons read alike, and a wrong pick reads like a right one). Each
    waits for its Ward preview (quiz, quiz-checked, library, new, settings,
    sheet; phone, SE, Pro Max, iPad; light and dark):
    1. The right answer in the mode's colour: Color.ward fixed the section
       into a colour when a view's body ran, so the quiz rows, drawn while
       the app was still outside any section, kept Cards' indigo by day.
       Every Ward colour now reads the look as it is drawn (WardLookNow),
       the root hands the look at rest down as a trait so each is resolved
       again when a shift ends, and the paper reads it too.
    2. Raised and pressed apart: the rim stands at 2, 2.5, 3, 3 points with
       a crisp blur of 2 (reach 4 to 5, under the gap of 8) and a darker
       shade (0.9 by day, 0.85 at night); pressed in sinks the whole of its
       lift's lights (depth 1, was 0.7) with the inner shade a quarter
       stronger; the shade's glide takes 0.21 and 0.26 s (was 0.15 and
       0.18), so it starts in at the speed it had.
    3. A wrong pick against the right answer: it lies flat (no rim) on the
       faded face, ringed in the faded ink (3.70:1 or more on the face, the
       cards and the base); at night the face is a plain grey #40444B,
       1.46:1 lighter than the cards (was blue-grey #353E4A, 1.32:1), the
       faded ink 5.77:1 on it; by day as it was. The right answer keeps its
       section's ring, pressed in at the new depth.
    Done (16 Oct): the ward suites 4 of 4 and tools/preflight.sh,
    PREFLIGHT OK; on 33b60aea the new tests fail (wardrelief 3,269 of
    12,135 checks, wardpalette 2 of 206, wardlook does not build).
  - [ ] Mode tile rings (16 Oct, the owner on New set: "make each button ring
    has the color of its corresponding mode"). Each kind's tile on New set
    rings in its own mode's section ink (Questions red, Cards indigo,
    Textbook teal, Cases orange, OSCE green, Narrate purple), light and dark;
    waits for its Ward preview (new; phone, SE, Pro Max, iPad; light and dark).
  - [ ] Each mode's colour plain to see (21 Oct, the owner: "colors don't match
    the mode" and "the mode colors don't change"; task T0074): one mode, one
    colour on home and category pages with row icons taking the section on
    show; New set takes the chosen kind's section with mode tiles keeping
    their own glyph and accent name; ground matte base takes a linear-light
    wash of the section on show (0.06 day, 0.10 night) shifting with the
    look's glide, while the launch opening keeps the neutral base until
    hand-off; waits for its Ward preview.
  - Deck island continuity and rounded corners (the owner, 16 Oct; task
    T0065): any place with a line across the opening (quiz bottom deck,
    header line) turns down into the outer line along a circular arc
    tangent to both with the panel's corner radius, matching the iPhone
    corner radius, with deck slab top corners rounded to meet the arc.
    The Foundation geometry (`WardEdgeCorner`, `WardEdgeJoin`, `WardEdge`)
    is in and tested (`wardrelief` suite); its drawing is the next task.
    - T0066 draws every deck and scroll edge into the frame, with clipped
      island strips, base-filled header pockets and rounded slab tops.
      An iPad's frame, moved home opening and islands take its 18 pt
      corners, including in multitasking windows. Awaiting the Ward preview.
    - Review U1 (16 Oct): REPAIR I-R1, in: the fold button's icon grows
      with the text up to the largest size its 44 by 28 pill holds (xxxLarge),
      on every deck, and shows in the Large Content Viewer past that; the
      fixed 17 pt on a joined deck was an accessibility regression. The
      integration preview (38938158628) shows quiz, quiz-folded and
      quiz-scrolled joined into the frame on the phone and the iPad, with no
      doubled ink where the arcs meet the frame's line. Open, the owner's
      call: a joined deck's slab draws flat, its soft relief clipped to the
      slab (WardSurfaces.swift `face.clipShape(shape)`); keeping it means a
      relief mask past the slab by its reach, cut only by the island.
    - T0073: recordings of the island's motions (deck folding, push and back)
      added to GraphPreviewUITests.swift; wait for the Design preview with
      only=testIsland.
    - T0076 (21 Oct): testIslandPushAndBack's swipe from the screen's edge
      did not go back because the page stands 16 pt in from the window
      (SkyRoot), so a touch at the edge landed on the paper, outside the
      navigation stack and its edge pan (an app bug; the quiz's More menu in
      the recording was the test's next step, run after the failure). Now
      the paper's leading gutter hands its touches to the page (WardEdgeReach)
      and the test is unchanged. And, the owner: "only on the upper side":
      the scroll edge's line under a page's header and its turn-down into
      the frame are gone on every page (wardScrollTopEdge removed); the
      deck's line and join at the bottom and the frame's ring are unchanged.
      Waits for the Design preview with only=testIsland.

### The launch mark (design/launch-anim), 15 Oct

- The owner, correcting an earlier relay: "i meant only the diaphragm i want
  the jagged parts fixed in both". Decided: only the light mark's blue
  chest-piece ring stays. Still open: the two drawings' shapes, which stay
  as they are for now (not the owner's choice).
- [x] The grey tube by night (Claude-Code 33f282f: 06-grey-flat-dark for
  the launch, icon-dark for the icon) and clean cuts for both marks and
  both icon layers: tools/make_launch_logo.py reads the mark by its colour,
  the chrome's rim included, and draws the outline with sub-pixel coverage.
  tests/art/clean-edges.test.mjs (fails on fb24d0e0's art) and
  tests/art/no-blue-tube.test.mjs check every size.
- [ ] Sent back to be redrawn: the dark launch drawing's thin blue line
  where the grey tube meets the chest piece's stem (the day drawing has
  none); the blue-tube test allows only that line until it is fixed.

- [x] A4, the opening's hand-off hold (final attempt, task launch-a4): the
  Launch recording 38723188012 on 446bbb36 measured gaps of 115 and 209 ms in
  the dark takes. Cause: the paper frame's Canvas redrew every frame from
  +0.73 s to +1.95 s, and the title's layer changed width as its letters
  spread. Fix: the paper at rest is one drawing that never changes during
  the hand-off (WardPaperRest), the cut is a Core Animation mask posed by a
  transform (WardPaperCutView), and the title draws one invisible box so its
  layer keeps one size (LetterSettle). Tick it when the push's Launch
  recording shows a gap of 100 ms or less in every light and dark take; if
  not, the next step is an advisor review, not more tuning.
  - Merged with the integration branch; awaits its Design preview and Launch recording.
  - Attempt 4 (a3f7477e, Launch recording 38768221249): dark 51 and 64 ms,
    light take 2 85 ms, but light take 1 303 ms at +1.22 s.
  - Advisor review (task T0046), applied here together with the owner's
    "remove the ring around the outer edge": the outer opening loses its ink
    outline (button rings, shadows and the chest-piece ring stay); one Core
    Animation paper sheet now runs from the warm-up frame through rest, so
    the mask and picture are composed before the reveal instead of first at
    +0.79 s; and the title draws its glyph slices at rest too, so slice
    drawing is warm before the first letter moves. The cause of the 303 ms
    take is a hypothesis until the recording shows it: if a take still
    holds over 100 ms, sample that cold take before any further change.
    The opening now ends on the ringless home with the same sheet, so
    there is no renderer swap at the end.
  - The advisor's fix (eb677f7c, Launch recording 38782361711): light 107
    and 85 ms, dark 96 and 91 ms. The 303 ms hold is gone, but light take 1
    still holds 107 ms, ending right as home goes still (+2.05 s). The
    recording now adds a third take, profiled with spindump (every thread's
    stack each 2 ms, not judged), and re-measures the two judged takes on
    the same code. Next: read what the main thread does in that take's
    longest hold, then fix that cause only.
  - The profiled recording (1a4fa025, 38785473364): light 117 ms at +0.94
    (35 refreshes, the Mac's load average 497) and 87 ms at +1.40 (load
    424); dark 50 ms at +1.56 and 126 ms at +1.03; the profiled take 69 ms
    at +1.62 (load 303). The holds now fall at a different moment each
    take. spindump came too late to show them: it attached 2 s after the
    app started and prints no time per stack. It does show the first frame
    (UIApplication's first commit, laying out the hosting view) taking
    about 139 of 820 samples on that busy Mac. The dark film was lost: the
    publish retry tried to check out the branch a second time, which git
    refuses while the first attempt's worktree holds it; the retry now
    works detached and pushes HEAD. Next: the advisor judges app or host
    before any change to the app.
  - The advisor's ruling: undetermined, leaning to the runner (the lost
    refreshes are spread through the window, and the light takes rank by
    load), though each long hold sits near an app event (just after the
    hand-off, or as home goes still). So, before any change to the app,
    each judged take now waits until the runner settles: the 1-minute load
    under 3 x its cores, read every 15 s, at most 5 minutes, with the load
    and "settled" or "unsettled" written beside each readout. The rule is
    fixed in advance and the same for every take, and the 100 ms gate is
    unchanged. The profiled take is gone (spindump can't time a hold). If a
    hold over 100 ms survives on a settled runner with full refreshes, it
    is the app's: then os_signpost intervals round the hand-off, read back
    with log show --signpost.
  - Diagnostics before any change to the app (no change to how the opening
    or home look or behave, the 100 ms gate unchanged): a recorded opening
    now also writes, after the old fields, `gaps=` (each gap over 50 ms:
    its end, length and the main thread's CPU time across it), `interval_ms=`
    and `marks=` (hand-off, home's first appearance, and the start..end of
    home's loads: due cards, the round's plan, the tiles; LaunchDiagnostics,
    WardHome). A gap with CPU near its length is the main thread working
    (the loads or drawing); with CPU near 0 it was waiting (the runner, or a
    lock). A control take with home's loads stood in for (since removed) ran
    after each judged one. The settle wait is replaced by a fixed 30 s sleep,
    and the timing file now has mdutil and the busiest processes round each
    launch.
  - Glows experiment (run 38812510377; the flags are removed again, see
    the next item): the control take after each judged one drew every Ward
    light as a 1-pt rim with no blur, three judged takes per mode. Gap in
    ms / refreshes, by take:

    | take | relief on | relief off |
    |---|---|---|
    | light | no readout; 42/62; 83/46 | 33/74; 48/59; 65/71 |
    | dark | 128/56; 54/61; 61/57 | 38/70; 33/73; 44/71 |

    All six relief-off takes passed with 59-74 refreshes, even at a higher
    runner load than the relief-on takes; relief-on failed twice (in the
    no-readout take the app still used 92% CPU 23 s after launch). So the
    per-frame blur of the relief lights is the cost: SwiftUI redraws every
    face's shadow blur each frame while home's parts change scale.
  - The ruling: draw the relief lights once, with the same look, instead of
    every frame. Done in this change (not yet seen in a recording):
    - [x] Each relief face is drawn by one drawing code (WardReliefDrawing,
      WardPressDrawing in WardSurfaces) that runs live or into an image
      (ImageRenderer, at the display scale, padded by the lights' reach;
      WardLightImages). A raised or inset face, and a press face at depth 0,
      show that image as a stretchable slice; the live drawing stays for a
      press in motion or held, a fill that is not a colour, a shape that is
      not a rounded rectangle, capsule or circle, and wardUnlit / flat faces.
    - [x] The slicing and the key are Foundation-only (WardLightSlice) with
      Linux tests (suite wardlightslice): reach per look, caps = pad + the
      corner's curve (1.53 x the radius, continuous) + reach, a capsule keyed
      by its height, a circle by its diameter, a side shorter than two caps
      and a core drawn whole and keyed by its size; the tests draw both with
      a Gaussian and check the stretched slice equals the larger drawing to
      within one 8-bit step, at every lift, raised and press.
    - [x] No image is made in the hand-off window (LaunchStage.handingOff,
      from the splash starting the opening until home is still): home is
      drawn whole under the splash (warm), which makes its styles; a style
      asked for in the window draws live and is made when it ends
      (WardLightImages.catchUp); the readout's marks show `relief-late` if
      that ever happens on a normal launch. A light/dark switch finds the
      other scheme's images made at rest (or makes them in the same frame);
      the swap is one step, no opacity.
    - [x] The experiment scaffolding is removed: `-uiPreviewStubHomeData`,
      HomeStandIn, homeDue, `-uiPreviewNoGlows`, and the workflow's control
      takes. Kept: three judged takes per mode, the fixed 30 s pause, the
      readout's gaps/cpu and marks (now also `relief` loads), the snapshots
      after each take, and the 100 ms gate as it was.
    - [x] Tick the item when the push's Launch recording shows 100 ms or
      less in every light and dark take. Check by eye that raised and inset
      faces, and buttons at rest, look as before (the image sits where the
      live face was; a Mac run was not possible here).
  - Ruling #4 (the judge, after run 38826276378, whose cached takes did no
    better than the live relief: light 106/57, 64/56, 55/48 ms/refreshes,
    dark 129/50, 66/43, 90/51; no `relief-late` mark, home's pictures
    identical before and after, so nobody could tell whether the cache drew
    at all): count, fix, then one decisive run.
    - [x] Count. The readout's last field counts every relief face on screen
      when home is still, once per take, by how it was drawn, and the images
      made before the hand-off: `relief=cached:12,live:plan@0x0:1 made=15/42ms`
      (`failed=N` after it if an image could not be drawn). Live tags:
      `shape` (uncovered shape), `fill` (not a colour, or no RGB), `plan@WxH`
      (no slice plan for that size), `failed` (render failed), `late` (asked
      for inside the hand-off), `press` (in motion or held), `none` (no
      lights to draw: flat, unlit, or lights not lit), `empty` (a box of no
      size), `off` (the relief-off take). WardReliefCensus (Foundation-only,
      tested), WardFaceToken, WardLitFace; LaunchStage.writeReadout.
    - [x] Fix. Covered now: a readiness ring's groove (WardAnnulus, the one
      shape on home that fell through as `shape`), and a circle in a box
      that is not square (drawn at its shorter side, in the middle, as live).
      A face smaller than its slices was already drawn whole at its own size
      (keyed by its pixels). A render that fails is no longer left live for
      good: it falls back to the renderer's CGImage, is tried again outside
      any face's drawing (three attempts) and counted in `failed=`. Not seen
      on a Mac: whether ImageRenderer ever fails here is for the run to say.
    - [x] The relief-off switch is back for the recording only
      (`-uiPreviewNoGlows`: every Ward light at radius 0 as a 1-pt rim, the
      ink edge and colours kept, drawn live, the cache bypassed). The Launch
      recording alternates, per mode, a cached take and a relief-off take,
      three of each. Cached readouts: film/handoff-$MODE.txt, gated as
      before; relief-off: film/handoff-$MODE-control.txt, not gated.
    - [x] The decisive run, and the decision rule, fixed in advance: a cached
      take counts only if every relief face with lights in the window drew
      from the cache (no `live:` tag but `none` and `empty`, no `failed=`);
      the relief-off takes must pass as in 38812510377 (59-74 refreshes, no
      gap over 100 ms) or the run is void. Three light and three dark
      counted passes (gap 100 ms or less, 55+ refreshes, same look) close
      the task and keep the cache. Otherwise the cache is reverted in one
      commit and the main-thread rule (narrower) is tried.
    - Closed by Launch recording 38837815702 on 52d7e26b (38835807482 before
      it was void: a relief-off light take at 102 ms / 66). Every cached take
      read `relief=cached:12`. Gap in ms / refreshes, by take:

      | take | cached | relief off |
      |---|---|---|
      | light | 37/74; 33/74; 55/59 | 34/73; 17/75; 74/56 |
      | dark | 40/66; 41/65; 51/55 | 17/75; 64/62; 47/63 |

      Same look: home's pictures on shots/relief-after-2 (the cache drawing)
      are byte-identical to shots/relief-after's (ca93de8b, where faces still
      fell back live), and differ from shots/relief-before only where those
      did (the date, and Start's edge under the dock). The cache stays; the
      relief-off take stays in the recording as its standing control.
- [x] Before design/launch-anim goes to personal: testDesignTour loses the
  app on its first attempt, at the dock switch (DesignTourUITests.swift:483;
  an assertion in UICollectionView's nested visible-cells update, called from
  SwiftUI's list), in all three Design previews of this branch (2465e89a,
  ca93de8b, 52d7e26b), and testStraightLines finds no examples banner
  (GraphPreviewUITests.swift:424) in all three. Neither fails on the Design
  previews of design/neurons-depth, which comes from personal. Root cause
  first, then the fix.
  Root cause (independent review): LaunchEntrance wrote its frame to view
  state from onGeometryChange for good once home was at rest, and it wraps
  whole groups of the list's rows, so each write redrew every row, which
  re-sized and moved them and wrote again: a loop from geometry to state to
  layout. The fix keeps the frame in a plain object (LaunchSpot), with a
  source check in LaunchOpeningTests. Tick when the Design preview of the
  fix passes the tour on its first attempt and testStraightLines finds the
  banner, and the Launch recording shows the readout and gate unchanged.
  The Design preview of that fix (6dd59b90, run 38846916363): the iPhone
  still loses the app after the dock's OSCE tab and still finds no banner
  (the iPad passed both, as it had before), and the Launch recording is
  unchanged. A second fix (183932ad: WardLightImages making a missing
  image on the next turn instead of inside a face's layout) made the iPad
  fail as well and changed the relief count from cached:12 to cached:11,
  so it is reverted.
  Root cause (a second independent review, 16 Oct): LibraryView put
  LaunchEntrance around modesSection and listBody, and each of those yields
  several Sections, so SwiftUI stacked every Section below the round card
  into one List row (the accessibility tree shows one cell from the set
  rows to examplesBanner, and the screenshots one tile with centred
  headings). On the iPhone that row is about five screens tall and its
  self-sizing never settles: the tour dies at the first accessibility
  snapshot after the dock switches page, and the swipes stall before the
  banner. On the iPad the row is short enough to settle. Fix 2's iPad
  failure was something else: a face switching from live to cached
  re-created the recording terms' agree button mid-tap, and the test kept
  tapping its corner, outside the capsule.
  The fix: the entrance comes off the two builders and goes on each row's
  own view (the set rows, each grid, the section headers, the build-session
  and examples buttons, the "Across the app" rows), never on a Section, a
  ForEach or a builder of several rows, with source checks in
  LaunchOpeningTests. Tick when one Design preview of it
  passes the iPhone tour on its first attempt (03-library-osce and
  04-library-audio), testStraightLines finds the banner, the accessibility
  tree shows one cell per row, the iPad passes both, and the Launch
  recording keeps every gap at 100 ms or less with the relief readout
  cached:18, live:empty:1, live:none:5, made=12 (each row now draws its own
  tile; the 16 Oct review set this readout). Recording: passed, run alone
  on eaac1d87 (38869778510, attempt 2): every gap 17-89 ms, controls
  included, and that readout on every take. A busier Mac had failed the
  first attempt with relief off too, so the runner, not the change, was at
  fault. Design preview 38869779008 (eaac1d87): the iPhone tour passed on
  its first attempt, with 03-library-osce and 04-library-audio not merged
  (the example set on its own tile, PRACTISE and TOOLS left-aligned, the
  iPhone's tools two across); testStraightLines found the banner on both
  devices; the iPad passed both. The accessibility tree is only published
  when a test fails, so those screenshots stand for "one cell per row".
  The iPad's testLinkLength failed once there (a simulator tap
  cancellation; a test-only follow-up, below).
- [ ] After that, from the same reviews, each with a Launch recording:
  WardRowTile's entrance only on home, not on the thirty other screens that
  use the row background; WardLightImages evicting its oldest images
  instead of clearing all 256 at once, and caching no size while it
  animates; and each live/cached switch (WardLitFace, WardPressRelief,
  WardReliefFace) as one structure with both layers and an opacity switch,
  so a face never becomes a new view, with a new accessibility node, in the
  middle of a tap.
- [ ] Test only: GraphPreviewUITests (about :357) taps the Look menu's item
  again when linkLengthBar has not appeared, the way the tour retries its
  taps; the iPad's one failure there was the simulator cancelling the tap.
- [ ] Home's name as the owner's logo, and smaller text on home (the owner,
  on the first IPA): BrandLogo (Foundation-only, tested in brandlogo) picks
  stethoscore-logo-dark.png at night if present, else stethoscore-logo.png,
  else nil; the logo is added to the root of the built app's bundle after
  build and is never committed. HomeHeader.nameLine fits the logo (or the
  typed name in a box of the same 1449 x 447 aspect and 72 pt default height,
  56 to 112 pt, scaled down when narrower) beside the ECG squiggle as one
  "Stethoscore" header accessibility element, and LaunchStage uncovers the
  logo from left to right on the same clock and span as the typed letters
  with the logo's frame as the title target. On home only, every text style
  steps one Dynamic Type size smaller. Waits for its Ward preview and Launch
  recording.

### The owner's answers of 16 Oct: retrieval for proof, and fact chains

The owner asked for advanced retrieval (RAG) and for a layer that turns a
patient story into small facts, each one checkable (D6). The brief, with
acceptance A1-A27 and gates G1-G10 fixed before any change, is
docs/verification/rag-plan.md. The owner's answers to it: deploys "if they
pass then go"; the proposer "its ok"; USPSTF stays out; D6's grade "make it
checked and the human step optional for later as it takes so much money and
effort"; the openFDA key "remind me later after all tasks finish".

Each phase: tools/preflight.sh, its bench against the fixed gates, an
independent review, a merge into personal, then the Worker deploy.
- [ ] T0. The bench first (design/rag-bench, no engine change): proxy mode
  (branch code without a deploy), retrieval set R with mechanical labels,
  the proof-only bench P, and the baseline at 2b7ef11e.
  Built 16 Oct (tools/verification-bench: proxy.mjs, retrieval-set.mjs,
  proof-only.mjs, labels/ with SHA256SUMS; tests in bench.test.mjs).
  Repaired 16 Oct after review (T0054): drugs by the bench's own RxNav and
  openFDA test, the FDA oracle past the first hit (salt-only drugs counted
  apart), MedlinePlus from its full XML, real vignettes (25 MedQA and 25
  MedMCQA case stems), nDCG@5's ideal holds the oracle, runs read the stored
  label inputs, --stub never goes live. An official document exists for 44
  of R-dev's 150 items and 21 of R-test's 90. Samples of 20 (R-dev; R-test):
  official recall@5 micro 16.7%; 16.7%, macro 11.1%; 38.9%; key-document
  recall@5 0 of 2; 0 of 3; label-2 documents outside the oracle 0; 0. P
  proved 0 of 20 (no failed lookups, no false proofs). In independent
  review; then the full R and P runs and the proxy baseline (at most one a
  day). Part B (A9-A14) done; worst-batch CPU fixture measured warm 3.6 ms, cold 78 ms.
- [ ] T1. D0: official recall for proof and a per-source quota in fusion
  (design/official-recall; 0 neurons).
- [ ] T2. D6: fact chains, the vignette route's real proposer generalised
  (design/fact-chain). FACT_PROPOSER stays off until A14-A16 pass, then on.
  A fully proven chain backs Checked; Verified also needs the owner's
  sign-off by content hash, which is optional and later (no sign-off screen
  now, but the hash binding stays).
- [ ] T3. D1-lite and D3: a BM25 filter, then one keyless corrective
  rewrite (design/evidence-filter; 0 neurons).
- [ ] T4. D2: lecture passages per claim, on the device
  (design/lecture-passages). They never back anything.
- T5 (a model reranker) and T6 (a dense leg) only when their triggers fire
  (A26).

### The core sciences (asked 29 Oct)

The owner asked for tools for the core medical sciences: anatomy as a 3D
reference (muscle, bone, organs, vessels, nerves), physiology with rendered
explanations, biochemistry, pathology, microbiology, immunology, genetics,
every body system and the other sciences, "ALL FROM FREE FOR COMMERCIAL USE
SOURCES ... WITHOUT USING ANYTHING WITH A LICENSE".

Read as Chat-me brief §23f §3: ship only public domain, CC0 or CC BY,
checked per source and credited on the Sources screen; CC BY-SA, ND, NC and
unclear licences are refused. Anything else may only inform, never be copied.
Facts are written fresh for the app; identifiers point to open databases
(Reactome and Cell Ontology, CC BY 4.0; NCBI Taxonomy, public domain).

Branch: the session branch claude/stethoscore-medical-sciences-isw7di (from
personal e433ca1); design/sciences for the App build and preview/sciences
for screenshots.

- [x] S1. The engines, Foundation only, in ios/RedPen/Shared/Sciences, with
  suites sciencephys (110 checks) and sciencelife (123 checks):
  - Physiology.swift: Nernst and Goldman, Hodgkin-Huxley (RK4; TTX, K block
    and hyperkalaemia), the oxygen curve (Severinghaus, Kelman shifts,
    fetal), Starling forces and four kinds of oedema, the alveolar gas
    equation, renal clearance and FENa, haemodynamics.
  - CardiacCycle.swift: time-varying elastance with a three-element
    Windkessel and quadratic (Bernoulli) valves; ten presets (normal, the
    four valve lesions, systolic and diastolic failure, hypertension,
    haemorrhage, exercise), each landing in textbook ranges.
  - AcidBase.swift: the stepwise blood gas (Winter's formula, compensation,
    albumin-corrected gap, delta ratio).
  - Biochemistry.swift: Michaelis-Menten with three inhibitions, Hill, and
    eight pathways step by step (glycolysis, PDH, TCA, beta-oxidation, urea,
    gluconeogenesis, pentose phosphate, haem).
  - Genetics.swift, Pharmacokinetics.swift, Biostatistics.swift,
    Microbiology.swift (39 organisms and an identification key that reaches
    each once), Immunology.swift.
- [x] S2. The licence ledger, docs/sciences/sources.md: what is in the app,
  what passed for later (bones, muscles, nerves, images, data), what was
  refused and why, what is unverified. ContentSources credits the HRA atlas
  (its line kept word for word with Resources/Anatomy/SOURCES.md by the
  credits suite), UBERON, Cell Ontology, Reactome and NCBI Taxonomy.
- [x] S3. Anatomy: tools/anatomy_atlas.py turns the Human Reference Atlas's
  male reference organ set v1.10 (united-male: one Visible Human body, CC BY
  4.0, pinned by SHA-256) and its crosswalk into Resources/Anatomy: 32 parts
  across all eleven body systems, 863 structures, about 334,000 triangles,
  3.2 MB, the same bytes every run. Labels and UBERON ids from the crosswalk,
  checked against each mesh: wrong ones corrected (CORRECTED), the brain
  mirrored (its left half sat on the body's right), three pairs' sides
  swapped back. Reader Shared/Sciences/AnatomyAtlas.swift, suite
  anatomyatlas (sides, bounds, winding, labels, search). In the Xcode
  project and the Playgrounds package as a folder, like the Earth maps.
  Gaps, with the CC BY candidates found (SOURCES.md there):
  - [x] S3a. Skull, ribs, shoulder girdle, humeri, in both bodies
    (tools/anatomy_gaps.py, called by anatomy_atlas.py with --skull and
    --ct): the skull from NIH 3D 3DPX-020591 (the Visible Human Male's own,
    CC BY 4.0; 13 bones, paired ones split), fitted on the man by his eyes
    and upper teeth and carried onto the woman by a warp of her head; the
    rest meshed from two TotalSegmentator v3.0.0 CT scans (Zenodo
    22688904, CC BY 4.0), s1803 (a man of 40) and s1764 (a woman of 32),
    each carried into its body by a thin-plate warp fitted on 41 shared
    bones and organs. Repairs, each checked by rendering: the skull kept
    under the skin (at most 5 mm in), the shared Allen brain scaled
    (0.92 for the man, 0.91 for the woman) to fit inside the skull, the rib cage widened round the
    chest's axis until the lungs, heart, liver, spleen, kidneys and colon
    sit inside it (16.9% of rib points were inside organs, then 0) but
    never past the skin, each shoulder turned down about its
    sternoclavicular joint under the skin, each humerus laid along the
    skin's arm. The forearm and hand bones followed (S3f); the foot bones
    are S3g.
  - [x] S3b. Named muscles from TotalSegmentator: gluteus maximus, medius
    and minimus, iliopsoas and the deep back muscles, both sides, both
    bodies (a closer warp of the pelvis, then pushed off the bone); with
    them the thyroid and adrenals (a new system, endocrine), the
    oesophagus and stomach. The atlas is now 44 parts and 932 structures
    for the man, 45 and 966 for the woman, about 460,000 triangles each,
    9.0 MB; the same bytes every run (the scans' masks pinned by digest).
    The card says when a structure comes from a scan, fitted to the body.
    Catalog topics added: the skull, the shoulder girdle and arm, the hip
    and back muscles, the oesophagus and stomach; the endocrine topic now
    opens the thyroid and adrenals. The rest of the muscles
    are still to be drawn for the app.
  - [ ] S3c. Peripheral nerves: no clean source (every rich set derives from
    BodyParts3D or Z-Anatomy, CC BY-SA); to be drawn for the app.
  - [x] S3d. Two bodies (owner, 29 Oct: "every single thing should be 2
    versions male and female"): the female reference organ set v1.10 (the
    Visible Human Female, CC BY 4.0, checked in its release metadata) added
    beside the male; manifest format 2 with `bodies`, files
    male-<part>.atlas and female-<part>.atlas, 33 and 35 parts, 865 and 900
    structures, 7.5 MB in all. The woman adds the breasts (fat a new tissue,
    half see-through), ovaries, uterine tubes, uterus, vagina, their
    ligaments and the sternum; the omentum is in both. The female crosswalk
    checked side by side against the meshes: sides swapped back (inferior
    pulmonary veins, round ligaments), liver segments, LAD, dural sheaths,
    hip bones, breast fat renamed; her sixth lumbar vertebra named as the
    normal variant; the placenta (outside the body) left out.
  - [x] S3e. Mesh repairs, found by rendering single-sided as the app draws:
    the femur's lower end had holes where the organ sets keep its condyles
    apart (folded back in: with its cartilage a closed solid, 0 open
    edges); cracks between the lung's segments and other pieces that meet
    (simplified with open edges kept: 2 and 10 open edges left of about
    1,700 and 2,600); stray debris left out and each piece simplified on
    its own above a floor, so cartilage rings and breast lobules hold
    their shape; the spleen's diaphragmatic surface and the female liver's
    bare area kept (each closes a hole); solid tissues drawn double-sided,
    so a vessel's cut end shows its inside. The suite checks each.
  - [x] S3f. The forearm and hand bones, 22 per arm (radius, ulna, the
    carpus as one structure, five metacarpals, fourteen phalanges), found
    by density in the CT itself (tools/anatomy_limbs.py; TotalSegmentator
    segments nothing below the humerus): the man's left from s1880 (a third
    scan; his own scan's hands lie outside it), the woman's right from her
    own s1764; the other side is the mirror image. The bone traced along
    each finger, the fingers named by where their metacarpals lie, the
    joints read from the CT straightened along each finger, each bone grown
    from seeds by a random walk, a tunnel left through a bone closed. Posed
    into the skin: each humerus stretched along its shaft (at most 20%) so
    its elbow divides the arm as the scan's does (man x0.98 and x1.03, woman
    x1.13 and x1.20), the forearm set on it and aimed at the skin's wrist,
    turned so the knuckles lie as the skin's do, each finger laid joint by
    joint along the skin's. Left outside the skin: a fingertip's 4% (man),
    the woman's right thumb metacarpal 3% and her mirrored left one 20%
    (the skin's thumb is thin there): fixed in S3g's build, the thumb now
    turned at its base (at most 20 degrees; hers 8) until it lies in the
    skin's, leaving 3% of her left radius outside. The atlas was then
    976 structures for the man and 1,010 for the woman, 9.0 MB.
  - [x] S3g. The foot bones, 26 per foot and the great toe's two sesamoids
    as one structure (tools/anatomy_feet.py; the Zenodo 5192130 CAD foot is
    not used): the woman's right from her own s1764, the man's left from
    s1767 (a man of 56; his own scan and s1880 end above the toes), the
    other side mirrored. Found as the hand's are, the toes' joints read
    along their rays, the tarsal bones along each metatarsal's straight
    line, the talus and calcaneus along the tibia's axis (the tibia's
    pieces kept: a young tibia's cortex is denser than the metal filter
    allowed). Posed into the skin: set on the body's tibia and fibula at
    the ankle (fit 5 to 6 mm), sized to the skin's foot (man x0.96 and
    x0.97, woman x1.12 and x1.05), turned and sized within bounds until the
    bones lie inside, each toe bent at its joints and, where the skin's toe
    is shorter, shortened (at most 20%; the man's right second toe x0.81).
    Outside the skin: none. The skin's heel pad is a lying body's, spread:
    the skin reaches 2 to 4 cm behind the heel bone. In the build with
    the thumb fix (S3f): 1,030 structures for the man and 1,064 for the
    woman, about 499,000 and 509,000 triangles, 10.0 MB. Topic: ankle and
    foot. The suite checks 27 foot bones a side, each with its UBERON id,
    the talus at the tibia's lower end, the heel below it, the toes in
    front and the great toe on the inner side.
  - [x] S3h. The woman's hip bones: her reference set's "hip bone" is the
    ilium alone, stopping 1 cm above the femoral head (no pubis or
    ischium, so no front to her pelvic ring). Now her own scan's whole hip
    bones (TS_hip_L and _R, "left/right hip bone", UBERON:0001272) stand in
    for it (anatomy_gaps.whole_hips): each fitted by a similarity to her
    ilium and her femoral head (x1.08 and x1.05, turned 8 degrees; within
    4 mm on the ilium, 1.4 mm at the head), then the two pubic bones eased
    together at the midline (8 and 17 mm; nothing 7 cm away moves). The
    crosswalk's "compact bone tissue" for the ilium, ischium and pubis is
    now named and given each bone's own UBERON id, in both bodies. The
    pelvis's warp (the hip and back muscles) now also fits the femurs'
    tops and the centres of their heads, so the muscles meet the hip joint.
    The suite checks that each body's hip bones reach well below the
    femur's top and that the pubic bones meet at the midline.
  - [ ] S3i. The elbows, the shoulder girdles and the skull. The tools are
    committed; the atlas is not yet rebuilt with them, so the suite's new
    checks, the credits and SOURCES.md wait in the working tree for it.
    Elbows: tools/anatomy_elbows.py finds each elbow whole in a scan that
    holds it (the man's left in s1831, the woman's right in her own s1764)
    and joins it to the hand scan's forearm; that humerus takes the body's
    place, and the forearm reaches the skin's wrist by turning at the
    shoulder and bending at the elbow (tools/anatomy_limbs.py pose). In a
    test build every humerus meets its scapula, ulna and radius within
    3 mm. Shoulder girdles: each side's clavicle and scapula one rigid
    piece, both sides at one scale, settled on the trunk
    (anatomy_gaps.settle_girdles). In the test build the woman's two sides
    came out mirror images within 12 mm (clavicles) and 21 mm (scapulae),
    where the warp had left 39 to 57 mm; the man's left girdle rests higher
    than his right, as his own skin stands 8 to 24 mm higher over the left
    shoulder. Next: fit each girdle to the body's own Visible Human CT
    (both whole-body scans are on hand), which shows where the bones lie.
    Skull: each body's own, meshed from its Visible Human head CT
    (tools/anatomy_skull.py; NLM's terms: no fees, credit "Courtesy of the
    U.S. National Library of Medicine"), with the NIH model naming the
    bones and standing in for the plates too thin to mesh. The model's
    jaw is fitted on its own to the CT's (the woman's lies 5 mm from where
    the warp carries the man's), then the whole model is bent onto the
    CT's thick bone. The blend (anatomy_skull.blend), from trial renders of
    both heads: the CT's bone is kept wherever it covers the model's
    surface within 4 mm (over 70% of the surface round a point; this keeps
    the woman's thinned parietals, which the old thickness-only rule
    patched with the model) or is 2 mm thick or more within 4 mm (this
    keeps the woman's chin, which the cover rule alone dented: her jaw
    sits about 2 mm off the model's), but not within 4 mm of the organ
    set's teeth (there the CT's own dense teeth made their sockets' thin
    walls count as thick, and they came out as a strap along the woman's
    back teeth); elsewhere near the model, its bone stands in. The face (within 8 mm of the model's maxillae, zygomatic,
    nasal, lacrimal, ethmoid and palatine bones and vomer, over 5 mm from
    its others) is the model's whole: the woman's facial plates, thinned
    at 59, came out of her CT as lace under every CT rule tried. The
    meshed surface is smoothed by Taubin's method (ten rounds), so the
    grid's steps go and the relief stays. The card says which bones are
    the model's (AnatomyStructure.modelFace). Known: thin lace arcs remain
    at the orbits' roofs (the frontal's orbital plates, not in the face's
    zone): on the woman they are the man's model roof, carried onto her,
    standing a little off her own; the man has small holes there. Tried
    and dropped: adding the model's thinnest frontal plates to the face's
    zone (the woman's arcs grew; nothing changed for the man). The
    simplifier (anatomy_atlas.simplify_piece) now goes gently first
    (fast_simplification's agg 3, then 5, 7 and 9 only where a pass stops
    short of the budget): agg 9 alone left fans of slivers that shaded as
    spikes across smooth bone (on a test sphere at one count, 3.4% of the
    triangles under 15 degrees at agg 9, 0.1% at agg 3; twice the
    triangles at agg 9 were still faceted). It changes every part. The
    rebuild with --vhct is in (4 Nov: 551,512 triangles for the man,
    564,764 for the woman; the CT skull 80,000 a body). Two things it
    showed, fixed in the tools for the next build: a ledge round the man's
    vault, 35 mm below its top, where one slice of his CT lies 4.2 mm to
    one side of both its neighbours (anatomy_skull.steady moves such a
    slice back; the woman's has none), and faint rings on the top of the
    vault from the 1 mm slices (anatomy_skull.level smooths thick bone
    along the slices' axis only). Where three or more of the skull's
    bones meet, welding could leave two of them 52 degrees apart (a and c
    each agreed with b, not with each other); vertices that face alike
    are now joined through one another. The suite's skull curvature check
    reads the vault's outer face (the CT's skull has its inner table,
    which hollows round the brain, so the whole's median is near 0).
    Still uneven, for the next build: the girdles (the woman's left
    scapula 33 mm higher and further back than her right, mirrored; the
    man's clavicles 11 degrees apart), so the suite's mirror-image check
    for them waits for it; and the man's left ribs (S3l). The CT skull is
    now the target the scanned skull is placed on, not drawn itself (S3m).
  - [x] S3j. The atlas's look (the owner, 4 Nov: "the texture is too
    artificial and artifacty and isn't seamless and has sharp borders that
    don't exist in real bones"). Each part's structures are shaded as one
    surface (AnatomyMesh.normals(welding:)): where a bone is cut into named
    pieces, the vertices at one place take the normals of every piece
    round them that face within 70 degrees, so the cut no longer shows as
    a line (it had: a median of 29 degrees between the skull's bones, 19 to
    21 between the kidneys', spleen's and vessels' pieces). Physically
    based materials, a roughness per tissue; a key light from above left
    that turns with the camera, a faint fill, a grey studio for ambient
    light and reflections, screen-space occlusion at High (AtlasLight).
    Bone and muscle have their own surface modifiers (AtlasShaders, in
    GraphShaderCatalog): a faint mottling and, close up, a fine grain for
    bone; streaks along each muscle's own long axis for muscle; fixed to
    the body (its own frame, not texture coordinates), so it runs on
    unbroken across a cut, on GraphShaderKit's new lattice noise, exact at
    a body's coordinates. The hollows (foramina, grooves, a fossa's floor)
    are a little darker and warmer, from the surface's own curvature read
    across the part (AnatomyMesh.curvature, AtlasRelief, a vertex colour).
    Bone is warmer (DDD1B6). tools/atlas_lab draws the atlas on Linux with
    the real shader sources under a stand-in for the light, which is where
    the numbers come from; the Mac screenshots confirm them (the tour now
    has the skull, the pelvis and the hip muscles close up:
    science-atlas-skull, -pelvis and -hip).
  - [ ] S3k. Next for the atlas's shapes, from the probes of 4 Nov.
    Muscles: the gluteus maximus pokes through the iliac crest, and the
    muscles hover about 3 mm off the bone, because make_room pushes them
    out of a 2 mm closed solid of the bones. Pushing the whole surface out
    moved muscles up to 28 mm (the closing fills the bone's hollows), and
    pushing only the deep crossings still creased the gluteus maximus. So
    the fix is a fit that knows the attachments: origins and insertions on
    the bone, the belly free (with the muscle attachments still to do).
    A trial on the man's hip muscles (4 Nov): each muscle's deep side
    (the vertices facing a bone within 8 mm) drawn to 0.5 mm off the
    bone's own surface, the pull spread over the muscle (Gaussian, 6 mm,
    at most 3 mm a round), then only out of the bone (3 mm): the gap under
    the deep side fell from a median of 4 to 5.7 mm to 0.6 to 1.5 mm, with
    under 1% of vertices left in bone and no creases in renders. Still to
    do: a bony point through a muscle with no vertex in the bone (the
    ischial tuberosity through the right gluteus maximus) needs the bone's
    points tested inside the muscle, and the push made from them.
    Vertebrae: the organ sets' looked coarse, but their sources are fine
    (15,000 to 18,000 triangles a vertebra); the coarseness was the old
    simplifier's slivers at 500 to 900 triangles each. The gentle
    simplifier at the same count is much smoother (a C5, T7 and L3 tried
    side by side); twice the count helps the lumbar processes a little
    more, so the column's budget (32,000) may rise once the rebuild's
    renders are seen. TotalSegmentator's vertebra masks (1.5 mm) would be
    coarser than the sources, so they are not needed. Tried and dropped: rounding the coarse meshes by
    PN triangles (curved patches through each triangle's normals) gained
    little for 110,000 more triangles a body, and the re-simplified result
    shades no better (measured with the old simplifier's slivers, S3i).
    Overtaken: the column is now scanned bone (S3m).
  - [ ] S3l. The owner, 4 Nov: "use free for commercial use image
    references that u can fall back to every time u make a change. use many
    images per change. these don't look anywhere near like muscle fibers
    they look like play doh. fix that please some bones are weirdly bent.
    please make a File having image references for u to use for every
    single thing in the 3d model. also build the model as a whole model not
    each part separate. we can separate them later."
    - References: tools/atlas_refs.py indexes, for every structure, the
      pictures its articles show in seven Wikipedias and its Commons
      category, kept only when free for commercial use (public domain,
      CC0, CC BY; CC BY-SA marked share-alike), each with its author and
      licence; looked at, never shipped or traced. Through the Wikidata
      Query Service's MediaWiki service (the wikis' own APIs refuse a
      shared address after a few calls). Done: the index,
      docs/sciences/anatomy-references.json (688 structures, left and
      right as one; 12,496 pictures, a median of 17 each; 77 with none),
      and a page per body system to browse on a phone,
      docs/sciences/anatomy-references/ (README.md lists them). Pictures
      of animals, fossils, Neanderthals and works of art in the articles
      are left out. For a change: `atlas_refs.py sheet <index> <regex>
      <png>` lays a structure's pictures out on one sheet. Still to do:
      pictures for the 77 (mostly the liver's and kidneys' segments, the
      brain's nuclei and gyri and the papillary muscles' heads: parts
      named too finely for an article of their own; their whole organ's
      pictures stand in).
    - Bent bones: the man's left ribs are 15 to 20% longer than his right
      and wavy (rib 9's wave 10 mm), though his scan's ribs are even and
      smooth: the warp and widen_cage's push, point by point, bend them.
      Fix: each scan bone moves rigidly (the warp's best similarity, one
      scale for all the ribs); room for the organs by turning each rib
      about its joint with the spine, the sides alike; the costal
      cartilages follow their ribs' ends. Long bones (femur, tibia,
      fibula, radius) bow within the normal range; the clavicles' lengths
      now match (161 and 164 mm). The fix is in tools/anatomy_gaps.py
      (rib_cage; widen_cage turning each rib about its head, at most 15
      degrees, the pair alike; the girdles settled as mirror images).
      Trial build (5 Nov): the ribs came out mirror images (each pair's
      boxes, mirrored about the spine, 7 to 31 mm apart; 13 to 46 before),
      but the girdles did not sit right. The man's turned 46.6 degrees
      about the sternum (22 to 25 before) and the woman's 27.6 (18 to 20),
      so his clavicles ran backward, his humeri's heads came 16 cm apart
      (33 in the bundled atlas), and the arm pose then turned his
      shoulders 91 and 135 degrees. Not shipped: the bundled atlas keeps
      its ribs and girdles, and the rib and girdle mirror checks wait for
      the girdle fix. The code above is still in tools/anatomy_gaps.py, so
      a full rebuild carries the fault until then.
      - [ ] Girdle fix: settle each girdle on its own joints (the clavicle
        on the sternum, the scapula on the ribs) without turning the pair
        about the sternum; then the full rebuild and the mirror checks
        (each rib pair within 34 mm, 24 mm in size and 7% in diagonal;
        each girdle within 13 and 15 mm). Where it went wrong (the trial's
        log): widen_cage carries each girdle by the widening field itself,
        and with the ribs rigid, each held to 15 degrees, the cage no
        longer cleared the organs (after four rounds 9.4% of its points
        still in them, 37 mm deep; 0.1 to 0.2% before), so the field grew
        every round while the ribs stayed: the man's left girdle rode 28
        mm forward and turned 9 degrees, its joint 15.5 mm from the
        sternum (4.9 before, the scan's 3.4), and settling it turned it
        the 46.6 degrees. A girdle should ride on what the ribs under it
        did, now that conform_trunk squeezes the organs in from the cage.
        - [x] The code (5 Nov, tools/anatomy_gaps.py): each girdle rides
          on the bone under it (its joint goes with the sternum, and it
          turns about that joint as the bone within 30 mm of it turned, by
          Kabsch), the ribs turn at most 4 degrees (15 before), and
          settle_girdles holds each clavicle's run backward near 20
          degrees (Ludewig et al. 2009). The ribs and the girdles are one
          person's scan, which fit each other: ribs turned further push
          into the shoulder blades, and settling then swings the girdle
          back round them. The chest steps alone, on the last base (a
          scratch harness with the warps cached): the woman's girdles turn
          17.0 degrees with the ribs at 4 (16.8 with none; 26.6 with 8, and
          38 with 15, failing), her clavicles 136 and 141 mm out and 44 and
          45 back, her humeri's heads 320 mm apart (217 with 8); the man's
          23.2 degrees (21.1 with none, 20.4 with 8, 31 with 15, all
          passing), his clavicles 137 and 146 mm out and 50 and 46 back,
          his humeri's heads 326 mm apart. The organs barely mind: the
          lungs move at most 79 and 75 mm with 4 degrees, 84 and 81 with
          none.
        - [ ] The full rebuild with it; then the rib and girdle mirror
          checks into the suite, and the arms' pose checked.
      - Suite, meanwhile: each clavicle runs out to the side (10 cm or
        more further out at its outer end, at most 7 cm behind its inner
        end); the humeri's heads 28 to 42 cm apart.
    - Muscle as fibre: the shader's streaks lay in the colour alone, faded
      at a normal distance and followed one axis per muscle.
      - [x] Bundles laid in the build (tools/anatomy_fibres.py): each
        skeletal muscle made finer (edges about 4.5 mm), its fibres along a
        harmonic length from the bones it arises from to those it inserts
        on (or its tips), tendon where it narrows near an end, and stripes
        a bundle wide along the fibres (Knoeppel et al. 2015's stripe
        patterns), forking where the muscle narrows; the triangles holding
        a fork split twice so its plain patch is too small to see. Per
        vertex the place across the bundles and the tendon share, in a
        <body>-<part>.fibres file beside the part (SAF1; 58 muscles, 34 in
        the man, 24 in the woman; the meshes from 551,512 and 564,764
        triangles to 696,267 and 707,545).
      - [x] The shader draws each bundle as a rounded cord in the normal
        (a bump across the bundles, its direction from how the coordinate
        changes between pixels), dark seams, finer fibres close up, a
        little wavering, seams deeper in some patches than others, each
        bundle a little unlike its neighbours, tendon white and glossy.
        Judged on Gray's plates (public domain) in the Linux lab.
      - [x] The atlas suite reads every bundles file: every skeletal
        muscle has its bundles, 1.5 to 6 mm wide, the rectus femoris's
        across the thigh a bundle a unit; cut-off, padded and mismatched
        files refused.
      - [x] Pairs alike (5 Nov). A muscle and its mirror are made finer
        as often as the coarser of them needs (split on one side only,
        the woman's right gluteus medius had three times the left's
        triangles); suite: each pair's triangles within twice each other.
        The glutei and iliopsoas arise fleshy and end in tendon, so theirs
        is read at the insertion only: read at the origin too, a broad
        muscle's narrow contact with its bone looked like tendon, and the
        man's left gluteus maximus was pale over a third of its origin,
        his right not at all.
      - [x] Finer (5 Nov; the owner: "these are too large surface muscle
        fibers they should be very small"). The shader splits each bundle
        in two, and in two again, down to cords 0.35 to 0.7 mm across (1.4
        to 2.8 mm at the Smooth budget), and draws the finest split whose
        cords lie at least 4 pixels apart, the next finer fading in from 2:
        close up the cords are 1.5 mm and finer where the 6 mm bundles
        stood, and a whole thigh keeps a fine striation where cords of one
        fixed width faded to a smooth surface. The bundles' own seams stay
        as a faint line. Each cord's height and slope are averaged over the
        pixel's span across it (exactly, from the arch's integral): shaded
        once a pixel, as on the phone and the tablet, the cords had
        shimmered and, on the thigh, made moiré (the lab shades 2 by 2); now
        once a pixel looks as the lab does, about a third of the error on a
        test wall. A review also found the fold that takes a whole bundle's
        jump off the pattern's change between pixels read bundles closer
        than 2 pixels as wide ones, drawing fine cords far off; it now folds
        only a change larger than the place's own could be. Each bundle's
        tint stays as the view comes closer, the cords' half as strong.
        Laying narrower bundles in the build instead (2 mm at most) looked
        the same close up but cost about 100,000 triangles a body.
      - [ ] Mac: screenshots of the hip and thigh close up; check the
        bundles on the device.
    - Whole model: bones rigid, soft tissue fitted round them, every part
      checked against every other, judged on whole-body renders; split
      into parts at the end.
  - [ ] S3m. The owner, 4 Nov, on screenshots: "coccyx are bent and the
    vertebraes look like crushed soda cans not bones ... the vertebrae
    looks like 90s games 3d with very sharp shapes. they lack any detail.
    the skulls don't look symmetrical". The skull, vertebrae, sacrum and
    coccyx now come from scans of real bone, each fitted onto the bone it
    replaces (tools/anatomy_bones.py; anatomy_atlas.py runs it after the
    gaps and before the fibres, as the gluteus maximus and iliopsoas arise
    on these bones).
    - [x] Skull: NIH 3D 3DPX-012260, the Visible Human Male's own skull
      (CC BY 4.0), placed on each body's CT skull by the best similarity
      from 168 starts (two of the skull's axes are nearly equal, so the 24
      axis-matched starts alone fell 33 degrees off): the man's cranium
      within 4.3 mm on average, his mandible 1.8; the woman's 4.9 and 2.5,
      then bent onto hers by a smooth field (to 1.3 mm). Turned to the
      body's plane of symmetry and its sides evened by a smooth field (the
      cranium's halves 1.5 to 1.2 mm apart); its own teeth take the organ
      sets' rows' place, under the same names; split into the CT skull's
      20 bones along its own sutures and folds, the woman's as the man's.
      Suite: the skull mirrored about its middle lands within a median of
      1.0 mm of itself (the skull before, 1.7).
    - [x] Column: KA 25 (figshare, CC BY 4.0; one dry skeleton scanned at
      0.15 mm): each vertebra (2,052 to 6,556 triangles; the organ sets'
      had 280 to 864), the sacrum (about 19,000; was 2,600 to 3,900) and
      the coccyx (2,000; was 260 to 540), each placed on the organ set's
      own by a similarity (1.4 to 2.6 mm on average, scaled 1.04 to 1.23).
      The skeleton has thirteen thoracic vertebrae (the bodies' seventh to
      twelfth are its eighth to thirteenth); the woman's six lumbar take
      its third twice. The coccyx rides on the sacrum's placement: it
      meets the sacrum's tip within 0.6 mm and hangs straight below it
      (its tip 0.2 and 0.9 mm across from the sacrum's; 3 to 5 mm before).
    - [x] Lumbosacral seat (5 Nov). The reviewer: "There is no L5/S1 disc.
      L5's body sits 22-26 mm in front of the sacrum ... Real: a 10-14 mm
      wedge-shaped disc, with L5 squarely on S1"; and the woman's
      sacroiliac joints stood 6 to 7 mm open. The sacrum is now seated by
      its joints (anatomy_bones.py seat_sacrum), the coccyx carried with
      it: the man's, 32 mm under his L5 (his organ set has no disc there),
      moved 21 mm, not turned, until S1's top lies 11 mm under L5, centred;
      in both, widened (x1.137 and x1.149) and bent by a smooth field until
      its auricular surfaces lie 2.5 mm from the ilia (the 30 nearest
      points now 1.0 to 1.35 mm apart). A disc is laid under the man's L5
      from the one above it: 13.9, 11.9 and 9.2 mm at the front, middle and
      back, a wedge of 18.9 degrees, sacral slope 44.8, L5 square on S1
      within 1.9 mm; the woman's L6/S1 disc is 13.4, 12.1 and 10.3. The
      facets that then met are eased apart to a joint's width (1 mm); each
      nucleus is named for the disc it lies in (the man's were named a level
      down, two of them swapped). The hip and back muscles, gut and vessels
      are pushed out of the new bones by a field spread over 15 mm by area
      (spread over 10 mm, the field creased the woman's gluteus maximus
      where it ran into the widened sacrum), the gut and vessels out of the
      sacrum, coccyx, last lumbar vertebra and the new disc. The organ
      sets' gut and vessels are coarse (the man's rectum has 532
      triangles, edges up to 4.5 cm, one through the coccyx's tip with
      every corner clear of it), so where a bone still meets the gut, the
      gut is first cut finer wherever the field reaches, each new point
      faired along its normal (anatomy_gaps.py fair: cut finer alone, the
      old triangles showed as creases); then each patch slides off the bone
      one way, from the bone to the soft part about it, by the same field
      (give_way), and what is still inside is pushed out, each round's pulls
      scaled alike (each held to 3 mm on its own, they left a crease a round
      along the man's rectum). The vessels are not cut first (faired one by
      one, they creased at the vena cava's fork). None of the seated
      sacrum's and coccyx's points now lie in his rectum; its back wall
      eased forward up to 14.6 mm along the sacrum's curve (532 to 8,337
      triangles), the coccyx's tip 0.7 mm clear of it (spread over 8 mm,
      the field wrapped the tip in an S-bend). The gut and vessels near the
      seat move as one mesh, so a vein stays joined to the next (moved one
      by one, the woman's vena cava and common iliac veins parted); the
      joins stay within 0.55 mm, as in the organ sets. Checked against
      Gray's erect posture (the
      ASIS and the symphysis' top in one frontal plane): the man's hip
      bones lean 8.5 degrees forward of it (the woman's 3); allowing for
      that, his pelvic inlet and outlet now lie at 61 and 15 degrees to the
      horizontal (before: 53 and 4; Gray's: 50 to 60, and about 15), so
      the sacrum belongs where it now sits; his iliac crests' tops lie at
      the L4/L5 disc (Tuffier's line); the coccyx's tip rose 18 mm with the
      sacrum. Suite: the man's L5/S1 disc meets both bones (within 1.5
      mm), its volume 0.7 to 1.6 times the disc above's, the patches it
      meets on each lined up within 12 mm front to back; every disc has its
      nucleus; each sacroiliac joint's 30 nearest points within 3 mm.
      Open: the sacrum's back is bare (muscle within 3 mm of 3 to 4% of it,
      10% before): the multifidus that fills the sacral gutters is not
      among the TotalSegmentator muscles.
      - [ ] The woman's gluteus maximus keeps a low ridge along its edge
        by the sacrum: the field fades with the distance to the nearest
        point it pushes, so the muscle's deep face moves further than its
        surface and the muscle thins there (spread over 30 mm the ridge
        softens, but 0.6% of the muscle stays in the bone). Wanted: a
        field that carries the muscle's whole thickness behind a pushed
        patch.
      - [ ] The gaps step's make_room still holds each point to its step
        one by one, which creased the seat's parts; scale its rounds alike
        in the next full build.
      - [ ] Still in bone after the seat: the man's iliopsoas 1.2 and 1.3%
        more than 1 mm inside the sacrum (0.5 and 0.6% before), and of the
        woman's right gluteus maximus 2.0% of its points inside the spine
        (1.4% before).
    - [x] 816,587 triangles for the man and 832,064 for the woman (from
      696,267 and 707,545); the skull, mouth, column, pelvis and hip
      muscles' files change, every other file is as it was. With the seat
      (built on the same base, so the ribs and girdles stay as they were):
      828,921 and 837,390; the column, pelvis, hip and back muscles (and
      their fibres), vessels and the man's colon change, the skull and
      mouth come out byte for byte as before. Both sources
      credited (SOURCES.md, ContentSources, Settings' list), the credits
      suite holding them to SOURCES.md word for word.
    - [ ] Mac: the tour's skull and pelvis screenshots with the scans.
  - S3, the owner's notes of 5 Nov (13:43, six screenshots) and 6 Nov ("u
    ignored most of the prompts i gave u", "u keep ignoring all the
    prompts i give u. continue everything"). None of the 5 Nov asks had
    reached the app: the build that carries the eye was held by failing
    rib and gluteus checks while those were fixed one at a time. Now each
    ask is worked side by side and shipped as it lands, with renders sent.
    - [ ] The eye: no pink on the sclera, a natural iris, the cornea a
      dome standing proud of the sclera (it read as a sunken window), no
      muscle through another, the superior oblique's tendon clean through
      the trochlea, no wrinkles, the rectus tendons thin and blending into
      the sclera (they read as pasted-on squares). tools/anatomy_eyes.py,
      AtlasShaders.swift.
      - [x] No pink on the sclera (11 Nov): each lid's lining laid just
        under the sclera's face, from the limbus to its fornix, where the
        lids (not drawn) would hold it; over the eyeball it was a pink film
        on the white.
      - [ ] The cornea, the tendons, the wrinkles, the muscles apart.
    - [x] Tubes hollow ("they are normally hollow in a human"), 11 Nov:
      each cut end of a vessel, the gut and the ducts open, with a clean
      rim, a wall as thick as its tissue's and a lumen running in
      (tools/anatomy_apart.py); a tube the organ set draws with its lumen
      has its two rims joined by the ring of its wall; a branch's mouth is
      sheeted. The pelvis is parted against the tubes sheeted flat, and the
      ends made hollow after: parted against hollow ends, two veins by a
      gut's cut end were left in its wall. Open: a sheet still closes a cut
      where a tube runs too short behind it to hold a lumen (32 ends in the
      man, 8 in the woman, most where three vessels meet); the man's left
      coronary artery and prostatic urethra are broken in the organ set and
      stay open.
    - [ ] Vessels a student can identify: arteries a red that stands out
      from the muscles (artery C8302C beside muscle B5483F now), webs and
      blobs made tubes again, and a way to find and name each vessel.
      - [x] The colours (11 Nov): arteries scarlet E8301E, veins 2F62C8,
        nerves F2CC3A, muscle and the heart a muted brownish red (8A4B40,
        8E3F38): an artery on a muscle CIEDE2000 19 apart (5 before), 13
        and 20 to eyes that confuse red and green. (Muscle is A8443C since
        the flesh look below: 13.4 apart, 10.5 and 14.6.)
      - [ ] Webs and blobs made tubes, broken-off parts joined, the names
        set right (tools/anatomy_vessels.py).
    - [ ] Every muscle's origin and insertion checked against Gray's (1918)
      and fixed: docs/sciences/muscle-attachments.json and an audit.
    - [ ] All 206 bones: an inventory (docs/sciences/bones-206.md), a
      quality audit, the missing and the worst fixed. The inventory (on
      atlas_K2e8): the man 182 present, 18 merged, 6 missing; the woman
      180, 18, 7, and 1 duplicated. Missing in both: the six ear ossicles;
      in her, the hyoid. Merged: the eight carpals a side (one structure
      each hand); the inferior nasal conchae only folds of the maxilla.
      Duplicated: her L4 is her L3's scan used twice. Order: the hand (the
      carpus split in eight), her hyoid and L4, the skull (conchae,
      ossicles, symmetry, the sawtooth edges where its bones were split),
      then the long bones and vertebrae (tools/anatomy_bone_audit.py).
    - [ ] The whole muscular system. The atlas has some 35 skeletal muscles
      in the man and 24 in the woman, where the owner's first ask was every
      muscle: a table of licensed sources per region (CC0, CC BY, public
      domain, NLM, Apache-2.0, MIT, BSD only: TotalSegmentator's Apache
      tasks on the CC BY scans, the Visible Human, Gray's plates), a plan
      for the 880,000-triangle bound (the builds use 852,000 to 867,000
      now), then the muscles batch by batch, each with its fibres, its
      attachments from Gray's and its image references.
    - [x] Muscles that read as flesh, not plastic, their fibres along the
      lines they truly run by (the owner, 11 Nov: "i want muscles to be
      more realistic not plasticy", with a video as a reference for the
      look only; then, of a first try with pale and dark streaks: "the
      streaks don't feel like muscles", "the surface of muscles don't match
      the true fiber direction of each muscle"). What was wrong: the fibres
      were stripes a bundle wide laid as a pattern that forked and waved
      (wood-grain), the same in every bundle, with seams where its pieces
      met; and every muscle's fibres ran tip to tip, none pennate.
      - The build (tools/anatomy_fibres.py) now gives each vertex a point on
        a circle: its angle is the harmonic conjugate of the muscle's line
        of pull, so it is the same all along a fibre and turns once round
        the muscle, with no seam and no split vertices; its radius tells
        tendon from belly. Measured on the 58 muscles: the angle's lines
        lie 4% off the line of pull's at the median (cosine; 22% at worst,
        the woman's right gluteus minimus), and close exactly round every
        muscle. A pennate muscle's fibres slant from the tendon they
        arise on (ARCHITECTURE: the rectus femoris bipennate at 14
        degrees from its front aponeurosis, Gray 1918 p. 470, Ward and
        others 2009); which tip a muscle arises from is said where it
        matters (ORIGIN_TOWARD). Small muscles are cut finer (the
        larynx's: a twentieth of their size an edge). File format SAF2
        (AnatomyFibres); the old stripe code is gone.
      - The shader (AtlasShaders.muscle): soft streaks of every width from
        16 mm bands to quarter-millimetre lines, each a noise across the
        fibres with a whole number of cells to a turn, drawn by its true
        size on the muscle (so fibres running together toward a tendon
        thin out, as they do), their strengths drifting along the fibre;
        a warm red (A8443C, from 8A4B40), paler and pinker where the belly
        faces the eye; roughness 0.5 (from 0.42); tendon in through pink
        along the fibres. An artery on a muscle is still told apart
        (CIEDE2000 13.4; 10.5 and 14.6 to eyes that confuse red and green,
        Machado's 2009 model; the old brown was 19, 13 and 20).
      - The app's atlas: the new fibres laid on the muscles as they were
        (their meshes unchanged but for the three smallest larynx muscles,
        cut finer); 870,230 and 869,459 triangles.
      - A second agent's check of the change, and what it led to. 15 of
        the 58 muscles had surface with no lines at all (one angle over a
        patch; a third of the woman's right gluteus minimus, an eighth of
        each iliopsoas, a third of each cricothyroid), drawn as rings.
        Three causes, each now handled in the build: a muscle in two
        pieces had one laid and the other left (each piece is now laid
        between its own ends); a muscle lying on its bone over a whole
        face had that face held as its origin, so its lines all left by
        the patch's near edge and its top had none (a broad end is now
        brought down to its far rim, far_rim); and surface behind an end
        had no way to the other (it now joins that end, which is then
        brought down to its far rim: stalled). After: 3 muscles keep 3 to
        4% (the vocalis, the woman's right gluteus minimus and left
        iliopsoas), none more. The shader draws plain flesh, not rings,
        where the angle stands still. Also: the count of cells is made
        by a shift (exp2 is not promised exact on a chip, and one short
        would crease every muscle at every second cell); the fibres
        reader refuses a count its file cannot hold before setting room
        aside (two tests); a muscle with no fibres laid is given the pair
        (0, 0) at every vertex rather than no coordinates.
        `tools/anatomy_fibres.py <folder> --again` lays the fibres anew
        on muscles that have them (meshes kept).
      - [ ] From the same check, not yet done: the streaks' widths are
        chosen from the angle's change, which is one number a triangle,
        so on a few muscles (gluteus medius and minimus, iliopsoas) the
        coarsest and finest streaks step at triangle edges; and tendon is
        read from the pair's distance from the origin, which a wide step
        in angle across one edge shortens, so the smallest larynx bellies
        show pale flecks. Both want a number of their own at each vertex
        (the angle's rate of change; tendon), which is a third and fourth
        number in the fibres file and a second set of coordinates in the
        view: to be tried on a Mac run, where the shader is seen.
      - [ ] Every other pennate, fan-shaped and multi-headed muscle gets
        its row in ARCHITECTURE (and its true origin and insertion areas
        in RULES) as it is added; the larynx's muscles still run tip to
        tip.
      - [ ] Marks where the rectus femoris's two sides meet below its
        aponeurosis: a chain of small zig-zag patches down the front
        midline (the check's close-up; not one triangle's worth, as first
        written here); the meeting line is rounded over an edge and a
        half, as the mesh can hold. Wants the same per-vertex numbers.
      - [ ] The 8 muscles a body that are not skeletal (papillary muscles,
        the bladder neck's smooth muscle, the ciliary muscles) are tagged
        muscle, so the first two show skeletal red; give each its organ's
        colour. The ciliary muscle keeps its own 8E4A3A and 0.42
        (tools/anatomy_eyes.py).
      - [ ] Red blotches a few millimetres across on the white tendon at
        the greater trochanter, both sides (seen before this change too):
        cause not found.
      - [ ] Mac: the muscle look on the device (Design preview on
        preview/sciences); Linux draws it with the same shader source
        (tools/atlas_lab).
    - [ ] Every muscle of the body (the owner, 11 Nov: "a render with every
      single muscle of the human body with its origin and insertion and
      orientation and size and arrangement"). The atlas has 35 muscle
      structures in the man (12 of the eye, 11 of the larynx, the rectus
      femoris and quadriceps tendon, three glutei and the iliopsoas a
      side, the deep back muscles): about 155 a side are missing. Sources
      and the order of work: the survey above (free for commercial use
      only). Each muscle comes with its origin and insertion areas on the
      bones (Gray's), its row in ARCHITECTURE, its fibres and an image
      reference, and is checked against its neighbours for crossing.
    - [ ] The whole body symmetrical and easy to read (the owner, 11 Nov:
      "realistic and accurate and symmetrical and easy for students to
      view and understand what each part is"): paired bones and muscles
      mirrored from the better side; a labelled render; labels in the app.
    - [x] Ribs seated on the scanned spine (tools/anatomy_ribs.py, Gray's
      costovertebral joints): the scan's ribs stopped at the transverse
      processes, so each has its neck and head drawn out to its joint, the
      2nd to 9th at the disc above their own vertebra, the 1st and the last
      three on their own; the woman's ribs now run down in order (her left
      did not), every head within 1.1 mm of its own vertebrae (up to 15 mm
      before), no rib more than 0.7 mm into a vertebra; the lungs and the
      organs the ribs met moved out of them. 11 Nov: no rib in the man's
      lungs (his right 4th was 7.8% inside one: the lung is cut finer where
      a triangle spans a rib), and the lungs keep their height: each lung
      point moves level, the shortest way into the chest's cavity at its
      own height (moved the shortest way in any direction, the vertebrae
      above drove the lungs' tops 18 to 20 mm down). Open: the woman's left
      1st rib, 4 of its 419 points up to 3 mm inside her lung by the spine;
      both 12th left ribs' heads 6 mm short.
    - [x] The gluteus maximus made anew in the build (its "made" marks
      cleared), so its contact and midline checks pass.
    - [x] The atlas reads a layer when it is first shown (11 Nov): a topic
      opens on its own parts at once and the rest of a layer is read when
      its chip is turned on, a spinner over the scene meanwhile
      (AnatomyBody.parts(showing:focus:alone:), AtlasModel.readMissing).
      Checked by a separate agent against the page's checklist (the check
      first proved on a copy with one planted difference). A part that
      cannot be read is left out without a word, as before: the suite
      holds every part's file to its hash.
- [x] S4. The catalog, Shared/Sciences/ScienceCatalog.swift: nine subjects,
  ten body systems, 29 tools and 75 topics, each a short note written for
  the app with points, its tools and its atlas parts; every system has
  anatomy, physiology and pathology, every tool and atlas part is reached
  (suite sciencecatalog). Pathology.swift adds the pathology tools: shock
  read from output, resistance and wedge; the infarct by age; necrosis;
  nephrotic or nephritic; tumour names (suite sciencepath).
- [ ] S5. The screens, in ios/RedPen/Features/Sciences, written after the
  ui-consistency phases (checklist and plan outside the repo; reference:
  the examples hub and the ward pocket's calculators):
  - The way in: Support's Sciences page (section Study, symbol atom) and a
    Sciences tile in Questions, Cards and Cases (StudyCategory.sciences).
  - SciencesView: the atlas, the nine subjects, the ten body systems; a list
    on a phone, tiles on a wide iPad; search over tools and topics.
  - SciencePages: a subject (its tools, its topics), a body system (topics
    by subject, "See it in 3D"), a topic (note, points, tools, atlas).
  - 28 tools on Swift Charts in three files (physiology; biochemistry,
    microbiology, immunology and genetics; pathology, pharmacology and
    statistics), built from ScienceToolParts; each ends with the
    learning-only line.
  - AnatomyAtlasView: SceneKit, meshes built off the main thread, a chip per
    body system and one for the structures inside, tap or search to choose,
    the UBERON link, the HRA credit under the chips. Male or Female above
    the chips (WardSegmented, remembered); a topic opens the body that has
    its parts (the female pelvic organs and the breast the woman's), and
    says so when the other body is chosen.
  - Catalog topics added with the female body: the female pelvic organs,
    the breast, the sternum and thoracic cage; the omentum joins the
    digestive tract.
  - Playgrounds: Features/Sciences is dropped from every core variant (the
    engines stay); core3 stands SciencesView in as "not in this build".
  - Checked by a separate agent against the checklist (calibrated first on
    a copy with one planted difference, which it found), two rounds of
    fixes: comparison lines grey, dashed, 1.5 points; results read as one
    element; figures before verdicts; one topic link; identifiers in the
    app's style; "No results" for every empty search. Kept on purpose, with
    reasons the checker accepted: the four inhibitions on a menu (too long
    for a segmented control on a phone), Haemodynamics' second figure last,
    two calculators on the tests page, the atlas model in place of a
    coordinator, wardEcg as an accent.
  - Screenshots: SciencesUITests opens sixteen pages straight from launch
    (-uiPreviewScreen science-<name>, SciencePreviewScreen); run it with
    design-preview.yml on preview/sciences, only=testSciencesTour,
    parts=iphone-tour,ipad. The first run showed the hub's, a subject's and
    a system's large titles missing (each page pushed on a stack of its
    own); they are inline now, as the examples hub's title is.
  - Male or Female in the tools too, the atlas's remembered choice: the
    oxygen curve starts each body at its own haemoglobin and reads it
    against the WHO's anaemia line (13 g/dL for a man, 12 for a woman); the
    renal tool reads the plasma creatinine as an eGFR for that body and age
    (CKD-EPI 2021, the ward pocket's WardFormula). The other tools' sums do
    not differ by sex.
  - Choosing a structure from search or a topic frames it with its
    surroundings, lifted clear of the card below (it sat under the card).
  - [x] S5a. App build green on design/sciences (d35dfc3, run 40950114091).
  - [x] S5b. Screenshots on preview/sciences, sent to the owner (run
    40974066351: 25 iPhone and 25 iPad pages, the atlas in both bodies).
  - S5 note, Design preview 152 (8bd070e, the whole suite): four UI tests
    failed, none from Sciences. On the iPhone 17 Pro the tour, the Arabic
    run and testStraightLines waited for dockCategory-questions while the
    dock showed its one-button list: personal's CategoryDock falls back to
    the list (ViewThatFits) where the full row is wider than the window.
    design/integration already keeps the full row on every phone (the
    names shrink a little), and the same three passed there (run
    40927507965), so they pass once that reaches personal.
    testIslandPushAndBack ("no studyMore button after returning") fails on
    design/integration too (runs 40671937709, 40927507965).
  - [ ] S5c. Proposals to put to the owner: lift the examples hub's tile
    and the Sciences tile into one Shared/Ward tile, and the ward pocket's
    text section beside it (ScienceTextSection is a copy); the plots stand
    220 points tall where Vitals' stand 150.

### The from-scratch body (asked 12 to 14 Nov)

The owner, 12 Nov: "start a from scratch with no 3d model import and use only
references to build a full anatomy model"; 13 Nov: "start the from scratch one
that u build without the help of premade 3d models". Newest marks (14 Nov, on
the palate and the face): "that's not irregularities i meant. this looks
unnatural right now. the texture i mean"; "bones don't normally look perfectly
straight like that"; "the jaw should be angled no? and it shouldn't be
perfectly straight in sides no?".

Where: tools/scratch_body (its README says how it is made, how to run it and
what is still wrong). Nothing is imported: outlines and measures are read off
Gray's Anatomy 1918 (public domain), each module naming its figures and pages.
Free-for-commercial-use sources only, as everywhere in the atlas.

- [x] F1. Skull, teeth and lower jaw of the man at 0.5 mm (skull2.py and its
  modules, teeth.py, mandible4.py): no tooth inside bone, jaw seated 1.2 mm
  clear of its socket.
- [x] F2. 14 Nov, the owner's circles behind the palate: the straight bars are
  gone. The pterygoid plates are thin curved sheets with uneven borders
  (pterygoid.py: Fig. 189, 187, 147), the hook and the palatine's pyramidal
  process are there, the vomer's hind edge is hollowed and spreads into its
  two wings above, the choanae have no frame. The tooth-bearing ridge ended in
  a ball 7 mm behind the last molar that hid the outer plate; it now ends 4 mm
  behind it.
- [x] F3. 14 Nov, the palate: the pits that ran together into a net of cracks
  are thinned out, the bumps are out, the septum's foot no longer shows in the
  mouth as a ruled strip, the midline suture wanders.
- [x] F4. The jaw is angled and its sides are no longer upright (14 Nov, the
  owner's red lines). Measured on the build, the owner was right twice over:
  the lower border lay 17.5 degrees off the Frankfurt plane with an angle of
  112.5, and seen from in front the side stood exactly upright for 20 mm (a
  flare at the angle and a hollow above it had undone the ramus's own lean).
  Earlier notes here said it would stay Gray's jaw and that a steeper border
  needed a chin 10 mm longer; both were wrong. The model's own usual sizes
  (landmarks.py: nasion to chin 120, joint to angle 62) give it: chin 4 mm
  lower, the angle a round turn. Now: lower border 22 degrees (Downs' norm
  21.9), angle 118.5 (Gray p. 177: 110 to 120), 121 mm across the joint heads
  and 98 across the angles with the side leaning in all the way down, 31 mm of
  bone at the chin (27 before) and 20.5 under the last molar (19.9). No tooth
  inside bone; joint clearance unchanged at 1.24 mm. Before-and-now picture
  sent. The chin is 4 mm below where Gray's two plates draw it.
- [ ] F5. Real bone surface in the app (the pictures here have fine grain,
  pores and a broken sheen; the app's own material is still to do).
- [x] F6. Every bone its own part (14 Nov): the split runs clean at 0.5 mm, 21
  skull bones each one piece, and with the jaw and the 32 teeth 54 parts
  (dev/try_bones.py --head). Coloured pictures sent: together, apart, face.
  Two things had to change for the finer grid: a suture wall is 3 mm thick
  whatever the grid, and the middle scrolls are joined to the ethmoid's block.
  Left for F8: writing the parts out for the app.
- [ ] F7. The side of the head (the arch's root, the crest above the mastoid,
  the mastoid from below; the ear opening is done, F7d), the orbit's
  fissures, the molars' crowns, the cranial floor.
- [x] F7a. The feature ledger (14 Nov): tools/scratch_body/LEDGER.md, written
  by dev/ledger.py. Every named detail of the skull's bones and the jaw in
  Gray's account (pp. 129 to 198), 144 of them, each with the page a search of
  the book's text finds it on: 82 built as shapes of their own, 22 there only
  as part of a larger form, 40 missing. The missing ones, the next to build in
  this order: the inside of the skull (the three fossae, sella, crista galli
  and cribriform plate, grooves, internal acoustic meatus: one smooth hollow
  now); the air sinuses (frontal, sphenoidal, maxillary: the bones are solid);
  the temporal lines (done, F7b); the orbit (supraorbital notch, done in
  F7b; lacrimal fossa and crests, nasolacrimal canal, ethmoidal foramina,
  true shapes of the two fissures); the small foramina (rotundum, pterygoid
  canal, sphenopalatine, zygomatic, parietal, mastoid).
- [x] F7b. The temple and the vault's sutures (14 Nov, after the owner's
  "bones don't normally look perfectly straight like that"). The sutures are
  retraced on Fig. 188 and checked over the plate (dev/plate_lines.py); they
  meet at bregma and lambda, and where Gray calls one serrated (pp. 177, 184)
  it has uneven teeth. The temporal lines and the frontal bone's crest are
  pressed in (temporal.lines_relief). The pillar beside the orbit was a slab
  with a flat back ending in a knob and a level ledge: it is now a plate 5 to
  6 mm thick whose hind border is the traced one, running up into the crest,
  with the fossa hollowed behind (temporal.fossa_front). Its top stood 3 mm
  inside the traced front outline because skull2.face sank the forehead's
  edge too low; the outline now follows the traced one within 1 mm from 30
  to 44 mm up. The face's surface fits its traced points to 0.27 mm rms
  (0.41 before): a sampling line that only grazed the braincase's side was
  pulling the crest back. Supraorbital notch and zygomaticofacial foramen
  cut. Ledger: 89 built, 19 plain, 36 missing. The split had to follow: the
  retraced pterion lies 6 mm further back, so the wall that roofs the
  sphenoid's small wings now reaches 20 mm forward of it (bones.py; with 12
  the frontal bone and the sphenoid came out as one piece), and the
  sphenofrontal line is kept out to the pillar's edge for the split while
  its groove stops in the fossa (drawn on to the edge it cut a pit in the
  pillar). 0 problems, 21 skull bones, 54 parts with the jaw and teeth.
- [x] F7c. The face's openings as natural shapes (14 Nov, after the owner's
  "the foramina look too ai generated and too rounded and too regular"). The
  infraorbital foramen was a round hole drilled square to the face. It is now
  the end of one curved path (Gray pp. 159, 188): a soft gutter on the
  orbit's floor from the lower fissure forward and inward, sinking into a
  canal that runs down and forward and meets the face 25 degrees off square,
  leaning down along it, so the opening is the oval under an overhanging
  upper lip that Fig. 190 draws, its floor running out below (run straight
  forward to the face it opened as a slanted slit). The mental foramen opens
  backward and upward under a front and lower lip (p. 173: the canal "turns
  back" to it). The zygomaticofacial hole is the end of a fine canal from
  the cheek bone's orbital surface, and the second canal Gray names (p. 165)
  runs from that surface into the temporal fossa. A lip that sharp is
  thinner than a cell of the grid and meshed as a row of teeth: the field is
  eased there (sdf.Field.ease). Ledger: 92 built, 19 plain, 33 missing.
- [x] F7d. The owner's three marks of 14 Nov on the side of the head and the
  jaw. (1) The ear, "i don't think a true skull has this round foramen.
  check what EXACTLY this should be": it is the outer opening of the bony
  ear canal, which a true skull has, but Gray's words are an "elliptical
  orifice" below the arch's hind root (p. 183), its long axis "directed
  downward and slightly backward" (p. 145), roofed by the squama and edged
  in front, below and behind by the tympanic part, whose outer border is
  "free and rough". The round hole in a raised ring is gone: the opening is
  7.1 by 9.4 mm, and the tympanic part is a curved plate with an uneven
  border running into the styloid's sheath. (2) The pillar beside the orbit,
  "fix those curves that i don't think should exist": Fig. 188 does draw its
  hind border with a nearly level run through the frontozygomatic suture
  between two corners, but Gray's text has the border "curved like an italic
  letter f" (p. 166) and the crest above running on from it (p. 1288). It is
  now one sweep (skull2.PILLAR_HIND into temporal.FRONTAL_CREST), nowhere
  flatter than 47 degrees and within 2.7 mm of the plate's line; the slot
  the old hollow cut into the pillar's back (it undercut the plate by up to
  6 mm) is the broad shallow hollow of p. 164. (3) The jaw behind the last
  molar, "fix this": the outline turned a square corner where the level
  tooth-bearing margin met the ramus's front border. The border now comes
  down in one sweep outside the last two molars into the oblique line (pp.
  172, 174), which is faint in front and stronger toward the ramus. Whole
  head: teeth 0.06 mm clear with no point inside bone, jaw 1.73 mm from the
  skull, split 0 problems and 54 parts. Before-and-now pictures sent for
  each.
- [x] F7e. The air sinuses (14 Nov, "make sure to do the air sinuses in the
  skull too"), tools/scratch_body/sinus.py, each opening where Gray has it
  (pp. 998 to 1000): maxillary 15.8 and 14.9 cm3 (Gray's average 14.75),
  frontal 3.7 and 2.2, sphenoidal 2.4 and 4.3, ethmoidal cells 11 and 12 in
  three groups; no hollow is shut off. For them the orbit's inner wall
  became the ethmoid's flat plate, the nose got its narrow upper cleft and
  the sphenoid's body its saddle. A sinus is whatever lies deeper than a
  wall's thickness under the bone's own surfaces, so its walls are the
  bone's surfaces seen from inside. Whole head: teeth 0.06 mm clear with no
  point inside bone, jaw 1.73 mm, split 0 problems and 54 parts (each upper
  jaw 26 cm3, was 41). Sawn-open pictures: dev/cut_open.py. Left: the drum's
  cavity and the antrum's way into it (the mastoid's cells are in F7f).
- [ ] F7f. Compact, cancellous and air-celled bone where each belongs (14
  Nov, "make bones compact - cancellous - spongy in each place each one
  should be and in each part of each bone. some bones also combine multiple
  types."). tools/scratch_body/structure.py and STRUCTURE.md: every bone's
  parts with Gray's own words on what each is made of (48 rows, the whole
  skeleton). Built in the skull and the lower jaw: a compact shell and the
  two tables with diploe between, thin plates compact all through, the
  petrous part dense, the mastoid's air cells (large high and forward, small
  at the tip, the antrum the largest), the jaw's thick lower border. It is
  the bone's inside, seen when a bone is sawn (dev/cut_open.py --inside,
  dev/try_structure.py); the outside is unchanged. Then (14 Nov, evening):
  the lower jaw's canal, found in the bone itself (the shortest way from the
  mandibular foramen to the mental foramen that keeps under the roots and
  3 mm inside the bone, 86 mm long, with the two small canals to the
  incisors); and a rule for every class of bone below the head
  (structure.Bone and PLANS: long bones with a marrow canal, short bones,
  flat bones, vertebrae). The from-scratch model has no bone below the head,
  so tools/anatomy_inside.py applies the rules to the atlas's bones and
  draws them in section; the app shows none of it. Left: the drum's cavity
  and the inner ear, which wait on the petrous part being built up inside
  the skull (it is a low slope there now, with no room for them); bars that
  follow the lines of load; the bars' true fineness (they are half a
  millimetre here, a fifth of that in life); a cut-open view in the app.
- [x] F9. 15 to 18 Nov, the skull's inside (the owner's rings on the sawn skull:
  "add the internal skull details and grooves", "this is too thick"): the
  cranial cavity's own surface (tools/scratch_body/inner.py): the four
  occipital fossae and the cross between them, the crest forking at the great
  opening, transverse, sigmoid, sagittal and inferior petrosal grooves, the
  petrous pyramids with the meatus, jugular tubercles, crista galli, the
  meningeal vessels' grooves, granulation pits, the convolutions' impressions.
  The hind wall is thinned to measured figures (Gray p. 132; Gupta et al. 2025,
  doi 10.7759/cureus.98489): 11 mm at the protuberance only, 2.3 mm compact in
  the cerebellar fossae. dev/inner_check.py finds no place broken through.
  Not done: the drum's cavity and inner ear, foramen rotundum, the carotid
  groove, the vault's own thickness map in front of the occipital. The owner
  has said to leave the skull for now.
- [ ] F10. 18 Nov, the owner: "ignore skull for now and start from foot
  upward." The foot's bones from scratch, traced from Gray's plates (Fig. 264
  to 291, pp. 262 to 277), compact and spongy inside by structure.py's rules;
  then the ankle and leg, and on up.
  - [ ] Calcaneus (`tools/scratch_body/foot.py`). The first one was sent 18
    Nov and the owner turned it down twice on 19 Nov: "the heel looks no
    where near similar as the images." and, of the rebuilt one, "bone surface
    details are not similar". Nothing more is sent until it stands beside
    the plates like for like. Rebuilt from the plates themselves:
    - `platematch.py` finds each plate's outline, the bone is what lies
      inside all four (Fig. 264 above, 265 below, 266 and 267 the sides),
      and `dev/fit_plates.py` finds how each plate is drawn. Neither side
      plate is a level side view: both are from about 14 degrees above, Fig.
      267 also 13 degrees from behind. Outlines lie about 1 mm apart on the
      mean (worst 3 to 5 mm).
    - cut in by hand from the plates and Gray's text: the upper surface
      (posterior facet, sulcus, sinus tarsi as a hollow, the shelf and its
      underside), the trochlear process as a level ridge with the groove for
      the peroneus longus under it, the lateral process, the tuberosity's
      line, the three joint surfaces.
    - `foot.emboss` turns each plate's shading into relief
      (`platematch.shading_relief`: a face turned from the light is dark and
      so is a hollow; first the broad run of tone, then what is finer than
      4 mm; kept off the joint surfaces).
    - marks traced in a plate's own pixels (`CALC_MARKS`, laid by
      `foot.lay`): the foramina each plate dots, the anterior tubercle and
      the slit foramina of the sole, the medial process's border, the
      tuberosity's rim, the sinus tarsi's lateral rim.
    - the plates' fine drawing laid on as relief (`platematch.ink_of`, kept
      in the traces): what is 0.4 to 2 mm across, run together along the
      plate's own lines so it comes out as the streaks the plates draw, not
      as pits; a quarter of a millimetre in and out.
    - the shelf's free border falls forward and is 6 to 7 mm tall, as Fig.
      267 draws it; the two processes' front border is 30 mm from the back
      and a clear step, as Fig. 265 draws it.
    - check: `dev/match_plates.py calcaneus` (all four plates, outlines and
      how alike the shading is) and `dev/zoom_plates.py calcaneus <fig>
      --over` (one plate enlarged, the model's edges drawn on it).
    Tried and taken out: a broad first stage of relief up to 8 mm (it tore
    the shelf and the joint surfaces' edges).
    Open, 19 Nov: beside the engravings it still reads as soft clay. The
    medial view (the groove under the shelf as a deep shadowed channel, the
    medial process), the sole (the cuboid surface's band, the underside of
    the shelf) and the lateral view (the pocket under the trochlear process)
    are the least like; shading alike 0.4 to 0.7 bare, 0.6 to 0.7 with
    relief and ink (1 would be the same picture).
    25 Nov, marks the layers themselves left, found and taken out: grids
    of dots on the medial wall (a plate's relief stopped dead along the
    shelf's shadow line; it now fades out over two millimetres), a zigzag
    from pixel to pixel in the shading solver, creases along the relief's
    limit (now bent over to it, limit 2 mm, one stage), and cross-hatched
    ink laid on as dimples (all but left out; streaks run 4 mm).
    Later that day, by a worker and passed in review: the seam under the
    shelf (the cut now comes in gradually), the straight borders (edges
    wander, the tuberosity's line varies from a step to a slope), a crack
    where two plates' relief disagreed, label leader lines laid on as
    grooves, the lateral process as a tooth. Outlines as before (mean 0.8
    to 1.1 mm from each plate's).
    Still open: the medial wall is too flat (Gray: "deeply concave"); the
    shelf's tip falls short of Fig. 267's outline; the tendon groove and
    the sole's cuboid band are weak; softer than the engravings overall.
  - [ ] Talus, the cuboid and the navicular: started 25 Nov, side by side
    with the heel bone (the owner: "u can run multiple bones at once"),
    each in a file of its own (talus.py, midfoot.py).
    Talus, 25 Nov: two repair rounds used, not accepted. Right: all four
    outlines (mean gap 0.62 to 0.75 mm), the three surfaces for the heel
    bone with their rims, the groove between them, the tendon groove
    behind. Wrong: the pulley surface for the tibia is still close to a
    box (near-straight top from behind, a crease along its front-lateral
    border, a near-vertical medial wall); the hind tubercle is a knob; the
    medial ankle facet does not read; the neck's rough bone is a band.
    Next try is a new task, not a third repair: build the body from
    cross-sections taken across the pulley, not from the plate outlines'
    common solid.
    Talus, later on 25 Nov: accepted against the bar after that new task
    and its two repair rounds. The body is built from cross-sections; the
    pulley surface's own border is traced from the line inside Fig. 270
    (not the silhouette), so from above it is a wedge whose front-to-back
    width ratio is 1.37 against the plate's 1.36, with the two ankle
    facets showing beside it as strips of the plate's widths. Outlines:
    mean gap 0.64 to 0.79 mm. The check pictures now use one side light
    with nothing clipped to white; the old ones flattened the top. Open:
    the pulley's front-lateral corner is sharp; the walls at the front
    are near vertical because the plate shows only a 1 mm strip there;
    the medial tubercle still reads rather round; softer than the
    engravings overall.
    Cuboid, 25 Nov: accepted against the bar after two repair rounds
    (Fig. 274 mean gap 0.51 mm, Fig. 275 0.52 mm). The surface for the
    heel bone has its rim, the tuberosity its oval facet, the rough bone
    its irregular pits; the ruled lines, the toothed edge and the dashed
    seam are gone. Open: at the lower left of Fig. 275 the outline stays
    up to 4 mm inside because Fig. 274 and Fig. 268 stop the bone there
    (the plates disagree); the upper surface is a little lumpy; the
    medial view's front top corner is squarish.
    Navicular, 25 Nov: two repair rounds used, not accepted. Right: the
    Fig. 276 outline (0.13 mm) and the three facets with their ridges.
    Wrong: a block edge along the upper surface's front border, a torn
    dark margin on the sole side and a seam on the lateral side (the
    facet and rim layers seen edge-on); fine streaks on the upper surface
    that come from the shared grain step in foot.py; and Fig. 277 (the
    surface for the talus) is still not fetched or fitted. Next try is a
    new task once Fig. 277 is in hand.
    Navicular, later on 25 Nov: accepted against the bar after that new
    task. Fig. 277 (cut from the 1918 scan) is fitted: mean gap 0.32 mm,
    worst 1.35; Fig. 276 0.23 mm. The surface for the talus is an oval
    hollow with a continuous raised lip, broader laterally; the
    tuberosity is rough and projects down; the block edges, steps, torn
    margin and seam are gone (the steps came from the hull being read
    from windowed outline points, now filled row by row and eased). The
    occasional facet for the cuboid is left out. Open: Fig. 277's pose is
    not fixed by its outline alone (nod and turn were set from the
    caption); one near-straight 8 mm border on the upper surface; the
    rough rim is thin at the top left from in front; on the sole side the
    front surface shows as a dark field past the tuberosity (a real edge,
    to be looked at again under side lighting). foot.grain's fibre term now takes
    its smoothing per axis (default unchanged, so the heel bone is the
    same); the short bones do not call it yet, so any streak left on
    them has another cause (layers taken on at a slant) and is to be
    looked for there.
  - [ ] The cuneiforms (cuneiforms.py), 25 Nov, three rounds: outlines and
    joints accepted (Fig. 278 to 283 mean gap 0.20 to 0.40 mm, worst
    2.1; no overlap; joint gaps median 1.0 to 1.6 mm), the joint
    surfaces traced from the engraved lines. Surface not accepted and
    the repair budget is spent: the surfaces are smooth planes meeting
    at hard creases, the rough bone is still evenly bumpy, the third's
    surfaces for the second and fourth metatarsals are faint, seams on
    the third from behind and above. Next: a new task with another
    method for the surface, after the navicular.
  - [ ] The navicular is reopened (accepted on Fig. 276 and 277 only): on
    Fig. 268, a right foot, its front outer corner stops 6 to 8 mm
    short, so the third cuneiform is 3.4 mm from touching it. Size is
    right; the tilt and the plan outline are wrong.
    Task B round 1 (not accepted, kept): tilt alone cannot fix it (width
    plus height stays 66 mm at any roll; the plates need 74): the
    missing 7 mm is the outer end, which Fig. 276 foreshortens. Refitted
    with its facet ridges on Fig. 268's joint lines: plan gap mean 0.68
    mm (was 1.67), worst 2.0 (was 7.3), corner at x -20.7 (was -14.8),
    no overlap with talus, cuboid or cuneiforms, third cuneiform 1.1 mm
    off. Wrong: facets are creased slabs, a slit on the talar hollow's
    rim, a shelf edge in front. Found on the way: the second and third
    cuneiforms were nudged back 1 to 1.6 mm to reach the old short
    navicular (to be reset), and the talus seated in the navicular sits
    about 11 mm lower than Fig. 290 and 268 draw it: the foot needs one
    assembly frame from Fig. 268, 290 and 291 before more bones.
    Task B, repair 1 (kept, not accepted; task stopped here): cuneiform
    nudges reset to Fig. 268's joint lines, outlines hold (plan 0.68 mm
    mean, Fig. 276 0.26, Fig. 277 0.34), the trough, ruled edge and step
    on the front are gone. Not met: the three front facets barely read
    as separate fields, a shadowed wall remains inside the talar rim,
    the rim is 0.0 mm thick at one place. Cause is outside the bone:
    with the cuneiforms on Fig. 268's lines their bodies overlap the
    navicular's outline by 1.0 to 1.6 mm, and the seated talus head
    eats the rim. So the last repair waits for the assembly frame.
  - [ ] Foot assembly frame: one frame from Fig. 268, 290 and 291 giving
    every tarsal bone's place and joint lines, with the conflicts
    between bones measured, before any bone is refitted.
    Measured (foot_frame.py, traces/foot_frame.npz; accepted as a
    measurement): the side plates' vertical is not Fig. 268's normal.
    Fig. 290 is turned 18.8 degrees and Fig. 291 12.3 against the plan
    view, so every height read from them as if upright is off by up to
    7 mm. Registration residuals 1.0 mm rms on Fig. 268, within 2.7 mm
    on the side plates. Causes: the talus has the wrong pose, not the
    wrong size (15 degrees head-up, 5.6 mm lateral, 4.8 mm back; plan
    gap 3.6 to 1.2 mm); the navicular's hollow was fitted to that
    wrong talus; the cuboid sits about 14 mm too high and needs 14
    degrees of roll (Fig. 291 alone, low confidence, with the third
    cuneiform's 6 mm rise). No bone needs rescaling.
    Order: talus to its target and the calcaneus placed; navicular's
    talar hollow refitted to the talus there; cuboid and third
    cuneiform together after re-reading Fig. 291 at 300 dpi; first and
    second cuneiforms; then the navicular's cuneiform facets (its last
    repair).
    Step 1 (talus.py, foot.py, midfoot.py; kept, not accepted): talus
    and calcaneus posed at the frame's targets (talus on Fig. 268 3.60
    to 1.17 mm mean, 290 3.95 to 2.99, 291 4.27 to 2.24; bone shapes
    bit-identical), the navicular's hollow cut by the talus head there:
    rim whole (least 1.0 mm all round, was 0.14), slit and pits gone,
    joint overlap 0, median gap 1.10, facing area 603 mm2. Not met: the
    talus floats over the calcaneus (posterior facet 8.3 mm apart,
    middle 6.4; only the anterior bears) and no pose seats it: the
    talus's facets span 32 mm centre to centre, the calcaneus's 19, so
    one bone's facets are misbuilt. A bar still crosses the navicular's
    hollow low down and the hollow fills less of the face than Fig.
    277 draws. The talus target may be 2 to 3 mm too far back.
  - [ ] Subtalar joint: find from each bone's own plates which facets
    are misplaced (calcaneus Fig. 264 to 267, talus Fig. 270 to 273),
    reshape that bone, seat the joint.
    Attempt 1 (talus.py, foot.py), kept, joint not seated: against
    their own plates the talus's hind facet was tilted (front outer
    part 1.6 to 3.2 mm high, hind part 1.2 to 3.4 low, Fig. 273) and
    the heel bone's hind facet 1 to 1.4 mm low behind (Fig. 266, 267);
    both corrected, own-plate fits the same or better. The gap only
    fell from 7.9 to 6.8 mm (middle facets 6.4). What is left is not
    in either bone's plates: Fig. 290 puts the joint 10 to 13 mm lower
    than both bones' middle facets and Fig. 291 puts it between the
    bones; Fig. 271 and Fig. 264 disagree on facet spacing by 5 to 14
    mm; both hind facets are convex across. The earlier note that the
    talus may sit 2 to 3 mm too far back is not supported. Next, a
    different method: pose the pair from the joint lines the two side
    plates draw (re-read at the joint), not from each bone's outline
    alone. (Started and stopped the same night: overtaken by the
    owner's change of method, next item.)
  - [ ] 26 Nov, the owner: "let's change the approach for complex bone
    collections. make the full foot bones then we separate them." So
    for the foot (and later the hand, the spine, the pelvis): build
    the whole set as one solid from the plates that show it together
    (Fig. 268 from above, 269 from below, 290 inner side, 291 outer
    side), then cut it along the joints into bones. Each joint is one
    shared surface, so the two faces fit by construction and nothing
    floats or passes through. Each bone's own plates (Fig. 264 to 283)
    then give the faces hidden in the joints and check each piece.
    The single-bone builds (foot.py, talus.py, midfoot.py,
    cuneiforms.py) stay as sources of detail, not as the assembly.
    Steps: 1 whole-foot solid and joint surfaces, tarsus first
    (foot_whole.py); 2 cut and check each tarsal against its own
    plates; 3 metatarsals and phalanges the same way; 4 surface detail.
    Step 1, attempt 1 (foot_whole.py), saved, not accepted: the joints
    do fit by this method (no two bones overlap; joint spaces 1.2 mm
    over 90 to 100% of nine of eleven joints; sinus tarsi open) and the
    whole matches the four plates' outlines at 0.7 to 1.5 mm. But the
    surface is ruined: pushing the rim to the outlines made flat walls
    and terraces, bridging the joints left flat waffled faces and
    stubs, each bone fits its own plates worse (1.1 to 2.6 mm against
    0.2 to 1.0), the peroneal trochlea and the cuboid's groove are
    flattened. Decided for repair 1: free surfaces come from the single
    builds warped smoothly (no silhouette clamp); a joint surface is
    shared only over the true contact; the line on Fig. 290 taken as
    the talocalcaneal joint (7 to 10 mm low) is not used as a joint
    line (it runs along the sustentaculum's under edge) and Fig. 291
    with the bones' own plates rules there; a bone may be stretched
    smoothly up to 12% to fill the whole, since Gray's single-bone
    plates carry no common scale.
    Step 1, repair 1 (foot_whole.py, traces/foot_whole_warps.json),
    saved, failed; the supervisor's ruling was the wrong way: the
    seven single builds, each moved and stretched smoothly within 12%
    and 2.5 mm and solved together, cannot be brought to fit. Keeping
    their own shape leaves the main joints 2.5 to 14 mm open and the
    whole 2 mm off the plates; forcing the joints pins every limit and
    still leaves 4 to 10 mm. The single bones' facets disagree with
    their partners in shape, not only place (talus on heel bone 5 to
    10 mm; the third cuneiform's traced cuboid facet faces up and back
    14 mm from the cuboid, so that build or its tracing is turned
    wrong). So the separately built bones cannot be the base. Task
    closed. Next, a new task and the owner's method taken literally:
    model the tarsus as one solid straight from the four whole-foot
    plates (each bone's own visible outline in each of the four views
    gives its territory; the drawn joint lines in two or more views
    give each joint surface), cut it, and only then lay each bone's
    own-plate detail onto its piece.
    Tarsus whole (tarsus.py, traces/tarsus_*), attempt 1, stopped by
    the worker: each tarsal's territory and joint lines traced on Fig.
    268, 269, 290, 291; the one solid as a top and a bottom surface
    over one plan outline gave vertical prism walls and no overhangs.
    Repair 1, saved, not accepted: the solid is lofted from coronal
    sections (width, top and bottom from the four plates; the shape
    between from the single-bone builds' normalised sections, never
    their size or pose); no prism walls; nine joint surfaces cut it
    into seven bones with no overlap. Calcaneal pitch 23.2 deg (plate
    23.1), navicular height 30.8 mm (29.6). Fails: midfoot bones do
    not fill out to their joints (spaces about 2 mm, cuneiforms 3 to
    6 mm apart off their facets, navicular short of the first
    cuneiform) and sit 2 to 3.5 mm inside their plate territories;
    torn edges round the talonavicular joint; talus box-like; own-
    plate relief not started. Repair 2 (the last) to follow.
    Repair 2, saved; task closed with the joint fit kept and the
    shape not accepted: each part's field is a true distance and the
    drawn joint lines of all four plates constrain every joint
    surface. Whole outline 1.02 and 1.03 mm on Fig. 268 and 269, 1.89
    on 290, 2.29 on 291 (target 2.0). No overlap; joint space median
    1.2 to 1.44 mm at every joint; within 0.8 to 2.0 mm over 92 to 97%
    of the talocalcaneal, calcaneocuboid and talonavicular facets and
    80 to 89% of the six midfoot facets (the rims fall away). The
    talonavicular joint is an ellipsoid, longer transversely, clean.
    Pitch 22.3 deg, navicular height 30.2 mm. Open: talus still box-
    like (normalising each section into its box flattens the dome);
    Fig. 268's talus hind border disagrees with the side plates'
    posterior process by 9 mm (re-read the trace); second cuneiform
    2 to 3.3 mm off on the side plates with a fringe and a fin on its
    faces; sinus tarsi 2.8 mm at its narrowest; no own-plate relief.
    So the whole-first method gives fitting joints; next, a new task
    with a different method for the shape: conform each single-bone
    build to its cut piece (joint faces from the cut, the rest of the
    surface from the single bone), instead of normalised sections.
    Conforming the single builds (26 Nov), blocked and not kept: each
    build was registered onto its piece (similarity plus a quadratic
    warp), moved onto the joint faces and re-cut. Position, outline
    and joint spaces held (whole outline 1.06, 1.09, 1.83, 2.14 mm;
    talus on its own plates 1.1 to 1.3 mm against the piece's 1.96),
    but wherever a build differed from its piece by more than about
    1 mm the shift and cut left terraces, fins and flaps on every
    bone, the builds' own rough texture came through, the calcaneus
    got a void and a loose fragment, the cuboid's build stood 6.6 mm
    above its piece, and the first cuneiform missed its plates (1.7 to
    1.8 mm). Lesson: the separately built tarsals cannot be carried
    into the assembly, as a base or as a skin. Next, a third method:
    model each bone's free surface afresh in the assembly frame from
    its own plates (Fig. 264 to 283), smooth by construction, keeping
    tarsus.py's joint surfaces; talus and calcaneus first.
    Sculpting afresh (26 Nov), blocked and not kept: talus and
    calcaneus modelled from primitives in the assembly frame and
    outline-fitted (own plates 0.9 to 1.5 mm against the pieces' 1.3
    to 2.9; joints 1.20; sinus tarsi 3.2 mm). It failed on shape: the
    joint and guard cuts on a free surface that does not reach the
    joint left fins, flaps and torn rims, the talus stayed boxy with a
    crease at the trochlea, outline moves ribbed the calcaneus, whole
    outline Fig. 291 went 2.29 to 2.45 and navicular height 30.2 to
    29.0. Lesson: any cut applied after the free surface is made
    leaves slivers. Next, a fourth method: no cuts; talus and
    calcaneus lofted together from shared cross-sections, the joint
    space drawn into each section.
  - [ ] The metatarsals, phalanges; the foot together.
- [ ] F11. 25 Nov, the owner: "switch back to the skull and mandible so we
  fix every single part of them especially the mandible and skull base";
  later the same day: CT, other radiology and ready-made 3D may help, "ONLY
  as helpers not main the mains are images" (measurements and sections
  only, no surface copied; plates win). One worker per file, judged against
  Fig. 176/177 (jaw) and 187/193 (base).
  - Skull base openings (foramina.py; skull2.whole now calls
    foramina.through): partly accepted after two repair rounds. Done: the
    three-sided block under each greater wing is gone; oval, spinous,
    lacerum, carotid and jugular openings pass into the cavity; the great
    opening's lower rim is within 1 mm of Fig. 187 at three stations; the
    condyles are the traced kidney shape, 19.8 / 36.1 mm apart front / back
    (plate 19.6 / 36.4), axes 37 degrees; the oval foramen is a plump oval;
    hypoglossal canals 3 mm. Open: the spinous foramen still shows a ring;
    the lacerum is not jagged enough; the carotid canal's passage narrowed
    to 3 / 2 mm because it ends in the now part-floored lacerum (it needs
    its own opening above the floor); from above the great opening's front
    is 8 mm wider at the upper edge than Fig. 193, and Fig. 187 and 193
    disagree there (built as a funnel between them); the carotid's bend
    cannot be seen from outside. The root cause of the block and the shut
    canals is in inner.py (refresh() grows the cavity mask down open canals,
    petrous() then fills them): worked round with lids, the real fix is
    open.
  - Still to assign, one file each: temporal.py (mastoid a ball, styloid a
    cone with a web), sinus.py (sella a block), inner.py (the fix above,
    the internal acoustic meatus a slit, the petrous ridge), the foramen
    rotundum (in no file), surface.py (pits reshuffle over the whole skull
    when any surface changes: seed them by position), pterygoid.py,
    occiput.py, teeth.py.
  - Mandible (mandible4.py): task A's three rounds were never accepted.
    Kept from them: the lingula without its crack, the chin without its
    shelf, and the owner's "turns" eased (body and ramus faces were joined
    over 16 mm; now about 50). Measured against five head CTs (helper):
    the joint's distance from the tooth row is within the real range, so
    the joint stays; the ramus is wrong: upright (89 degrees to the bite
    plane, CT 104), angle about 90 (CT 120), 76 mm tall (CT 61), 93.5 mm
    across the angles (CT 100). Task B rebuilds the side profile from
    Fig. 176 anchored by the tooth row and the joint head.
    Task B, round 1 (not accepted, kept): the ramus leans (101 degrees),
    angle 109 (plate 105, CT 120), 99.5 mm across the angles, the corners
    seen from above and below are gone (largest turn 10.5 degrees per
    5 mm, was 27). Still wrong: the ramus borders and the coronoid are
    ruler-straight, the lower border and chin sit 3 to 8 mm below the
    plate, a pit under the joint head. Open question for the owner: with
    the plate anchored on the teeth, both Fig. 176 and CT put the joint
    head about 5 mm lower than the skull's joint holds it (Fig. 176 also
    4 mm further back); fixing that means moving the skull's joint.
    Task B, repair 1 (partly accepted): the outline now follows the
    plate's engraved line (mean gap 0.7 mm outside the joint head; lower
    border 0.3, chin 0.6, front border 0.2, hind border 0.7), the chin is
    1.3 mm from the plate's (was 7.6 low), the foramen is an oval mouth,
    the pit under the head is a shallow hollow. Open, and held until the
    owner answers on the joint because they come from it: the neck (8 mm
    off the plate, a faint line down its outer side, a small head on a
    broad column from the side), the hind border still rounded like a
    column from behind, the coronoid narrow. One repair round is left.
    Owner, 25 Nov, on lowering the joint: "don't lower". The joint stays.
    Task B, repair 2 (last; kept, task closed partly accepted): the line
    down the outer ramus is gone (it came from a sudden change of
    curvature in the centre sheet), the neck's front edge is concave
    into the notch, the coronoid broader with a convex front edge, the
    hind border tapers in section. Not met and passed to a new task C
    with another method (head and neck rebuilt from sections): from the
    side the joint head is a small knob at the top front of a broad
    column, the hind border still reads as a column from behind, a
    smooth swelling inside the angle, masseter ridges knobbly.
    Task C, round 1 (kept, not accepted): head and neck are a loft of
    horizontal sections under the fixed joint surface; the knob is gone
    and from in front and behind the head is one transverse cap. Not
    met: from the side the head is a dome on a ring groove (a collar),
    where Fig. 176 has the neck's hind edge running straight up into
    the head and one long hollow in front; the hind border still shows
    a bright strip from three-quarter behind; pterygoid ridges and the
    tubercle too faint to see. Joint, sockets, outline numbers held.
    Upper tooth row (skull2.py, palate.py, landmarks.py), accepted with
    open items: sockets on a wider, rounder arch after Fig. 996
    (intercanine 26.7 to 30.5, first molars 42.3 to 47.2, front radius
    15 to 22.6, rows 12.6 to 8.0 degrees each side), every socket within
    1.2 mm of its target (was up to 4.1); ridge, palate, its openings
    and the face of the maxilla follow; bone over the roots no thinner
    on the cheek side; nothing changed outside the maxilla. Open: the
    built teeth in contact are 3 per cent shorter along the row than
    Gray's (so the arch is 1.6 mm short of full width; a teeth.py
    task), the palate ends 6 mm behind the third molar where Fig. 160
    has about 13 (moves the choanae; own task), lesser palatine
    foramina barely visible.
    Lower tooth row and body (mandible2.py, mandible4.py, landmarks
    LOWER_ARCH), partly accepted: round front and near-parallel molar
    rows (front radius 16 to 24.4, rows 13.2 to 6.3 degrees each side,
    first molars 40.9 to 47.1 mm apart), body widened to 64 mm at the
    first molar (CT 64.7), upper row outside the lower all round,
    overjet 2.5 mm, root cover better on seven of eight teeth, joint
    and head unchanged, neck lumps gone. Not met: canines 23.7 mm
    apart (target 27.2; Fig. 997 wider still) and sockets 1.5 to 3.6
    mm from target, because the built teeth do not pack like Gray's
    (front crowns flare, molars 12.1 mm long against 10 to 11); chin
    gap 0.60 to 0.68; a softened ledge behind the third molar and a
    long line on the inner face from below; the stretch behind the
    third molar is 46.6 mm (CT 33 to 44). Next: tooth widths in
    teeth.py, then both rows refitted through the packing.
    Tooth widths (teeth.py, teeth2.py), accepted: every lower tooth
    stood back to front (teeth.frame turned x round for the lower jaw;
    hind cusps and root bends pointed forward), now fixed. A WIDTH
    table scales each tooth along the row to Gray's size, built within
    0.13 mm: upper 8.65 6.2 7.6 7.0 6.7 10.5 9.6 9.3, lower 4.9 5.75
    6.95 7.1 7.3 10.45 9.95 10.75. A tooth's own size follows the
    single-tooth plate (Fig. 1002) where the arch drawing disagrees,
    so the upper row is 1.5 mm longer than Fig. 996. Contacts all on
    the crowns' contact areas. Found: the socket targets given to both
    row tasks were crown centres read off the plates, not sockets (the
    supervisor's error); front crowns lean out, so sockets lie on a
    smaller curve. Not yet done: both rows refitted with targets at the
    crowns, and the jaws' sockets rebuilt and checked, since the lower
    roots now bend the other way (socket walls move up to 6 mm).
    Both rows refitted to the crowns (skull2.py, palate.py,
    landmarks.py, mandible.py, mandible2.py, mandible4.py), kept, partly
    accepted: crowns sit on Gray's arches (Fig. 996 upper: worst miss
    1.27 mm at the second incisor, mean 0.87; Fig. 997 lower: worst
    1.17, mean 0.73); upper front teeth bite outside the lower (overjet
    2.6, overbite 3.1); bone round every socket (thinnest 0.64); width
    across canines 33.2 upper, 26.3 lower; across first molars 49.2 and
    47.3; joint not moved. Not met, repair 1: the body is 68.0 mm wide
    at the first molar (bar 62 to 66, CT 64.7); about 1 mm of daylight
    between upper and lower molars with the jaw shut; a shelf of bone
    above the chin in front of the lower incisors; the turn near the
    mental spines (11.8 and 13.8 degrees at x 4 and 6) not shown clear
    of a crease; palate bone thin inside the upper second premolar and
    outside the third molar. A chore: make.py line 164 still places
    sockets by the old table, up to 2 mm from the packed teeth.
    Repair 1 (mandible2.py, mandible4.py), kept: with the jaw shut the
    premolars and molars now meet (least gaps 0.03 to 0.12 mm, none
    passing into another; lower P1 to M3 raised 0.2 to 1.9 mm with
    their bone, joint and upper row untouched); the shelf above the
    chin is gone; the body is 65.9 mm wide at the first molar; the
    inner chin shows no crease under raking light; upper cover found
    already sound (2.8 and 1.8 mm). Not accepted, repair 2: thinning
    the outer plate over the molars left a groove and ripples on the
    cheek face between the second premolar and first molar; a
    square-edged block shows at the incisor sockets' front rim in the
    bone-only view; the lower canine's tip stays 0.9 mm short of the
    upper teeth.
    Repair 2 (mandible2.py, mandible4.py), accepted; task closed: the
    groove and ripples on the cheek face are gone (root swellings are
    one long low swelling; the wall thins in one smooth taper), at the
    cost of breadth: 66.8 mm at the first molar, 0.8 over the bar,
    taken because a clean surface matters more. The incisor sockets'
    front rim is thin and scalloped with pointed septa. The lower
    canine now stands 0.25 mm from the upper teeth. Bite, rows, joint
    unchanged. Open, small: a square-edged block on the tongue side at
    the midline between the central incisor sockets (seen in the left
    three-quarter bone-only view; may be the mirror seam or the view's
    own cut, to be checked first); make.py line 164.
    Palate's hind border (palate.py, skull2.py), accepted with open
    items: read at 300 dpi, Fig. 996 puts the posterior nasal spine
    12.6 mm behind the third molars' line with the border concave to
    either side (9.9 mm at its shallowest); built 12.3, every point
    within 0.5 mm (was 5.7). The choanae's lower edge and the nose
    floor follow; transverse suture moved to the plate's place; the
    two lesser palatine foramina now open on the pyramidal process
    (they were being filled by pterygoid.py); the cliff behind the
    greater foramen is a slope. Tooth row, sockets, bite, clearances
    unchanged. Plate conflict, ruled: Fig. 187 draws the spine only
    7.8 mm behind the third molar; the plates' palatine plates are the
    same length, they differ in where the teeth sit. Fig. 996 rules
    because the tooth row was fitted to it. Open: pterygoid.py's
    pyramidal process must move back 3 to 4 mm to follow, is still a
    squared block and now shows a sharp notch; the vomer's foot ends 8
    mm short of the spine (nose.py); bones.py line 258 still carries
    the old border; no whole-skull build was run (needs 13 GB).
    Pyramidal process, vomer's foot, bones map (pterygoid.py, nose.py,
    bones.py, palate.py), kept, not accepted: the process and the
    plates' lower ends moved back up to 3 mm and now stand within 1 mm
    of Fig. 996 at x 17.6 to 22.6; the notch is gone; the process is a
    rounded wedge; the outer plate's lower hind corner no longer
    sticks back as a rod (Fig. 189); the vomer's hind edge reaches the
    spine; bones.py reads palate.HIND and paints the new hind palate
    as palatine bone. Border, teeth, bite unchanged; clearances to the
    last molar and tuberosity grew. Not accepted, repair 1: seen from
    behind, the process and the palate's corner make a level straight
    band running outward from the hamulus; the outer plate's lower
    part still reads as a dark bar edge-on. Still regional builds only.
    Repair 1 (pterygoid.py), accepted; task closed: the process is now
    a wedge filling the notch between the two plates' lower ends, its
    hind face grooved into the pterygoid fossa, its lower end sloping
    down and outward to the tuberosity (Fig. 169, 187, 189); no level
    band from behind; the outer plate's lower front is thicker and
    runs into the tuberosity, so the bar is gone. Positions within 1
    mm at x 17.6 to 22.6 (1.25 at x 15.5, set by the hamulus root);
    fossa no shallower; clearances hold (tuberosity to plate 3.0).
    Open, small: a 2 to 3 mm knob where the outer plate meets the
    tuberosity; the second lesser foramen reads as a slit obliquely.
    Base openings, attempt 1 (foramina.py; kept, repair to follow),
    against Fig. 187 and 193: foramen spinosum no longer a drilled
    ring (small uneven opening, canal leaning to the middle fossa);
    spine of the sphenoid added; foramen lacerum brought from 10.6 by
    6.9 to about 6.5 by 5, ragged, upper mouth on Fig. 193; carotid
    canal has its own mouth, rises, bends and opens into the lacerum's
    hind wall; the magnum's front rim is thick and rounded and the
    clivus one slope (the 3 mm step and the side ledge are gone).
    Not accepted: the spine reads as a peg; the carotid mouth and the
    stylomastoid foramen read as round pits; a faint notch on the
    clivus. For other files: inner.py (petrosal groove sealed inside
    bone on the right, internal acoustic meatus about 5 mm behind
    Fig. 193, ruled creases on the petrous crest, middle fossa floor
    13 to 17 mm thick at the ovale), sinus.py (sella a hard box).
    Repair 1 (foramina.py), accepted; task closed: the spine of the
    sphenoid is a flattened pointed blade grown from the wing's hind
    angle with a wide root, the two sides different; the carotid and
    stylomastoid mouths are uneven ovals, sharp on one side with a
    soft slope on the other; the ovale's inner ledge is gone (upper
    and lower bores matched); the clivus notch is eased. Outside the
    base box 0.001 mm; styloid 0.017 mm. Open, small: the lacerum from
    below is still 20 to 50% over Fig. 187; the stylomastoid foramen
    is still a plain dark pit at 0.5 mm.
    Sella turcica, attempt 1 (sinus.py; kept, not accepted): the box
    is replaced by a saddle: tuberculum sellae, chiasmatic groove,
    hypophyseal fossa (10.8 mm long, plates 10.3 and 9.7; 8.0 mm deep,
    plate 8.8), dorsum sellae with posterior clinoid processes,
    carotid grooves. Sinus wall 1.0 mm under the fossa (Lazaridis et
    al., Clin Anat 2010: floor 0.9 mm), thinnest 0.88. Clivus line
    unchanged. Fails in the real build: inner.middle_fossa's cut
    turns the body's sides into upright walls at x 8.5 (passed to the
    inner.py task); the dorsum reads as a slab with steep straight
    sides; the fossa's front edge is nearly straight.
    Repair 1 (sinus.py), accepted; task closed: the fossa is a
    rounded oval wider than long (half-width 7.0), concave both ways,
    open at the sides, its front wall a curved slope from the
    tuberculum; the dorsum is narrower above than at its root, with
    a notch for the abducent nerve on each side, the posterior
    clinoids as knobs and its back hollowed across into the clivus
    (clivus margins up to 0.25 mm, midline unchanged); the body's
    sides slope into the carotid groove. Length 11.0 mm (plates 10.3,
    9.7), depth 7.9 (8.8); floor over the sinus 1.05 mm. Open: a
    small pit on the body's side near (10, 7, 20) cut by the foramen
    lacerum's upper funnel in foramina.through (passed to that
    task); the dorsum's back with the clivus top reads as a broad
    trapezoid (Gray calls it a square plate).
    Inside of the base, attempt 1 (inner.py; saved, not accepted),
    against Fig. 193: the petrous top is rebuilt as a height field
    over the plate's crest (blunt uneven ridge, superior petrosal
    groove, arcuate eminence, tegmen, trigeminal impression); the
    ruled creases are gone. Internal acoustic meatus moved to the
    plate's place as an oval funnel (left 1.1 mm off, right 2.0 and
    too small). Inferior petrosal groove open on both sides, the
    sealed slit gone. Middle fossa floor thinned from 4 to 7 mm to
    about 3 mm at the ovale (CT beside the ovale 2 to 3 mm). The
    middle fossa hollow kept off the sphenoid body. Fails: on the
    thin floor foramina.through's upper funnel and lip make the ovale
    and spinosum read as craters from above (ovale 14 by 13 against
    the plate's 6 by 4) with a squared notch; the sella still reads
    as a box from above; right meatus; a few new thin spots; the
    crest 3 to 4 mm off at x 55 where the model is 8 to 10 mm
    narrower than the plate. Repair to follow in inner.py and
    foramina.py together.
    Repair 1 (inner.py, foramina.py), accepted; task closed: the
    crater came from thinning a round patch into a thick floor; the
    whole floor is now thinned from the petrous edge forward and
    fades out before the jaw socket, and foramina.through's upper
    funnel is a third of the local floor thickness. From above the
    ovale is 8.0 by 4.2 (plate 7.6 by 4.0), the spinosum about 2.5
    (2.0); meatus left 0.4 mm off, right 0.9, 4.4 by 2.3 and 3.7 by
    1.7 (plate 4.2 by 3.0). No new thin bone. The lacerum's funnel is
    kept off the sphenoid body (the pit is gone). Under face
    unchanged. Supervisor's ruling: the upper mouths of the ovale and
    spinosum sit 4.5 and 2 mm behind Fig. 193's because a 3 mm floor
    cannot carry the canal that far; Fig. 187 (the firmer
    registration) and the thin floor are kept, and Fig. 193's
    registration in the middle fossa is to be re-checked. Open,
    small: the meatus's short axis; a soft ramp on the floor at x 31
    to 40; a rolled rim round the lacerum's upper mouth; thin bone
    from sinus.air at (-17.7, -2.3, 5.4).
    Whole-skull check (26 Nov, bf6fa85): the whole skull with the jaw
    seated builds at 0.5 mm in under 3 minutes and 2.3 GB (skull2.build
    on the full box, skull2.whole, mandible4.build seat=True; needs
    tools/anatomy_teeth.py on the path). Every skull check from here is
    on the whole build: the regional scripts swallowed two exceptions
    (inner.sagittal, inner.front) and cut the sinuses short (maxillary
    1 cm3 against 15 to 16). The audit's 25 faults, to work through:
    lower central incisor sockets merge (no septum for 10 mm); coronoid
    9.5 mm low and thin, angle about 101 degrees; condyle's medial pole
    0.1 to 0.4 mm from the socket roof; ruled crease down the dorsum
    sellae and clivus (sinus.body mirrored half); boxy sphenoidal sinus;
    two flat lumps over the choanae and a bar under the basisphenoid;
    sockets read as drilled holes, 11 loose bone crumbs by the canine
    sockets; straight edges under the tympanic plate and along the arch;
    blocky mastoid; meatus and jugular openings too round; no foramen
    rotundum; straight olfactory grooves; one midline strip on the
    maxilla under the nose; digastric fossae not visible. make.py's
    do_skull still builds the old skull.py and mandible.py.
    Sutures (skull2.sutures, plates.SUTURE_TEETH), accepted: each side
    is cut after mirroring with its own teeth (left against mirrored
    right correlates under 0.25; before, exact copies); the teeth are
    interlocking tongues of uneven breadth, reach and lean (Gray p. 134,
    177, 284), the squamosal smooth; courses are draped every 0.1 mm on
    the real surface, so the coronal and lambdoid leave bregma and
    lambda without a straight chord or corner (coronal on Fig. 188
    within 0.3 mm, lambdoid 0.8). Groove 0.4 mm deep, 1.0 mm wide at
    half depth. Open: the lambdoid's lobes are rounded and of similar
    size where Gray draws deep loops (limit of the 0.5 mm grid);
    bones.py not rerun with the new "<name>, left/right" midline keys.
    Jaw shape (mandible4.py, traces/mandible_fig176_outline.json),
    accepted on the whole build: the side outline is refitted to Fig.
    176 (registered on condyle top, gonion, pogonion; the plate's
    lettering taken out of the trace). Coronoid tip 0.4 mm from the
    plate (was 3.1 low, 5.7 back) and 8.25 mm broad 5 mm below the tip
    (plate 7.45); notch a wide sigmoid, lowest point 0.8 mm off; angle
    106 degrees (was 101; plate 105); mean outline miss 0.66 mm (was
    1.62). A 0.76 mm septum parts the lower central sockets (they had
    merged for 10 mm). The head's medial pole is shaved 1 mm on its
    upper face: at least 1.07 mm to the socket roof (was 0.14); the
    condyle top and the socket are not moved. Mental spines are four
    small unequal tubercles, digastric fossae two shallow ovals
    (chin_marks). Open: the septum touches the central roots (0.12 mm)
    because the roots lean to the midline (teeth.packed; a distal root
    tip in teeth.py would cure it); coronoid tip 2.75 mm from the
    infratemporal surface and its front border 2.1 mm from the maxilla
    behind the third molar; re-check the joint if the socket changes.
    Sphenoidal sinus (sinus.py), accepted on the whole build: the box
    is replaced by two unequal cavities of rounded lobes with a bent,
    off-centre septum and a crescent partial septum each side (Gray p.
    149); left 3.4 cm3, right 4.5; openings forward kept. Sella
    unchanged (within 0.01 mm); wall under the fossa 1.04 mm on the
    midline; least wall 0.72 mm (as before); longest straight run of
    wall 7.3 mm (was 16.7). Two audit items closed as not real: the
    "crease" down the dorsum and clivus is the septum inside the body,
    not the surface (surface slope across the midline under 0.1), and
    the "bar" under the basisphenoid is the smooth rise set by
    base.HEIGHTS. To do, found by switching parts off: the lumps over
    the choanae come from pterygoid.build (x 12, z 29 to 33) and the
    skull2.py Ellipsoid((19,-10.5,37.5),(8.5,5.5,5.5)) (x 10 to 20,
    z 32 to 37).
    Tooth sockets (teeth2.py, teeth.py), accepted for the upper arch
    and the roots: the sockets are moulds of teeth2's roots, so the
    roots were given what Gray describes (p. 1116-17): a lean along
    the arch growing to the tip (ROOT_LEAN), grooves down the contact
    faces of single roots (GROOVES), a rounded vault under the lower
    molars' fork (FURCATION). Crowns and the bite unchanged (0.06 mm).
    Upper lateral incisor and canine sockets no longer merge (septum
    0.93 mm; was 0, with the palatal wall broken through); upper
    molars show three root sockets from 4 to 6 mm, first premolar two
    at depth; the nine bone crumbs by the canines are gone (roots now
    1.16 mm apart; teeth.loose as a guard). Lower central roots are
    0.63 mm from the midline and clear the septum (min 0.80). Upper
    periodontal space median 0.30 mm. Open, in mandible4.sockets: the
    lower space is 0.45 median (gap=0.3 plus recuts; gap=0.18 gives
    0.3, proved in a scratch build); the lower front sockets still
    join at the crest (margin blur RIM_FRONT and the soft lip); the
    lower molars' inter-radicular septum starts 6 mm down (molar blade
    and blur). Two crumbs left at (8.5, 0, 77) and (47, -0.5, 12.5),
    left side only, made in skull2.whole (probably surface.roughen,
    whose pit draw also reshuffles every pit when the surface changes).
    Lower sockets (mandible4.sockets and the wear clip in whole),
    accepted on the whole build: the repeated soft cuts were pushing
    the wall out, so the cut is now square below the lip and soft only
    within 1.5 mm of the margin (SOCKET_GAP 0.28, RIM_THIN 0.2,
    RIM_SOFT 0.4, SOCKET_WEAR 0.02); the ease that ate the molar septa
    is gone; the chin's marks may not grow bone into a socket.
    Periodontal space median 0.27 to 0.28 (was 0.45), no root touching
    bone. Septa at 1 mm below the crest: central-lateral 1.06 and 1.10
    (were 0.12 and 0.04), canine-first premolar 1.25 (0.72), centrals
    1.02. Inter-radicular septum's crest below the tooth's margin
    point: first molar 2.7 to 2.95 mm, second 3.25 to 3.45, third 4.5
    to 4.85 (were 3.4 to 5.7). Bone over the roots and the joint
    clearance unchanged or better. Open: the third molar's septum is
    low because the tooth forks only 3.85 mm down in teeth2 (a teeth
    task); from above the molar septa still read as a ridge inside one
    pit rather than two clear sockets.
    Choanal roof and the maxilla under the nose (pterygoid.py,
    skull2.py), accepted: the ellipsoid in skull2 that made the block
    over each choana is gone; pterygoid.Web's sloping hind face closes
    the top of the pterygoid fossa instead, the inner plate rises into
    the body in a concave curve (no 1.9 mm step), and the vaginal
    processes are thin leaves (pterygoid.Vaginal), different each
    side. Choanae and nasal opening unchanged (0.01 mm); least wall
    where the ellipsoid stood 1.05 mm (was 0.70). Under the nose the
    single midline strip came from skull2.face's side-view line
    standing 5 mm proud at x 0; it is drawn back, and skull2.juga adds
    the root ridges (canine largest), the incisive fossa and a fine
    intermaxillary suture. Open: the pharyngeal canal is a furrow, not
    a canal (the palatine's sphenoidal process is not built); rounded
    masses beside the roof behind z 29 come from base relief; the juga
    are mirror copies. Built on 5d3bbef, before the tooth-root
    commits: to be confirmed on a whole build of everything together.
    Whole build of 89235c5 (all six changes together): no measurement
    flagged. Joint 1.33 and 1.07 mm, coronoid 2.78 and 2.83, no tooth
    in another tooth or the other jaw, periodontal space medians 0.30
    above and 0.27 below with no root touching bone, every interdental
    septum at least 0.92 mm, bone in front of the upper incisors and
    canines 2.60 to 2.75 mm, the jaw one piece. It found four loose
    pieces of bone (3.4 mm3) inside the new sphenoidal sinus: the right
    sinus kept a 2 to 3 mm wall off the left sinus's air, leaving a
    sheet floating beside the septum. Fixed in sinus.py by capping
    that wall by its distance to the septum plane, with a guard that
    clears loose bone in the sinus's box; volumes (3.34 and 4.51 cm3),
    least wall (0.72) and the sella floor (1.04) unchanged. The skull
    is now the main body plus the two old 0.1 mm3 crumbs at
    (8.5, 0, 77) and (47, -0.5, 12.5).
    Temporal bone (temporal.py; accepted after one repair): the mastoid
    is a loft from Fig. 188 plan outlines, blunt behind and running
    into the occipital surface (tip 33.4 mm below Frankfurt, 15.8 mm
    behind porion; side-outline miss 1.50/0.43 mm; no flat 4 by 4 mm
    patch; the first attempt's fin and full-length crease from behind
    are gone, longest crease on the outer or hind face 6.2 mm at the
    mastoid foramen). The notch is one rounded groove, lip within 1 mm
    of the plate. The tympanic plate's lower border is bowed by a
    separate lip (straight run 6.3 to 5.3 mm), the supramastoid crest
    follows the plate (straight run 15 to 17 mm, now 7 to 8). Joint
    field unchanged (0.0005 mm), clearances as before. Open: the
    tympanomastoid fissure is one 17 mm pressed line; two 1.6 mm sharp
    spots in the notch; base.floor_cut refills cut bone with no blend;
    the arch's straight borders are skull2's (task under way).
    Zygomatic arch (skull2.py; accepted after one repair): both
    borders are the lines traced from Fig. 188 (ARCH_TOP, ARCH_LOW)
    as smooth arcs, the bar thinner from side to side, the masseter's
    fine serration on the lower border, relief seeded per side. Miss
    against the plate, upper border 3.55/1.08 to 2.10/0.57 mm, lower
    3.60/0.91 to 3.20/0.51; no flat 4 by 4 mm patch (13 before); joint
    and coronoid clearances unchanged. The first attempt added a
    0.55 mm wave to beat a "no straight run over 8 mm" limit and read
    as knobs: that limit was wrong, the plate's own curve is the
    test. Open: the root's upper border stands about 2 mm high at
    z 12 to 18 and 0.55 to 1.1 mm at z 18 to 20 (condyle lock); the
    arch is about 1.5 mm narrower than Fig. 187 at z 30 to 33. The
    muscles built on the older arch must be rebuilt on this one.
    Jaw marks for the muscles (mandible4.py, new trace
    traces/mandible_marks_fig176_177.json; accepted after one repair):
    the masseter's and medial pterygoid's rough areas are the strokes
    traced from Figs. 176 and 177, each at its plate length, blunt and
    uneven (0.1 to 0.5 mm), seeded per side; the temporal crest and
    the grooved triangle in front of it; the mylohyoid groove a
    rounded 2 mm furrow from the foramen's lip that fades out. The
    mandibular foramen moved back and down to the plate's place
    (44.1, -44.4, 21.9), a rimless funnel behind with the lingula as
    a spine on its front lip; the canal's path beyond the mouth did
    not move and keeps 1.5 mm of bone round it. Condyle change 0,
    joint 1.33/1.07, coronoid to arch 2.78/2.83, sockets unchanged.
    The first attempt drew the ridges as thin welts and the groove
    as a knife cut. Open: the lower third molar's septum is low
    because teeth2.py parts its roots 3.95 mm deep and under 1.1 mm
    apart, where Gray (p. 1118) says they are more or less united
    (the owner cancelled the reshaping on 26 Nov: "no need for teeth
    roots to be like grey they look wierd"; the roots stay as they
    are); the foramen's upper hind edge is still crisp.
    Heavy builds on GitHub's Linux machines (the owner: "use github
    machines too to help"): .github/workflows/scratch-build.yml runs
    one job directory (run.sh and its scripts) against a pushed
    commit plus an uncommitted patch of tools/scratch_body, and puts
    the pictures, numbers and log on shots/scratch-<name>. Pack with
    tools/scratch_ci.py pack, dispatch on the working branch, bring
    back with tools/scratch_ci.py fetch. The job that runs the code
    holds no write credential; a second job filters the result to
    small files of a few kinds before the push. Free runners only:
    the paid Opus job stays unused without the owner's word. Tested
    on 26 Nov (shots/scratch-probe: patch applied, results back).
    Skull's inner surface, second pass (inner.py, foramina.py;
    accepted with open items after two repairs): the jugular foramen
    is one opening on Fig. 193's outline, the larger hind part and
    the smaller front part with blunt intrajugular points, the right
    side the larger (Gray p. 181), and the sigmoid groove ends in
    its hind part; the internal acoustic meatus is a canal about
    1 cm long; each side of the crista galli is a real cribriform
    plate with 18 or 19 scattered foramina, each proven through,
    the crista unchanged. Lacerum, ovale, spinosum, carotid canal
    and the under face outside the jugular boxes unchanged; pieces
    and voids no worse (4, 6). Open: the meatus mouth still reads
    round with a crisp hind rim (5.0 x 2.2 and 5.6 x 2.4 against
    the plate's 4.3 x 2.7); the jugular throat's free radius is
    1.24 / 1.47 mm (1.74 / 2.40 before) and four places in its walls
    are under 0.6 mm; the petrous crest's sagitta on the left
    (1.92 against 2.63); the lacerum's lip (7 to 8 rays, as before);
    least bone between the cribriform foramina and the ethmoidal
    cells not proven; the straight trough beside the olfactory
    grooves comes from skull2.py and sinus.py.
    Bone colour and pores (surface.py, view.py; accepted after two
    repairs; the owner: "there are wierd white spots in the color of
    skull"): the pale patches are gone (0 counted on skull and jaw)
    and so are the small dark stain islands (0, where the old colour
    had 2,641 on the skull). Tone is now one broad drift of 0 to 3 L*
    (45 and 90 mm), plus suture margins, recesses and seams. Pores on
    flat bone are round pin-pricks turned at random (median 0.18 mm,
    aspect about 1.2, at most 1.9; faint, the largest tenth dark);
    they follow the grain only on ridges. Roughening is placed by a
    hash of position, so a rebuild gives the same mesh (md5 equal).
    Open, for the app's shader on a Mac run: whole-view lightness and
    chroma, the vault's 8 to 20 mm variation, paleness of joints.
    Orbit and middle fossa (skull2.py; accepted with open items after
    two repairs): comma-shaped superior orbital fissure, the inferior
    one a slit, the infratemporal crest, the foramen rotundum in
    Fig. 193's place. The lacrimal fossa is a shallow hollow (0.30,
    0.45, 0.60 mm deep from above down) between low crests (at most
    0.55 mm) that fan apart upward, and the nasolacrimal canal has
    its own oval mouth at the floor's front inner corner. The middle
    fossa's front wall sits 2.2 mm further back as one even concave
    surface (0.12 mm off a smooth fit) with the rotundum at its foot.
    Outside the boxes nothing moved (0.004 mm); joint 1.33/1.07,
    coronoid 2.78/2.83. Open: the canal's mouth reads as a crisp
    round hole; the rotundum is a notch, not an oval, from steeply
    above; the superior fissure's outer tail ends in a hairline;
    a few one-voxel bubbles in the roughening at the lower end of
    the posterior lacrimal crest (also there before).
    Talus and calcaneus, two methods closed without a result (files
    kept out of the repository): a loft through shared sections was
    smooth but gave a boxy talus and a blobby calcaneus and broke
    the posture (pitch 19.0 against 24.1 degrees); a visual hull of
    each bone's four plates with locked cameras came out faceted,
    with flat swept faces. Four near-axis outlines cannot give a
    cross-section. The committed tarsus.py bones stay. Under way: the
    committed bones corrected station by station from Gray's section
    figures, with CT numbers as helpers only (tarsus_sect.py).
    That third method was closed too (27 Nov): nudging the old bones
    left a boxy talus, and a talus composed from its named parts
    passed every number but read as balls of clay. Four views of an
    irregular bone do not fix the surface between them. The owner's
    decision for these two bones only ("let it guide"): the Visible
    Human CT may guide the surface, placed in the foot's pose,
    corrected toward Gray's plates by at most 2 mm, joints fitted to
    the neighbours; a small encoded shape goes in the repository,
    no scan data. Everywhere else CT stays a helper for measurements.
    Begun as tarsus_ct.py, never committed, and lost on 2 Dec when the
    session's machine was replaced (see "All sources, averaged" below,
    which takes this task over).
    Muscles, the owner's rule (27 Nov): "the temporalis doesn't cover
    the entire temporal fossa as it should. for muscles u should make
    them according to their features not just a traced shape from a
    book. also the muscles look a bit tooo bright compared to the
    bones." So every muscle is built from its origin and insertion
    areas on the built bone, its route and its fibre directions; the
    plate is a likeness check. The temporalis fills the whole fossa
    to the temporal line, the orbit's outer rim and the supramastoid
    crest. Flesh is darker than bone in the same light and the
    tendon is not pure white. Under way in muscles.py (masseter and
    temporalis), not yet accepted.
    Muscles, state on 27 Nov (muscles.py, MUSCLES.md; built on the
    bone of 11c34da; not wired into the app). Temporalis accepted:
    it covers 99.7% of this skull's fossa up to the temporal line
    (gap median 0.35 mm, worst 1.67 mm at the hind low corner by the
    supramastoid crest), fibres converge on a pale tendon under the
    arch to the coronoid and the ramus's front border, bundles of
    unequal width. Flesh L* 41 against bone 55; tendon 60. Masseter
    not accepted: four-sided with four tendon tongues a side and its
    attachments taken from the built arch and jaw, but the deep part
    shows as a smooth fibreless blob at the lower back, folds and
    dark slivers remain under the arch's hind end, outline stairs
    are 0.13 to 0.24 mm (wanted under 0.1), its gloss is 0.21%
    (wanted 0.5 to 2), and the temporalis clears the left arch by
    only 0.27 mm. The insertion no longer matches Fig. 176 to 1.1 mm
    (2.7 to 2.8) because it follows the built jaw; that is intended.
    Next: a masseter task on the GitHub machines, then pterygoids.
    All sources, averaged (the owner, 2 Dec): "combine all models and
    all sources in one based on average. the output should be the
    average of all thier sums.i mean all sources : grey - images -
    radiology- ct - 3d models". This replaces "the mains are images"
    and "gray is right" as the bar for shape: no source is the main
    one any more. Read as: five classes (Gray 1918; other images;
    radiology other than CT; CT; ready-made 3D models). Within a
    class each independent donor, specimen or plate is one vote and
    the class's shape is their average; a structure's final shape is
    the equal-weight average of the classes that show it; a class
    that says nothing about a patch of surface does not vote there.
    Size is averaged too, men and women apart. Kept from before: every
    detail the ledger lists survives (the built Gray model is the
    Gray class's entry and the template that carries the details);
    nothing jagged or artificial; groups built whole and split at the
    end; nothing passes through anything; muscles from their features
    on the bone. Licences unchanged and now stricter in effect, since
    the average is made from every source in it: public domain, CC0,
    CC BY, U.S. government, Apache, MIT, BSD only; share-alike
    (BodyParts3D, Z-Anatomy), NC, ND and research-only sources stay
    out of the average altogether; every source in it is credited.
    Nothing raw is committed: code, a ledger of sources and small
    encoded average shapes only.
    2 Dec, the machine was replaced: everything not committed was
    lost (the CT-guided talus and calcaneus, the masseter repair, the
    downloaded scans and Gray's scan; nothing accepted). From now on
    work in hand is committed, marked as not accepted, rather than
    left on the machine.
    2 Dec, later (not accepted work, the base for it): the method is
    written, tools/scratch_body/CONSENSUS.md (three designs, three
    judges, merged, attacked by two critics, revised), with the
    supervisor's rulings and the pilot's task list in
    CONSENSUS-PILOT.md (it wins where the two differ). In short: the
    built Gray model is the template that carries every named detail;
    each source says how far the template's surface should move; a
    class is the mean of its donors; the classes that speak at a
    point weigh equally; a drawing votes only gently and smoothly
    round its outline (a full-weight vote there draws a belt along
    every silhouette); named details are measured and set back to
    their averaged sizes after the move; the foot moves as one piece
    and is cut at the end to the averaged joint widths. Its
    experiments are in tools/scratch_body/dev/consensus.
    The foot's sources are searched and each licence re-read by a
    second worker (dev/consensus/inventory/foot). For the talus and
    calcaneus every class has something: CT (30 men as published
    shape coefficients, a standing-CT group, 7 and 1 more), radiology
    (about 34 feet from MRI, two CC0 radiograph sets), 3D models (a
    CAD foot, one segmented skeleton, one scanned talus), Gray (29
    plates), other images (a CC0 dry foot and about 30 public-domain
    atlas plates). Found on the way: the large CT archive has no foot
    labels, so it is not a foot source; all the foot's 3D sources come
    as surfaces already cut out, so the pilot fetches no scan volumes.
    Held: the dry-bone scans on Sketchfab (free to use, but a download
    needs an account, so a public machine cannot rebuild from them).
    Put to the owner: the Visible Human scans stay in on this
    repository's standing decision, though the checker would refuse
    their custom terms.
    2 Dec, evening. The owner answered the two-bone pilot with "no
    start the entire 206 bones at once". So there is no pilot first:
    every bone is in work side by side. The rulings for that are in
    tools/scratch_body/CONSENSUS-SKELETON.md (it wins over the other
    two); the 206 bones and their ids are in skeleton/bones.json (120
    shapes: a paired bone is one shape, the right its mirror). Most
    bones have no Gray-built model, so they start from a borrowed
    shape (one CT subject's whole skeleton) that must wash out: a
    shape is accepted only when a second start from another subject
    ends on the same mean. The large CT archive speaks for the spine,
    ribs, sternum, shoulder girdle, humerus, femur and hip bone, and
    is silent for the forearm, hand, lower leg and foot.
    The same afternoon every worker was stopped at once by the
    account's five-hour usage limit (reset 17:20 Cairo). Nothing
    accepted was lost; the five core builders' half-written files are
    on the machine and their successors carry on from them.
    2 Dec, 17:38 Cairo. The owner asked that every worker run on the
    smallest model tier, none on a larger one. So they all do
    (builders, checkers,
    searchers, transcribers, designers); the ones running on larger
    models were stopped and restarted, picking up from the files
    already written. Because a smaller model holds less at once, the
    two largest builds were cut: T2 into T2a (frame), T2b (encode),
    T2c (named details), T2d (template role); T5 into T5a (fetch) and
    T5b (probe role). The supervisor reads every licence admission,
    every checker's verdict and the design itself before accepting.
    In the tree, NOT accepted (saved so a machine restart cannot lose
    them; several are still being written): avg_bspline.py,
    avg_checks.py, avg_frame.py, avg_job.py, avg_fetch.py,
    requirements-fetch.txt, avg_ledger.py, avg_ledger.json,
    AVG_CREDITS.md, dev/avg_synth.py, dev/avg_dispatch.py,
    dev/avg_skel_probe.py, and the ten skeleton/gray_*.json tables
    (each ticked below once accepted).
    [x] T2b accepted (avg_encode.py): the compact file a result is
        committed as. Coefficients stored to 0.01 mm come back within
        0.005 mm; three lattice levels fit in 79 to 250 KB (limit
        400 KB); a template that differs from the recorded one by
        0.02 mm, lacks a bone or holds a NaN is refused with a
        printed reason. Rerun by the supervisor. Follow-up, small:
        the refusal tolerance is read from the file it guards, so pin
        it in code; the template task must use this module's
        fingerprint packing, not its own.
    [x] T3 accepted (avg_bspline.py, dev/avg_synth.py): the smooth
        warp. Rerun by the supervisor: the whole check in 110 s, peak
        258 MB. Five made-up donors of one bone: the mean B-spline
        lands 0.046 mm (p95) from the true mean where averaging the
        distance fields lands 0.095; a 5 mm canal keeps 98.5% of its
        depth. The warp never folds (volume change 0.87 to 1.06) and
        inverts to 1e-8 mm. Holds at femur size (460 mm box, steps
        16/8/4) and ossicle size (5 mm box, steps 1/0.5/0.25).
        To settle in the design, not defects: the stiffness at steps
        other than 8/4/2 mm is the builder's interpolation; next to a
        touching bone one fit recovers 1.65 of a 3 mm shrink (the
        stiffness limits it), so the rounds must close the rest.
    [x] T2a accepted (avg_frame.py): the frame, the hook other groups
        plug into, shape ids. Checker's own runs plus the supervisor's
        reruns of the hook and near-pair tests: a toy group registers
        as a dict or an object, sample spacing scales with the grid
        step, a 0.02 mm change of a field reads as 0.0200 mm, a step
        mismatch and a duplicate group are refused, the cuneiforms map
        to their modern ids; the tarsus has three near pairs that do
        not articulate (1.4 to 3.4 mm apart) and no CT in its build.
        Fixed with it: requirements.txt now lists fast-simplification
        0.2.0 (MIT), which sdf.simplify has imported since the skull
        was first built. Follow-up done and accepted: a mask that
        covers every vertex made surface_metrics throw, as an ossicle
        could; it now gives None with a note, and every other number
        of the earlier tests is unchanged (the checker's diff of the
        supervisor's logs).
    Gray tables: seven of ten finished a first pass (arm, hand, spine,
    thorax, leg, foot, sphenoid/ethmoid/ossicles); every quote is on
    its page. What a table holds is now ruled in
    CONSENSUS-SKELETON.md section 5 (adult surface structures in
    parts; variants, deformities, soft tissue, relations and inner
    structure in other; ossification left out). A last correction
    pass under that ruling is running on all ten; where its checker
    leaves items open, the supervisor rules on each and one more
    pass applies only those (diffed against the table as it then
    stands).
    [x] gray_hand.json accepted: quote test passes (296 exact, 24
        allowing for scan errors, 0 failed); the full diff read by the
        supervisor (group names out of parts, merges explained, the os
        centrale and the thumb's sesamoids in other, two triquetral
        areas restored by ruling).
    [x] gray_arm.json accepted (299 exact, 14 allowing, 0 failed): the
        earlier pass's removals read one by one; "head of the scapula"
        is Gray's other name for the lateral angle and sits in its
        words, the coracoid's root is its base.
    [x] gray_skull_whole.json accepted (477 exact, 31 allowing, 0
        failed): the views, fossae and cavities of the whole skull,
        with sutures and named points as their own entry.
    [x] gray_cranial_a.json accepted (frontal, parietal, occipital,
        temporal; 386 exact, 30 allowing, 0 failed): 47 removals read,
        each a rename, a move to other, a duplicate or a fetal stage;
        the checker's two last items (the sagittal-sinus groove, the
        inion) are already there under Gray's main names (sagittal
        sulcus, external occipital protuberance; the inion is also in
        the whole-skull table).
    Last passes (2 Dec, 23:00 Cairo), one per table, on the supervisor's
    rulings only: cranial_b (ear soft tissue out, joints to
    articulations, lamina papyracea back, the ethmoidal canals split,
    two occasional canals to other), thorax (no entry for a nerve in a
    groove, the second rib's tubercle back, a bone named as itself is
    not its own part), face (the mandible's old-age measures beside the
    maxilla's, the orbital process's air cell), foot (the great toe's
    distal phalanx is an ungual phalanx, as in the hand), leg (the
    pelvic brim once), spine (the coccyx's foramen for the fifth sacral
    nerve, two summary entries out). Ruled with no edit: Meckel's
    cartilage and the inner alveolar border are development, left out;
    each bone keeps its own share of a fossa it helps form; a joint
    goes under articulations, never parts.
    [x] gray_foot.json accepted (343 exact, 25 allowing, 0 failed):
        group names (tarsus, metatarsus) out of parts, the arches to
        measures, the sesamoids and os trigonum to other, the
        epiphysis (ossification) out, two articulations on a garbled
        line of p275 dropped; the great toe's distal phalanx joins the
        ungual entry.
    [x] gray_leg.json accepted (375 exact, 40 allowing, 0 failed):
        the femur's trabecular systems (inner structure) out, muscle
        and fascia lines from parts to attachments, the pelvis's
        spaces, axes and diameters to measures (its bony rims stay as
        parts), joints to articulations, the brim once.
    [x] gray_spine.json accepted (305 exact, 32 allowing, 0 failed):
        the coccyx's foramen added (its quote cut to the 25-word
        limit), two summary entries out.
    [x] gray_cranial_b.json accepted (sphenoid, ethmoid, ossicles; 241
        exact, 19 allowing, 0 failed): the 17 removals read (ear soft
        tissue, joints, merged duplicates; the pterygoid canal stays
        as its two openings).
    [x] gray_thorax.json accepted (219 exact, 34 allowing, 0 failed):
        the costal cartilages to other (cartilage, not bone), the
        clinical chest forms and the cervical rib to other, a nerve in
        a groove named only in the groove's words. Known gap, by the
        section 5 rule: the ribs' common description applies to the
        third to ninth, so the first, second, tenth, eleventh and
        twelfth carry only what Gray says of each; what they share
        with the others is for the rib features to take when those
        are built.
    [x] gray_face.json accepted (411 exact, 39 allowing, 0 failed):
        old-age measures for the jaw as for the maxilla, the orbital
        process's air cell, a duplicate angle measure removed, no bone
        named as its own part (the same fix for the parietal).
    All ten tables now pass together, and every one of the 120 shapes
    of skeleton/bones.json (the 206 bones, left and right sharing a
    shape) has an entry.
    The probe of the whole-skeleton sources (T9), three of four jobs
    back, numbers only: the one-subject skeleton has 145 closed
    surfaces in mm, a file of its own for 127 of the 206 bones and
    only combined surfaces for the other 79; the CT archive has 1,228
    people with 117 labels each, about 0.76 MB of labels per person
    on the wire, so the bone labels can be read by range without the
    23 GB download. Open: the people table was read with the wrong
    separator, so the age, sex and disease counts are still to come.
    The fourth job (the CT masks of 20 people spread through the
    archive): every label is a 1.5 mm voxel grid, 62 bone labels per
    person, about 0.3 MB of labels each, all 1,228 people readable in
    about 3 hours with 4 reads in flight (0.37 GB). How often a bone is
    whole, not cut by the scan's edge (of the 20): ribs 5 to 10,
    thoracic and lumbar vertebrae 5 to 10, hip bones 10, sacrum 8,
    sternum 7; cervical vertebrae 2 or 3; femur, humerus, scapula and
    clavicle 1 or 2; the skull 1. So the archive speaks mostly for the
    trunk, and long bones and the skull rest on partial views.
    2 Dec, after 18:00 Cairo: the account's five-hour limit stopped
    every worker a second time (reset 22:20 Cairo). Nothing was lost;
    at 22:33 every stopped run was resumed from where it was cut off,
    finished steps replayed from their records.
    Rulings (CONSENSUS-SKELETON.md section 3, "Rulings on single
    sources"): of the eight Visible Human rows only the CT votes, the
    seven others are held (one donor, one vote); BodyParts3D 4.0 as
    served by its archive is admitted for the probe under CC BY 4.0,
    its older page's share-alike wording recorded as a doubt; a
    licence named without its version is held, not refused.
    [x] Head and whole-body source searches (verdicts in
        dev/consensus/inventory/head and whole; one picture-gap
        check of the whole-body search still to rerun).
    [ ] S: six more source searches (hand; arm and forearm; spine;
        thorax; pelvis and leg; ossicles), each licence read twice.
        All six searched (2 Dec); their verdicts are filed in
        dev/consensus/inventory/<region> (3 Dec, 00:05; private paths
        replaced; the leg's Gray page list kept as gray-pages.json) and
        go into the ledger in T1e, with the review queue's rulings
        (misfiled classes, duplicate donors, holds). The arm and spine checkers refused
        Gray plates on the 1918 editor's death year; ruled in
        CONSENSUS-SKELETON.md section 3: the plate's draughtsman counts.
    [x] G: Gray's name, pages, figures and every named part for all
        206 bones, checked against the scan (skeleton/gray_*.json).
    [ ] C, running (2 Dec, 23:23 Cairo): T0, T1 and T5a each used
        their two repairs and passed most lines; what is left of each
        became a smaller task. T1c: the merge path's licence gate, two
        vertebra levels over-claimed, one count's label, one row's
        condition (the NIH 3D version question was ruled; see
        CONSENSUS-SKELETON.md section 3). T1c accepted 23:43 (checked
        again here: 263 rows, 0 rule breaks, counts add up), so T1 is
        done. T1d accepted 00:05: the ledger's builder and decision
        table are in the repo (dev/avg_ledger_build.py, reading only
        committed files); it rebuilds the old ledger byte for byte, and
        status_reason parts are now joined with "; " (rebuilt here, same
        sha). Next, T1e adds the six regions (its two text leftovers:
        the 'about' line still names a scratch build, and two reasons
        read ".;"). T5a2: an empty or non-OBJ file
        and NaN or infinite coordinates must be clear read errors. T0b:
        the logger kept on every way out of a role, its counts read
        after the pipe drains, free text withheld, harness refusals
        printed, A16 failing when a result has no timing.json, the STL
        signature needing its structure (ruled in CONSENSUS.md 13.4).
        3 Dec, 00:35: T5a2 and T0b each failed one line after their
        repairs; drafts saved unaccepted (1547451), now cut smaller.
        T5a3: one shared finite check is the rule (a reader refuses
        only records the finished array cannot show), MATLAB read by
        its points and faces only, an inf array never taken for faces.
        T0c: the role runs as a child process with its output piped to
        the harness (a role could leave by os._exit or write to the
        job's own output through an inherited descriptor), and the STL
        pattern made linear (200 KB took 75 s); ruled in 13.4. T1e
        running: the hand, spine and ossicles verdicts into the ledger
        with the review queue's rulings; arm, thorax and leg follow.
        3 Dec, 01:35: T5a3 and T0c accepted, each after its builder
        stopped on a line of the packet, rightly. T5a3: the readers
        pass 86 of 86, safety 18 of 18, and a MATLAB probe written here
        (an all-inf variable refused, an all-NaN one skipped, a mixed
        one refused); ruled in CONSENSUS.md 2.3 that skipping an
        all-NaN variable chooses the data and is not a value check.
        T0c: nine hostile roles written here (a header line, free text,
        os._exit, a raw write to fd 1, SIGKILL, a grandchild printing
        after the role ends, sys.exit(0), an error message, stderr):
        no line leaked, every leak attempt and abnormal end failed the
        job, and free text alone ended it with 0 and its count; ruled
        in 13.4 (the packet had asked every mode to fail). T1e stopped
        without a change: its builder lost the packet to a memory gap.
        T1e2 (the same work under loop v3.4): the first run failed two
        checks on rows the checkers had caught (Gray plates read by
        name, a file that answered 403 or 429 left live, donors not
        linked); re-cut twice with those made program checks and the
        rows ruled one by one (held until fetched, merged where two
        rows are one record, one Gray plate kept on its age, refused
        by a checker on its editor's death year). Accepted 3 Dec
        (8656b98, 382 rows) after five cuts: every row is checked by
        program for one address per source and Sketchfab rows held,
        and the UNCG and Charles University rows each carry one lab
        donor key. Left for T1f: 64 older foot, head and whole rows
        still live although their own verdict says the download
        answered 429, and three older donor keys that differ from
        their lab's.
    [ ] L: the build loop takes the two posts the owner sent (3 Dec):
        checks a program runs, written before the build; return blocks
        (UNIT, VERDICT, REASON, EVIDENCE, SCOPE) for the failed units
        only; lanes by how far a wrong change reaches; one lens per
        checker in its own context; the evidence order (checks,
        trajectory, earlier failures, the builder's claim last); three
        attempts, and a repair that turns no unit green ends the task;
        TASK.md on disk; lessons (tools/scratch_body/LESSONS.md) copied
        into every later task they apply to. Being tested by breaking
        it in sandboxes before the ledger task runs on it again. The
        second attack round (six lenses) found 41 real gaps, each
        reproduced here (claims spelled in look-alike letters, moves
        and links that hid a file from the scope check, checks that
        rewrote what they graded, lint bypasses, a chain counted from
        the files on disk, acceptance without the gated bytes); all
        are closed in loop v3.2 or written down as its limits.
        tools/scratch_body/BUILD-LOOP.md says what the loop does and
        what it does not guard against. v3.2 passes 143 smoke cases
        and 22 workflow scenarios (3 Dec, 02:09); a third round (seven
        lenses, each with a planted copy) is running on it. Third and
        fourth rounds done (3 Dec): every finding reproduced here
        before it counted; v3.3 fixed 36 of 38 (two stated as limits),
        v3.4 (c05db36) all 30 of the fourth round, each with a case
        that fails on the old version. One attacker wrote four probe
        files into the repository; moved out before the commit.
        3 Dec, the owner: the builder that writes and repairs a task's
        code runs on the model he named for building; the relays and
        the two checkers stay on the one he named for every other
        worker, so the builder is never judged by its own model. A
        baked script is refused unless its build and repair calls name
        the builder's model and every other call the workers' (a guard
        outside the repository, attacked by three agents: 27 ways past
        an early version, all now refused), and before a task lands
        the model each agent was actually served is read from the
        run's transcripts.
    [ ] A, running: the averaging engine (CONSENSUS.md task T4), task by
        task on the build loop. T4a, the phantom population (nine rows,
        each testing one rule of the combine against a known truth):
        accepted 3 Dec on its own commit, built in one attempt by the
        builder model, every check green and both checkers agreeing.
        An earlier build had passed too, but a checker found the seed
        check would pass a module that ignored its seed; the check was
        fixed and shown to fail two planted faults, and the module was
        rebuilt from the packet. T4b1, round 0 of the combine (one
        donor one vote, each class's mean with its presence, the
        level-by-level mean across classes): accepted 3 Dec, built in
        one attempt, six checks green, matching the supervisor's own
        numbers to 1e-14 mm. A checker found one gap no check covers:
        a point with no neighbour within 2.6 mm and no coverage makes
        the hole fill singular and its value NaN, without an error.
        The phantom never hits it, but a real mesh with a stray vertex
        would, so T4b2 must guard it (a check plants such a point).
        T4c1, the refit by level and the shape warp (avg_warp.py):
        accepted 3 Dec, built in one attempt, five checks green and
        both checkers agreeing. The combined displacement is refitted
        one lattice at a time, each weighted by its own presence
        (coefficients equal to the supervisor's); the map is judged on
        each bone's 4 mm band (det of I + grad u in [0.5, 2], largest
        singular value under 0.7) and a map outside that is never used;
        each bone is warped and redistanced to the exact distance from
        its own warped surface (|D(W(p))| p95 0.09 and 0.12 mm; row a
        in all 78 s, 915 MB). CONSENSUS 4.5 step 2 redistances with
        tarsus._true_distance; at 1 mm that moves the surface 0.4 to
        0.5 mm at p95, which is why the exact distance is used. The
        facet clause of A7 is T4c2's.
        T5b2, the probe of the foot's real 3D sources
        (avg_role_probe.py): accepted 3 Dec, three attempts, all seven
        checks green. It reads what each admitted address answers and
        holds, in numbers only, and charges a failed download's bytes
        to the row's budget (read from the download's own count, the
        whole grant when that cannot be read); ids are cleaned before
        they reach the log. Left for later tasks: _measure peaks near
        1.3 GB on an 8M-face mesh (needs its own bound); the listing
        budget is a fixed 80 MB, not what the row has left; the
        archive's tail exemption could pass a request for a
        non-surface member placed last; a missing ledger stops the
        whole probe rather than one row.
        T6a, the rigid half of registration (avg_register.py: area
        sampling, the mirror, R-a the group's similarity with the side
        test, R-b each bone's posture): accepted 3 Dec, built in one
        attempt, all seven checks green and both checkers agreeing.
        The solve uses an analytic Jacobian (checked against central
        differences). Rotation off under 0.01 degree and centroid off
        under 0.01 mm on the moved phantoms; a mirrored source is
        caught by 1.7 to 2.4 mm; a bone 30% in view is held to the
        group. The hostile checker found two things no check covers,
        both now T6b's: a source collapsed to one point fits at scale
        0 and passes g1 (g1 must bound the scale), and a one-point
        bone or a non-finite coordinate raises a numpy error instead
        of a named ValueError. Also seen: the 2 mm coverage of g1 is
        counted in the source's own mm, so a source five times larger
        reads 0.87 rather than 1.00; real sources are adult bones at
        scale near 1, so it stands.
        From 3 Dec the builder is the model the owner named that day;
        checkers and relays are unchanged. T6a was the last task the
        earlier builder built.
        Ruled after T6a (CONSENSUS 3.4): every length R-a and R-b judge
        by is in the template's mm, so g1's rms and coverage, the side
        test and R-b's view are each scaled by the fitted s; R-a refuses,
        with a ValueError that names the cause, a value that is not
        finite, a shared bone with fewer than 3 points, and a scale that
        is not finite or below 1e-6. T6b carries this as its item 11,
        with checks that fail on T6a's code as it stands (6 cases) and
        pass on the supervisor's reference.
        T5c (a record's or an archive's file list in its ledger row)
        built both its files with all six checks green, then stopped
        because a check file was added to the loop's check folder while
        it ran (the loop fingerprints that folder). Re-cut as T5c4 from
        those files; check files now go in before any task starts, never
        during a run.
        T5c4 landed 3 Dec (six checks green, on its second attempt). The
        first attempt asked an archive's size with its byte 0, which is
        the first member's header, so a member nobody listed was read;
        the size is now asked past the archive's end. Two faults the
        checkers found are older than T5c4 and stay for a later task: a
        server's Content-Length that is not a number escapes the fetch
        as a plain error instead of a refusal, and an address with a
        space passes the address test but fails at request time.
        Next: the real probe of the foot's rows on a runner, and
        T5c, which keeps a record's
        or an archive's list of measured files in its ledger row so
        avg_fetch can fetch the row by that list (59 MRI bones sit in
        one record, 27 tali in one archive). Then T6, registration,
        cut in three: T6a the similarity, side test and per-bone
        posture (avg_register.py); T6b the non-rigid fit with the vote
        weights and gates; T6c the runner role. The feature terms of
        3.3 wait for T2c2r, which waits on question 14; T6 starts
        without them, and they come in as their own task.
        T6b's first run (3 Dec) passed every machine check and
        stopped on its own weight line, which said every point in a
        hole has weight 0 while the method fades the weight across
        the rim (0.93 at the rim, 0 from 2.6 mm inside it). The line
        now names the points the check samples (4 mm inside the rim,
        more than 1 mm past the field's edge; CONSENSUS, ruled on
        T6b's stop; lesson L13), and T6b runs again from that work.
        An independent review of that run (three agents, each finding
        put to three refuters) confirmed one defect, 3 of 3: R-a and
        R-b solved in the source's units, so a source in metres with
        outliers fitted differently from the same source in mm. The
        second cut fixes it, and also makes the 6000-point thinning
        independent of row order (refuted as outside the change, but
        real). The API check now holds both; the fix was proven on a
        scratch reference, where the two units agree to 1e-14. 3.4's
        local outlier patch (8.2) is left out on purpose: it needs the
        previous round's class centre, so it comes with the shard role
        (T6c), from round 1.
        Second cut done 3 Dec: all seven checks green on the first
        attempt, both checkers green; metres and mm now agree to 1e-14
        with outliers, and a shuffled source to 1e-14. T6a's own API
        and ROBUST checks no longer pass, by design: T6b adds the
        spline import, and g1's coverage is now counted at 2 mm of the
        template (2 s in the source), which T6b's API checks instead.
    [ ] C, running: T2c named details (talus, calcaneus), first half
        (table, tags, masks). Table and tags built (25 of 28 features;
        3 missing with reasons); masks stopped on two questions, now
        ruled in CONSENSUS.md (a spacing is the sampling's radius; tags
        of different parts are disjoint, masks may share a border).
        First half accepted 23:52 (checked again here: 25 of 28 found,
        tags of different parts share no vertex, spacing holds at 0.75
        and 1.5 mm; pictures viewed). Second half next (T2c2):
        detectors, joint assignment, A6's baseline and its sense test,
        the residual edit. Seen in the pictures: the calcaneus's cuboid
        surface is tagged by forward-facing normals and comes out about
        five times the posterior talar facet; T2c2 tags joint surfaces
        by contact with the partner bone, as the talar facets already
        are. T2c2 stopped itself on 3 Dec: contact tags, joint
        assignment and words pass (cuboid surface now 201 mm2); some
        pass lines contradicted the method's own limits. Ruled in
        CONSENSUS.md 3.3: a detector finds its own tag within the
        feature's least resolvable scale (2.25 mm) and moves with the
        template; a feature under confidence 0.5 is replaced from
        Gray's table; the flattening must remove the process; the
        residual request stays under its cap. T2c2r stopped on 3 Dec
        on the rule for regions: a closing curvature edge reproduced
        0 of 20 region tags. Its avg_features.py changes are saved
        unaccepted. Ruling, draft 1 withdrawn after three critics:
        its fallback reproduced nothing, the talus head stayed
        missing (its window centre lies inside the bone), and its
        test could not fail a copied rule; checked here, the present
        rigid test moves the frames with the surfaces, so it cannot
        fail anything (every INVARIANT reads 0.000). Draft 2: a rule
        written as a direction in the bone frame reads the source; a
        template position bounds the search only, never shapes the
        answer (the head ellipsoid, the drawn facet outlines and the
        1.5 mm curve band go); each counted feature must follow its
        surface when the surfaces move 3 mm or bend with the frames
        held, and a region must not be bounded by its own threshold.
        Ruled 3 Dec after five rounds of critique, each checked here
        with probes on the template: CONSENSUS.md 3.3 "What a detector
        may read" (points 1 to 12: what a rule may read, points, the
        window, regions, contact facets, the trochlea, curves, the
        template tests 9a to 9h, confidence, missing features, the
        count), with section 14 (T2), 17, 18 (questions 14 and 15) and
        20. On this template at most 12 of the 28 named parts can pass,
        and 9 if the trochlea fails: the head, the neck, the three
        talus-calcaneus facets on each bone and the two sulci, among
        others, are not shown by the template's build. Owner's call
        (open question 14): a template task that makes the build show
        them (recommended), or a lower count. Next: the detectors'
        task, cut from points 1 to 12.
    [ ] C, after those: T2d template role, T5b probe role (the foot's
        sources read from a GitHub machine).
    [x] P: T9 a GitHub machine reads the whole-skeleton sources and
        reports what each holds, in numbers only. Accepted 3 Dec, 00:14
        (self-test rerun here, 27 of 27). Found: TotalSegmentator v2 is
        one 23.6 GB zip, 1,228 subjects, 117 labels each, read by range
        (20 subjects' labels: 38 s each; all subjects 3.25 h at four in
        flight; no CT file fetched). The NIH one-subject skeleton (38 of
        40 entries) gives 127 bone ids as a file of their own and 79 only
        inside a combined surface; it stays held. BoneDat's bone surfaces
        sit in seven .rar parts of about 48 GB and are unread. The
        probe's log is free text, scanned by its own no-raw check; the
        whitelist rule of CONSENSUS.md 13.4 binds avg_job's jobs.
    [ ] D: the method stretched to the whole skeleton (starts, frames,
        grid steps, CT masks, matching rib and vertebra levels,
        assembly), attacked, then added to CONSENSUS-SKELETON.md.
        Drafted twice and attacked twice (2 Dec); not accepted. Two of
        its defaults went against the owner's instruction and are
        overturned: Gray and the pictures vote, and every class that
        shows a shape weighs the same, a class of one included. All
        397 tier-1 adults are used, not 240. Shard result branches are
        kept unless the owner says otherwise. The revision waits for
        the ledger to hold the six regions, since the CT class is every
        admitted CT source, not one archive.
    [x] BodyParts3D 4.0: third reading done (CC BY 4.0 on the
        archive's licence page; see the ruling). The owner is told.
    [ ] T4 combine, warp and split on phantoms (after T2, T3).
    [ ] T6 registration (after T2, T3, T5).
    [ ] The rounds for every region as side-by-side GitHub jobs; the
        first whole-skeleton picture (progress, not accepted).
    [ ] Gray's plates and the other pictures vote; each region judged.
    [ ] Start-bias check (A20) for every borrowed start.
    Task C, repair 1 (head and neck accepted; task closed): the ring is
    gone. Each section under the head is solved to silhouette targets
    from Fig. 176 and 177: the hind edge runs straight into the head,
    the front has one shallow hollow, the poles draw in over 6 mm. The
    neck is 11 mm deep front to back where the CT band asked 12 to 16;
    the plate wins (12 needs a neck deeper than the head). Open, small:
    two soft lumps low on the neck's outer face (ridge marks, to come
    out with the lower-arch task), the bright strip down the hind
    border from three-quarter behind, pterygoid ridges still faint.
    Finish, attempt 1 (mandible4.py, make.py; kept, repair to follow):
    the square block on the tongue side at the midline was the old
    mental-spine pattern clipped flat (a 5 by 6 mm patch 0.3 to 0.5 mm
    proud), not a seam; now two low pairs of spines (Fig. 177). The
    hind border keeps 85% of its thickness to the edge and is round
    (about 2.3 mm radius; Gray: thick, smooth, rounded) instead of two
    straight bevels. Pterygoid ridges were being smoothed away; they
    are added after the smoothing. A crease behind the third molar on
    the inner face is gone. make.py's dental_arches reads the fitted
    rows. Sockets, bite, chin and joint unchanged. Not accepted: the
    masseter ridges on the angle's outer face read as lumps.
    Repair 1 (mandible4.py), accepted; task closed: four oblique
    masseter ridges running down and back to the angle, each one
    narrow crest 6 to 17 mm long, unequal, fading at both ends (Fig.
    176). The band down the hind border is the lit round edge, not a
    facet (curvature continuous round the border). Fixed values
    unchanged. Open, small: a few soft low swellings in the angle's
    outer face come from the body face's smooth fit.
  - Temporal bone (temporal.py), task A round 1 (not accepted, kept): the
    mastoid is a leaning cone on Fig. 188's outline instead of a ball
    (side outline within 0.9 mm, was 2.8), the styloid a slender 25 mm
    spine, the tympanic plate's lower border on Fig. 187's line, a
    petrotympanic fissure and a mastoid foramen added; nothing outside
    the region moved (0.009 mm). Fig. 187 and Fig. 188 disagree on the
    styloid's tip by 11 mm; Fig. 188 kept. Still wrong: the tympanic
    plate reads from below as two straight parallel rails, the fissure
    is a straight groove, the mastoid is smooth from below.
    Repair 1 (not accepted, kept): one crest instead of two rails and
    the trough filled, the fissure a fine broken curving crack, the
    notch's lip within 1.5 mm. Wrong: the crest waves evenly like a
    drawn wave, and the mastoid's new roughness is warts and a hooked
    pit instead of low ridges. One repair round is left.
    Repair 2 (last; partly accepted): accepted are the mastoid (cone on
    Fig. 188's outline, side border within 0.9 mm, fine oblique striae,
    no warts, blunt tip, foramen), the slender styloid, the tympanic
    crest as one irregular line on Fig. 187's edge (0.2 mm at x 50),
    the fissure; joint roof unchanged, nothing outside the region moved.
    Not accepted: the new sheath round the styloid's root reads as a
    cuff with an even rim (a single-item follow-up). Open, small: notch
    lip at z -20 is 1.8 mm inside the plate; mastoid tip 2.4 mm from
    Fig. 187's (uncertain reading).
    Follow-up (accepted): the cuff is replaced by a thin plate laid on
    the root's front and outer side, running down from the crest and
    fading behind; it reads a little full, not as a sharp lip (0.5 mm
    grid). Joint unchanged.
  - Tooth rows, 25 Nov, the owner with red lines on the mandible from
    above: "sokets arent in their right spots fix that in it and also
    the maxillas accordingly". Measured: both rows too narrow and
    pointed (between canines 21.8 lower / 26.7 upper, between first
    molars 40.9 / 42.3; Gray Fig. 996 and 997 with CT as a check give
    27.2 / 32.2 and 47.2 / 48.8), molar rows 13 degrees to the midline
    (about 5 to 6), and the mandible's body about 5 mm narrow each side
    at the first molars with the sockets 3 mm to the tongue side of its
    centre line. Sockets are no longer a fixed constraint. Upper row
    first (skull2.py, palate.py), then the lower row with the body
    (mandible2.py, mandible4.py) once the head-and-neck task ends.
- [ ] F8. Mesh checks, the neck and down, the muscles, the woman, and where
  the from-scratch model goes in the app.
- [ ] F12. 3 Dec, the owner: "do both : the sources and manual sculpting",
  after a post showing a model sculpting a figure from clay (about 434 balls
  dropped one by one, then fill, detail and paint passes, then a 360°
  turn). Two tracks, kept apart:
  - The sources' average (CONSENSUS.md, the T tasks) stays the measured
    model. Its passes follow CONSENSUS 9.2 (clay at 8 mm, fill at 8 and
    4 mm, detail at 2 mm, paint as review colours, a 24-view turn).
  - The sculpt: the builder shapes each bone from clay by hand, using only
    Gray's 1918 plates and text, as this section's rule has it (no mesh,
    scan or source model is read). A sculpt is a list of clay strokes (a
    ball, an egg, a coil; a press takes clay away with a soft edge) in
    passes: clay, up to 3 fill, up to 4 detail, 2 paint, then the turn.
    After every pass the sculptor renders the bone beside its plates,
    looks and writes one line; a pass that makes it worse is undone. No
    cut after the surface is made (the lesson of 26 Nov: cuts leave
    slivers); every stroke blends. Measured against the plates'
    outlines, and against the sources' average once a bone has one: the
    difference is shown as colour on the turn, never mixed into the
    average.
  - S1, the clay kit (clay.py, built by the loop as task T9a, seven
    checks: the call shapes, each stroke's distance against the checks'
    own formulas, the field against a brute-force one, the pass rules
    with 34 wrong sculpts refused, a closed outward mesh, the 24-view
    turn sheet, and a 1,115-stroke sculpt within time and memory):
    strokes to field, mesh and turn. Landed 3 Dec, all seven checks
    green on the first attempt (the 1,115-stroke sculpt meshed in 4 s
    and turned in 17 s, at 250 MB). The checkers noted two edges for a
    later pass: the command creates its output folder outside its
    error handling, so a bad --out prints a traceback; and strokes at
    absurd coordinates (1e200 mm) give a degenerate grid instead of a
    refusal.
  - 3 Dec, the owner: "build the entire 206 bone skeleton from clay at
    once not bone by bone". So the old S2 (talus and calcaneus first) and
    S3 (the rest later) are replaced by one sculpt of the whole skeleton,
    pass by pass:
    - S2, the armature (task T9b, seven checks), done 3 Dec: all
      seven checks green, both checkers green, the code read line by
      line. A loop fault (three stamps at once overwrote one record in
      an unlocked graph file) stopped its first run; its record was put
      back from its intact stamp, and the lock is the loop's next fix.
      Boxes without a Gray size take their landmarks' span (C4 56 mm
      wide, T6 64 by 61 mm, L3 86 mm wide, MT1 63.5 mm long), so a
      vertebra's processes lie inside its box. A program,
      make_armature.py, writes armature.json. It places every one of the
      120 shapes (a paired bone is sculpted as the left and mirrored) in
      one 1.75 m man in the anatomical position: its box, its axes, its
      ends and joint surfaces, and the Gray pages it follows. It also
      lists the 182 joints with their kind and gap. The checks cover the
      shapes and boxes, the joints, the 15 head and neck landmarks of
      landmarks.py, the body's levels (shoulder, elbow, wrist, knee,
      ankle), the long bones' and the column's lengths, the pose (palms
      forward, the column's four curves) and that the program writes
      exactly the file. They were proven on a stick skeleton of the
      supervisor's, which passes them all, and they caught 42 of 42
      planted mistakes.
    - S3, the skeleton kit (task T9c), done 3 Dec: all seven checks
      green on the first attempt, both checkers green. A 24-view sheet
      of all 206 bones draws in about 19 s (one mesh per colour), and
      the whole check set runs in 46 s at 535 MB. It assembles the
      206 from the per-shape sculpts (the right side mirrored) and draws
      the whole-body 24-view turn and a sheet per region. It also finds
      where two bones overlap, reports each bone's numbers, and sets each
      bone beside its Gray plates.
    - S4, the sculpt (T9d): one pass at a time across all 206 bones
      (clay, then fill, detail and paint), with region sculptors working
      in parallel. The regions are the cranium and ear; the face; the
      cervical and thoracic column; the lumbar column, sacrum, coccyx and
      leg; the thorax; the arm; the carpals and metacarpals; the hand's
      phalanges; the tarsals and metatarsals; and the foot's phalanges.
      After each pass, the whole skeleton's turn goes to the owner.
      Each region's round is one task (T9d-<region>-<pass>) with seven
      checks: the folder loads and only this pass was added; every joint
      point lies on the surface (within 3 mm at clay, 2 at fill, 1.5
      after) and the bone stays within 3 mm of its box; each bone is
      closed, in one piece, and spans at least 75% of its box on every
      axis; no two bones run into each other more than 0.5 mm (1.0 for
      two that share a joint); enough strokes and a note naming the Gray
      figure looked at; a likeness score; and two checkers who judge the
      sculpt beside its plates by eye.
      - The likeness score: the sculpt's outline from a plate's view
        against the bone's outline in that plate (labels left out; the
        best over turning, mirroring and scale), at least 0.60 at clay,
        0.66 at fill and 0.72 after. The supervisor checked 82 plates'
        outlines by eye and kept the 64 that come out whole and alone,
        covering 46 shapes (the rest are judged by eye only). A bundle
        of sticks scores about 0.5 on the heel bone, a plain ellipse
        about 0.8, the plate's own blurred outline 0.95.
      - The checks were proven on a crude sculpt of the foot's 12 shapes
        (clay and first fill both pass) and caught 20 of 20 planted
        mistakes, each by the check meant for it.
      - A pass runs in two waves of five regions, so that neighbouring
        regions never sculpt at the same time and each wave sees the
        other's bones: head, thorax, the lumbar column and leg, the
        carpus and the toes; then the face, the upper column, the arm,
        the fingers and the tarsus.
      - Clay, wave 1 (3 Dec):
        - [x] Toes: done on the second cut. All seven checks green, and
          both checkers green. The first cut's eye check had read the
          middle phalanges as metatarsals, so the packets now carry a
          short glossary of the bone names and Gray's words on the toes.
        - [x] Carpus: done on the second cut, all seven checks green.
          The first cut stopped on a blind spot in the check: Gray drew
          the wrist's lone bones from no named side, and the check
          skipped every such plate. The repaired check compares them from
          each side where the sculpt shows its broad face (end-on, a
          stick looks like a disc). It was proven on a planted
          stick-shaped pisiform (0.34, caught). The lunate is now Gray's
          crescent, deeply hollowed below (p. 224, Fig. 222).
        - [x] Tarsus and metatarsals: done on the first cut, all seven
          checks green. For the fill pass: the calcaneus is boxy from the
          side and its sustentaculum is a square tab (Figs. 264 to 267);
          the metatarsal shafts are thin.
        - [x] Fingers (wave 2): done on the first cut, all seven checks
          green. For the fill pass: the distal phalanges' tips are as
          wide as their bases; Gray's are flat spades with a horseshoe
          tuberosity (p. 230).
        - [x] Arm (wave 2): clavicle, scapula, humerus, radius and ulna,
          done on the first cut, all seven checks green. For the fill
          pass: the scapula's spine and coracoid are still rods; the
          radial head is 17 mm across and the clavicle's S-curve shallow,
          both held by the armature's boxes, which want widening first.
        - [x] Upper column (wave 2): C1 to T12, done on the first cut,
          all seven checks green. The transverse processes' tips sit on
          the ribs already sculpted. For the fill pass: the cervical
          pillars are square from above and the thoracic bodies plain
          cylinders.
        - [x] Face (wave 2): mandible, maxilla, zygomatic, nasal,
          lacrimal, palatine, vomer, inferior concha and hyoid, done on
          the fourth cut, all seven checks green. The ethmoid was first
          repaired on its own (its front now 12 mm from the midline),
          with a new repair mode in the check: a repair may change the
          named shape's pass only and no other shape. The second and
          third cuts stopped on the look of the thin bones; the fourth
          gave them numeric limits and printed their thickness (lacrimal
          about 1.5 mm, nasal 1.8 to 2.9, palatine and vomer 2.0,
          inferior concha 1.1 to 1.7). For the fill pass: the lacrimal is
          a flat slab with a rod for its crest; the nasal is a plain
          tapering plate; the hyoid's greater cornua rise only about 9 mm
          over 25 mm (Fig. 186 has them higher), held by the armature's
          horn tip; measure a plate's thickness along its known normal,
          not with a ball, which reads about 1 mm thick.
        - [x] Head: done on the fourth cut. The second and third cuts
          stopped on the frontal: first a solid cone, then a right
          squama with its orbital plates built as rods. It is now Gray's
          cockle-shell, a thin squama with two thin triangular orbital
          plates either side of the ethmoidal notch (Figs. 134, 135). Two
          faults in the check were fixed on the way: the incus sheet was
          drawn mirrored, and the inner surfaces of the frontal and
          occipital (Figs. 130, 135) were shown from the side. For the
          fill pass: the frontal's zygomatic process is a rod.
        - [x] Thorax: done on the second cut, all seven checks green on
          the first attempt. The armature was left as it is: the first
          rib's front end has to sit just under the clavicle, which sets
          its fall. The fault was the sculpt's form, now a flat curved
          band whose faces look up and down (Gray p. 125). For the fill
          pass: ribs 2 to 12 are round tubes, not Gray's flat bands.
        - [x] Lumbar column, sacrum, coccyx and leg: done on the third
          attempt (the first was spoiled by a stray file of the
          supervisor's in the checks folder). The checkers sent back a
          lumbar series made from one recipe with shifted copies; each
          level is now made from its own row of Gray pp. 105-106. Every
          outline now beats a plain disc on its plate. For the fill
          pass: the femur's shaft is too thin (about 1:25 length to
          breadth, against about 1:16).

      - Fill (the owner, 4 Dec: "now with accuracy and seamlessness"):
        two new rules hold from the fill passes on. SEAM reads every
        joint of the armature over its contact patch: the gap between
        the two bones within a tolerance of the joint's cartilage or
        suture space, and the two surfaces following each other (the
        spread of the patch's gaps). The tolerance tightens pass by pass,
        1.5 and 4 mm at fill1 to 0.5 and 2 mm at paint; at clay 180 of
        331 joints were within 1 mm and the median spread was 2.9 mm.
        LIKE now also asks each outline to match its plate better than
        a plain ellipse of the plate's spread (20 of 70 shapes did not
        at clay). The clavicle's box was widened to 40 mm front to back,
        its S-curve as Gray's Fig. 200 draws it (0.28 of its length).
        After each pass the whole skeleton's joints are read again, and a
        joint between two regions that slipped is repaired on its own.
        - [ ] Fill1, wave 1: head, thorax, lumbar column and leg,
          carpus, toes.
        - [ ] Fill1, wave 2: face, upper column, arm, fingers, tarsus.

### Waiting on the owner

- The marks on the latest screens.
- What they think of the voice itself, now that it plays.
- Each Worker deploy (the last: 15 Oct, about 8:12 am Cairo, run
  38685298818 from personal at bc611221). Given on 16 Oct for each retrieval
  phase that passes its gates and the independent review.
- OpenSkeleton (a full CT skeleton) is under NMDID's terms, research and
  education only: left out unless the owner gets written leave for an app.
- Whether CC BY-SA meshes (BodyParts3D, Z-Anatomy: every muscle and nerve)
  may ship. Brief §23f says no; they would make the atlas whole, but the
  share-alike would reach the files made from them.
- After all current tasks: the free openFDA key, as the Worker secret
  OPENFDA_API_KEY (120,000 label lookups a day instead of 1,000 per
  address).

## 6. Standing rules

Secrets and privacy
- Never paste tokens or keys anywhere, and never commit secrets.
- red-pen-ios and Chat-me are both public. Never commit the owner's images
  or files to either: stage by path or with `git add -u`, never `git add -A`.
- Groin_Hernia.pdf and owner-claim.txt are never committed.
- Never send the owner's email address to any service.

Money and deploys
- Free tiers only, and no paid AI outside Pro (PRO_PAYS).
- Deploy the Worker only on the owner's word, each time.

Macs
- Use all five macOS runners and never leave one free (owner, 15 Oct,
  8:28 am Cairo: "use all 5 macs don't leave any free to finish faster").
  No stream has a Mac cap. Never cancel a build, test or preview just to
  free a Mac; cancel only a run that a newer push replaces. Keep the next
  useful run queued, so a free Mac starts it at once. Speed comes from
  parallel Macs, never from skipping checks or the independent review.

Git
- Never force-push, and never delete remote branches.
- No pull requests unless asked.
- personal is the working branch; keep the session branch (now
  claude/repo-branch-status-check-4k6js8) equal to it. Build on design/<name> (app-build runs there) and take screenshots
  through preview/<name>.
- Commit messages: a plain-English subject, a body saying why, and the
  session's trailer lines. No model names or IDs in commits, PRs or code.
- Never merge codex-fixes.

Never propose
- Modal, a Whisper fallback, GEMINI_API_KEY in the app, Gemini 3.6 Flash,
  challenge-a-friend, ranks or leaderboards, XP, a Rank card, a Clerk badge,
  or a personal self-learning model.

Cases
- Clean room: rebuild only from docs/design/cases-rebuild.md, never read the
  old Cases code, and no patient questioning (that part was another
  person's).

Permission refusals
- When the permission system refuses something, don't retry it and don't
  ask another session or agent to do it; tell the owner instead. Refused so
  far: deleting remote branches, merging codex-fixes, and curl of the agent
  proxy's status page. Write access to NoNeed2name444/claude-code and push
  to Chat-me were refused too, until the owner attached both repositories
  to this session on 9 Oct at about 7:00 AM.

Code
- Keep test-covered logic in Foundation-only files, and fence Apple-only
  imports with `#if canImport(...)`. A new suite goes in
  tools/swift_suites.txt, or tools/swift_suites_mac_only.txt if it needs
  Compression or CryptoKit.
- Swift Playgrounds (tools/make_swiftpm.py, variants core, core1, core2 and
  core3) is how the app reaches the owner's iPad. A kept file must not name
  a type its variant drops (tools/playgrounds_cut.py). The "graph3d" cut
  drops every Features/Notes/Graph*.swift except GraphLineStyle.swift.

## 7. Commands and shell habits

- Swift for Linux: `export PATH=/opt/swift/usr/bin:$PATH`.
- Suites: `timeout 900 python3 tools/swift_suites.py --only a,b [--release]`.
- Preflight runs in the background, takes about 9 minutes and ends with
  "PREFLIGHT OK". Don't edit files while it runs:
  `export PATH=/opt/swift/usr/bin:$PATH; timeout 1500 tools/preflight.sh > <log> 2>&1; echo "exit $?" >> <log>`
- CI: `python3 tools/ci_status.py <branch|sha> [--wait]` (exit 0 green, 1
  failed, 2 running). Read a few lines, never whole logs.
- What a push runs: app-build.yml on personal and design/** (or by
  dispatch); design-preview.yml on preview/**, committing shots to
  shots/<name>; swift-tests on every branch but claude/** (path-filtered);
  server-tests on server/** changes (not claude/**); swiftpm-check on
  personal and design/lanes.
- Push with retries, and if it's rejected as behind,
  `git pull --rebase origin <branch>` and push again:

```
for d in 2 4 8 16 0; do git push origin HEAD:refs/heads/<branch> 2>&1 | tail -n 1; rc=${PIPESTATUS[0]}; [ $rc -eq 0 ] && { echo pushed; break; }; [ $d -eq 0 ] && { echo "push failed"; break; }; sleep $d; done
```

- gh: GraphQL is blocked here (403), so `gh repo view --json` and the like
  fail. Use REST: `gh api repos/<owner>/<repo>/...`.
- Chat-me (/home/user/chat-me, branch personal): push with git; the gh
  contents API refuses writes (403).
- A stop hook won't let a turn end with uncommitted or untracked files or
  unpushed commits.
- The shell's working directory can change between calls: start every
  command with `cd /absolute/path && ...`.
- Never use a bare `git stash`; the stash is shared with other sessions. Make
  a WIP commit instead.
- Don't grep or find across /root/.claude or .claude/worktrees; they're
  huge. Search a known path.
- `pkill -f <pattern>` can match its own shell; kill by process ID.
- No foreground sleep: run long jobs in the background and get notified.
- Keep edits small: a short python replace that asserts the old text occurs
  once, and write big files in appended chunks, to stay under the output
  limit.
