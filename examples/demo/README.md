# miniblink49 demo

Minimal Win32 host that loads `miniblink_4975_*.dll` and renders a page. It uses
`mb.h`'s function-pointer mode, so no import library is needed.

## Build

Unpack a miniblink package (the artifact produced by
`.github/workflows/windows-build.yml`) somewhere, then:

```bat
set MB_SDK=D:\path\to\miniblink-4975-win
set MB_ARCH=x64
build.bat
```

`demo.exe` and the matching `miniblink_4975_*.dll` end up in this folder.

## Run

```bat
demo.exe                          :: loads demo.html from this folder
demo.exe https://www.bing.com     :: loads a URL instead
demo.exe /autoclose               :: closes itself after 8 seconds
```

## Two things worth knowing

**Do not define `ENABLE_MBVIP`.** With it defined, `mb.h` turns every entry point
into an `__declspec(dllexport)` prototype, which cannot be consumed from a
client. Without it, `mb.h` declares function pointers and `mbInit()` resolves
them with `GetProcAddress` after loading the DLL. Because the default DLL names
are `mb_x64.dll` / `miniblink_x64.dll`, call `mbSetMbDllPath()` first.

**Never call wke-level APIs from host or callback threads.** Functions such as
`mbGetContentWidth` / `mbGetContentHeight` are gated on miniblink's own internal
main thread, which is neither the host window thread nor the blink thread. A
cross-thread call pops a `禁止多线程调用此接口` dialog and then terminates the
process. Route such calls through `mbCallBlinkThreadSync` / `mbCallUiThreadSync`,
or avoid them.

## Video

HTML media playback needs an FFmpeg DLL next to the miniblink DLL: `ffmpeg.dll`
for x86 and `ffmpeg_x64.dll` for x64 (the DLL delay-loads it). Without it,
`<video>` elements fail to play. See `docs/` for the matching FFmpeg build.
