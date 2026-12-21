#!/usr/bin/env python3
"""Permit modern macOS SDK stdio headers in old vendored zlib. Classic Mac is not Darwin."""
from pathlib import Path
import subprocess
xcode=subprocess.check_output(["xcodebuild","-version"],text=True).splitlines()[0]
if int(xcode.split()[1].split(".")[0]) < 26:
    print("Xcode < 26: no classic-Mac stdio compatibility adjustment needed.")
    raise SystemExit(0)
old=b"#if defined(MACOS) || defined(TARGET_OS_MAC)"
new=b"#if !defined(__MACH__) && (defined(MACOS) || defined(TARGET_OS_MAC))"
# This zlib guard assumes classic Mac OS has no fdopen. Darwin supplies the actual
# routine in stdio.h; replacing its declaration with a NULL macro is invalid.
for path in Path(".haxelib").rglob("zutil.h"):
    data=path.read_bytes()
    if old in data and b"define fdopen(fd,mode) NULL" in data:
        path.write_bytes(data.replace(old,new))
        print("Narrowed the classic Mac guard in",path)
