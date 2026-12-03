#!/usr/bin/env python3
"""Dump the Mu engine's C ABI surface.

Scans src/script/*.crl for `pub` function declarations named __mu_* (the
symbols dlopen'd Mu scripts bind) plus the `pub struct` types they cross,
maps Coral types to C types, and emits:

  api/muengine_api.h    — C header with struct typedefs + prototypes
  api/muengine_api.json — same surface as structured JSON

Usage: python3 tools/dump_api.py   (run from the repo root)
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src" / "script"
OUT = ROOT / "api"

# Files that define the exported __mu_* surface, in dependency order.
API_FILES = [
    "mualloc.crl",   # allocator bridge, traps
    "mustr.crl",     # string runtime
    "mulog.crl",     # log runtime
    "mucont.crl",    # builtin containers
    "sceneapi.crl",  # scene + component access
    "physicsapi.crl",  # physics world / body / character access
    "moduleapi.crl",   # assets / input / actions / cvars access
    "renderapi.crl",   # debug draw + renderer state
    "events.crl",      # script event ring + dynsyms
    "fontapi.crl",     # font metrics / glyph queries
]

# Coral scalar -> C type. Everything pointer-sized crosses as uintptr_t.
C_TYPES = {
    "usize": "uintptr_t",
    "isize": "intptr_t",
    "u8": "uint8_t",
    "i8": "int8_t",
    "u16": "uint16_t",
    "i16": "int16_t",
    "u32": "uint32_t",
    "i32": "int32_t",
    "u64": "uint64_t",
    "i64": "int64_t",
    "f32": "float",
    "f64": "double",
    "bool": "int",
    "void": "void",
    "rawptr": "void*",
    "str": "MuStr",
}

STRUCT_RE = re.compile(r"pub\s+struct\s+(\w+)\s*\{([^}]*)\}", re.S)
FIELD_RE = re.compile(r"([A-Za-z_][\w:<>,\s\*]*?)\s+(\w+)\s*;")
FN_RE = re.compile(
    r"(?:#\[\[no_mangle\]\]\s*)?pub\s+([A-Za-z_][\w:<>,\s\*]*?)\s+"
    r"(__mu_\w+)\s*\(([^)]*)\)\s*\{?",
    re.S,
)


def strip_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return re.sub(r"//[^\n]*", "", text)


def parse_structs(text: str):
    """name -> [(ctype, fname), ...] preserving declaration order."""
    structs = {}
    for m in STRUCT_RE.finditer(text):
        name, body = m.group(1), m.group(2)
        fields = []
        for fm in FIELD_RE.finditer(body):
            ftype = " ".join(fm.group(1).split())
            fields.append((ftype, fm.group(2)))
        structs[name] = fields
    return structs


def c_type(coral_type: str, structs: dict) -> str:
    t = " ".join(coral_type.split()).rstrip("*").strip()
    ptr = coral_type.rstrip().endswith("*")
    if t in C_TYPES:
        base = C_TYPES[t]
    elif t in structs:
        base = t
    else:
        base = "uintptr_t"  # unknown aggregate: pointer-sized fallback
    return base + ("*" if ptr else "")


def parse_params(param_text: str, structs: dict):
    params = []
    for piece in param_text.split(","):
        piece = piece.strip()
        if not piece:
            continue
        # "const Foo* name" / "Foo* name" / "usize name" / "name" (K&R style)
        m = re.match(r"(.+?)\s+(\w+)$", piece)
        if m:
            params.append({"type": m.group(1).strip(), "name": m.group(2)})
        else:
            params.append({"type": piece, "name": "arg"})
    return params


def main():
    structs = {}
    functions = []
    for fname in API_FILES:
        path = SRC / fname
        if not path.exists():
            print(f"warning: missing {path}", file=sys.stderr)
            continue
        text = strip_comments(path.read_text())
        module = fname[:-4]
        structs.update(parse_structs(text))
        for m in FN_RE.finditer(text):
            ret, name, params_raw = m.group(1), m.group(2), m.group(3)
            params = parse_params(params_raw, structs)
            functions.append({
                "name": name,
                "module": module,
                "returns": " ".join(ret.split()),
                "params": params,
            })

    # JSON dump
    api = {
        "abi": "muengine",
        "version": 1,
        "structs": [
            {"name": n, "fields": [{"type": t, "name": f} for t, f in fs]}
            for n, fs in structs.items()
        ],
        "functions": [
            {
                "name": fn["name"],
                "module": fn["module"],
                "returns": fn["returns"],
                "params": fn["params"],
            }
            for fn in functions
        ],
    }

    OUT.mkdir(exist_ok=True)
    (OUT / "muengine_api.json").write_text(json.dumps(api, indent=2) + "\n")

    # C header
    module_docs = {
        "mualloc": "allocator bridge, traps",
        "mustr": "string runtime",
        "mulog": "log runtime",
        "mucont": "builtin containers",
        "sceneapi": "scene + component access",
        "physicsapi": "physics world / body / character access",
        "moduleapi": "assets / input / actions / cvars access",
        "renderapi": "debug draw + renderer state",
    }
    lines = [
        "/* Mu engine C ABI — generated by tools/dump_api.py; do not edit. */",
        "#ifndef MUENGINE_API_H",
        "#define MUENGINE_API_H",
        "",
        "#include <stddef.h>",
        "#include <stdint.h>",
        "",
        "#ifdef __cplusplus",
        'extern "C" {',
        "#endif",
        "",
    ]
    for sname, fields in structs.items():
        lines.append(f"typedef struct {sname}")
        lines.append("{")
        for ftype, fname_ in fields:
            lines.append(f"    {c_type(ftype, structs)} {fname_};")
        lines.append(f"}} {sname};")
        lines.append("")
    last_module = None
    for fn in functions:
        if fn["module"] != last_module:
            last_module = fn["module"]
            doc = module_docs.get(last_module, "")
            lines.append(f"/* ---- {last_module}: {doc} ---- */")
        ret = c_type(fn["returns"], structs)
        params = ", ".join(
            f"{c_type(p['type'], structs)} {p['name']}" for p in fn["params"]
        ) or "void"
        lines.append(f"{ret} {fn['name']}({params});")
    lines += ["", "#ifdef __cplusplus", "}", "#endif", "", "#endif /* MUENGINE_API_H */", ""]
    (OUT / "muengine_api.h").write_text("\n".join(lines))

    print(f"dumped {len(functions)} functions, {len(structs)} structs -> api/")


if __name__ == "__main__":
    main()
