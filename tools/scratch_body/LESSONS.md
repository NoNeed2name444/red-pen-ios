# Lessons of the all-sources build

Each line is a rule a finished task proved: a cause confirmed by a result, accepted or failed. It goes back into the
brief that shapes every later task (the long return path), so the next break starts where this one ended. A lesson
applies to the files its brackets name (`all` for every task); the build loop copies the ones that apply into each
task's TASK.md. Only the supervisor adds a line, after checking the result it comes from.

Format: `- L<n> [file patterns] (from <task>, <date>): <rule>, because <what showed it>.`

- L1 [all] (from T2c2, 3 Dec 2026): A pass line never asks for more than the method allows: a tolerance comes from the method's own limit (its least resolvable scale, its cap) and the line names it, because T2c2 asked a residual edit for 0.5 mm where the cap was 0.18 mm and a detector for 0.5 mm where the scale is 2.25 mm, and stopped on the contradiction.
- L2 [avg_fetch.py, *read*] (from T5a2, 3 Dec 2026): Validate once, on the finished output, in one shared check; copies of a check inside each reader drift apart, because T5a2's per-reader finite checks refused a MATLAB file over an unrelated variable and let an infinite array pass as faces.
- L3 [avg_job.py, avg_checks.py, avg_role_*.py] (from T0b, 3 Dec 2026): Keep untrusted code apart with a process boundary, not with guards inside the same process, because a role left T0b's in-process logger through os._exit and wrote to the job's real output through an inherited descriptor.
- L4 [all] (from T0b, 3 Dec 2026): A regular expression that reads untrusted or generated text runs in linear time, shown on a 2 MB pathological input, because T0b's STL pattern backtracked and took 75 s on 200 KB.
- L5 [all] (from T1d, 3 Dec 2026): A committed file holds no private or scratch path; paths are relative to tools/scratch_body, because the repository is public and T1d's builder had to scrub its first draft.
- L6 [avg_ledger*, dev/avg_ledger_build.py, dev/consensus/inventory/*] (from the review of six regions, 2 Dec 2026): A 403, a 429 or an HTML page instead of the file is a download problem: the source is held for a re-probe, never refused, because checkers refused Gray plates and NIH entries that a GitHub machine can read.
- L7 [all] (from T2c1 and T2c2, 2 to 3 Dec 2026): A test that can pass by reading the stored answer is not a test: a detector or check measures the thing itself and never returns the tag, the expected value or the cached result, because the packet had to forbid it twice.
- L8 [all] (from T1e, 3 Dec 2026): The task is the file TASK.md in the scratch directory, re-read after any gap in memory; acceptance lines are never rebuilt from memory, because T1e's builder lost its packet to a context summary, listed acceptance IDs that did not exist and stopped without a change.
- L9 [avg_role_*.py, avg_job.py, avg_skel_probe.py] (from T9, 3 Dec 2026): A runner job's results carry numbers in whitelisted key=value lines; free text is withheld and counted, because a free-text line can carry a scan header or a donor's name into a public log.
- L10 [avg_ledger*, dev/avg_ledger_build.py] (from T1c, 2 Dec 2026): Every path that writes a ledger row passes the same licence gate, merges included, because T1c found a merge path that skipped it.
- L11 [all] (from T5a3, 3 Dec 2026): A packet that forbids a kind of code names the uses it still permits by their purpose (choosing which data to read is not checking its values), because T5a3's packet forbade every reader-local finite test and its builder rightly stopped at the test that picks which MATLAB variable is the surface.
- L12 [avg_job.py, avg_checks.py, avg_role_*.py] (from T0c, 3 Dec 2026): Text the judge withholds is kept out, not a fault: a job fails on a header word, an abnormal end or a non-zero status, never on withheld free text alone, because T0c's packet asked every hostile role to fail and that would have tied every role's exit code to its chatter.
- L13 [all] (from T6b, 3 Dec 2026): Where the method fades a value across a border (an erosion, a smoothing), a pass line names the region by the distance its check samples (4 mm inside the rim, more than 1 mm past the edge), never by the bare region, because T6b's line said points in the hole have weight 0 while its own erosion and 3 mm smoothing leave weight up to 0.93 at the rim, and its builder rightly stopped
