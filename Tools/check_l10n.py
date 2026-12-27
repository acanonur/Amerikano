#!/usr/bin/env python3
"""Checks App/Localization/L10n.swift.

The app localises itself in code. A key that is missing from one language shows up as the raw key
("online.title") on screen in release builds, so this runs in CI. It fails when

  * a key exists in Turkish but not in English (or the other way round),
  * the code uses "some.key" that is in neither table,
  * the Turkish and English text of a key use different format placeholders (%@, %d, %1$@ ...),
  * a text for exactly one ("1 card") belongs to no text with a number.

Usage: python3 Tools/check_l10n.py
"""
import glob
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
src = open(os.path.join(ROOT, "App/Localization/L10n.swift"), encoding="utf8").read()

i_tr = src.index("static let tr: [String: String] = [")
i_en = src.index("static let en: [String: String] = [")
i_one = src.index("static let enOne: [String: String] = [")
entry = re.compile(r'^\s*"([A-Za-z0-9_.\-]+)"\s*:\s*"((?:[^"\\]|\\.)*)"\s*,?\s*$', re.M)
tr = dict(entry.findall(src[i_tr:i_en]))
en = dict(entry.findall(src[i_en:i_one]))
one = dict(entry.findall(src[i_one:]))

problems = []

for k in sorted(set(tr) - set(en)):
    problems.append(f"key only in Turkish: {k}")
for k in sorted(set(en) - set(tr)):
    problems.append(f"key only in English: {k}")

prefixes = {k.split(".")[0] for k in tr}
used = {}
for path in glob.glob(os.path.join(ROOT, "App/**/*.swift"), recursive=True):
    text = open(path, encoding="utf8").read()
    rel = os.path.relpath(path, ROOT)
    if rel.endswith("L10n.swift"):
        continue
    # Keys are also passed on as plain strings ("coach.otherTurn"), so every literal that looks like a key counts.
    for k in re.findall(r'"([a-z0-9]+\.[A-Za-z0-9_.\-]*)(?:"|\\\()', text):
        if k.split(".")[0] in prefixes and not re.search(r"\.(v\d+|swift|json|plist)$", k):
            used.setdefault(k, rel)
for k, where in sorted(used.items()):
    if k not in tr and any(t.startswith(k) for t in tr):   # beginning of a key built at run time: "ruleset." + id
        continue
    if k not in tr or k not in en:
        problems.append(f"{where} uses \"{k}\" but the key is missing from a table")


def specs(s):
    return sorted(re.findall(r"%(?:\d+\$)?l?[@dfs]", s))


for k in sorted(set(tr) & set(en)):
    if specs(tr[k]) != specs(en[k]):
        problems.append(f"placeholders differ for {k}: tr={specs(tr[k])} en={specs(en[k])}")

for k, text in one.items():
    if specs(en.get(k, "")) != ["%d"] or specs(text) or "1" not in text:
        problems.append(f"enOne: {k} does not say what \"{en.get(k)}\" says for 1")

print(f"{len(tr)} Turkish keys, {len(en)} English keys, {len(used)} keys used in code")
code = "\n".join(open(f, encoding="utf8").read() for f in glob.glob(os.path.join(ROOT, "App/**/*.swift"), recursive=True) if not f.endswith("L10n.swift"))
helpers = src[:i_tr]
unused = [k for k in tr if k not in used and f'"{k}"' not in helpers and k not in code
          and f'"{k.split(".")[0]}." +' not in helpers and not any(k.startswith(p) for p in used if p not in tr)]
if unused:
    print("Not used anywhere: " + ", ".join(sorted(unused)))
if problems:
    print("PROBLEMS:")
    for p in problems:
        print("  -", p)
    sys.exit(1)
print("L10n OK")
