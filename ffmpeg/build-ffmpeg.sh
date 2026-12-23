#!/usr/bin/env bash
# Build the FFmpeg DLL that miniblink delay-loads for HTML5 media.
#
# Usage: bash build-ffmpeg.sh <x64|x86> <output-dir>

set -euo pipefail

ARCH="${1:?usage: build-ffmpeg.sh <x64|x86> <output-dir>}"
OUT="${2:?usage: build-ffmpeg.sh <x64|x86> <output-dir>}"

case "$ARCH" in
    x64) FF_ARCH=x86_64; TRIPLE=x86_64-w64-mingw32; DLL_NAME=ffmpeg_x64.dll ;;
    x86) FF_ARCH=x86;    TRIPLE=i686-w64-mingw32;   DLL_NAME=ffmpeg.dll     ;;
    *) echo "unknown arch: $ARCH" >&2; exit 1 ;;
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/third_party/ffmpeg"
DEF="$ROOT/ffmpeg/ffmpeg.def"
BUILD="$ROOT/ffmpeg/build-$ARCH"

mkdir -p "$BUILD" "$OUT"

chmod +x "$SRC/configure" 2>/dev/null || true
find "$SRC" -maxdepth 2 -name '*.sh' -exec chmod +x {} + 2>/dev/null || true

cd "$SRC"
make distclean >/dev/null 2>&1 || true

echo "== applying mingw compatibility patches =="
python3 "$ROOT/ffmpeg/mingw-compat.py" "$SRC"

echo "== configuring ffmpeg for $FF_ARCH ($TRIPLE) =="
# Keep the default (full) set of decoders / demuxers / parsers so the container
# paths Chromium's media pipeline expects are all present and their internal
# dependencies intact. Trimming with --disable-everything breaks matroska and
# other multi-track containers at runtime. Only strip encoders / hwaccels, which
# a media *playback* DLL does not need.
# The extra-cflags keep the AVPacket/AVPacketList layout of this DLL in sync
# with what the miniblink media pipeline assumes at compile time (orig_chrome/media/
# ffmpeg/ffmpeg_common.h forces FF_API_CONVERGENCE_DURATION to 0). Without this,
# FFmpegDemuxer::OnFindStreamInfoDone walks the internal packet_buffer list with
# wrong offsets and crashes on files that buffer packets during probing.
bash ./configure \
    --cross-prefix="${TRIPLE}-" \
    --target-os=mingw32 \
    --arch="$FF_ARCH" \
    --disable-shared --enable-static \
    --disable-programs --disable-doc --disable-debug \
    --disable-avdevice --disable-avfilter --disable-postproc --disable-avresample \
    --disable-encoders --disable-hwaccels \
    --extra-cflags="-DFF_API_CONVERGENCE_DURATION=0" \
    > "$BUILD/configure.log" 2>&1 || { tail -40 "$BUILD/configure.log"; exit 1; }

echo "== building static libraries =="
make -j"$(nproc)" > "$BUILD/make.log" 2>&1 || { tail -60 "$BUILD/make.log"; exit 1; }

echo "== linking single DLL =="
"${TRIPLE}-gcc" -shared -o "$OUT/$DLL_NAME" \
    -Wl,--whole-archive \
        "$SRC/libavformat/libavformat.a" \
        "$SRC/libavcodec/libavcodec.a" \
        "$SRC/libswresample/libswresample.a" \
        "$SRC/libswscale/libswscale.a" \
        "$SRC/libavutil/libavutil.a" \
    -Wl,--no-whole-archive \
    "$DEF" \
    -Wl,--out-implib,"$OUT/${DLL_NAME%.dll}.dll.lib" \
    -static-libgcc -lws2_32 -lsecur32 -lbcrypt -luser32 -lkernel32 -lole32 \
    > "$BUILD/link.log" 2>&1 || { tail -40 "$BUILD/link.log"; exit 1; }

echo "== verifying exports =="
"${TRIPLE}-objdump" -p "$OUT/$DLL_NAME" > "$BUILD/objdump.txt"
MISSING=0
while read -r name; do
    case "$name" in ''|LIBRARY*|EXPORTS*|';'*) continue ;; esac
    name="$(echo "$name" | tr -d '[:space:]')"
    [ -z "$name" ] && continue
    if ! grep -qE "\[[[:space:]]*[0-9]+\][[:space:]]+${name}\$" "$BUILD/objdump.txt"; then
        echo "  MISSING: $name"
        MISSING=$((MISSING + 1))
    fi
done < <(sed 's/;.*//' "$DEF")

if [ "$MISSING" -ne 0 ]; then
    echo "== $MISSING required symbol(s) missing from $DLL_NAME ==" >&2
    grep -A5 'Ordinal/Name Pointer' "$BUILD/objdump.txt" | head -10 >&2
    exit 1
fi

ls -l "$OUT/$DLL_NAME"
echo "== done: $OUT/$DLL_NAME =="
