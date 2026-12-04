# Source and screen audit

Source revision [NoNeed2name444/red-pen-ios at 82a00b1](https://github.com/NoNeed2name444/red-pen-ios/tree/82a00b194910704348f73c22ec051751f3d557e8/ios). The iOS project manifest identifies the application and extension targets. The canonical iOS source takes precedence over the older phase description in the upstream README.

- [Screen walkthrough](screens.md) maps all 130 supplied screenshot captions to user actions, transitional states and implementation areas.
- [File inventory](files.tsv) covers 475 app, eight widget and 99 test Swift files. Filter by path to distinguish runtime and test implementations.
- [Function inventory](functions.tsv) traces 7,903 declarations, including initializers and computed properties. Filter by owner or file to see signature, location, adjacent source documentation, calls, branches, early returns and assignments. Fields extracted from bodies are static evidence; call names can have multiple overloads.
- [UI index](ui.tsv) indexes constructors and selected SwiftUI presentation, interaction and accessibility modifiers with owner, line, expression and action/content excerpt. Its 16,105 rows include layout primitives, helper values, repetitions and test calls. Each row is a source occurrence. A loop can produce many controls at runtime.
- [View expressions](view-expressions.tsv) adds calls inside SwiftUI source files, including custom lower-case modifiers and action closures. Use file/line and owning declaration to trace through a wrapper such as a Ward control to its underlying action.

The audit includes Ideas to identify dependencies that need removal. Generated playground packaging, server code and pipelines sit outside the iOS targets. These results describe the pinned source and the supplied screenshots. OS-generated chrome, remotely generated content, conditional capabilities, VoiceOver behavior and every runtime combination require device verification.

## Behaviors that matter beyond the screens

**Opening a set.** The library routes by six stored kinds: MCQ, Anki, book, OSCE, narrate and cases. Textbook has its own saved position even when reached from a shelf. Questions and timed mocks have different rules for revealing answers. An unsaved generated quiz needs an explicit save action; a mixed practice session has no permanent library set to resume.

**Question identity.** The quiz shuffles displayed options and records original option indices. A stable question ID owns flags, confidence and answer history across mixed sessions. Strike-through and highlights belong to the sitting. A rebuild that records the displayed letter can silently grade shuffled questions incorrectly.

**Scheduling.** The Anki scheduler seeds 1-minute Again, 5-minute Hard, 10-minute Good and 4-day Easy intervals. Good can graduate a learning card to one day. Exam caps affect interval previews. Deck review and Due Today must write to the same card record. ReviewStore keeps schedules separately from image-bearing library data, coalesces writes, and distinguishes unreadable protected storage from an empty schedule.

**Conversions.** MCQ to cards reuses the right answer and explanation. OSCE to cards preserves step order. Cards to MCQ uses existing answers as alternatives when there is enough material. Other conversions prefill the writer. New sets inherit folder, subject, images and sources; turning into a recording is outside the supported output list.

**Mock recovery.** MockSittingSave stores question IDs, option orders, selections, flags, strike-through, highlights, time spent and section clock. The saved clock waits while the app is closed. A reopened mock must restore the same paper before computing weak subjects or pass guidance.

**Source handling.** A share/file import is previewed before insertion. Lecture text, figures, spoken segments, annotations, credits and question sources have separate roles. Deleting the Ideas workspace must preserve provenance and lecture-backed study tools. The Lens tracker works locally; tapping a recognized question requests an answer. The answer state distinguishes loading, result and failure.

**Sync and deletion.** Store stamps real edits and records tombstones. SyncMerge compares local/remote documents against the last agreed version. Concurrent edits can yield a preserved conflict copy; a winning deletion suppresses the copy, while a later edit can win. Preserve these rules before enabling cross-device writes.

**Other entry points.** The widget target includes due cards, exam countdown, study streak, the review control, and focus/exam Live Activities. Inspect Shared/Platform for URL routing, app lock, intents and digest publication. Shared/LLM contains generation routing, parsing and jobs. Reported accuracy and generated content are separate states. An account, model download or active network should not be prerequisites for opening saved material.
