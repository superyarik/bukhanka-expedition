"""Put the light pictures of the page into an export of the preset Web or Web Offline.

Godot writes art/splash.png and icon.png into the page as they are, and no server compresses a PNG: 1.7 MB that a player
waits for before the game itself. The ready pictures lie in tools/web/pictures: a build needs no other program for them
and has the same bytes each time. Run it after each export and before tools/desktop/offline.py; tests/web_shaders.gd
refuses a build without them. After a change of art/splash.png or icon.png make them anew:

    cwebp -m 6 -q 85 -sharp_yuv art/splash.png -o tools/web/pictures/splash.webp
    sips -Z 128 icon.png --out tools/web/pictures/icon.png
    shasum -a 256 art/splash.png icon.png > tools/web/pictures/made_from.sha256
"""
import argparse
from hashlib import sha256
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[2]
PICTURES = PROJECT / "tools/web/pictures"
SPLASH = 'src="index.png"'


def check_sources():
    for line in (PICTURES / "made_from.sha256").read_text(encoding="utf-8").splitlines():
        made_from, name = line.split(maxsplit=1)
        if sha256((PROJECT / name).read_bytes()).hexdigest() != made_from:
            raise ValueError(f"{name} has changed: make the pictures of the page anew, see the head of page_pictures.py.")


def put(folder):
    check_sources()
    page = folder / "index.html"
    html = page.read_text(encoding="utf-8")
    light = SPLASH.replace(".png", ".webp")
    if html.count(SPLASH) + html.count(light) != 1:
        raise ValueError(f"Unexpected Godot web template, expected one {SPLASH}")
    (folder / "index.webp").write_bytes((PICTURES / "splash.webp").read_bytes())
    (folder / "index.icon.png").write_bytes((PICTURES / "icon.png").read_bytes()) # the worker of the page keeps it by this name
    page.write_text(html.replace(SPLASH, light), encoding="utf-8")
    (folder / "index.png").unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("export_dir", type=Path)
    put(parser.parse_args().export_dir)
