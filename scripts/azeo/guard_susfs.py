#!/usr/bin/env python3
"""Guard optional SuSFS UID-filter code in the pinned KernelSU tree.

The pinned KernelSU may include a SuSFS UID-filter command handler and parser
hooks that are newer than the SuSFS headers in this kernel tree. When the
kernel headers do not define CMD_SUSFS_SET_SUS_PATH_UID_FILTER, that code
cannot compile. This script wraps the handler and the parser calls in
#ifdef CMD_SUSFS_SET_SUS_PATH_UID_FILTER so they compile only when the
kernel side actually provides the command.

Properties:
  - Idempotent: running it twice changes nothing the second time.
  - Fail-hard: if the expected code shape is not found at all, it exits
    nonzero with a clear message instead of silently skipping. That usually
    means the pinned KernelSU changed and a human should look before the
    guard is adjusted or removed.

Usage:
  python3 scripts/azeo/guard_susfs.py [kernel-root]
"""

import re
import sys
from pathlib import Path

GUARD = "CMD_SUSFS_SET_SUS_PATH_UID_FILTER"
HANDLER_NEEDLE = "if (cmd == CMD_SUSFS_SET_SUS_PATH_UID_FILTER)"
PARSER_CALL = re.compile(
    r"^(?P<indent>[ \t]*)susfs_parse_sus_path_app_strings\(\s*\)\s*;[ \t]*$"
)


def fail(message: str) -> "SystemExit":
    return SystemExit(f"[azeo] ERROR: {message}")


def find_block_end(source: str, brace: int) -> int:
    """Return the index just past the closing brace matching source[brace]."""
    depth = 0
    state = "code"
    index = brace
    while index < len(source):
        char = source[index]
        nxt = source[index + 1] if index + 1 < len(source) else ""
        if state == "code":
            if char == "/" and nxt == "/":
                state = "line_comment"
                index += 2
                continue
            if char == "/" and nxt == "*":
                state = "block_comment"
                index += 2
                continue
            if char == '"':
                state = "string"
            elif char == "'":
                state = "char"
            elif char == "{":
                depth += 1
            elif char == "}":
                depth -= 1
                if depth == 0:
                    return index + 1
        elif state == "line_comment":
            if char == "\n":
                state = "code"
        elif state == "block_comment":
            if char == "*" and nxt == "/":
                state = "code"
                index += 2
                continue
        elif state in ("string", "char"):
            if char == "\\":
                index += 2
                continue
            if (state == "string" and char == '"') or (
                state == "char" and char == "'"
            ):
                state = "code"
        index += 1
    raise fail("Could not find the closing brace of the SuSFS UID-filter handler.")


def guard_handler(kernelsu_dir: Path) -> str:
    """Wrap the UID-filter command handler in supercall.c. Returns a status."""
    source_path = kernelsu_dir / "supercall" / "supercall.c"
    if not source_path.is_file():
        raise fail(
            f"{source_path} not found. KernelSU integration must run before "
            "this script, and the pinned KernelSU layout may have changed."
        )

    source = source_path.read_text()
    start = source.find(HANDLER_NEEDLE)
    if start < 0:
        raise fail(
            f"Could not find the expected SuSFS UID-filter handler "
            f"({HANDLER_NEEDLE!r}) in {source_path}. The pinned KernelSU "
            "probably changed: check whether the handler was renamed, "
            "removed, or already guarded upstream, then update or drop "
            "this guard deliberately."
        )

    guard_line = f"#ifdef {GUARD}"
    if guard_line in source[max(0, start - 160) : start]:
        return "already guarded"

    line_start = source.rfind("\n", 0, start) + 1
    brace = source.find("{", start)
    if brace < 0:
        raise fail("Could not find the opening brace of the SuSFS UID-filter handler.")
    end = find_block_end(source, brace)

    source = (
        source[:line_start]
        + guard_line
        + "\n"
        + source[line_start:end]
        + "\n#endif"
        + source[end:]
    )
    source_path.write_text(source)
    return "guarded"


def guard_parser_calls(kernelsu_dir: Path) -> tuple[int, int]:
    """Wrap susfs_parse_sus_path_app_strings() calls. Returns (new, existing)."""
    guard_line = f"#ifdef {GUARD}"
    newly_guarded = 0
    already_guarded = 0

    for source_path in sorted(kernelsu_dir.rglob("*.c")):
        lines = source_path.read_text().split("\n")
        out: list[str] = []
        changed = False
        for line in lines:
            match = PARSER_CALL.match(line)
            if match:
                previous = out[-1].strip() if out else ""
                if previous == guard_line:
                    already_guarded += 1
                    out.append(line)
                    continue
                indent = match.group("indent")
                out.append(f"{indent}{guard_line}")
                out.append(line)
                out.append(f"{indent}#endif")
                newly_guarded += 1
                changed = True
            else:
                out.append(line)
        if changed:
            source_path.write_text("\n".join(out))

    return newly_guarded, already_guarded


def main(argv: list[str]) -> int:
    root = Path(argv[1]).resolve() if len(argv) > 1 else Path.cwd()
    kernelsu_dir = root / "drivers" / "kernelsu"
    if not kernelsu_dir.is_dir():
        raise fail(
            f"{kernelsu_dir} not found. Run KernelSU integration first "
            "(scripts/azeo/build.sh does this before calling this script)."
        )

    status = guard_handler(kernelsu_dir)
    print(f"[azeo] SuSFS UID-filter handler: {status}")

    newly, existing = guard_parser_calls(kernelsu_dir)
    if newly == 0 and existing == 0:
        raise fail(
            "Could not find any susfs_parse_sus_path_app_strings() calls to "
            "guard under drivers/kernelsu. The pinned KernelSU probably "
            "changed: check whether the parser hooks were renamed or "
            "removed, then update or drop this guard deliberately."
        )
    print(
        f"[azeo] SuSFS parser calls: {newly} newly guarded, "
        f"{existing} already guarded"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
