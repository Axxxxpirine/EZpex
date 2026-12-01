"""Package Polestar's installed Forever leveling guides as offline EZpex data, one pack per language."""

from pathlib import Path
import shutil
import subprocess

from locales import LANGUAGE, LOCALES


def build_guides(addons, stage):
    compiler = Path(__file__).with_name("guide_compile.lua")
    source = addons / "Polestar_Guides" / "Polestar_Guides.toc"
    fields = source.read_text(encoding="utf-8-sig").splitlines()
    interface = next(line for line in fields if line.startswith("## Interface:"))
    version = next(line for line in fields if line.startswith("## Version:"))
    names = []
    for code in LOCALES:
        name = f"EZpex_Guides_{code}"
        target = stage / name
        target.mkdir()
        subprocess.run(["lua", str(compiler), str(addons), str(target), code], check=True)
        (target / f"{name}.toc").write_text("\n".join([
            interface, version, f"## Title: EZpex — Guides ({LANGUAGE[code]})",
            "## Author: Polestar, adaptation EZpex", "## X-License: GPL-3.0-only",
            "## LoadOnDemand: 1", "## Dependencies: EZpex", "Guides.lua", "",
        ]), encoding="utf-8")
        for part in ("Guides", "Guides_Alliance", "Guides_Horde"):
            shutil.copyfile(addons / ("Polestar_" + part) / "LICENSE-DATA.txt",
                            target / ("LICENSE-" + part + ".txt"))
        shutil.copyfile(addons / "Polestar" / "LICENSE", target / "LICENSE")
        if code != "enUS":
            shutil.copyfile(addons / f"Polestar_{code}" / "LICENSE-DATA.txt", target / f"LICENSE-{code}.txt")
            shutil.copyfile(addons / f"Polestar_{code}" / "CREDITS.md", target / f"CREDITS-{code}.md")
        names.append(name)
    return names
