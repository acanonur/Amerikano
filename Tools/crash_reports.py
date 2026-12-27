#!/usr/bin/env python3
"""Says what the app was doing when it closed itself in a simulator of this Mac (reports of the last hour, newest first)."""
import json
import pathlib
import sys
import time

FOLDER = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "~/Library/Logs/DiagnosticReports").expanduser()

reports = [f for f in FOLDER.glob("Amerikano*.ips") if f.stat().st_mtime > time.time() - 3600]
print(f"{len(reports)} reports")
for file in sorted(reports, key=lambda f: -f.stat().st_mtime)[:3]:
    print("==", file.name)
    try:
        report = json.loads(file.read_text(encoding="utf-8", errors="replace").split("\n", 1)[1])     # the first line is a heading
        print(report.get("exception"), report.get("asi", ""))
        thread = next(t for t in report["threads"] if t.get("triggered"))
        for frame in thread["frames"][:25]:
            image = report["usedImages"][frame["imageIndex"]].get("name", "?")
            where = f'{frame["sourceFile"]}:{frame.get("sourceLine")}' if "sourceFile" in frame else ""
            print("  ", image, frame.get("symbol") or hex(frame["imageOffset"]), where)
    except (LookupError, StopIteration, ValueError) as problem:
        print("   not readable:", repr(problem))
