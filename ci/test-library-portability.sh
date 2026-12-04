#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
testdir=$(mktemp -d)
trap 'rm -rf "$testdir"' EXIT
xcrun --sdk macosx swiftc App/{StudySession,StudySetConversion,QuestionCoaching,ReasoningModels,LensQuestionDetector,QuizPractice,StudyContent,FSRS,Verification,AccuracyRules,SharedSet,AnkiArchive,AnkiNoteParsing,AnkiPackage,AnkiZstd,BackupFiles,OfficeStudyText}.swift Tests/Portability/main.swift -lsqlite3 -o "$testdir/check"
"$testdir/check"
