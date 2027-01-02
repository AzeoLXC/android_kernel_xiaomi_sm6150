#!/usr/bin/env python3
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
    source_path = kernelsu_dir / "supercall" / "supercall.c"
    if not source_path.is_file():
        raise fail(
            f"{source_path} not found. KernelSU integration must run before "
            "this script, and the pinned KernelSU layout may have changed."
        )

    source = source_path.read_text(encoding="utf-8")
    if source.count(HANDLER_NEEDLE) > 1:
        raise fail(
            f"Found {source.count(HANDLER_NEEDLE)} SuSFS UID-filter handlers "
            f"in {source_path}, expected exactly one. The pinned KernelSU "
            "probably changed: check the extra handlers before extending "
            "this guard."
        )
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
    line_start = source.rfind("\n", 0, start) + 1
    previous_lines = [
        line.strip() for line in source[:line_start].split("\n") if line.strip()
    ]
    if previous_lines and previous_lines[-1] == guard_line:
        return "already guarded"

    brace = source.find("{", start)
    if brace < 0:
        raise fail("Could not find the opening brace of the SuSFS UID-filter handler.")
    between = source[start + len(HANDLER_NEEDLE) : brace]
    if between.strip():
        raise fail(
            "The SuSFS UID-filter handler is not followed directly by its "
            f"opening brace (found {between.strip()!r} in between) in "
            f"{source_path}. The pinned KernelSU probably changed the "
            "handler shape: check it before extending this guard, because "
            "guarding a later block would wrap unrelated code."
        )
    end = find_block_end(source, brace)

    source = (
        source[:line_start]
        + guard_line
        + "\n"
        + source[line_start:end]
        + "\n#endif"
        + source[end:]
    )
    source_path.write_text(source, encoding="utf-8")
    return "guarded"


def guard_parser_calls(kernelsu_dir: Path) -> tuple[int, int]:
    guard_line = f"#ifdef {GUARD}"
    newly_guarded = 0
    already_guarded = 0
    total_calls = 0

    for source_path in sorted(kernelsu_dir.rglob("*.c")):
        text = source_path.read_text(encoding="utf-8")
        total_calls += len(
            re.findall(r"susfs_parse_sus_path_app_strings\s*\(\s*\)\s*;", text)
        )
        lines = text.split("\n")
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
            source_path.write_text("\n".join(out), encoding="utf-8")

    if total_calls != newly_guarded + already_guarded:
        raise fail(
            f"Found {total_calls} susfs_parse_sus_path_app_strings() calls "
            f"but only {newly_guarded + already_guarded} in the standalone "
            "form this guard handles. The pinned KernelSU probably changed: "
            "check the other call shapes before extending this guard."
        )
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
