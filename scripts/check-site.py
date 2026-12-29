#!/usr/bin/env python3
import argparse
import base64
import hashlib
import re
import struct
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parent.parent
SITE = PROJECT / "site"
PAGES = {"pt": SITE / "index.html", "en": SITE / "en" / "index.html"}
NGINX = PROJECT / "infra" / "nginx.conf"
VERSION = (PROJECT / "VERSION").read_text().strip()
PIXELS_PER_POINT = 2
STAMPED = re.compile(r'((?:\.\./)?assets/(?:site\.(?:css|js)|shots/[\w/-]+\.webp))(?:\?v=\w+)?(?=")')
IMAGE = re.compile(r'<img [^>]*src="(?P<source>[^"?]+)[^"]*"[^>]*>')
INLINE_SCRIPT = re.compile(r"<script>(.*?)</script>", re.S)


def webp_size(path):
    data = path.read_bytes()[:40]
    kind = data[12:16]
    if kind == b"VP8X":
        return (int.from_bytes(data[24:27], "little") + 1, int.from_bytes(data[27:30], "little") + 1)
    if kind == b"VP8L":
        bits = int.from_bytes(data[21:25], "little")
        return ((bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1)
    width, height = struct.unpack("<HH", data[26:30])
    return (width & 0x3FFF, height & 0x3FFF)


def points(path):
    return tuple(round(side / PIXELS_PER_POINT) for side in webp_size(path))


def assets_stamp():
    digest = hashlib.sha256()
    for path in sorted((SITE / "assets").rglob("*")):
        if path.is_file():
            digest.update(str(path.relative_to(SITE)).encode())
            digest.update(path.read_bytes())
    return digest.hexdigest()[:8]


def with_size(tag, width, height, names=("width", "height")):
    for name, value in zip(names, (width, height)):
        tag = re.sub(rf'(?<![\w-]){name}="\d+"', f'{name}="{value}"', tag)
    return tag


def refreshed(language, path, stamp):
    text = path.read_text(encoding="utf-8")

    def sized_image(match):
        source = match.group("source")
        if "/shots/" not in source:
            return match.group(0)
        return with_size(match.group(0), *points((path.parent / source).resolve()))

    def sized_tab(match):
        shot = SITE / "assets" / "shots" / language / f"settings-{match.group(1)}.webp"
        return with_size(match.group(0), *points(shot), names=("data-width", "data-height"))

    text = IMAGE.sub(sized_image, text)
    text = re.sub(r'<button class="settings-tab"[^>]*data-page="(\w+)"[^>]*>', sized_tab, text)
    text = STAMPED.sub(rf"\1?v={stamp}", text)
    text = re.sub(r'data-shots-version="\w*"', f'data-shots-version="{stamp}"', text)
    text = re.sub(r'(site-footer__version">)v[\d.]+', rf"\1v{VERSION}", text)
    return re.sub(r'"softwareVersion":"[\d.]+"', f'"softwareVersion":"{VERSION}"', text)


def problems(language, path):
    text = path.read_text(encoding="utf-8")
    identifiers = set(re.findall(r'\bid="([^"]+)"', text))
    for anchor in re.findall(r'href="#([^"]+)"', text):
        if anchor not in identifiers:
            yield f"{path.name}: #{anchor} does not exist"
    for source in re.findall(r'(?:src|srcset|href)="((?:\.\./)?assets/[^"?]+)', text):
        if not (path.parent / source).resolve().is_file():
            yield f"{path.name}: {source} does not exist"
    if text.count("<section") != PAGES["en" if language == "pt" else "pt"].read_text(encoding="utf-8").count("<section"):
        yield "the two languages have a different number of sections"
    policy = NGINX.read_text()
    for script in INLINE_SCRIPT.findall(text):
        digest = base64.b64encode(hashlib.sha256(script.encode()).digest()).decode()
        if f"'sha256-{digest}'" not in policy:
            yield f"{path.name}: inline script 'sha256-{digest}' is not allowed by the policy in nginx.conf"


def main():
    parser = argparse.ArgumentParser(description="Checks that the landing matches its images, scripts and the app version.")
    parser.add_argument("--fix", action="store_true", help="rewrite image sizes, cache stamps and the version")
    arguments = parser.parse_args()
    stamp = assets_stamp()
    found = []
    for language, path in PAGES.items():
        updated = refreshed(language, path, stamp)
        if updated != path.read_text(encoding="utf-8"):
            if arguments.fix:
                path.write_text(updated, encoding="utf-8")
                print(f"updated {path.relative_to(PROJECT)}")
            else:
                found.append(f"{path.relative_to(PROJECT)}: sizes, stamps or version are out of date; run scripts/check-site.py --fix")
        found += problems(language, path)
    print("\n".join(found) or f"landing matches {VERSION}, stamp {stamp}")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
