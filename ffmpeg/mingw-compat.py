#!/usr/bin/env python3
"""Apply the minimum source fixes needed to build the vendored FFmpeg 2.8.git
tree with mingw-w64 instead of MSVC.

Chromium's vendored tree carries two patches that assume MSVC:

  1. libavutil/mathematics.c defines an unguarded `_tzcnt_u64` shim implemented
     with MSVC's `__lzcnt64` intrinsic. GCC has no such identifier, and the shim
     is only referenced by the ICC/MSVC code paths in libavutil/x86/intmath.h.
  2. libavutil/log.c calls `_set_FMA3_enable(0)` under
     `#if defined(_WIN32) && defined(_M_X64)`. mingw-w64 also defines `_M_X64`,
     but the function only exists in the MSVC CRT.

Both are compile-time only and do not affect the ABI, so patching them at build
time keeps the tree in the repository untouched.

Usage: mingw-compat.py <path-to-third_party/ffmpeg>
"""

import pathlib
import sys

ZTZCNT = """unsigned __int64 _tzcnt_u64(unsigned __int64 value)
{
    return __lzcnt64(value);
}"""

ZTZCNT_GUARDED = """#if defined(_MSC_VER)
unsigned __int64 _tzcnt_u64(unsigned __int64 value)
{
    return __lzcnt64(value);
}
#endif"""

FMA3_OLD = "#if defined(_WIN32) && defined(_M_X64)"
FMA3_NEW = "#if defined(_WIN32) && defined(_M_X64) && defined(_MSC_VER)"


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2

    root = pathlib.Path(sys.argv[1])
    failures = []

    def patch(rel, old, new, label):
        path = root / rel
        text = path.read_text(encoding="utf-8", errors="surrogateescape")
        text = text.replace("\r\n", "\n")
        if new in text:
            print(f"  already patched: {label}")
            return
        if old not in text:
            failures.append(label)
            print(f"  PATTERN NOT FOUND: {label}")
            return
        path.write_text(text.replace(old, new, 1), encoding="utf-8", errors="surrogateescape")
        print(f"  patched: {label}")

    patch("libavutil/mathematics.c", ZTZCNT, ZTZCNT_GUARDED,
          "mathematics.c: guard the _tzcnt_u64 shim")
    patch("libavutil/log.c", FMA3_OLD, FMA3_NEW,
          "log.c: gate the FMA3 workaround on MSVC")

    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
