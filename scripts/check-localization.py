#!/usr/bin/env python3
import re
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parent.parent
SOURCES = PROJECT / "Sources" / "Toolbelt"
ENGLISH = PROJECT / "Resources" / "Localization" / "en.lproj" / "Localizable.strings"
VIEW_CALLS = (
    "Text|Toggle|Button|Label|Section|Picker|LabeledContent|Stepper|TextField|ProgressView|Link|InstructionRow"
)
STRING = r'"((?:[^"\\]|\\.)*)"'
CALL_PATTERNS = [
    re.compile(r"String\(localized:\s*" + STRING),
    re.compile(r"(?<![\w.])(?:" + VIEW_CALLS + r")\(\s*" + STRING),
    re.compile(r"\.(?:help|navigationTitle|confirmationDialog)\(\s*" + STRING),
    re.compile(r"\b(?:title|summary|prompt):\s*(?:Text\()?" + STRING),
    re.compile(r"InstructionRow\([^\n]*\btext:\s*" + STRING),
]
TERNARY = re.compile(r"(?:Text|\.help)\([^\"\n]*\?\s*" + STRING + r"\s*:\s*" + STRING)
FORMAT_SPECIFIER = re.compile(r"%(?:\d+\$)?(?:@|l*[du]|\.?\d*l?f)")
UNTRANSLATED = {"", "Toolbelt", "macscan", "·", "—", "dev"}


def without_interpolations(literal):
    result = []
    index = 0
    while index < len(literal):
        if literal.startswith("\\(", index):
            depth = 1
            index += 2
            while index < len(literal) and depth:
                depth += {"(": 1, ")": -1}.get(literal[index], 0)
                index += 1
            result.append("\0")
        else:
            result.append(literal[index])
            index += 1
    return "".join(result)


def flatten_interpolations(source):
    result = []
    index = 0
    inside_string = False
    while index < len(source):
        character = source[index]
        if inside_string and source.startswith("\\(", index):
            depth = 1
            index += 2
            while index < len(source) and depth:
                depth += {"(": 1, ")": -1}.get(source[index], 0)
                index += 1
            result.append("\\()")
            continue
        if inside_string and character == "\\":
            result.append(source[index:index + 2])
            index += 2
            continue
        if character == '"':
            inside_string = not inside_string
        result.append(character)
        index += 1
    return "".join(result)


def normalized_key(literal):
    text = without_interpolations(literal)
    return text.replace("\\t", "\t").replace('\\"', '"').replace("\\n", "\n")


def used_keys():
    keys = {}
    for path in sorted(SOURCES.glob("*.swift")):
        if path.name == "LandingScreenshots.swift":
            continue
        source = flatten_interpolations(path.read_text())
        for pattern in CALL_PATTERNS:
            for match in pattern.finditer(source):
                keys.setdefault(normalized_key(match.group(1)), path.name)
        for match in TERNARY.finditer(source):
            for group in match.groups():
                keys.setdefault(normalized_key(group), path.name)
    return {key: name for key, name in keys.items() if re.search(r"[A-Za-zÀ-ú]{2}", key.replace("\0", "")) and key not in UNTRANSLATED}


def translations():
    entries = re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";$', ENGLISH.read_text(), re.M)
    return {normalized_key(FORMAT_SPECIFIER.sub("\0", key).replace("%%", "%")): value for key, value in entries}


def main():
    used = used_keys()
    translated = translations()
    missing = sorted(key for key in used if key not in translated)
    unused = sorted(key for key in translated if key not in used)
    for key in missing:
        print(f"missing\t{used[key]}\t{key!r}".replace("\\x00", "{}"))
    if "--unused" in sys.argv:
        for key in unused:
            print(f"unused\t\t{key!r}".replace("\\x00", "{}"))
    print(f"{len(used)} keys in the code, {len(translated)} translated, {len(missing)} missing, {len(unused)} unused")
    sys.exit(1 if missing else 0)


if __name__ == "__main__":
    main()
