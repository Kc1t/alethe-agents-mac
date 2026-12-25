#!/usr/bin/env python3
"""Copies the screen captures exported from an xcresult bundle under their test names."""
import json
import re
import shutil
import sys
from pathlib import Path

CAPTURE = re.compile(r"^((?:light|dark)-\d\d-[a-z0-9-]+)")

source, target = Path(sys.argv[1]), Path(sys.argv[2])
target.mkdir(parents=True, exist_ok=True)
manifest = json.loads((source / "manifest.json").read_text())
copied = 0
for test in manifest:
    for attachment in test.get("attachments", []):
        match = CAPTURE.match(attachment.get("suggestedHumanReadableName") or "")
        if match:
            shutil.copy(source / attachment["exportedFileName"], target / f"{match.group(1)}.png")
            copied += 1
print(f"name-screens: {copied} capture(s) in {target}")
if copied == 0:
    sys.exit(1)
