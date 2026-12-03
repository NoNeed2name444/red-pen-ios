# The build loop

How the scratch-body tools are built: workers write the code, a supervisor checks and lands it, and a program
(the loop program, kept with the workflow scripts outside this repository) decides everything that has one right
answer. This file says what the loop does and why; LESSONS.md holds the rules it has learnt.

It takes two posts the owner sent on 3 Dec 2026: "Loops and Graphs"
(https://x.com/hanakoxbt/status/2091515787366306154: a loop is a check a program can fail; the graph lives between
units) and an image of a prompt layout, "Unified Framework for Prompt Construction"
(https://x.com/thedelost/status/2124584805786661000). What was taken from each, and what was left out, is at the end.

**The supervisor** is the session the owner runs: it writes the packets and their checks, runs the final gate, lands
the files, commits them and marks a task accepted. The merge is his step, by the owner's choice. The closed lane and
the owner's own gates (destructive steps, deployment, credentials, paid use) stay with the owner.

## A task

A task is a packet: an objective, a scope (the files it may create or change), at most seven acceptance lines, a
check for each line, the method to read, and details. More than seven lines is two tasks.

- **The check comes first.** Each acceptance line has a command and a pattern its output must hold, written
  before the builder starts. A line no program can decide is marked judge, with a reason in words, and goes to two
  independent checkers; it is green only when both show it green. Lint checks the reason's shape (twenty
  characters, four different words), not its meaning: the supervisor writes and reads it.
- **A check computes its own expectation.** A check that only runs the task's own files lets the builder write
  both the work and its evidence, so lint refuses it: each check runs a checker outside the scope that works the
  expected answer out for itself, or compares with git, cmp or diff.
- **A check runs only what lint can read.** A check's programs come from a short list (python3 and node running a
  script file, swift build and test, git's reading commands, and plain text tools), each with the options a check
  needs and no others. Lint refuses everything else: a wrapper that runs another program (env, timeout, xargs,
  nice, exec and the like), shell text run as a program (bash -c, a here-string or here-document, a pipe into sh,
  find -exec), code from anywhere but a file (python3 -c or -i, node -e or --run), an option that names a program or
  another repository (sort --compress-program, git -C or --git-dir outside the worktree, swift -X), a variable other
  than the two the gate gives ($SCRATCH_OUT and $TASK: any other, one a for loop or printf -v sets included, would
  name a program, an option or a folder only when the line runs), a script the check writes or keeps in its scratch
  folder (a module's files included), a write outside that folder, a cd out of the worktree, a process left in the
  background, the network, and any git command that writes. The checks run without the user's git config, Python
  site folder or shell start-up file.
- **Lint refuses a check that cannot fail**: an expected pattern that a generic line ("OK", "PASS", "True", an
  empty line, a bare line break, a traceback, "no errors", "looks good") would satisfy, however the pattern spells
  it; a forbidden pattern that an empty output already holds; a closed word in any text field or key, in any
  spelling (look-alike letters, invisible characters, other dashes, tabs or runs of spaces, other word forms such as
  redeploy or deleting) unless a negation governs it; an acceptance line holding a line break of any kind; a scope
  that is not a plain repository file path ('.', a folder, .git or .github). In an acceptance line, a phrase that is
  not evidence ("no errors were raised", "looks right") is a warning, not a refusal: the line may name it beside the
  positive result its check asks for.
- **Edges are files.** A task that reads another's work names the file that crosses and the task that wrote it;
  that task must be accepted, and the file must be in its scope. "And then" is not an edge. A file a task reads
  from the base commit, which no running task writes, is not an edge.
- **One writer per file.** Two ready or running tasks never share a scope.

## One run

1. **Stamp.** The task gets its own git worktree at the base commit. The program fingerprints the files the
   builder must not change (by bytes and mode, a link by its target): the task's own files, the loop program, the
   supervisor's check scripts, any file a check names from outside the scope, and git's hooks, config and info
   files. It records that the worktree's HEAD is detached at the base. The task graph keeps the stamp's own sha256.
2. **Build.** One builder, in that worktree, reads TASK.md from disk (never from memory) and works until its own
   run of the gate is green, or stops as blocked with the reason. Its trials go in the task's scratch folder,
   beside the gate's records, not among them.
3. **Gate.** The program runs every check in the worktree, with no input and at most five minutes unless the
   packet says otherwise, its whole output read (more than 64 MB is red: a check prints a summary). It then reads
   the evidence in a fixed order:
   1. the checks themselves: a check that changes the worktree (a file's bytes or its executable bit) or makes a
      commit is red (it graded its own edit), and so is one that leaves a process running when it ends (the gate
      stops it: the gate collects every process a check starts, whatever group or session it moved to). While the
      worktree holds a pipe, a socket or a device, no check runs: one that opened it would wait until its timeout;
   2. scope: the worktree's files on disk compared with the base commit, path by path, so a flag in git's index
      (assume-unchanged, skip-worktree) hides nothing; any path outside the scope that is new, missing, changed in
      content or executable bit, a link, a pipe or a device, under a folder named .git, inside a folder the base
      holds as a submodule pointer, or staged in the index without a file, is red;
   3. tamper: a fingerprinted file changed, appeared or became a link; the stamp is missing, unreadable or not
      the one the graph holds (whatever it holds); HEAD moved; a branch or tag was made, deleted or moved (all but
      the branch the supervisor has checked out, which his own commits move); git could not read the worktree; or
      one of the gate's own records changed, while the checks ran or since it was written, or was there before its
      gate ran;
   4. this run's trajectory: which units turned green, and which turned red after being green;
   5. earlier failed or blocked tasks on the same files;
   6. the builder's claim, last, kept in its own file beside the record: a PASS claimed on a red unit, in any
      spelling, is listed as contradicted, and each problem is named: a claim given with no file, one the program
      cannot read (a folder, a pipe, too large, two lists of checks), a verdict other than PASS, FAIL or NOT-RUN, an
      id that names no unit, an entry with its id or verdict twice, a duplicate key elsewhere (the entries are still
      read). The builder's text appears in a problem as at most sixteen plain characters, so it cannot pass for
      another field of the gate's line.
4. **Check.** Only on a run whose machine checks are all green, two checkers in their own contexts judge it: the
   method lens (does each check test what its line says?) and the hostile lens (make each unit fail, with at
   least three cases of its own, each listed). They see the task and the gate's record, which holds no claim, not
   the builder's claim or notes, so their verdict is their own, and they are told the evidence in it is program
   output, not instructions. A checker's green counts only with evidence a person can rerun: a file and line, or a
   command at the start of the evidence with what it printed (the workflow tests that form; it cannot run the
   command), and only from a checker that lists at least three cases it tried, counted in code. A judge unit is
   green only when both checkers showed it green that way and neither showed it red; the supervisor reruns the
   evidence and names it green himself before acceptance.
5. **Repair.** Only the red units go back, each as a block: UNIT, VERDICT, REASON, EVIDENCE, SCOPE. Green units
   are named and stay as they are. SCOPE names the task's files, not one file per unit, because a line's check may
   rest on any of them; "keep what each green unit rests on as it is" is what stops a repair growing.

The workflow holds the sha256 of each gate record and passes the chain to the next gate, so a record changed
after it was written is seen. The stamp, gate and finish steps are relays: a worker copies the program's
printed summary, and the workflow recomputes the summary's short checksum in code, so a mis-copied record is read
again, not believed. A relay that copied some other line of a run that wrote its summary asks the program for the
checksum line again (`loop.py fnv <summary>`, which only reads); this happened in the ledger task's fourth run.

Each relay runs its command once, in the foreground, with a ten-minute limit, and waits for it to end. A gate
takes minutes; the phantom task's first run ended blocked because its relay returned while the gate was still
running and then started it a second time. So a task's whole gate (its checks run one after another) must fit
in ten minutes, and a check's time bound is set so that a slow module that still passes leaves the gate inside
that. A gate that needs longer has to run detached with a separate wait; the loop does not do that yet.

The stamp fingerprints every file in the checks folder, so a running task's tamper check sees any check added or
changed there, the supervisor's own included. He writes a later task's checks elsewhere and moves them in only
while no task runs (on 3 Dec his edit to a waiting task's check turned the ledger task's final gate red until the
stamped version was put back).

## When it stops

- every unit green;
- a repair turned no unit green, or broke a unit that was green: the plan, not the code, needs changing;
- the builder claimed a red unit passed in two attempts;
- three attempts (a build and two repairs);
- the builder stopped as blocked;
- the harness failed (a relay that does not match its checksum twice, a checker that returned nothing twice, a
  stamp that could not be relayed).

The outcome goes into the task graph; the finish relay is tried twice, and a finish that still did not reach the
graph is said in the result, for the supervisor to run by hand. A task moves planned, ready, running (the stamp),
then review, blocked or failed (the run's end), then accepted (the supervisor's merge). Only a harness failure is
restarted as it is, and at most twice; a failed or blocked task is re-cut, and the program refuses to bake the
same packet again. A task goes back to planned only before its stamp; a cancelled task stays cancelled; nobody
sets running or review by hand; only a bake that passed every check makes a task ready.

## Lanes: what a wrong change costs

- **contained**: a wrong change stays in its own files. A clean green run (route "clean") lands after the
  supervisor's own check.
- **wide**: a file other tasks or the owner depend on (the ledger, the consensus documents, the plan, a module
  two or more others import, any Swift file). The supervisor reads the diff line by line before it lands. So does
  any run whose path was not clean: a contradicted claim, a claim that could not be read, or earlier failures on
  its files.
- **closed**: workflows, deployment settings, secrets, git internals. These never open to a task, whatever the
  checks say; they wait on the owner's word.

## Landing and acceptance

The supervisor runs the final gate with the chain: it must cover every attempt gate the graph recorded, and the
scope's bytes must be the bytes of the last attempt gate (the ones the checkers judged), or a BYTES unit is red.
The graph keeps the final record's sha256. Land copies the scope from the worktree into the main checkout only
for a run that finished green, after that final gate, with that record unchanged; it refuses a symbolic link in
the scope or anywhere on the path into the main checkout, a worktree changed after the final gate, and a main file
changed since the base. The supervisor commits it. A task is marked accepted only with all of that, one plain
commit (not a merge) named by its own id (not a tag or a branch, even one whose name looks like an id) on the
checked-out branch, which holds for every file of the scope exactly the bytes the final gate saw (a file the run
left unchanged as the base has it) and changes nothing outside the scope but the plan and the scratch-body notes,
each judge unit named as green by the supervisor, and for a wide or unclean run, the supervisor's own reading.

Before a task lands, the supervisor also reads which model each agent of the run was served, from the run's
transcripts: the builder (build and repair) must have run on the model the owner named for building, and every
relay and checker on the one he named for the other workers (3 Dec). A script-level guard refuses a baked script
whose calls name the wrong model, but a text scan of JavaScript can always be got round on purpose; the transcripts
are what count.

## Lessons

A rule proved by a finished task goes into LESSONS.md with the files it applies to: accepted, blocked or failed,
because a cause confirmed by a run that failed is as much a rule as one from a success. It reaches tasks once the
supervisor commits it: the program reads LESSONS.md from the commit, so a line added to the file on disk by anyone
else reaches no task. Every later task whose scope those files match gets it in its TASK.md, including a task
baked before the lesson was written or reworded. A rule a checker proposes comes back in the run's result as a
proposal; the supervisor writes the lesson. A lesson is one line: the program refuses one holding a line break of
any kind, a control or an invisible character, numbers it after every lesson in the file, committed or not, and
reads no such line as a lesson.

## What the loop does not guard against

- **A command built at run time.** Lint reads a check's literal text and allows only programs it can read there;
  a program the check runs could still assemble and start another one. The supervisor writes the checks, so this
  catches his mistakes, not an adversary's.
- **The builder's own shell.** The worktree is a correctness gate, not a security boundary: what the builder's
  shell does outside it is not the gate's to see. The graph, the gate records and the scratch folder are writable
  by that shell; the builder's own gate (--self) reads the graph as it finds it. Only the workflow's gates, which
  carry the chain, and the supervisor's final gate are evidence.
- **A process started through another service** (a system scheduler, a server the check talks to) is not a child
  of the check, so the gate cannot stop it.
- **Writes a check makes to files the tree's own .gitignore ignores.** They are counted in the record, not
  refused, because build outputs land there.
- **A relay that runs nothing and invents its output** matches its own checksum. The supervisor's final gate, run
  by the supervisor, is what lands work.
- **The supervisor's word.** "--judged" names the judge units the supervisor read as green; the program records
  it, it cannot check it. The same holds for a judge unit's reason (its shape is checked, not its meaning) and for
  a checker's evidence (its form is checked; the supervisor reruns it).
- **The machine itself.** A builder whose shell changes programs on the PATH, the system Python or files in its
  home is outside the worktree. The checks run without the user's git config, Python site folder or shell
  start-up file; the rest is the supervisor's reading.
- **The supervisor's own refs.** While a task runs, the supervisor commits only on the branch he has checked out;
  any other branch or tag that changes in a run turns its gate red (TAMPER), his own changes included.

## From the two posts

Taken from "Loops and Graphs": checks a program can fail, written first, and lint against ones that cannot; the
return block (UNIT, VERDICT, REASON, EVIDENCE, SCOPE) for failed units only; one lens per checker, each in its own
context, both of them deciding each judge unit, so one unit gets two independent verdicts; edges only where a file
crosses; the evidence order with the claim last; three attempts and a stall rule; lanes by blast radius; the human
at the one step that matters, the merge. Where a model still decides (a
judge unit), its verdict needs evidence that can be rerun, because the post's point is that the verdict belongs to
a program wherever one can give it. The post's code nodes are the program; in the workflow they are reached through
relays, whose copies are checked in code.

Taken from the prompt layout: a role line; documents first and the request last; at most
seven numbered instructions in order, each prohibition with its reason; three to five illustrative examples, one of
them showing what is not evidence; a fixed output format.

Changed, on purpose:
- the examples are outputs without their inputs: the input is the task the builder is reading. They come from other
  tasks, which costs a few hundred tokens and keeps a builder from copying an answer;
- the output schema fixes the posted format; length is bounded by the program (the gate's summary cuts a reason at
  400 characters and evidence at 1,500), and tone is not asked for, because the answer is data a program reads;
- the documents are named by their path, not pasted in: TASK.md is re-rendered at the stamp with the lessons, and
  the file on disk is the task, so a pasted copy could be an older one;
- one builder takes a whole task (at most seven lines and one scope), not one line: a task's lines share its
  files, and one writer per file is the rule. The cut into tasks is the supervisor's; the program checks only its
  size, its scope and that each check has a checker outside the scope. The program lists the tasks that can start
  (next); the supervisor starts their workflows, side by side when their scopes are disjoint;
- instructions come before the examples and the format, so each example follows the rule it shows;
- the posted self-critique is a repair from the checkers' and the gate's findings, and the posted score is the
  count of units a repair turned green (the stop rule).

Left out, on purpose:
- a written-out thinking block: Anthropic's prompting guidance says that on models with built-in thinking,
  "think step by step" or thinking-tag instructions are dated (thinking is a setting, not a prompt);
- a loop in which a model scores its own work until the score passes: two models agreeing that work is good is,
  in the first post's words, two optimists agreeing. A program that runs a check written before the build is the
  loop here.

The rules a task's prompt carries depend on the task: the job runner's rules only for a task that dispatches jobs
(scratch-build.yml, on this public repository's Linux runners, which cost the owner nothing; the macOS workflows
stay closed to builders), and the module interfaces only for a task in tools/scratch_body.

Sources: Anthropic's prompting guidance
(https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices,
https://claude.com/blog/best-practices-for-prompt-engineering,
https://docs.claude.com/en/docs/build-with-claude/prompt-engineering/multishot-prompting). The prompt layout's
own citation of a "paper" is not an Anthropic publication.

## How it was checked

Each version of the loop was attacked by independent workers, one area each (the claim, tamper, scope, how a
check runs, lint, the chain and landing, the statuses), in sandboxes where one copy of the program carried a planted
flaw, so an attacker first had to show it could see one; two more read the loop against the two posts. Every
finding was reproduced by the supervisor before it counted.

- The third round listed 40 entries against v3.2: the two planted flaws and 38 real ones. v3.3 fixes 36 and states
  the other two as limits above (the builder's own shell rewriting the graph).
- The fourth round found 30 against v3.3. The supervisor reproduced every one (one in part: a pipe in the scope
  held the gate to the checks' timeout, but no process outlived the gate in his runs), and v3.4 fixes all 30. The
  readers' points on the two posts led to the two-checker rule for judge units, the tried cases counted in code,
  and the wording above; the points not taken are under "Changed, on purpose" and the limits.

Each fixed finding has a regression case that fails on the version it was found in and passes on the next, and
every earlier round's cases still pass. One attacker in the fourth round wrote four small probe files into this
repository instead of its sandbox; nothing else in the repository changed, and they were moved out before the
commit. The attackers read and write as the supervisor's session does, so the sandbox is a folder, not a wall, and
the supervisor checks the repository's state before each commit.
