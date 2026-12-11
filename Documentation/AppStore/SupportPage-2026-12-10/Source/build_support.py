"""Generate matching repository text and a static support website. No app changes."""
from pathlib import Path
from html import escape
from html.parser import HTMLParser
import hashlib
import json
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "Source" / "Content.json"
content = json.loads(SOURCE.read_text())
sections = content["sections"]
tokens = sorted(set(re.findall(r"\[[A-Z_]+\]", json.dumps(content))))
draft = bool(tokens)

md = ["# Red Computing Support", ""]
if draft:
    md += ["> **UNPUBLISHED DRAFT:** Replace the bracketed publisher, contact and privacy-policy fields before publishing or using this page in App Store Connect.", ""]
md += [content["intro"], "", "**Publisher:** " + content["publisher"], "",
       "**Support email:** " + content["email"], "", "## On this page", ""]
for section in sections:
    md.append(f'- [{section["title"]}](#{section["id"]})')
md += [""]
html_sections = []
expected = [content["intro"], content["publisher"], content["email"]]
for section in sections:
    md += ["## " + section["title"], ""]
    html = [f'<section id="{escape(section["id"])}"><h2>{escape(section["title"])}</h2>']
    for block in section["blocks"]:
        if "heading" in block:
            md += ["### " + block["heading"], ""]
            html.append("<h3>" + escape(block["heading"]) + "</h3>")
            expected.append(block["heading"])
        if "text" in block:
            md += [block["text"], ""]
            html.append("<p>" + escape(block["text"]) + "</p>")
            expected.append(block["text"])
        if "items" in block:
            md += ["- " + x for x in block["items"]] + [""]
            html.append("<ul>" + "".join("<li>" + escape(x) + "</li>" for x in block["items"]) + "</ul>")
            expected.extend(block["items"])
        if "template" in block:
            md += ["```text", block["template"], "```", ""]
            html.append("<pre>" + escape(block["template"]) + "</pre>")
            expected.append(block["template"])
        if "privacy" in block:
            policy = content["privacyURL"]
            if policy.startswith("https://"):
                md += [f'[Read the privacy policy]({policy})', ""]
                html.append(f'<p><a href="{escape(policy, quote=True)}">Read the privacy policy</a></p>')
            else:
                md += ["Privacy policy: " + policy, ""]
                html.append("<p>Privacy policy: " + escape(policy) + "</p>")
    html.append('<p class="back"><a href="#top">Back to top</a></p></section>')
    html_sections.append("\n".join(html))

(ROOT / "SUPPORT-COPY-PASTE.txt").write_text("\n".join(md))
email = content["email"]
email_html = escape(email)
if not draft:
    if not re.fullmatch(r"[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+", email):
        raise SystemExit("Invalid email format; actual delivery/monitoring still needs owner verification.")
    email_html = f'<a href="mailto:{escape(email, quote=True)}">{escape(email)}</a>'
nav = "".join(f'<a href="#{escape(s["id"])}">{escape(s["title"])}</a>' for s in sections)
banner = '<aside class="draft"><strong>Unpublished draft.</strong> Real publisher, contact and policy details are needed before publication.</aside>' if draft else ""
robots = '<meta name="robots" content="noindex,nofollow">' if draft else ""
page = f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
{robots}<meta name="description" content="Support for Red Computing: PC build planning, saved builds, sharing, comparison references and troubleshooting.">
<title>Red Computing Support</title><link rel="stylesheet" href="styles.css"></head>
<body><a class="skip" href="#main">Skip to support content</a><header id="top"><div class="wrap"><p class="brand">RED COMPUTING</p><h1>Support for your next build.</h1><p>{escape(content["intro"])}</p></div></header>
<main id="main" class="wrap">{banner}<section class="contact" aria-labelledby="contact-title"><h2 id="contact-title">Contact support</h2><p><strong>Publisher:</strong> {escape(content["publisher"])}</p><p><strong>Email:</strong> {email_html}</p><p>You can contact support by email without a GitHub account.</p></section>
<nav aria-label="Support topics">{nav}</nav>{''.join(html_sections)}</main>
<footer class="wrap"><p>Red Computing support · PC build planning and educational reference for iPhone and iPad.</p></footer></body></html>
'''
(ROOT / "GitHubPages" / "index.html").write_text(page)
(ROOT / "GitHubPages" / ".nojekyll").write_text("")

class Check(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = []
        self.links = []
        self.text = []
        self.forbidden = []
    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if "id" in attrs:
            self.ids.append(attrs["id"])
        if "href" in attrs:
            self.links.append(attrs["href"])
        if tag in {"script", "iframe", "form", "img"}:
            self.forbidden.append(tag)
    def handle_data(self, data):
        self.text.append(data)

check = Check()
check.feed(page)
assert len(check.ids) == len(set(check.ids))
for link in check.links:
    if link.startswith("#"):
        assert link[1:] in check.ids, link
    elif not link.startswith(("mailto:", "https://")):
        assert (ROOT / "GitHubPages" / link).is_file(), link
assert not check.forbidden
flat = " ".join(check.text)
assert all(x in flat for x in expected)
result = {"draftStructurePass": True, "publicationReady": not draft,
          "unresolvedFields": tokens, "duplicateIDs": 0, "brokenLocalLinks": 0,
          "scriptsFormsOrEmbeddedMedia": check.forbidden,
          "publicURLVerified": False, "supportMailboxVerified": False,
          "deploymentPerformed": False,
          "files": [{"path": str(f.relative_to(ROOT)), "bytes": f.stat().st_size,
                     "sha256": hashlib.sha256(f.read_bytes()).hexdigest()}
                    for f in sorted(ROOT.rglob("*")) if f.is_file() and f.name != "Validation.json"]}
(ROOT / "Validation.json").write_text(json.dumps(result, indent=2) + "\n")
if "--release" in sys.argv and draft:
    print("RELEASE BLOCKED: " + ", ".join(tokens))
    raise SystemExit(1)
print(json.dumps({k: v for k, v in result.items() if k != "files"}, indent=2))
