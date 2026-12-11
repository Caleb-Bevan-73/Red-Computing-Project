"""Copy validated public screenshot deliverables locally; excludes internal capture evidence."""

import hashlib
import json
import shutil
import sys
import zipfile
from pathlib import Path

root = Path(sys.argv[1]).resolve()
delivery = Path(sys.argv[2]).resolve()
archive = delivery.with_suffix(".zip")
if delivery.exists() or archive.exists():
    raise SystemExit("Refusing to overwrite an existing screenshot delivery")

manifest = json.loads((root / "LayoutManifest.json").read_text())
images = manifest["images"]
if len(images) != 17:
    raise SystemExit("Expected six medium-phone, six large-phone and five iPad images")
for record in images:
    path = root / "Upload" / record["path"]
    if hashlib.sha256(path.read_bytes()).hexdigest() != record["sha256"]:
        raise SystemExit("Upload image no longer matches its validated fingerprint: " + str(path))

delivery.mkdir(parents=True)
for name in ["README.txt", "References.txt", "LayoutManifest.json", "index.html"]:
    shutil.copyfile(root / name, delivery / name)
for name in ["Upload", "Preview"]:
    shutil.copytree(root / name, delivery / name)

with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as package:
    for path in sorted(delivery.rglob("*")):
        if path.is_file():
            package.write(path, str(Path(delivery.name) / path.relative_to(delivery)))

with zipfile.ZipFile(archive) as package:
    names = package.namelist()
    if package.testzip() is not None or any("/Evidence/" in name or name.startswith("/") for name in names):
        raise SystemExit("Unexpected evidence/path or damaged ZIP member")
    for record in images:
        name = str(Path(delivery.name) / "Upload" / record["path"])
        if hashlib.sha256(package.read(name)).hexdigest() != record["sha256"]:
            raise SystemExit("ZIP image differs from its validated upload fingerprint")

digest = hashlib.sha256(archive.read_bytes()).hexdigest()
archive.with_suffix(".zip.sha256").write_text(digest + "  " + archive.name + "\n")
receipt = {
    "folder": str(delivery), "zip": str(archive), "zipSHA256": digest,
    "uploadImageCount": len(images), "zipMemberCount": len(names),
    "allZipUploadImagesMatchValidatedHashes": True, "internalEvidenceIncluded": False,
    "uploadedToAppStoreConnect": False,
}
(root / "DeliveryReceipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
print(json.dumps(receipt, indent=2))
