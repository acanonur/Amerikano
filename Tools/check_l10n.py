#!/usr/bin/env python3
"""Checks App/Localization/L10n.swift.

The app localises itself in code. A key that is missing from one language shows up as the raw key
("online.title") on screen in release builds, so this runs in CI. It fails when

  * a key exists in Turkish but not in English (or the other way round),
  * the code uses L("some.key") that is in neither table,
  * the Turkish and English text of a key use different format placeholders (%@, %d, %1$@ ...).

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
entry = re.compile(r'^\s*"([A-Za-z0-9_.\-]+)"\s*:\s*"((?:[^"\\]|\\.)*)"\s*,?\s*$', re.M)
tr = dict(entry.findall(src[i_tr:i_en]))
en = dict(entry.findall(src[i_en:]))

problems = []

for k in sorted(set(tr) - set(en)):
    problems.append(f"key only in Turkish: {k}")
for k in sorted(set(en) - set(tr)):
    problems.append(f"key only in English: {k}")

used = {}
for path in glob.glob(os.path.join(ROOT, "App/**/*.swift"), recursive=True):
    text = open(path, encoding="utf8").read()
    rel = os.path.relpath(path, ROOT)
    for pat in (r'\bL\(\s*"([A-Za-z0-9_.\-]+)"', r'BannerMessage\(key:\s*"([A-Za-z0-9_.\-]+)"'):
        for k in re.findall(pat, text):
            used.setdefault(k, rel)
for k, where in sorted(used.items()):
    if k.endswith("."):          # prefix of a key built at run time, e.g. L("ruleset." + id)
        continue
    if k not in tr or k not in en:
        problems.append(f"{where} uses L(\"{k}\") but the key is missing from a table")


def specs(s):
    return sorted(re.findall(r"%(?:\d+\$)?l?[@dfs]", s))


for k in sorted(set(tr) & set(en)):
    if specs(tr[k]) != specs(en[k]):
        problems.append(f"placeholders differ for {k}: tr={specs(tr[k])} en={specs(en[k])}")

print(f"{len(tr)} Turkish keys, {len(en)} English keys, {len(used)} keys used in code")
if problems:
    print("PROBLEMS:")
    for p in problems:
        print("  -", p)
    sys.exit(1)
print("L10n OK")
