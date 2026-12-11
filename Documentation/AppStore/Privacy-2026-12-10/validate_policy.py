"""Validate the local privacy draft; --release rejects unresolved factual fields.

This does not publish a site or verify a deployed URL, a release binary, or laws.
"""

import argparse
import html
from html.parser import HTMLParser
import json
from pathlib import Path
import re
from urllib.parse import urlsplit


class PageInspection(HTMLParser):
    def __init__(self):
        super().__init__()
        self.headings = 0
        self.local_references = []
        self.forbidden_elements = []
        self.remote_resources = []

    def handle_starttag(self, tag, attrs):
        attributes = dict(attrs)
        if tag == "h1":
            self.headings += 1
        if tag in {"script", "iframe", "form", "object", "embed"}:
            self.forbidden_elements.append(tag)
        for attribute in ("src", "href"):
            value = attributes.get(attribute, "")
            if not value:
                continue
            parsed = urlsplit(value)
            if parsed.scheme or parsed.netloc:
                if tag != "a":
                    self.remote_resources.append(value)
            elif parsed.path:
                self.local_references.append(parsed.path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--release", action="store_true")
    options = parser.parse_args()
    root = Path(__file__).resolve().parent
    policy = json.loads((root / "PolicyDraft.json").read_text())
    assert policy["sections"]
    for section in policy["sections"]:
        assert section["title"] and section["paragraphs"]
        assert all(isinstance(value, str) and value for value in section["paragraphs"])
    pages = sorted((root / "SiteDraft").glob("*.html"))
    assert len(pages) == 3
    content = [(root / "PolicyDraft.json").read_text(), (root / "PrivacyPolicyDraft.txt").read_text()]
    for page in pages:
        text = page.read_text()
        inspection = PageInspection()
        inspection.feed(text)
        assert inspection.headings == 1, page
        assert not inspection.forbidden_elements, page
        assert not inspection.remote_resources, page
        assert 'name="viewport"' in text, page
        assert 'lang="en"' in text, page
        for reference in inspection.local_references:
            assert (page.parent / reference).is_file(), (page, reference)
        content.append(html.unescape(text))
    css = (root / "SiteDraft" / "styles.css").read_text()
    assert not re.search(r"@import|url\s*\(", css, re.IGNORECASE)
    placeholders = sorted(set(re.findall(r"\[([A-Z][A-Z0-9_]*)(?::[^\]]*)?\]", "\n".join(content))))
    report = {
        "draftStructureAndLocalLinks": "PASS",
        "pages": len(pages),
        "scriptsFormsFramesOrRemoteResources": False,
        "unresolvedFields": placeholders,
        "publicationReady": not placeholders and policy.get("status") == "FINAL",
        "deployedURLVerified": False,
        "inAppPolicyAccessImplemented": False,
    }
    (root / "DraftValidation.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))
    if options.release and (not report["publicationReady"] or any("noindex" in page.read_text() for page in pages)):
        raise SystemExit("RELEASE BLOCKED: resolve factual fields and finalize the public pages first.")


if __name__ == "__main__":
    main()
