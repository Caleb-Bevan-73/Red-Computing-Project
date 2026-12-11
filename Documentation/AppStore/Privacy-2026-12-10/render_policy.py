"""Synchronize policy text and static pages from approved PolicyDraft.json content.

This local tool does not decide privacy practices, finalize content, copy to Desktop,
publish a site, or verify public URLs. Edit JSON content and templates, not outputs.
"""

from html import escape
import json
from pathlib import Path
import re


ROOT = Path(__file__).resolve().parent
policy = json.loads((ROOT / "PolicyDraft.json").read_text())
placeholders = re.findall(r"\[[A-Z][A-Z0-9_]*(?::[^\]]*)?\]", json.dumps(policy))
final = policy.get("status") == "FINAL"
if final and placeholders:
    raise SystemExit("Cannot render FINAL content while factual placeholders remain.")

text = []
if not final:
    text.extend(["DRAFT — NOT FOR PUBLICATION", "Confirm all bracketed publisher/hosting/support facts before publishing or bundling in the app.", ""])
text.extend([policy["title"], "Effective date: " + policy["effectiveDate"],
             "Publisher: " + policy["publisher"], "Privacy contact: " + policy["email"], ""])
body = ["<h1>" + escape(policy["title"]) + "</h1>",
        '<p class="meta">Effective date: ' + escape(policy["effectiveDate"]) +
        "<br>Publisher: " + escape(policy["publisher"]) +
        "<br>Privacy contact: " + escape(policy["email"]) + "</p>"]
for section in policy["sections"]:
    text.append(section["title"])
    body.append("<section><h2>" + escape(section["title"]) + "</h2>")
    for paragraph in section["paragraphs"]:
        text.extend([paragraph, ""])
        pending = ' class="pending"' if re.search(r"\[[A-Z_]+(?::|\])", paragraph) else ""
        body.append("<p" + pending + ">" + escape(paragraph) + "</p>")
    body.append("</section>")
(ROOT / "PrivacyPolicyDraft.txt").write_text("\n".join(text) + "\n")

nav = '<nav aria-label="Main navigation"><a href="index.html">Red Computing</a><a href="privacy.html">Privacy Policy</a><a href="support.html">Support</a></nav>'
banner = "" if final else '<p class="draft"><strong>Unpublished draft — not ready for users.</strong> Publisher, contact, hosting, support and diagnostics facts remain unconfirmed. Do not deploy or submit this page with bracketed fields.</p>'


def page(title, content):
    robots = "" if final else '<meta name="robots" content="noindex,nofollow">'
    suffix = "" if final else " — Draft"
    return ('<!doctype html><html lang="en"><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width,initial-scale=1">' + robots +
            '<link rel="stylesheet" href="styles.css"><title>' + escape(title + suffix) +
            "</title></head><body><main>" + nav + banner + content + "</main></body></html>\n")


site = ROOT / "SiteDraft"
(site / "privacy.html").write_text(page(policy["title"], "\n".join(body)))
index = ('<h1>Red Computing</h1><p>PC build planning, hardware comparisons, and practical guides for iPhone and iPad.</p>'
         '<p>Use the navigation above to ' + ("read the privacy policy and get support." if final else "review the draft privacy policy and support page.") + "</p>")
(site / "index.html").write_text(page("Red Computing — Policy and Support", index))
support = ("<h1>Red Computing Support</h1><p>Publisher: " + escape(policy["publisher"]) +
           "</p><p>Contact: " + escape(policy["email"]) + "</p>" +
           "<p>For help, include your device model, iOS or iPadOS version, app version/build, the steps leading to the issue, and what you expected to happen. Share a screenshot only if useful and remove personal information first.</p>" +
           "<p>Please do not send passwords, payment details, or unrelated personal information. Build files and build titles may contain information you entered; check them before sending.</p>" +
           "<p>Builds are saved on your device. Export a build file if you want to keep a separate copy. Deleting the app removes its related local data; offloading preserves it. Separately exported files and backups may remain.</p>" +
           '<p>See the <a href="privacy.html">Privacy Policy</a> for information handling and requests.</p>')
(site / "support.html").write_text(page("Red Computing Support", support))
print("Synchronized policy text and three HTML pages. Status: " + policy["status"])
