#!/usr/bin/env python3
"""Measure what a saved file's bytes say about the charset, and say whether it is the charset the tab restored with.

WHY THIS IS A FILE OF ITS OWN. The hot-exit charset fix has one user-visible consequence: after a kill and a restart,
saving a tab must write the bytes in the charset that was persisted, not in UTF-8. A row cannot assert that from a toast
- `Toast` does not reach the accessibility dump reliably and it does not log - so it asserts it from the bytes, and the
bytes need a measurement that can itself be wrong. That is what this is: one predicate, with a self-test whose fixtures
include the failing case, so a green here means the row would have caught the bug.

The two shapes it knows:
  cp1252   the accented byte must still be ONE byte (0xE9 for e-acute). UTF-8 would have written two (0xC3 0xA9).
  utf16le  the file must still carry a UTF-16LE BOM and decode as UTF-16LE to text holding the marker.

Usage:
  hotenc_bytes.py --file PATH --marker TEXT --expect cp1252|utf16le [--json]
  hotenc_bytes.py --self-test
Exit 0 when the bytes are what was expected, 1 when they are not, 2 when the file could not be read at all (a
precondition, never a product verdict).
"""
import argparse
import json
import os
import sys
import tempfile

# The characters the fixtures and the row use. E_ACUTE is U+00E9: one byte in cp1252, two in UTF-8.
E_ACUTE = "\u00e9"


def measure(data, marker):
    text_cp1252 = None
    try:
        text_cp1252 = data.decode("cp1252")
    except UnicodeDecodeError:
        pass
    text_utf16 = None
    if data[:2] in (b"\xff\xfe", b"\xfe\xff"):
        try:
            text_utf16 = data.decode("utf-16")
        except UnicodeDecodeError:
            pass
    elif len(data) % 2 == 0 and data.count(b"\x00") >= max(2, len(data) // 4):
        # BOM-less UTF-16LE. Without this branch the marker is invisible (every ascii character is two bytes) and the
        # judge blamed the save for not carrying the edit when it had. Run 47721915003 produced exactly that file:
        # 74 bytes of UTF-16LE holding "ZMrenc16" and no BOM, and the reason line pointed at the write instead of the
        # BOM.
        try:
            text_utf16 = data.decode("utf-16-le")
        except UnicodeDecodeError:
            pass
    return {
        "bytes": len(data),
        "first2": data[:2].hex(),
        "marker_ascii": data.count(marker.encode("ascii")),
        "e9_single": data.count(b"\xe9"),
        "c3a9_pair": data.count(b"\xc3\xa9"),
        "bom_utf16le": data[:2] == b"\xff\xfe",
        "nul_bytes": data.count(b"\x00"),
        "decodes_cp1252": text_cp1252 is not None,
        "decodes_utf16": text_utf16 is not None,
        "marker_in_cp1252": bool(text_cp1252 and marker in text_cp1252),
        "marker_in_utf16": bool(text_utf16 and marker in text_utf16),
    }


def judge(m, expect, marker):
    """The verdict, and the one sentence that says what decided it."""
    if m["marker_ascii"] + m["marker_in_cp1252"] + m["marker_in_utf16"] == 0:
        return False, "the marker %r is not in the saved bytes at all, so the save did not carry the edit" % marker
    if expect == "cp1252":
        if m["c3a9_pair"]:
            return False, ("the saved bytes carry %d UTF-8 e-acute pair(s) (c3 a9) and %d single e9: the tab saved as "
                           "UTF-8, which is the defect this row exists for" % (m["c3a9_pair"], m["e9_single"]))
        if m["e9_single"] != 1:
            return False, "expected exactly one single-byte e9 in the saved file, found %d" % m["e9_single"]
        if not m["decodes_cp1252"]:
            return False, "the saved bytes do not decode as cp1252"
        return True, "one single-byte e9, no c3 a9 pair, marker %r present, decodes as cp1252" % marker
    if expect == "utf16le":
        if not m["bom_utf16le"]:
            if m["marker_in_utf16"]:
                return False, ("the saved bytes are UTF-16LE and carry the marker, but they start with %s instead of "
                               "ff fe: the file lost the BOM it was opened with, so anything that sniffs the BOM "
                               "(this app included) reads it as a single-byte charset" % m["first2"])
            return False, ("no UTF-16LE BOM in the saved bytes (first two bytes %s, %d nul bytes) and the marker is "
                           "not readable as UTF-16 either" % (m["first2"], m["nul_bytes"]))
        if not m["decodes_utf16"]:
            return False, "the saved bytes carry a UTF-16LE BOM but do not decode as UTF-16"
        if not m["marker_in_utf16"]:
            return False, "the marker %r is not in the UTF-16 text, so the save did not carry the edit" % marker
        return True, "UTF-16LE BOM present, decodes as UTF-16, marker %r present" % marker
    raise SystemExit("unknown --expect %r" % expect)


def check_file(path, marker, expect):
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError as e:
        return 2, {"error": "cannot read %s: %s" % (path, e)}
    m = measure(data, marker)
    ok, why = judge(m, expect, marker)
    m.update(verdict="PASS" if ok else "FAIL", reason=why, expect=expect, file=path)
    return (0 if ok else 1), m


def self_test():
    """Fixtures whose answers are known, including the two failing shapes the row must catch."""
    fails = []
    checks = [0]

    def _tmpfile(data):
        with tempfile.NamedTemporaryFile(delete=False) as f:
            f.write(data)
            return f.name

    def case(name, data, expect, marker, want_ok):
        code, m = (None, None)
        with tempfile.NamedTemporaryFile(delete=False) as f:
            f.write(data)
            path = f.name
        try:
            code, m = check_file(path, marker, expect)
        finally:
            os.unlink(path)
        checks[0] += 1
        got = code == 0
        if got != want_ok:
            fails.append("%s: expected %s, got %s (%s)" % (name, "PASS" if want_ok else "FAIL", m.get("verdict"), m.get("reason")))

    text = "caf%s ZM1 line\r\nsecond ZM1end\r\n" % E_ACUTE
    case("cp1252 good", text.encode("cp1252"), "cp1252", "ZM1", True)
    case("cp1252 written as utf-8 (the bug)", text.encode("utf-8"), "cp1252", "ZM1", False)
    case("cp1252 with no accent", b"plain ZM1\r\n", "cp1252", "ZM1", False)
    case("cp1252, marker missing", b"caf\xe9 nothing here\r\n", "cp1252", "ZM1", False)
    case("utf16le good", text.encode("utf-16"), "utf16le", "ZM1", True)
    case("utf16le saved as utf-8 (the bug)", text.encode("utf-8"), "utf16le", "ZM1", False)
    case("utf16le without bom", text.encode("utf-16-le"), "utf16le", "ZM1", False)
    # The reason matters as much as the verdict: the BOM-less file still HOLDS the marker, and a reason that says
    # "the marker is not in the saved bytes" sends the next reader to the save path instead of to the BOM.
    checks[0] += 1
    code, m = check_file(_tmpfile(text.encode("utf-16-le")), "ZM1", "utf16le")
    if "BOM" not in (m.get("reason") or ""):
        fails.append("utf16le without bom: the reason does not name the BOM (%r)" % m.get("reason"))
    checks[0] += 1
    code, m = check_file(_tmpfile(b"caf\xe9 nothing here\r\n"), "ZM1", "cp1252")
    if "marker" not in (m.get("reason") or ""):
        fails.append("cp1252, marker missing: the reason does not name the marker (%r)" % m.get("reason"))
    case("utf16le, marker missing", ("caf%s\r\n" % E_ACUTE).encode("utf-16"), "utf16le", "ZM1", False)

    # An unreadable file is a precondition, not a verdict: exit 2, never a green.
    checks[0] += 1
    code, _ = check_file("/nonexistent/hotenc", "ZM1", "cp1252")
    if code != 2:
        fails.append("a missing file returned %r, expected 2 (precondition)" % code)

    for f in fails:
        print("FAIL:", f)
    print("hotenc_bytes_selftest: %d checks, %d failed" % (checks[0], len(fails)))
    return 1 if fails else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--file")
    ap.add_argument("--marker")
    ap.add_argument("--expect", choices=["cp1252", "utf16le"])
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        sys.exit(self_test())
    if not (a.file and a.marker and a.expect):
        raise SystemExit("need --file, --marker and --expect, or --self-test")
    code, m = check_file(a.file, a.marker, a.expect)
    if a.json:
        print(json.dumps(m))
    elif code == 2:
        print("NO-SIGNAL: %s" % m["error"])
    else:
        print("%s %s: %s" % (m["verdict"], a.file, m["reason"]))
    sys.exit(code)


if __name__ == "__main__":
    main()
