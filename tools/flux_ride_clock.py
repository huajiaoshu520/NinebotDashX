"""Replace recognized wall-clock labels with the Flux ride-duration binding."""

from __future__ import annotations

import re


WALL_CLOCK = re.compile(
    r"\b(?:DateFormatter|Calendar|ISO8601DateFormatter)\b|\bDate\s*\(|\.timestamp\s*\.formatted\s*\("
)
FUNCTION = re.compile(r"\bfunc\s+\w+\s*\(([^{}()]*)\)\s*(?:->\s*\w+\s*)?\{")
LOCAL_VALUE = re.compile(r"\blet\s+(\w+)\s*(?::\s*String\s*)?=\s*$")
SWIFT_TEXT_PATTERN = r'//[^\n]*|/\*|(?P<hash>\#*)(?P<quote>"""|")'
SWIFT_TEXT = re.compile(SWIFT_TEXT_PATTERN)
INTERPOLATION = re.compile(SWIFT_TEXT_PATTERN + r"|[()]")
BLOCK_COMMENT = re.compile(r"/\*|\*/")
BRACES = re.compile(r"[{}]")
FORMATTER = re.compile(
    r'(?m)^[ \t]*let\s+(?P<name>\w+)\s*=\s*DateFormatter\(\)\s*\n'
    r'[ \t]*(?P=name)\.dateFormat\s*=\s*(?P<format>"[^"\n]*")[ \t]*(?:\n|$)'
)
TIME_FORMATS = {"H:mm", "HH:mm", "H:mm:ss", "HH:mm:ss", "h:mm a", "hh:mm a"}


class UnsupportedWallClock(ValueError):
    """A theme's wall-clock result cannot be safely identified as display text."""


def comment_end(source: str, position: int) -> int:
    depth = 1
    for boundary in BLOCK_COMMENT.finditer(source, position):
        depth += 1 if boundary[0] == "/*" else -1
        if depth == 0:
            return boundary.end()
    return len(source)


def interpolation_end(source: str, position: int) -> int:
    start = position
    depth = 1
    while match := INTERPOLATION.search(source, position):
        position = match.end()
        if match[0] in ("(", ")"):
            depth += 1 if match[0] == "(" else -1
            if depth == 0:
                if WALL_CLOCK.search(source, start, position):
                    raise UnsupportedWallClock("wall clock inside string interpolation")
                return position
        elif match[0] == "/*":
            position = comment_end(source, position)
        elif match["quote"]:
            position = string_end(source, match) + len(match["hash"] + match["quote"])
    raise UnsupportedWallClock("unclosed string interpolation")


def string_end(source: str, match: re.Match) -> int:
    terminator = match["quote"] + match["hash"]
    escape = "\\" + match["hash"]
    position = match.end()
    delimiter = re.compile(f"{re.escape(terminator)}|{re.escape(escape)}[\\s\\S]")
    while boundary := delimiter.search(source, position):
        if boundary[0] == terminator:
            return boundary.start()
        position = boundary.end()
        if boundary[0] == escape + "(":
            position = interpolation_end(source, position)
    raise UnsupportedWallClock("unclosed string literal")


def masked_code(source: str) -> str:
    """Mask comments and literal text without shifting source offsets."""
    masked = list(source)
    position = 0
    while match := SWIFT_TEXT.search(source, position):
        start = match.start()
        position = match.end()
        end = position
        if match[0] == "/*":
            end = position = comment_end(source, position)
        elif match["quote"]:
            # Keep the quotes as sentinels for the formatter dateFormat assignment.
            start = position
            end = string_end(source, match)
            position = end + len(match["quote"] + match["hash"])
        masked[start:end] = ["\n" if c == "\n" else " " for c in source[start:end]]
    return "".join(masked)


def closing_brace(code: str, start: int) -> int:
    depth = 1
    for brace in BRACES.finditer(code, start):
        depth += 1 if brace[0] == "{" else -1
        if depth == 0:
            return brace.start()
    return len(code)


def text_argument_at(body: str, start: int, end: int, text_argument: re.Pattern) -> bool:
    return text_argument.search(body[:start]) is not None and body[end:].lstrip().startswith(",")


def is_display_value(body: str, start: int, end: int, text_argument: re.Pattern) -> bool:
    if text_argument_at(body, start, end, text_argument):
        return True
    binding = LOCAL_VALUE.search(body[:start])
    if not binding or not re.match(r"[ \t]*(?:\n|;|$)", body[end:]):
        return False
    uses = list(re.finditer(rf"\b{binding[1]}\b", body))
    return len(uses) > 1 and all(
        text_argument_at(body, use.start(), use.end(), text_argument)
        for use in uses
        if use.start() != binding.start(1)
    )


def display_replacements(body: str, original: str, canvas: str, argument: str) -> list[tuple[int, int, str]]:
    replacement = f"snapshotClockText({argument})"
    text_argument = re.compile(
        rf"(?<![.\w]){canvas}\s*\.\s*(?:drawText|drawGradientText)\s*\(\s*text\s*:\s*$"
    )
    time_source = rf"(?:Date\s*\(\s*\)|{re.escape(argument)}\s*\.\s*timestamp)"
    date_api = (
        r"(?:date\s*:\s*\.omitted\s*,\s*time\s*:\s*\.(?:shortened|standard)"
        r"|\.dateTime\s*\.\s*hour\(\)\s*\.\s*minute\(\)(?:\s*\.\s*second\(\))?)"
    )
    direct = re.compile(rf"{time_source}\s*\.\s*formatted\s*\(\s*{date_api}\s*\)")
    edits = [
        (match.start(), match.end(), replacement)
        for match in direct.finditer(body)
        if is_display_value(body, match.start(), match.end(), text_argument)
    ]

    for formatter in FORMATTER.finditer(body):
        name = formatter["name"]
        fmt = original[formatter.start("format") + 1:formatter.end("format") - 1]
        if fmt not in TIME_FORMATS:
            continue
        read = re.compile(rf"\b{name}\s*\.\s*string\s*\(\s*from\s*:\s*{time_source}\s*\)")
        reads = [match for match in read.finditer(body, formatter.end()) if
                 is_display_value(body, match.start(), match.end(), text_argument)]
        known_positions = {formatter.start("name"), body.index(name, formatter.end("name"), formatter.end())}
        known_positions.update(match.start() for match in reads)
        if reads and all(use.start() in known_positions for use in re.finditer(rf"\b{name}\b", body)):
            edits.append((formatter.start(), formatter.end(), ""))
            edits.extend((match.start(), match.end(), replacement) for match in reads)
    return edits


def transform_ride_clock(source: str) -> str:
    if not WALL_CLOCK.search(source):
        return source
    code = masked_code(source)
    edits: list[tuple[int, int, str]] = []
    end = 0
    for function in FUNCTION.finditer(code):
        if function.start() < end:
            continue
        start = function.end()
        end = closing_brace(code, start)
        if not WALL_CLOCK.search(code, start, end):
            continue
        signature = function[1]
        canvas = re.search(r"\b(\w+)\s*:\s*DashCanvas\b", signature)
        snapshot = re.search(r"\b(\w+)\s*:\s*TelemetrySnapshot\b", signature)
        context = re.search(r"\b(\w+)\s*:\s*DashThemeContext\b", signature)
        if not canvas or not (snapshot or context):
            continue
        name = (snapshot or context)[1]
        body = code[start:end]
        names = rf"(?:{name}|{canvas[1]})"
        if re.search(rf"\b(?:let|var|for)\s+{names}\b|\b{names}\s+in\b|\bfunc\b", body):
            continue
        telemetry = name if snapshot else name + ".s"
        edits.extend(
            (start + left, start + right, replacement)
            for left, right, replacement in display_replacements(body, source[start:end], canvas[1], telemetry)
        )
    for start, end, replacement in sorted(edits, reverse=True):
        source = source[:start] + replacement + source[end:]
        code = code[:start] + replacement + code[end:]
    if match := WALL_CLOCK.search(code):
        raise UnsupportedWallClock(f"unrecognized clock at line {code.count(chr(10), 0, match.start()) + 1}")
    return source
