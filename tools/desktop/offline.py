"""Pack a single-threaded Godot 4.8 Web Offline export into a local HTML file."""
import argparse
from base64 import b64decode, b64encode
import gzip
from hashlib import sha256
import json
from pathlib import Path
import re


def replace_once(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"Unexpected Godot web template, expected one {old!r}")
    return text.replace(old, new)


def check_shaders(html, src):
    """The page needs the list of the shaders of this very export, or the game stops for seconds at each first sight."""
    found = re.search(r'id="shader-list">([^<]*)<', html)
    if not found:
        raise ValueError("The page has no list of shaders. Run first: node tools/web/shader_list.cjs " + str(src))
    made = json.loads(gzip.decompress(b64decode(found[1]))).get("made", {})
    for part in ("pck", "wasm"):
        if sha256((src / f"index.{part}").read_bytes()).hexdigest() != made.get(part):
            raise ValueError(f"The list of shaders was made with another index.{part}. Run again: node tools/web/shader_list.cjs " + str(src))


def pack(src, dest):
    html = (src / "index.html").read_text(encoding="utf-8")
    check_shaders(html, src)
    js = (src / "index.js").read_text(encoding="utf-8")
    if '"serviceWorker":' in html or 'GODOT_THREADS_ENABLED = false;' not in html:
        raise ValueError("Use the Web Offline preset with PWA and threads disabled.")
    if '"index.png"' in html:
        raise ValueError("The page has the heavy pictures of the export. Run first: python3 tools/web/page_pictures.py " + str(src))
    for suffix in ("webp", "icon.png", "apple-touch-icon.png"):
        name = "index." + suffix
        image = b64encode((src / name).read_bytes()).decode("ascii")
        html = replace_once(html, f'"{name}"', f'"data:image/{suffix.split(".")[-1]};base64,{image}"')

    # Only redirect Godot's asset loader. Leave the browser's fetch API intact.
    js = replace_once(js, "return fetch(file).then(", "return bundledAsset(file).then(")
    # Local files have no service worker registration, even when the API exists.
    callback = "function _godot_js_pwa_cb(p_update_cb){"
    js = replace_once(js, callback, callback + 'if(location.protocol==="file:")return;')
    for suffix in ("audio.worklet.js", "audio.position.worklet.js"):
        data = b64encode((src / ("index." + suffix)).read_bytes()).decode("ascii")
        url = f'"data:text/javascript;base64,{data}"'
        js = replace_once(js, 'return `${loadPath}.' + suffix + '`;', f"return {url};")
    if "</script" in js.lower():
        raise ValueError("Cannot inline this generated engine script.")

    assets = []
    for name in ("index.wasm", "index.pck"):
        compressed = gzip.compress((src / name).read_bytes(), compresslevel=6, mtime=0)
        data = b64encode(compressed).decode("ascii")
        assets.append(f'<script type="application/octet-stream" id="{name}">{data}</script>')

    loader = """
async function bundledAsset(name) {
    const tag = document.getElementById(name);
    if (!tag) throw new Error("Missing game file " + name);
    if (!window.DecompressionStream) throw new Error("Обновите браузер для запуска игры.");
    const raw = atob(tag.textContent);
    tag.remove();
    const bytes = new Uint8Array(raw.length);
    for (let i = 0; i < bytes.length; i++) bytes[i] = raw.charCodeAt(i);
    const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip"));
    const type = name.endsWith(".wasm") ? "application/wasm" : "application/octet-stream";
    return new Response(stream, {headers: {"Content-Type": type}});
}
"""
    content = "\n".join(assets) + "\n<script>" + loader + js + "\n</script>"
    html = replace_once(html, '<script src="index.js"></script>', content)
    dest.write_text(html.replace('<html lang="en">', '<html lang="ru">'), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("export_dir", type=Path)
    parser.add_argument("html", type=Path)
    args = parser.parse_args()
    pack(args.export_dir, args.html)
