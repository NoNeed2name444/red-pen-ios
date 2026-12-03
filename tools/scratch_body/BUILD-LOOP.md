# The build loop

How the scratch-body tools are built: workers write the code, a supervisor checks and lands it, and a program
(the loop program, kept with the workflow scripts outside this repository) decides everything that has one right
answer. This file says what the loop does and why; LESSONS.md holds the rules it has learnt.

It takes two posts the owner sent on 3 Dec 2026: "Loops and Graphs"
(https://x.com/hanakoxbt/status/2091515787366306154: a loop is a check a program can fail; the graph lives between
units) and an image of a prompt layout, "Unified Framework for Prompt Construction"
(https://x.com/thedelost/status/2124584805786661000). What was taken from each, and what was left out, is at the end.

## A task

A task is a packet: an objective, a scope (the files it may create or change), at most seven acceptance lines, a
check for each line, the method to read, and details. More than seven lines is two tasks.

- **The check comes first.** Each acceptance line has a command and a pattern its output must hold, written
  before the builder starts. A line no program can decide is marked judge, with the reason, and goes to two
  independent checkers.
- **A check computes its own expectation.** A check that only runs the task's own files lets the builder write
  both the work and its evidence; lint warns on it, and the supervisor adds a checker script outside the scope
  that works the expected answer out for itself.
- **Lint refuses a check that cannot fail**: an expected pattern that a generic line ("OK", "PASS", "True",
  "success", an empty line, a traceback) would satisfy; phrases that are not evidence ("no errors were raised",
  "looks right"), however the pattern spells them; a command that writes to git, reaches the network, deletes on
  a server or outside the check's own scratch folder, raises rights, runs built text (eval, backticks, a variable
  in the command's place) or runs a script it has just written; a closed word in any text unless a negation
  governs it; a scope that is not a plain repository path.
- **Edges are files.** A task that reads another's work names the file that crosses and the task that wrote it;
  that task must be accepted, and the file must be in its scope. "And then" is not an edge.
- **One writer per file.** Two ready or running tasks never share a scope.

## One run

1. **Stamp.** The task gets its own git worktree at the base commit. The program fingerprints the files the
   builder must not change: the task's own files, the loop program, the supervisor's check scripts, any file a
   check names from outside the scope, and git's hooks, config and info files. The task graph keeps the stamp's
   own fingerprint.
2. **Build.** One builder, in that worktree, reads TASK.md from disk (never from memory) and works until its own
   run of the gate is green, or stops as blocked with the reason.
3. **Gate.** The program runs every check in the worktree, with no input, its whole output read (more than 64 MB
   is red: a check prints a summary) and anything it leaves running stopped, and then reads the evidence in a
   fixed order:
   1. the checks themselves (a check that changes the worktree or makes a commit is red: it graded its own edit);
   2. scope: any path outside the scope that differs from the base, committed or not, moved (both names count),
      hidden from git, or a symbolic link, whatever its name;
   3. tamper: a fingerprinted file changed or appeared, the stamp was rewritten, a commit was made, git could not
      read the worktree, or one of the gate's own records changed since it was written or was there before its
      gate ran;
   4. this run's trajectory: which units turned green, and which turned red after being green;
   5. earlier failed or blocked tasks on the same files;
   6. the builder's claim, last: a PASS claimed on a red unit, in any spelling, is listed as contradicted, and a
      claim the program cannot read, or a verdict other than PASS, FAIL or NOT-RUN, is named.
4. **Check.** Only on a run whose machine checks are all green, two checkers in their own contexts judge it: the
   method lens (does each check test what its line says?) and the hostile lens (make each unit fail, with at
   least three cases of its own, each listed). They see the task and the gate's evidence, not the builder's claim
   or notes, so their verdict is their own. A checker's green counts only with evidence a person can rerun: a
   command and what it printed, or a file and line. A judge unit is green only when a checker showed it green
   that way and no checker showed it red; the supervisor still names it green himself before acceptance.
5. **Repair.** Only the red units go back, each as a block: UNIT, VERDICT, REASON, EVIDENCE, SCOPE. Green units
   are named and stay as they are.

The workflow holds the sha256 of each gate record and passes the chain to the next gate, so a record changed
after it was written is seen. Each summary relayed from the program carries a short checksum the workflow
recomputes in code, so a mis-copied record is re-read, not believed.

## When it stops

- every unit green;
- a repair turned no unit green, or broke a unit that was green: the plan, not the code, needs changing;
- the builder claimed a red unit passed in two attempts;
- three attempts (a build and two repairs);
- the builder stopped as blocked;
- the harness failed (a relay that does not match its checksum twice, a checker that returned nothing twice, a
  stamp that could not be relayed).

The outcome goes into the task graph. A task moves planned, ready, running (the stamp), then review, blocked or
failed (the run's end), then accepted (the supervisor's merge). Only a harness failure is restarted as it is; a
failed or blocked task is re-cut, and the program refuses to bake the same packet again. Nobody sets running or
review by hand.

## Lanes: what a wrong change costs

- **contained**: a wrong change stays in its own files. A clean green run lands after the supervisor's own check.
- **wide**: a file other tasks or the owner depend on (the ledger, the consensus documents, the plan, a module
  two or more others import). The supervisor reads the diff line by line before it lands. So does any run whose
  path was not clean: a contradicted claim, a claim that could not be read, or earlier failures on its files.
- **closed**: workflows, deployment settings, secrets, git internals. These never open to a task, whatever the
  checks say; they wait on the owner's word.

## Landing and acceptance

The supervisor runs the final gate with the chain (it must cover every gate the graph recorded, not only the
records on disk), then lands the task: only a run that finished green, its scope copied from the worktree into
the main checkout, refused for a symbolic link, a worktree changed after that gate, or a main file changed since
the base. The supervisor commits it. A task is marked accepted only with a green final gate, its files landed, a
commit on the branch that holds exactly the bytes the final gate saw, each judge unit named as green by the
supervisor, and for a wide or unclean run, the supervisor's own reading.

## Lessons

A rule proved by a finished task (accepted, blocked or failed: a cause confirmed, not a guess) goes into
LESSONS.md with the files it applies to. Every later task whose scope those files match gets it in its TASK.md,
including a task baked before the lesson was written or reworded.

## What the loop does not guard against

- **A command built at run time.** Lint reads a check's literal text. It refuses the usual ways of building one
  (a variable or substitution in the command's place, eval, backticks, a script the check writes and runs), but
  a command assembled by a program from pieces is out of its reach. The supervisor writes the checks, so this
  catches his mistakes, not an adversary's.
- **The builder's own shell.** The worktree is a correctness gate, not a security boundary: what the builder's
  shell does outside it is not the gate's to see. The builder is a worker of this project, briefed on the rules.
- **Writes a check makes to files the tree's own .gitignore ignores.** They are counted in the record, not
  refused, because build outputs land there.

## From the two posts

Taken from "Loops and Graphs": checks a program can fail, written first, and lint against ones that cannot; the
return block (UNIT, VERDICT, REASON, EVIDENCE, SCOPE) for failed units only; one lens per checker, each in its own
context; edges only where a file crosses; the evidence order with the claim last; three attempts and a stall
rule; lanes by blast radius; the human at the one step that matters, the merge. Where a model still decides (a
judge unit), its verdict needs evidence that can be rerun, because the post's point is that the verdict belongs to
a program wherever one can give it.

Taken from the prompt layout: a role line; documents first and the request last; at most seven instructions;
three to five illustrative examples, one of them showing what is not evidence; a fixed output format.

Left out, on purpose:
- a written-out thinking block: Anthropic's prompting guidance says that on models with built-in thinking,
  "think step by step" or thinking-tag instructions are dated (thinking is a setting, not a prompt);
- a loop in which a model scores its own work until the score passes: two models agreeing that work is good is,
  in the first post's words, two optimists agreeing. A program that runs a check written before the build is the
  loop here.

Sources: Anthropic's prompting guidance
(https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices,
https://claude.com/blog/best-practices-for-prompt-engineering,
https://docs.claude.com/en/docs/build-with-claude/prompt-engineering/multishot-prompting). The prompt layout's
own citation of a "paper" is not an Anthropic publication.
