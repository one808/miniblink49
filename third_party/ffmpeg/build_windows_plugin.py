#!/usr/bin/env python3

import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[2]
FFMPEG_DIR = ROOT / "third_party" / "ffmpeg"
CONFIG_DIR = FFMPEG_DIR / "chromium" / "config" / "Chrome" / "win" / "x64"
OUTPUT_DIR = ROOT / "out" / "x64Release" / "plugins" / "ffmpeg"
OBJECT_DIR = ROOT / "out" / "tmp" / "x64ffmpeg" / "release"


def remove_json_comments(text):
    output = []
    in_string = False
    escaped = False
    index = 0
    while index < len(text):
        char = text[index]
        if in_string:
            output.append(char)
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            index += 1
            continue
        if char == '"':
            in_string = True
            output.append(char)
            index += 1
            continue
        if text.startswith("//", index):
            newline = text.find("\n", index)
            if newline == -1:
                break
            output.append("\n")
            index = newline + 1
            continue
        output.append(char)
        index += 1
    return re.sub(r",\s*([}\]])", r"\1", "".join(output))


def load_config():
    config = json.loads(remove_json_comments(
        (FFMPEG_DIR / "ffmpeg.json").read_text(encoding="utf-8")))
    source_root = str(ROOT).replace("\\", "/")

    def resolve(path):
        return Path(path.replace("${srcPath}", source_root))

    compile_config = next(item["compile"] for item in config
                          if "compile" in item)
    sources = {
        resolve(path)
        for path in compile_config.get("prebuildSrc", []) +
        compile_config["src"]
    }
    return compile_config, sorted(sources)


def find_tool(name):
    tool = shutil.which(name)
    if not tool:
        raise RuntimeError(
            "Required build tool '%s' was not found on PATH." % name)
    return tool


def compiler_flags(compile_config):
    flags = []
    for raw_flag in compile_config["cmd"]:
        flag = raw_flag.strip('"')
        if flag.startswith("-imsvc") or flag.startswith("-Wno-"):
            continue
        if flag.startswith("--target=") or flag == "-fms-extensions":
            continue
        if flag.startswith("-D"):
            flag = "/D" + flag[2:]
        elif flag.startswith("-I"):
            flag = "/I" + flag[2:]
        flags.append(flag)
    for include_dir in compile_config["include"]:
        path = Path(include_dir.replace("${srcPath}", str(ROOT)))
        flags.append("/I" + str(path))
    flags.extend([
        "/I" + str(CONFIG_DIR),
        "/I" + str(FFMPEG_DIR),
    ])
    return flags


def object_path(source):
    digest = hashlib.sha1(str(source).encode("utf-8")).hexdigest()[:10]
    return OBJECT_DIR / (source.stem + "_" + digest + ".obj")


def compile_source(source, compiler, flags, assembler):
    output = object_path(source)
    output.parent.mkdir(parents=True, exist_ok=True)
    if source.suffix.lower() == ".asm":
        if source.name.lower() == "x86inc.asm":
            return None
        command = [
            assembler,
            "-f", "win64",
            "-I" + str(CONFIG_DIR) + os.sep,
            "-I" + str(FFMPEG_DIR) + os.sep,
            "-p", str(CONFIG_DIR / "config.asm"),
            "-I" + str(source.parent) + os.sep,
            "-o", str(output),
        ]
        for flag in flags:
            if flag.startswith("/D"):
                command.extend(["-D", flag[2:]])
        command.append(str(source))
    else:
        command = [compiler, "/nologo", "/c", str(source),
                   "/Fo" + str(output)] + flags
    result = subprocess.run(command, cwd=ROOT, text=True,
                            stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT)
    if result.returncode:
        raise RuntimeError("Compile failed for %s:\n%s" %
                           (source.relative_to(ROOT), result.stdout))
    return output


def build():
    compile_config, sources = load_config()
    compiler = find_tool("cl.exe")
    linker = find_tool("link.exe")
    assembler = shutil.which("yasm.exe") or shutil.which("nasm.exe")
    if not assembler:
        raise RuntimeError("Required yasm.exe or nasm.exe was not found on PATH.")
    flags = compiler_flags(compile_config)

    OBJECT_DIR.mkdir(parents=True, exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(
            max_workers=min(os.cpu_count() or 2, 8)) as executor:
        objects = list(executor.map(
            lambda source: compile_source(
                source, compiler, flags, assembler), sources))
    objects = [str(path) for path in objects if path is not None]

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    dll_path = OUTPUT_DIR / "ffmpeg_x64.dll"
    link_command = [
        linker, "/nologo", "/DLL", "/MACHINE:X64",
        "/OUT:" + str(dll_path),
        "/IMPLIB:" + str(OUTPUT_DIR / "ffmpeg_x64.dll.lib"),
        "/DEF:" + str(FFMPEG_DIR / "ffmpeg_x64.def"),
        "/PDB:" + str(OUTPUT_DIR / "ffmpeg_x64.dll.pdb"),
        "/INCREMENTAL:NO",
        *objects,
        "kernel32.lib", "user32.lib", "gdi32.lib", "winspool.lib",
        "comdlg32.lib", "advapi32.lib", "shell32.lib", "ole32.lib",
        "oleaut32.lib", "uuid.lib", "odbc32.lib", "odbccp32.lib",
    ]
    subprocess.run(link_command, cwd=ROOT, check=True)
    print("Built %s" % dll_path)


if __name__ == "__main__":
    try:
        build()
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
