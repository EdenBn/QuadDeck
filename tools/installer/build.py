# QuadDeck · © 2026 Eden Banim · MIT
# Builds dist/QuadDeck-installer.html: the installer page with qd-model.js and every widget file inside it,
# so it runs from a download or a web page with nothing else next to it.
import base64, json, pathlib, re
root = pathlib.Path(__file__).resolve().parents[2]
src, here = root / "src", root / "tools" / "installer"
files = {}
for p in sorted(src.rglob("*")):
    rel = p.relative_to(src).as_posix()
    if p.is_file() and (rel.startswith("WIDGETS/QuadDeck/") or rel == "SCRIPTS/TOOLS/QD_Find.lua" or rel == "IMAGES/quaddeck.png" or rel.startswith("THEMES/QuadDeck/")) \
            and "/crafts/" not in rel and not rel.endswith(".luac"):
        files[rel] = base64.b64encode(p.read_bytes()).decode()
# QuadDeck mono (black-and-white radios, untested on a real one): its SCRIPTS files from the sibling quaddeck-mono repo
mono_src = root.parent / "quaddeck-mono" / "src"
if not (mono_src / "SCRIPTS" / "TELEMETRY" / "qd.lua").is_file():
    raise SystemExit("build.py: " + str(mono_src) + " is missing (QuadDeck mono's sources). Put the quaddeck-mono repo next to this one.")
mono = {}
for p in sorted(mono_src.rglob("*")):
    rel = p.relative_to(mono_src).as_posix()
    if p.is_file() and (rel in ("SCRIPTS/TELEMETRY/qd.lua", "SCRIPTS/TOOLS/QD_Find.lua") or re.fullmatch(r"SCRIPTS/QuadDeck/[\w.-]+", rel)) \
            and not rel.endswith(".luac"):
        mono[rel] = base64.b64encode(p.read_bytes()).decode()
page = (here / "index.src.html").read_text(encoding="utf-8")
page = page.replace("/*QDMODEL*/", (here / "qd-model.js").read_text(encoding="utf-8"), 1)
page = page.replace("/*QDSETTINGS*/", (here / "qd-settings.js").read_text(encoding="utf-8"), 1)
page = page.replace("/*FILES*/{}", json.dumps(files, indent=0), 1)
out = root / "dist" / "QuadDeck-installer.html"
out.parent.mkdir(exist_ok=True)
out.write_text(page, encoding="utf-8", newline="\n")
print(out, len(files), "files", out.stat().st_size // 1024, "KB")
# the setup page in the site's design: the same logic and files, the radio in 3D
page = (here / "setup.src.html").read_text(encoding="utf-8")
page = page.replace("/*SETUP*/", (here / "setup.js").read_text(encoding="utf-8"), 1)
page = page.replace("/*QDSETTINGS*/", (here / "qd-settings.js").read_text(encoding="utf-8"), 1)
page = page.replace("/*QDMODEL*/", (here / "qd-model.js").read_text(encoding="utf-8"), 1)
page = page.replace("/*QDVERSIONS*/", (here / "qd-versions.js").read_text(encoding="utf-8"), 1)
page = page.replace("/*QDEDGETX*/", (here / "edgetx.js").read_text(encoding="utf-8"), 1)
page = page.replace("/*QDBIND*/", (here / "elrs-bind.js").read_text(encoding="utf-8"), 1)
# what QuadDeck is tested with: tools/tested.txt, and the newest MSP API from the widget's TESTED
api = re.search(r"TESTED = \{[^}]*api = ([\d.]+)", (src / "WIDGETS/QuadDeck/main.lua").read_text(encoding="utf-8")).group(1)
page = page.replace("/*TESTED*/{}", json.dumps({"text": (root / "tools" / "tested.txt").read_text(encoding="utf-8"), "api": float(api)}), 1)
page = page.replace("/*FILES*/{}", json.dumps(files, indent=0), 1)
page = page.replace("/*MONO*/{}", json.dumps(mono, indent=0), 1)
(root / "dist" / "setup.html").write_text(page, encoding="utf-8", newline="\n")
# the settings page: reads and edits the widget's own files on the card, the radio drawn flat beside it
page = (here / "settings.src.html").read_text(encoding="utf-8")
page = page.replace("/*QDSETTINGS*/", (here / "qd-settings.js").read_text(encoding="utf-8"), 1)
page = page.replace("/*SETTINGS*/", (here / "settings.js").read_text(encoding="utf-8"), 1)
(root / "dist" / "settings.html").write_text(page, encoding="utf-8", newline="\n")
