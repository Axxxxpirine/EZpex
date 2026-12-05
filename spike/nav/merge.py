"""Fold the terrain and language packs into the single EZpex addon.

WoW reads every file of an addon at login, so the packs used to wait in
load-on-demand addons. EZpex now ships as one folder: the terrain parts load
with the rest, and each language file returns at once unless it matches the
client, so only that language's names stay in memory.

    python3 spike/nav/merge.py <AddOns directory holding the split packs>
"""

import argparse
from pathlib import Path
import shutil

PARTS = ("EK", "Kalimdor")


def toc_entries(toc):
    return toc.read_text(encoding="utf-8-sig").splitlines()


def merge(root):
    root = Path(root)
    main = root / "EZpex"
    toc = main / "EZpex.toc"
    lines = toc_entries(toc)

    # Terrain: the parts' chunks fill the continent maps declared in Nav<id>.lua,
    # so they must run after the last Nav file and before API.lua checks them.
    nav_entries = []
    for map_id, part in enumerate(PARTS):
        folder = root / f"EZpex_Nav_{part}"
        # Notices already in the main addon are dropped; others sit beside the terrain.
        for notice in ("LICENSE", "CREDITS.md"):
            text = (folder / notice).read_bytes()
            kept = main / "Nav" / notice
            if text == (main / notice).read_bytes():
                continue
            if kept.exists() and kept.read_bytes() != text:
                raise ValueError(f"{folder / notice} differs from {kept}")
            kept.write_bytes(text)
        for entry in toc_entries(folder / f"EZpex_Nav_{part}.toc"):
            if entry.startswith("#") or not entry.strip():
                continue
            shutil.move(str(folder / entry), str(main / "Nav" / entry))
            nav_entries.append("Nav\\" + entry)
        declaration = main / "Nav" / f"Nav{map_id}.lua"
        data = declaration.read_bytes()
        old = f'\tpart = "EZpex_Nav_{part}",\n'.encode()
        if data.count(old) != 1:
            raise ValueError(f"Cannot locate the part declaration in {declaration}")
        declaration.write_bytes(data.replace(old, b""))
        shutil.rmtree(folder)
    last_nav = max(i for i, line in enumerate(lines) if line.startswith("Nav\\"))
    lines[last_nav + 1:last_nav + 1] = nav_entries

    # Languages: after locale.lua, which sets ns.Locale.
    lang_entries = []
    for folder in sorted(root.glob("EZpex_Lang_*")):
        code = folder.name.removeprefix("EZpex_Lang_")
        target = main / "Lang"
        target.mkdir(exist_ok=True)
        notice, rest = (folder / "Names.lua").read_text(encoding="utf-8").split("\n", 1)
        if not rest.startswith("EZpexLangNames = {"):
            raise ValueError(f"Unexpected names file in {folder}")
        guard = f'local _, ns = ...\nif ns.Locale ~= "{code}" then return end\n'
        (target / f"Names-{code}.lua").write_text(notice + "\n" + guard + rest, encoding="utf-8")
        for name in (f"LICENSE-{code}.txt", f"CREDITS-{code}.md"):
            shutil.move(str(folder / name), str(target / name))
        lang_entries.append(f"Lang\\Names-{code}.lua")
        shutil.rmtree(folder)
    at = lines.index("locale.lua") + 1
    lines[at:at] = lang_entries

    toc.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    merge(parser.parse_args().root)


if __name__ == "__main__":
    main()
