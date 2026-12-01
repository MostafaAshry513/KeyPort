#!/usr/bin/env python3
"""Static APK packaging check (no device). Usage: apk_check.py new.apk [old.apk]
Rows printed as 'ID|PASS/FAIL/INFO|evidence'. ABI rows prove packaging only, never runtime."""
import sys, zipfile, struct, subprocess, shutil, glob, os, re
REQ = ["arm64-v8a", "armeabi-v7a", "x86_64"]
EM = {"arm64-v8a": 183, "armeabi-v7a": 40, "x86_64": 62}; BITS = {"arm64-v8a": 2, "armeabi-v7a": 1, "x86_64": 2}
def row(i, r, e): print("%s|%s|%s" % (i, r, e))
def libs(z):
    d = {}
    for n in z.namelist():
        m = re.match(r"lib/([^/]+)/([^/]+\.so)$", n)
        if m: d.setdefault(m.group(1), set()).add(m.group(2))
    return d
z = zipfile.ZipFile(sys.argv[1]); L = libs(z)
row("ABI1", "PASS" if all(a in L for a in REQ) else "FAIL", "abis in apk: %s (required %s)" % (sorted(L), REQ))
ref = None
for a in REQ:
    if a in L and "libbusybox.so" not in L[a]: row("ABI2-" + a, "FAIL", "libbusybox.so missing")
    elif a in L: row("ABI2-" + a, "PASS", "libbusybox.so present, %d libs" % len(L[a]))
for a in REQ:
    if a not in L: continue
    try:
        h = z.read("lib/%s/libbusybox.so" % a)[:20]
        ok = h[:4] == b"\x7fELF" and h[4] == BITS[a] and struct.unpack("<H", h[18:20])[0] == EM[a]
        row("ABI3-" + a, "PASS" if ok else "FAIL", "libbusybox.so ELF class=%d machine=%d (want class=%d machine=%d)" % (h[4], struct.unpack("<H", h[18:20])[0], BITS[a], EM[a]))
    except KeyError: pass
base = L.get("arm64-v8a", set())
for a in REQ:
    if a == "arm64-v8a" or a not in L: continue
    miss = sorted(base - L[a]); extra = sorted(L[a] - base)
    row("ABI4-" + a, "PASS" if not miss else "FAIL", "libs in arm64-v8a but not in %s: %s%s" % (a, miss, ("; extra: %s" % extra) if extra else ""))
# python runtime (Chaquopy) per ABI
for a in REQ:
    if a in L:
        py = [x for x in L[a] if "python" in x]
        row("ABI5-" + a, "PASS" if py else "FAIL", "python runtime libs: %s" % sorted(py))
for t in ("assets/chaquopy",):
    row("ABI6", "INFO", "chaquopy asset entries: %d" % len([n for n in z.namelist() if n.startswith(t)]))
bt = sorted(glob.glob(os.path.expandvars("$ANDROID_HOME/build-tools/*")) + glob.glob(os.path.expandvars("$ANDROID_SDK_ROOT/build-tools/*")))
def tool(n): return next((os.path.join(b, n) for b in reversed(bt) if os.path.exists(os.path.join(b, n))), shutil.which(n))
def badge(apk):
    a2 = tool("aapt2")
    if not a2: return {}
    o = subprocess.run([a2, "dump", "badging", apk], capture_output=True, text=True).stdout
    g = lambda p: (re.search(p, o) or [None, ""])[1]
    return dict(code=g(r"versionCode='(\d+)'"), name=g(r"versionName='([^']*)'"), pkg=g(r"package: name='([^']*)'"), abis=g(r"native-code: ([^\n]*)"))
def cert(apk):
    s = tool("apksigner")
    if not s: return ""
    o = subprocess.run([s, "verify", "--print-certs", apk], capture_output=True, text=True).stdout
    return (re.search(r"certificate SHA-256 digest: ([0-9a-f]+)", o) or [None, ""])[1]
nb = badge(sys.argv[1]); nc = cert(sys.argv[1])
row("VER1", "INFO", "new: %s" % nb); row("SIG1", "INFO", "new cert sha256: %s" % (nc or "apksigner not found"))
if nb.get("abis"): row("ABI7", "PASS" if all(a in nb["abis"] for a in REQ) else "FAIL", "manifest native-code: %s" % nb["abis"])
if len(sys.argv) > 2:
    ob = badge(sys.argv[2]); oc = cert(sys.argv[2])
    row("VER2", "INFO", "old: %s" % ob)
    if nb.get("code") and ob.get("code"):
        row("VER3", "PASS" if int(nb["code"]) >= int(ob["code"]) else "FAIL", "versionCode new %s vs old %s (an in-place upgrade needs new >= old; equal is accepted by pm only with -d or reinstall -r on the same code)" % (nb["code"], ob["code"]))
        row("VER4", "PASS" if int(nb["code"]) > int(ob["code"]) else "INFO", "versionCode strictly increases: %s -> %s (a same-code upgrade works with install -r but Play-style updates expect an increase)" % (ob["code"], nb["code"]))
    if nc and oc: row("SIG2", "PASS" if nc == oc else "FAIL", "signing cert continuity new=%s old=%s (a mismatch makes in-place upgrade impossible: INSTALL_FAILED_UPDATE_INCOMPATIBLE)" % (nc[:16], oc[:16]))
