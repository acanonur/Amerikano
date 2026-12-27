#!/usr/bin/env python3
"""Checks the store texts: docs/store/LISTING.md (App Store) and docs/store/PLAY_LISTING.md (Google Play).

Every "### Heading (max N)" that is followed by a ```text block is measured. The block's text must be at most N characters (the
stores count characters, not bytes). Also fails on empty blocks, on spaces after the commas of the keyword field (they waste
characters) and on what Google Play does not allow in names, short descriptions and descriptions of pictures.

With --release it also fails when a block still contains a {{PLACEHOLDER}} that you have to replace with your own value.

Usage: python3 Tools/check_store_listing.py [--release]
"""
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
RELEASE = "--release" in sys.argv
PLACEHOLDER = re.compile(r"\{\{[A-Z_]+\}\}")
# https://support.google.com/googleplay/android-developer/answer/9898842: no rankings, prices or calls to action.
NOT_ON_PLAY = re.compile(r"(?i)en iyi|bir numara|ücretsiz|bedava|hemen indir|şimdi oyna|\bbest\b|#1|\bfree\b|\bnew\b|download now|play now|[!★☆✓✔]")
EMOJI = re.compile("[\U0001F000-\U0001FAFF\u2600-\u27BF]")

problems = []
checked = 0


def check(path):
    global checked
    play = "PLAY" in path
    name = os.path.basename(path)
    text = open(os.path.join(ROOT, path), encoding="utf8").read()
    locale, lines, i = "?", text.split("\n"), 0
    print(name)
    before = checked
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
            where = f"{name}: {locale} / {field}"
            print(f"  {'ok ' if 0 < n <= limit else 'BAD'} {locale[:22]:22s} {field[:38]:38s} {n:5d}/{limit}")
            if n == 0:
                problems.append(f"{where}: empty")
            elif n > limit:
                problems.append(f"{where}: {n} characters, limit {limit}")
            if field.lower().startswith("keywords") and re.search(r",\s", value):
                problems.append(f"{where}: remove the spaces after commas")
            if play and field in ("App name", "Short description") and NOT_ON_PLAY.search(value):
                problems.append(f"{where}: Google Play does not allow '{NOT_ON_PLAY.search(value).group(0)}' here")
            if play and EMOJI.search(value):
                problems.append(f"{where}: no emoji or symbols ({EMOJI.search(value).group(0)})")
            if RELEASE and PLACEHOLDER.search(value):
                problems.append(f"{where}: still contains {PLACEHOLDER.search(value).group(0)}")
            i = k
        # Google Play: the descriptions of the pictures, one row for each, Turkish and English.
        row = re.match(r"^\| (`\d\d-[a-z-]+`|Feature graphic) \| (.+?) \| (.+?) \|$", line) if play else None
        for words in row.groups()[1:] if row else []:
            checked += 1
            if len(words) > 140:
                problems.append(f"{name}: the description of {row.group(1)} has {len(words)} characters, limit 140")
        i += 1

    # Blocks without a "(max N)" in their heading (URLs, copyright...) are not length-checked, but placeholders matter.
    if RELEASE:
        for found in {m.group(0) for m in PLACEHOLDER.finditer(text)} - {"{{SOMETHING}}", "{{PLACEHOLDER}}", "{{PLACEHOLDERS}}"}:
            if not any(found in p for p in problems):
                problems.append(f"{name}: still contains {found}")
    if checked == before:
        problems.append(f"{name}: no '### ... (max N)' blocks found: is the file format intact?")


check("docs/store/LISTING.md")
check("docs/store/PLAY_LISTING.md")

print(f"{checked} fields checked")
if problems:
    print("PROBLEMS:")
    for p in problems:
        print("  -", p)
    sys.exit(1)
print("Store listing OK")
