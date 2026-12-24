#!/usr/bin/env python3
"""Static APK packaging check (no device). Usage: apk_check.py new.apk [old.apk] [release.apk]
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
# WHERE aapt2 IS, WHICH IS NOT ONE PLACE. The two variables this used to read are unset on a box whose SDK sits at
# /root/android-sdk, and aapt2 is not on PATH there either, so this check reported "aapt2 not found: could not read the
# debug flag" as a FAIL about the apk. The roots below are the ones the runners and the boxes actually use; the environment
# comes first so a runner can always override, and the fixed paths are the images' own defaults.
SDK_ROOTS = [os.environ.get(k) for k in ("ANDROID_SDK_ROOT", "ANDROID_HOME", "ANDROID_SDK")] + [
    "/root/android-sdk", "/usr/local/lib/android/sdk", os.path.expanduser("~/Android/Sdk"),
    os.path.expanduser("~/android-sdk"), "/opt/android-sdk"]
SDK_ROOTS = [r for r in SDK_ROOTS if r]
bt = sorted({p for r in SDK_ROOTS for p in glob.glob(os.path.join(r, "build-tools", "*"))})
def tool(n): return next((os.path.join(b, n) for b in reversed(bt) if os.path.exists(os.path.join(b, n))), shutil.which(n))
def no_tool(n):
    """The sentence a row carries when the instrument is not installed: where it looked, so the fix is one line."""
    looked = [os.path.join(r, "build-tools", "*") for r in SDK_ROOTS]
    return ("no %s to read this apk with: looked in %s and on PATH, so this row has no reading of the apk rather than a "
            "verdict about it" % (n, ", ".join(looked) if looked else "no sdk root set"))
def badge(apk):
    a2 = tool("aapt2")
    if not a2: return {}
    o = subprocess.run([a2, "dump", "badging", apk], capture_output=True, text=True).stdout
    g = lambda p: (re.search(p, o) or [None, ""])[1]
    return dict(code=g(r"versionCode='(\d+)'"), name=g(r"versionName='([^']*)'"), pkg=g(r"package: name='([^']*)'"), abis=g(r"native-code: ([^\n]*)"))
def badging_text(apk):
    a2 = tool("aapt2")
    if not a2: return ""
    return subprocess.run([a2, "dump", "badging", apk], capture_output=True, text=True).stdout
def cert(apk):
    s = tool("apksigner")
    if not s: return ""
    o = subprocess.run([s, "verify", "--print-certs", apk], capture_output=True, text=True).stdout
    return (re.search(r"certificate SHA-256 digest: ([0-9a-f]+)", o) or [None, ""])[1]
nb = badge(sys.argv[1]); nc = cert(sys.argv[1])
row("VER1", "INFO", "new: %s" % nb); row("SIG1", "INFO", "new cert sha256: %s" % (nc or "apksigner not found"))
if nb.get("abis"): row("ABI7", "PASS" if all(a in nb["abis"] for a in REQ) else "FAIL", "manifest native-code: %s" % nb["abis"])
# The link extras (kp_link_host / kp_link_port / kp_link_code) are read only when the app is debuggable, so that
# one flag decides whether a build accepts a host from the command line: a shipped build must not carry it.
dbt = badging_text(sys.argv[1])
if not dbt:
    # NO-SIGNAL, NOT FAIL: a missing aapt2 is a fact about the machine this ran on, and a FAIL here is a verdict about a
    # product nobody measured. The same rule as every other row that cannot prove its setup.
    row("DBG2", "NO-SIGNAL", no_tool("aapt2") + "; the debug apk's debuggable flag is unread")
else:
    has = "application-debuggable" in dbt
    row("DBG2", "PASS" if has else "FAIL", "debug apk debug flag: %s (the two-emulator guest check needs it to point the guest at a host)" % ("present" if has else "absent"))
REL = sys.argv[3] if len(sys.argv) > 3 else ""
if not REL or not os.path.exists(REL):
    row("DBG1", "NO-CONTROL", "not applicable, no release apk supplied (%s): on a release build this row must run and prove application-debuggable absent" % (REL or "no path given"))
else:
    rbt = badging_text(REL)
    if not rbt:
        row("DBG1", "NO-SIGNAL", no_tool("aapt2") + "; the release apk's debuggable flag is unread")
    else:
        has = "application-debuggable" in rbt
        row("DBG1", "FAIL" if has else "PASS", "release apk debug flag: %s (a debuggable release would take a host address from the command line)" % ("present" if has else "absent"))
if len(sys.argv) > 2 and sys.argv[2]:
    ob = badge(sys.argv[2]); oc = cert(sys.argv[2])
    row("VER2", "INFO", "old: %s" % ob)
    if nb.get("code") and ob.get("code"):
        row("VER3", "PASS" if int(nb["code"]) >= int(ob["code"]) else "FAIL", "versionCode new %s vs old %s (an in-place upgrade needs new >= old; equal is accepted by pm only with -d or reinstall -r on the same code)" % (nb["code"], ob["code"]))
        row("VER4", "PASS" if int(nb["code"]) > int(ob["code"]) else "INFO", "versionCode strictly increases: %s -> %s (a same-code upgrade works with install -r but Play-style updates expect an increase)" % (ob["code"], nb["code"]))
    if nc and oc: row("SIG2", "PASS" if nc == oc else "FAIL", "signing cert continuity new=%s old=%s (a mismatch makes in-place upgrade impossible: INSTALL_FAILED_UPDATE_INCOMPATIBLE)" % (nc[:16], oc[:16]))
