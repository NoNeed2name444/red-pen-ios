#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
testdir=$(mktemp -d)
trap 'rm -rf "$testdir"' EXIT
compiler=(swiftc)
if [[ "$(uname -s)" == Darwin ]]; then compiler=(xcrun --sdk macosx swiftc); fi
"${compiler[@]}" App/{StudySession,StudySetConversion,QuestionCoaching,ReasoningModels,LensQuestionDetector,QuizPractice,StudyContent,FSRS,CardSchedule,ExamCurriculum,ExamSitting,SharedSet,StudyAssistant,GeneratedDraft,StudyExamples,Verification,AccuracyRules}.swift Tests/main.swift -o "$testdir/check"
"$testdir/check"

"${compiler[@]}" App/{WardPocket,WardPocketScores,LabRanges}.swift Tests/Ward/main.swift -o "$testdir/ward"
"$testdir/ward"
