#!/usr/bin/env bash
# Build the FFmpeg DLL that miniblink delay-loads for HTML5 media.
#
# miniblink links against 3rdlib/ffmpeg.dll.lib (x86) and
# 3rdlib/ffmpeg_x64.dll.lib (x64), both generated from an FFmpeg 2.8.git build.
# The vendored tree in third_party/ffmpeg carries the matching headers
# (libavcodec 57.22.100 / libavformat 57.21.100 / libavutil 55.13.100), so
# building that same tree keeps struct layouts ABI-compatible.
#
# FFmpeg's own shared build emits one DLL per library. miniblink wants a single
# DLL, so this script links the static libraries into one image and pins the
# export surface to the whitelist in ffmpeg/ffmpeg.def.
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

rc() { echo "== $* =="; }

mkdir -p "$BUILD" "$OUT"

# Checkout may not preserve the exec bit.
chmod +x "$SRC/configure" 2>/dev/null || true
find "$SRC" -maxdepth 2 -name '*.sh' -exec chmod +x {} + 2>/dev/null || true

cd "$SRC"
make distclean >/dev/null 2>&1 || true

rc "applying mingw compatibility patches"
python3 "$ROOT/ffmpeg/mingw-compat.py" "$SRC"

rc "configuring ffmpeg for $FF_ARCH ($TRIPLE)"
bash ./configure \
    --cross-prefix="${TRIPLE}-" \
    --target-os=mingw32 \
    --arch="$FF_ARCH" \
    --disable-shared --enable-static \
    --disable-programs --disable-doc --disable-debug \
    --disable-avdevice --disable-avfilter --disable-postproc --disable-avresample \
    --disable-everything \
    --enable-decoder=h264,h263,hevc,av1,aac,aac_latm,mp3,mp2,mpeg4,vp8,vp9,vorbis,opus,flac,pcm_s16le,pcm_s16be,pcm_u8,pcm_f32le,pcm_s24le,gsm,adpcm_ima_qt,alac,silk \
    --enable-demuxer=mov,matroska,webm,flv,mp3,wav,ogg,oga,ogv,avi,mpegts,aac,flac,m4v,aiff,asf \
    --enable-parser=h264,h263,aac,mpegaudio,vorbis,opus,vp8,vp9,av1,mpegvideo,hevc,gsm \
    --enable-bsf=h264_mp4toannexb,aac_adtstoasc,h264_metadata,hevc_mp4toannexb,vp9_superframe,dump_extradata \
    --enable-protocol=file,pipe,crypto,data \
    > "$BUILD/configure.log" 2>&1 || { tail -40 "$BUILD/configure.log"; exit 1; }
# Build the FFmpeg DLL that miniblink delay-loads for HTML5 media.
#
# miniblink links against 3rdlib/ffmpeg.dll.lib (x86) and
# 3rdlib/ffmpeg_x64.dll.lib (x64), both generated from an FFmpeg 2.8.git build.
# The vendored tree in third_party/ffmpeg carries the matching headers
# (libavcodec 57.22.100 / libavformat 57.21.100 / libavutil 55.13.100), so
# building that same tree keeps struct layouts ABI-compatible.
#
# FFmpeg's own shared build emits one DLL per library. miniblink wants a single
# DLL, so this script links the static libraries into one image and pins the
# export surface to the whitelist in ffmpeg/ffmpeg.def.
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

rc() { echo "== $* =="; }

mkdir -p "$BUILD" "$OUT"

# Checkout may not preserve the exec bit.
chmod +x "$SRC/configure" 2>/dev/null || true
find "$SRC" -maxdepth 2 -name '*.sh' -exec chmod +x {} + 2>/dev/null || true

cd "$SRC"
make distclean >/dev/null 2>&1 || true

rc "applying mingw compatibility patches"
python3 "$ROOT/ffmpeg/mingw-compat.py" "$SRC"

rc "configuring ffmpeg for $FF_ARCH ($TRIPLE)"
bash ./configure \
    --cross-prefix="${TRIPLE}-" \
    --target-os=mingw32 \
    --arch="$FF_ARCH" \
    --disable-shared --enable-static \
    --disable-programs --disable-doc --disable-debug \
    --disable-avdevice --disable-avfilter --disable-postproc --disable-avresample \
    --disable-everything \
    --enable-decoder=h264,h263,h263_v4l2m4,hevc,av1,aac,aac_latm,mp3,mp2,mpeg4,vp8,vp9,vorbis,opus,flac,pcm_s16le,pcm_s16be,pcm_u8,pcm_f32le,pcm_s24le,pcm_f64le,gsm,adpcm_ima_qt,alac,silk \
    --enable-demuxer=mov,matroska,webm,flv,mp3,wav,ogg,oga,ogv,avi,mpegts,aac,flac,m4v,aiff,asf,wmv \
    --enable-parser=h264,h263,aac,mpegaudio,vorbis,opus,vp8,vp9,av1,mp3,mpegvideo,hevc,gsm \
    --enable-bsf=h264_mp4toannexb,aac_adtstoasc,h264_metadata,hevc_mp4toannexb,vp9_superframe,dump_extradata,noise \
    --enable-protocol=file,pipe,crypto,data \ 
    > "$BUILD/configure.log" 2>&1 || { tail -40 "$BUILD/configure.log"; exit 1; }

rc "building static libraries"
make -j"$(nproc)" > "$BUILD/make.log" 2>&1 || { tail -60 "$BUILD/make.log"; exit 1; }

rc "linking single DLL"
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

rc "verifying exports"
"${TRIPLE}-objdump" -p "$OUT/$DLL_NAME" > "$BUILD/objdump.txt"
MISSING=0
while read -r name; do
    case "$name" in ''|LIBRARY*|EXPORTS*|';'*) continue ;; esac
    name="${name%%;*}"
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
rc "done: $OUT/$DLL_NAME"
