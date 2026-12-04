"""Export the app's named PNG test attachments from an xcresulttool manifest."""

import hashlib
import json
import os
import re
import shutil
import sys
from pathlib import Path

output, *sources = map(Path, sys.argv[1:])
parity = {"account", "audio", "exam", "library", "onboarding", "review"}
redesign = {"home", "pinned", "card-library", "quiz", "feedback", "create", "options", "recall", "osce", "audio"}
classic = {"today", "study", "quiz", "player", "transcript", "create", "tools"}
preview = os.environ.get("STUDY_CLASSIC_PREVIEW")
if preview == "tour":
    groups = {"tour": {"search", "choices", "quiz", "case", "complete"}}
elif preview == "1":
    groups = {"classic": classic}
elif preview == "changes":
    groups = {"classic": {"opening", "signup", "signin", "setup-motion", "today", "study", "quiz", "cards", "player"}}
else:
    groups = {"parity": parity, "redesign": redesign}
expected = {f"{theme}-{group}-{screen}" for theme in ("light", "dark")
            for group, screens in groups.items() for screen in screens}
seen = set()
hashes = set()
output.mkdir(parents=True, exist_ok=True)
for attachments in sources:
    theme = attachments.name.split("-")[0]
    for test in json.loads((attachments / "manifest.json").read_text()):
        for entry in test["attachments"]:
            label = entry["suggestedHumanReadableName"]
            if label.startswith(("classic-", "tour-")):
                label = f"{theme}-{label}"
            match = re.match(r"(light|dark)-(parity|redesign|classic|tour)-[a-z]+(?:-[a-z]+)*", label)
            if not match or match[0] not in expected:
                continue
            name = match[0]
            source = attachments / entry["exportedFileName"]
            data = source.read_bytes()
            if not data.startswith(b"\x89PNG\r\n\x1a\n"):
                sys.exit(f"Invalid PNG attachment: {name}")
            digest = hashlib.sha256(data).digest()
            if name in seen or digest in hashes:
                sys.exit(f"Duplicate screen or attachment: {name}")
            seen.add(name)
            hashes.add(digest)
            shutil.copyfile(source, output / f"{name}.png")

if seen != expected:
    sys.exit("Missing screenshots: " + ", ".join(sorted(expected - seen)))
print(f"Exported {len(seen)} simulator screenshots.")
