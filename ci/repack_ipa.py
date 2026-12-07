# language: Python, file: ci/repack_ipa.py
# Rebuilds the unsigned .ipa with a self-sign friendly bundle id.
# A binary plist is what Xcode emitted; plistlib round-trips it back to binary.
import plistlib, shutil, sys, zipfile, pathlib

src = pathlib.Path(sys.argv[1])
out = pathlib.Path(sys.argv[2])
bundle_id = sys.argv[3]

work = src.parent / "_repack"
if work.exists():
    shutil.rmtree(work)
work.mkdir()

with zipfile.ZipFile(src) as z:
    z.extractall(work)

app = next(work.glob("Payload/*.app"))
plist_path = app / "Info.plist"
with open(plist_path, "rb") as fh:
    info = plistlib.load(fh)

old = info.get("CFBundleIdentifier")
info["CFBundleIdentifier"] = bundle_id
with open(plist_path, "wb") as fh:
    plistlib.dump(info, fh, fmt=plistlib.FMT_BINARY)

if out.exists():
    out.unlink()
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for p in sorted(work.rglob("*")):
        z.write(p, p.relative_to(work).as_posix())

shutil.rmtree(work)
print(f"{old} -> {bundle_id}")
print(f"{out}  {out.stat().st_size/1024:.1f} KB")
