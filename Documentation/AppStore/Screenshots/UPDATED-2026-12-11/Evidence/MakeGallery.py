"""Build a local review gallery from the actual artwork recipe; never uploads anything."""

import html
import json
import sys
from pathlib import Path

root = Path(sys.argv[1])
records = json.loads((root / "LayoutRecipe.json").read_text())["images"]
groups = [
    ("iPhone-Medium-1206x2622", "iPhone — medium Dynamic Island — 1206 × 2622"),
    ("iPhone-Large-1320x2868", "iPhone — optional large composition — 1320 × 2868"),
    ("iPad-13-2064x2752", "iPad — 13-inch — 2064 × 2752"),
]
parts = ["""<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Red Computing — UPDATED App Store screenshots — 2026-12-11</title>
<style>body{font:17px/1.5 system-ui,sans-serif;background:#f9f7f3;color:#202222;margin:0}
main{max-width:1500px;margin:auto;padding:32px}h1{font-size:36px}h2{margin-top:48px}
a{color:#a61c12}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:22px}
figure{margin:0;padding:12px;background:white;border:1px solid #ddd;border-radius:16px}
img{width:100%;height:auto}figcaption{padding:12px 4px}.note{max-width:1050px}</style>
<main><h1>Red Computing — UPDATED screenshots</h1><p>December 11, 2026</p>
<p class="note">Fresh current-app captures in the same captioned style as the December 9 set.
Upload only individual <strong>UPDATED-*.png</strong> files from the matching Upload folder.
Preview sheets are for review only. Apple acceptance has not been claimed.</p>
<p><a href="README.txt">Upload instructions</a> · <a href="References.txt">Apple references</a>
· <a href="LayoutManifest.json">Format and image hashes</a></p>"""]
for folder, title in groups:
    images = [record for record in records if record["file"].split("/")[1] == folder]
    parts.append(f'<h2>{html.escape(title)} ({len(images)} images)</h2>')
    parts.append(f'<p><a href="Upload/{folder}/">Upload folder</a> · '
                 f'<a href="Preview/UPDATED-{folder}.png">Preview sheet — do not upload</a></p><div class="grid">')
    for record in images:
        file = html.escape(record["file"], quote=True)
        title = html.escape(record["title"])
        description = html.escape(record["description"])
        name = html.escape(Path(record["file"]).name)
        parts.append(f'<figure><a href="{file}"><img loading="lazy" src="{file}" alt="{title}"></a>'
                     f'<figcaption><strong>{title}</strong><br>{description}<br>'
                     f'<a download href="{file}">Download {name}</a></figcaption></figure>')
    parts.append("</div>")
parts.append("</main></html>")
(root / "index.html").write_text("\n".join(parts) + "\n")
print(root / "index.html")
