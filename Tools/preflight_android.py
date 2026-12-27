#!/usr/bin/env python3
"""Checks what can be checked before the Android app goes to Google Play. (The iPhone app has Tools/preflight.sh.)

    python3 Tools/preflight_android.py                                      # what the repository shows
    python3 Tools/preflight_android.py app-release.aab --release            # strict: the file you want to upload

It also prints the fingerprints that have to be in Firebase, otherwise "Continue with Google" fails. Needs only Python;
with a file it also uses `keytool`, which comes with Java and Android Studio. Exit code 0 = nothing is wrong.
"""
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
RELEASE = "--release" in sys.argv
BUNDLE = next((a for a in sys.argv[1:] if not a.startswith("--")), None)
OFFLINE = os.environ.get("ALLOW_OFFLINE_RELEASE") == "1"
failed = False


def ok(text): print("  ok    " + text)
def warn(text): print("  warn  " + text)


def bad(text):
    global failed
    failed = True
    print("  FAIL  " + text)


def strict(text): bad(text) if RELEASE else warn(text)
def read(path): return open(os.path.join(ROOT, path), encoding="utf8").read()


def plain(fingerprint): return fingerprint.replace(":", "").lower()


print("== App ==")
gradle = read("android/app/build.gradle.kts")
app = re.search(r'applicationId = "([^"]+)"', gradle).group(1)
target = int(re.search(r"targetSdk = (\d+)", gradle).group(1))
ok(f"package name {app} (it can never be changed after the first upload)")
ok(f"made for Android API {target}") if target >= 36 else bad(f"targetSdk is {target}: Google Play takes new apps from 36 on")

print("== Online play and Google sign-in ==")
hashes = []
services = os.path.join(ROOT, "android/app/google-services.json")
if os.path.exists(services):
    client = next((c for c in json.load(open(services, encoding="utf8"))["client"] if c["client_info"]["android_client_info"]["package_name"] == app), None)
    if client is None:
        bad(f"google-services.json has no app with the package name {app}")
    else:
        ok("google-services.json belongs to this app (online play will be offered)")
        ids = client.get("oauth_client", [])
        hashes = [c["android_info"]["certificate_hash"].lower() for c in ids if c.get("client_type") == 1 and "android_info" in c]
        if any(c.get("client_type") == 3 for c in ids):
            ok("the web client id for Google sign-in is there")
        else:
            strict("no web client id: switch on Google under Firebase > Authentication, then download google-services.json again")
        if len(hashes) >= 4:
            ok(f"{len(hashes)} SHA-1 fingerprints are registered in Firebase: {', '.join(hashes)}")
        elif hashes:
            warn(f"SHA-1 fingerprints in Firebase: {', '.join(hashes)}. The store signs the app again with Google's own keys, a new app with three: after the first upload all of them have to be here too (docs/RELEASE.md section 4.6)")
        else:
            strict("no SHA-1 fingerprint in Firebase: Google sign-in will fail (docs/RELEASE.md section 4.6)")
elif OFFLINE:
    ok("no google-services.json: offline-only build, allowed on purpose (ALLOW_OFFLINE_RELEASE=1)")
else:
    strict("no android/app/google-services.json: this would be an offline-only build, but 1.0 ships with online play (docs/RELEASE.md section 4.3)")

if BUNDLE:
    print("== " + os.path.basename(BUNDLE) + " ==")
    bundle = zipfile.ZipFile(BUNDLE)
    names = bundle.namelist()
    if any(b"amerikano/kut/together" in bundle.read(n) for n in names if n.endswith(".dex")):
        bad("made with -Ptogether, only for Tools/android_together.py: it plays online against an emulator on your computer")
    if not any(re.fullmatch(r"META-INF/[^/]+\.(RSA|EC|DSA)", n) for n in names):
        bad("the file is not signed: is android/keystore.properties there? (docs/RELEASE.md section 6.2)")
    elif not shutil.which("keytool"):
        warn("signed, but `keytool` is not installed here, so nobody can say by whom")
    else:
        out = subprocess.run(["keytool", "-J-Duser.language=en", "-printcert", "-jarfile", BUNDLE], capture_output=True, text=True).stdout
        owner = re.search(r"Owner: (.*)", out)
        sha1 = re.search(r"SHA1: ([0-9A-F:]+)", out)
        sha256 = re.search(r"SHA256: ([0-9A-F:]+)", out)
        if not (owner and sha1):
            bad("the signature cannot be read")
        elif "CN=Android Debug" in owner.group(1):
            strict("signed with the debug key: Google Play refuses it")
        else:
            ok("signed by " + owner.group(1))
            ok("upload key SHA-1   " + sha1.group(1))
            ok("upload key SHA-256 " + (sha256.group(1) if sha256 else "?"))
            if hashes and plain(sha1.group(1)) not in hashes:
                warn("this SHA-1 is not in Firebase: sign-in would fail in a build that you install yourself")
    if os.path.exists(services) and not any(n.endswith("resources.pb") for n in names):
        bad("this is not an app bundle (.aab)")

print("== Pages and store texts ==")
left = [os.path.basename(p) for p in glob.glob(os.path.join(ROOT, "docs/*.html")) if re.search(r"\{\{[A-Z_]+\}\}", open(p, encoding="utf8").read())]
strict("unfilled {{PLACEHOLDERS}} in the web pages: " + ", ".join(sorted(left))) if left else ok("the web pages have no unfilled {{PLACEHOLDERS}}")
listing = subprocess.run([sys.executable, os.path.join(ROOT, "Tools/check_store_listing.py")] + (["--release"] if RELEASE else []), capture_output=True, text=True)
ok("the store texts fit the limits") if listing.returncode == 0 else bad("store texts: " + " ".join(re.findall(r"^\s+- (.*)", listing.stdout, re.M)[:3]))

print()
print("PREFLIGHT FAILED" if failed else "PREFLIGHT PASSED")
sys.exit(1 if failed else 0)
