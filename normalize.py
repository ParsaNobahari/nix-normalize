"""Canonical module headers and dotted static bindings, checked by Nix itself."""

import argparse
import ctypes
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from tree_sitter import Language, Parser

# Nixpkgs provides the grammar as a shared library, not a Python extension.
grammar = ctypes.CDLL(sys.argv.pop(1))
grammar.tree_sitter_nix.restype = ctypes.c_void_p
capsule = ctypes.pythonapi.PyCapsule_New
capsule.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_void_p]
capsule.restype = ctypes.py_object
parser = Parser(
    Language(capsule(grammar.tree_sitter_nix(), b"tree_sitter.Language", None))
)


def edits(node, prefix=b""):
    if node.type == "binding":
        key = node.child_by_field_name("attrpath")
        value = node.child_by_field_name("expression")
        # Repeating a dynamic key can create duplicate definitions at evaluation.
        if (
            key
            and value
            and value.type == "attrset_expression"
            and not node.has_error
            and all(part.type == "identifier" for part in key.named_children)
            and not any(c.type == "comment" for c in node.named_children)
        ):
            body = next(
                (c for c in value.named_children if c.type == "binding_set"), None
            )
            if body and all(
                c.type in ("binding", "comment") for c in body.named_children
            ):
                yield node.start_byte, value.named_children[0].start_byte, b""
                yield from edits(body, prefix + key.text + b".")
                yield value.named_children[-1].end_byte, node.end_byte, b""
                return
        if prefix:
            yield node.start_byte, node.start_byte, prefix
    for child in node.named_children:
        yield from edits(child, prefix if node.type == "binding_set" else b"")


def header(source):
    expr = parser.parse(source).root_node.child_by_field_name("expression")
    formals = expr and expr.child_by_field_name("formals")
    if not formals or formals.has_error:
        return source
    args = formals.named_children
    if not args or any(
        c.type != "ellipses" and (c.type != "formal" or c.named_child_count != 1)
        for c in args
    ):
        return source
    names = sorted(c.text for c in args if c.type == "formal")
    if args[-1].type == "ellipses":
        names.append(b"...")
    else:
        names[-1] += b","
    tail = source[formals.end_byte :]
    if tail.startswith(b":") and not tail[1:].lstrip().startswith((b"#", b"/*")):
        tail = b":\n\n" + tail[1:].lstrip()
    return (
        source[: formals.start_byte] + b"{\n  " + b",\n  ".join(names) + b"\n}" + tail
    )


def parse(source):
    return subprocess.check_output(
        ["nix-instantiate", "--store", "dummy://", "--parse", "-"], input=source
    )


def normalize(source):
    parts = []
    cursor = 0
    for start, end, text in edits(parser.parse(source).root_node):
        parts.extend((source[cursor:start], text))
        cursor = end
    parts.append(source[cursor:])
    result = header(
        subprocess.check_output(
            ["nixfmt", "--strict", "--verify", "-"], input=b"".join(parts)
        )
    )
    if source != result and parse(source) != parse(result):
        raise ValueError("Refusing to change the parsed Nix expression")
    return result


def process(files, check):
    if files == ["-"]:
        source = sys.stdin.buffer.read()
        result = normalize(source)
        if not check:
            sys.stdout.buffer.write(result)
        return check and source != result
    if not files or files == ["."]:
        paths = subprocess.check_output(
            ["git", "ls-files", "-zco", "--exclude-standard", "--", "*.nix"]
        )
        files = [p for p in os.fsdecode(paths).split("\0")[:-1] if Path(p).is_file()]
    changed = False
    for path in map(Path, files):
        if path.is_symlink():
            continue
        if not path.is_file() or not path.name.endswith(".nix"):
            raise ValueError(f"Expected a regular .nix file: {path}")
        source = path.read_bytes()
        try:
            result = normalize(source)
        except (subprocess.CalledProcessError, ValueError) as error:
            raise ValueError(f"{path}: {error}") from error
        if result == source:
            continue
        changed = True
        if check:
            print(path)
            continue
        with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
            replacement = Path(tmp) / path.name
            replacement.write_bytes(result)
            replacement.chmod(path.stat().st_mode)
            if path.read_bytes() != source:
                raise ValueError(f"{path} changed while formatting")
            replacement.replace(path)
    return check and changed


def main():
    cli = argparse.ArgumentParser(prog="nix-normalize", description=__doc__)
    cli.add_argument(
        "--check", action="store_true", help="report changes without writing"
    )
    cli.add_argument(
        "files",
        nargs="*",
        metavar="FILE",
        help="Nix files, or - for stdin (default: Git working tree below this directory)",
    )
    args = cli.parse_args()
    if "-" in args.files and len(args.files) != 1:
        cli.error("Use - by itself for stdin")
    try:
        sys.exit(process(args.files, args.check))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        cli.exit(2, f"{cli.prog}: {error}\n")


if __name__ == "__main__":
    main()
