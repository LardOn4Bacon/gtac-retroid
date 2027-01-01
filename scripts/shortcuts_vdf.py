#!/usr/bin/env python3
"""Read and write Steam's binary shortcuts.vdf.

The shortcut appid is crc32(exe + name) with the high bit set, which is the
formula Steam uses for non-Steam shortcuts. Strings and integers already in
the file are written back. The merge only appends shortcuts whose exe path
is not already present.

Steam's file is one binary object, so it ends with that object's 0x08. A
shortcut whose last field is the tags map therefore ends with four 0x08
bytes: tags, the shortcut, the shortcuts map, and the root. The reader does
not keep the root marker. Every write puts it back, including when the input
was already missing it. A run that adds nothing does not rewrite the file.
"""

import argparse
import json
import os
import struct
import sys
import zlib

TYPE_MAP = 0x00
TYPE_STRING = 0x01
TYPE_INT32 = 0x02
TYPE_END = 0x08


class VdfError(ValueError):
    pass


def shortcut_appid(exe, name):
    digest = zlib.crc32((exe + name).encode("utf-8")) & 0xFFFFFFFF
    return (digest | 0x80000000) & 0xFFFFFFFF


def _cstring(data, index):
    end = data.find(b"\x00", index)
    if end < 0:
        raise VdfError("unterminated string")
    return data[index:end].decode("utf-8"), end + 1


def parse_map(data, index):
    items = []
    while index < len(data):
        kind = data[index]
        index += 1
        if kind == TYPE_END:
            return items, index
        name, index = _cstring(data, index)
        if kind == TYPE_MAP:
            child, index = parse_map(data, index)
            items.append((name, ("map", child)))
        elif kind == TYPE_STRING:
            value, index = _cstring(data, index)
            items.append((name, ("str", value)))
        elif kind == TYPE_INT32:
            if index + 4 > len(data):
                raise VdfError("truncated int")
            value = struct.unpack_from("<I", data, index)[0]
            index += 4
            items.append((name, ("i32", value)))
        else:
            raise VdfError("unsupported binary VDF type %s" % kind)
    raise VdfError("map ended without an end marker")


def parse_file(data):
    """Parse a shortcuts.vdf blob.

    The root object's closing 0x08 is not stored. dump_path writes it back.
    """
    items = []
    index = 0
    while index < len(data):
        if data[index] == TYPE_END:
            index += 1
            continue
        kind = data[index]
        index += 1
        name, index = _cstring(data, index)
        if kind == TYPE_MAP:
            child, index = parse_map(data, index)
            items.append((name, ("map", child)))
        elif kind == TYPE_STRING:
            value, index = _cstring(data, index)
            items.append((name, ("str", value)))
        elif kind == TYPE_INT32:
            if index + 4 > len(data):
                raise VdfError("truncated int")
            value = struct.unpack_from("<I", data, index)[0]
            index += 4
            items.append((name, ("i32", value)))
        else:
            raise VdfError("unsupported binary VDF type %s" % kind)
    return items


def emit_map(items):
    out = bytearray()
    for name, (kind, value) in items:
        raw_name = name.encode("utf-8") + b"\x00"
        if kind == "map":
            out.append(TYPE_MAP)
            out += raw_name
            out += emit_map(value)
            out.append(TYPE_END)
        elif kind == "str":
            out.append(TYPE_STRING)
            out += raw_name
            out += value.encode("utf-8") + b"\x00"
        elif kind == "i32":
            out.append(TYPE_INT32)
            out += raw_name
            out += struct.pack("<I", value & 0xFFFFFFFF)
        else:
            raise VdfError("cannot write %s" % kind)
    return bytes(out)


def emit_file(items):
    """Serialize shortcuts.vdf, including the root 0x08 Steam requires."""
    return emit_map(items) + bytes([TYPE_END])


def load_path(path):
    with open(path, "rb") as handle:
        return parse_file(handle.read())


def dump_path(items, path):
    with open(path, "wb") as handle:
        handle.write(emit_file(items))


def normalize_exe(value):
    text = value.strip()
    if len(text) >= 2 and text[0] == '"' and text[-1] == '"':
        text = text[1:-1]
    return text


def _find_map(items, name):
    for key, (kind, value) in items:
        if key == name and kind == "map":
            return value
    return None


def _field(entry, name):
    for key, (kind, value) in entry:
        if key == name:
            return kind, value
    return None, None


def _next_index(entries):
    used = []
    for key, _node in entries:
        if key.isdigit():
            used.append(int(key))
    if not used:
        return 0
    return max(used) + 1


def _shortcut_node(exe, name, startdir, options):
    appid = shortcut_appid(exe, name)
    quoted_exe = '"%s"' % exe
    quoted_dir = '"%s"' % startdir if startdir else ""
    return appid, [
        ("appid", ("i32", appid)),
        ("AppName", ("str", name)),
        ("Exe", ("str", quoted_exe)),
        ("StartDir", ("str", quoted_dir)),
        ("icon", ("str", "")),
        ("ShortcutPath", ("str", "")),
        ("LaunchOptions", ("str", options or "")),
        ("IsHidden", ("i32", 0)),
        ("AllowDesktopConfig", ("i32", 1)),
        ("AllowOverlay", ("i32", 1)),
        ("OpenVR", ("i32", 0)),
        ("Devkit", ("i32", 0)),
        ("DevkitGameID", ("str", "0")),
        ("DevkitOverrideAppID", ("i32", 0)),
        ("LastPlayTime", ("i32", 0)),
        ("FlatpakAppID", ("str", "")),
        ("tags", ("map", [])),
    ]


def merge_shortcuts(items, additions):
    """Append shortcuts whose exe path is not already stored. Never deletes."""
    shortcuts = _find_map(items, "shortcuts")
    if shortcuts is None:
        shortcuts = []
        items = list(items) + [("shortcuts", ("map", shortcuts))]
    else:
        # _find_map returns the live list inside items.
        pass
    existing = set()
    for _key, (kind, entry) in shortcuts:
        if kind != "map":
            continue
        _field_kind, exe = _field(entry, "Exe")
        if isinstance(exe, str):
            existing.add(normalize_exe(exe))
    added = []
    skipped = []
    appids = {}
    index = _next_index(shortcuts)
    for addition in additions:
        exe = addition["exe"]
        name = addition["name"]
        appids[name] = shortcut_appid(exe, name)
        if normalize_exe(exe) in existing:
            skipped.append(name)
            continue
        _appid, node = _shortcut_node(
            exe, name, addition.get("startdir", ""), addition.get("options", "")
        )
        shortcuts.append((str(index), ("map", node)))
        existing.add(normalize_exe(exe))
        added.append(name)
        index += 1
    return items, {"added": added, "skipped": skipped, "appids": appids, "changed": bool(added)}


def main(argv):
    parser = argparse.ArgumentParser(description="merge Steam shortcuts.vdf entries")
    parser.add_argument("command", choices=("merge",))
    parser.add_argument("--vdf", required=True)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--input", help="JSON list of shortcuts; default stdin")
    args = parser.parse_args(argv)
    raw = sys.stdin.read() if not args.input else open(args.input, encoding="utf-8").read()
    additions = json.loads(raw)
    try:
        items = load_path(args.vdf) if os.path.isfile(args.vdf) else []
    except OSError as error:
        sys.stderr.write("%s\n" % error)
        return 1
    items, report = merge_shortcuts(items, additions)
    if report["changed"] and not args.dry_run:
        dump_path(items, args.vdf)
    sys.stdout.write(json.dumps(report) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
