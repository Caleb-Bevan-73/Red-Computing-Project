#!/usr/bin/env python3
# Maintenance tooling only: the Swift app consumes its prepared resources and does not execute this module.
# Maintenance inputs and outputs are separate from the app’s offline resource-reading path.
"""Compare approved English policy, bundled content, and optional live/built copies.

Run from the project root after any owner-approved policy revision. This is an
internal release check, never an app resource or a remote policy updater.
"""
import argparse
import hashlib
from html.parser import HTMLParser
import json
from pathlib import Path


# Collect ordered policy headings, paragraphs, and metadata from HTML for comparison with approved
# structured content.
class PolicyHTML(HTMLParser):
    # Start a fresh HTML extraction state for one policy document.
    def __init__(self):
        super().__init__()
        self.in_section = False
        self.tag = None
        self.value = ""
        self.nodes = []
        self.metadata = ""
        self.in_metadata = False

    # Track the current HTML element so only the intended visible policy content is collected.
    def handle_starttag(self, tag, attrs):
        if tag == "section":
            self.in_section = True
        if tag == "p" and dict(attrs).get("class") == "meta":
            self.in_metadata = True
        if tag == "br" and self.in_metadata:
            self.metadata += "\n"
        if tag == "h1" or self.in_section and tag in ("h2", "p"):
            self.tag, self.value = tag, ""

    # Accumulate text from the policy elements currently being tracked.
    def handle_data(self, data):
        if self.tag:
            self.value += data
        if self.in_metadata:
            self.metadata += data

    # Finish the current extracted element and retain its ordered text for later comparison.
    def handle_endtag(self, tag):
        if tag == self.tag:
            self.nodes.append((tag, self.value))
            self.tag = None
        if tag == "section":
            self.in_section = False
        if tag == "p":
            self.in_metadata = False


# Stop validation with a specific message when an approval or consistency condition is not satisfied.
def require(condition, message):
    if not condition:
        raise SystemExit("FAIL: " + message)


# Hash the exact bytes so legal-text differences cannot be hidden by an equal filename.
def digest(data):
    return hashlib.sha256(data).hexdigest()


# Compare authoritative source, bundled policy, and explicitly supplied live/built copies without publishing
# or rewriting them.
def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--built-app", type=Path)
    parser.add_argument("--live-file", type=Path, help="HTML downloaded from the exact public policy URL with verified TLS")
    args = parser.parse_args()
    root = Path.cwd()
    approved_dir = root / "Documentation/AppStore/Privacy-2026-12-10"
    approved_bytes = (approved_dir / "PolicyDraft.json").read_bytes()
    policy = json.loads(approved_bytes)
    require(policy["status"] == "FINAL", "source policy is not FINAL")
    require(policy["effectiveDate"] == "December 11, 2026", "unapproved effective date")
    require(policy["publisher"] == "David Delano and Caleb Bevan", "unapproved publisher")
    require(policy["email"] == "daviddelano@outlook.com", "unapproved privacy contact")
    resource = root / "Red Computing/Models/PrivacyPolicy.json"
    require(resource.read_bytes() == approved_bytes, "bundled policy differs from approved JSON bytes")
    plain = (approved_dir / "PrivacyPolicyDraft.txt").read_text()
    values = [policy[k] for k in ("title", "effectiveDate", "publisher", "email")]
    nodes = [("h1", policy["title"])]
    for section in policy["sections"]:
        values += [section["title"]] + section["paragraphs"]
        nodes += [("h2", section["title"])] + [("p", text) for text in section["paragraphs"]]
    require(all(value in plain for value in values), "approved text and JSON differ")
    metadata = "\n".join(["Effective date: " + policy["effectiveDate"],
                          "Publisher: " + policy["publisher"], "Privacy contact: " + policy["email"]])
    prepared = (approved_dir / "PublishReady/privacy.html").read_bytes()
    inputs = [("prepared HTML", prepared)]
    if args.live_file:
        live = args.live_file.read_bytes()
        require(live == prepared, "live policy differs from prepared HTML")
        inputs.append(("downloaded live HTML", live))
    for name, content in inputs:
        html = PolicyHTML()
        html.feed(content.decode())
        require(html.nodes == nodes, name + " ordered title/sections/paragraphs differ")
        require(html.metadata == metadata, name + " metadata differs")
    text = approved_bytes.decode()
    for marker in ("/Users/", "/var/folders/", "file://", "[PRIVACY", "TODO", "DRAFT"):
        require(marker not in text, "unexpected private/internal marker in app resource")
    if args.built_app:
        require(args.built_app.is_dir(), "built app path must be an existing app directory")
        require((args.built_app / "PrivacyPolicy.json").is_file(), "actual built app is missing PrivacyPolicy.json")
        require((args.built_app / "PrivacyPolicy.json").read_bytes() == approved_bytes,
                "actual built app policy differs or is missing")
        require(not (args.built_app / "Documentation").exists(), "internal Documentation bundled in app")
        for name in ("PROJECT_HISTORY.txt", "DOCUMENTATION_INDEX.txt", "PolicyDraft.json",
                     "PrivacyPolicyDraft.txt", "EditingValidation.json", "Implementation.txt"):
            require(not any(args.built_app.rglob(name)), "internal document unexpectedly bundled: " + name)
    print(json.dumps({"result": "PASS", "sections": len(policy["sections"]),
                      "paragraphs": sum(len(s["paragraphs"]) for s in policy["sections"]),
                      "effectiveDate": policy["effectiveDate"], "policyJSONSHA256": digest(approved_bytes),
                      "preparedHTMLSHA256": digest(prepared), "liveHTMLChecked": bool(args.live_file),
                      "builtAppChecked": bool(args.built_app)}, indent=2))


if __name__ == "__main__":
    main()
