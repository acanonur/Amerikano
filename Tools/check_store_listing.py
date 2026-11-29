#!/usr/bin/env python3
"""Checks docs/store/LISTING.md against App Store Connect's character limits.

Every "### Heading (max N)" that is followed by a ```text block is measured. The block's text must be at most N
characters (App Store Connect counts characters, not bytes). Also fails on empty blocks and on the keyword
field containing spaces after commas (wastes characters).

With --release it also fails when a block still contains a {{PLACEHOLDER}} that you have to replace with your own value.

Usage: python3 Tools/check_store_listing.py [--release]
"""
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
RELEASE = "--release" in sys.argv
PLACEHOLDER = re.compile(r"\{\{[A-Z_]+\}\}")
text = open(os.path.join(ROOT, "docs/store/LISTING.md"), encoding="utf8").read()

problems = []
checked = 0
locale = "?"
lines = text.split("\n")
i = 0
while i < len(lines):
    line = lines[i]
    if line.startswith("## "):
        locale = line[3:].strip()
    m = re.match(r"^###\s+(.*?)\s*\(max (\d+)\)", line)
    if m:
        field, limit = m.group(1), int(m.group(2))
        j = i + 1
        while j < len(lines) and not lines[j].startswith("```"):
            j += 1
        k = j + 1
        body = []
        while k < len(lines) and not lines[k].startswith("```"):
            body.append(lines[k])
            k += 1
        value = "\n".join(body).strip("\n")
        n = len(value)
        checked += 1
        status = "ok " if 0 < n <= limit else "BAD"
        print(f"  {status} {locale[:22]:22s} {field[:38]:38s} {n:5d}/{limit}")
        if n == 0:
            problems.append(f"{locale} / {field}: empty")
        elif n > limit:
            problems.append(f"{locale} / {field}: {n} characters, limit {limit}")
        if field.lower().startswith("keywords") and re.search(r",\s", value):
            problems.append(f"{locale} / {field}: remove the spaces after commas")
        if RELEASE and PLACEHOLDER.search(value):
            problems.append(f"{locale} / {field}: still contains {PLACEHOLDER.search(value).group(0)}")
        i = k
    i += 1

# Blocks without a "(max N)" in their heading (URLs, copyright...) are not length-checked, but placeholders matter.
if RELEASE:
    for block in re.findall(r"```text\n(.*?)```", text, flags=re.S):
        found = PLACEHOLDER.search(block)
        if found and not any(found.group(0) in p for p in problems):
            problems.append(f"a text block still contains {found.group(0)}")

if checked == 0:
    problems.append("no '### ... (max N)' blocks found: is the file format intact?")

print(f"{checked} fields checked")
if problems:
    print("PROBLEMS:")
    for p in problems:
        print("  -", p)
    sys.exit(1)
print("Store listing OK")
