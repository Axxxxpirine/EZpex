"""Package Polestar's installed Forever leveling guides as offline EZpex data."""

from pathlib import Path
import shutil
import subprocess


def build_guides(addons, stage):
    target = stage / "EZpex_Guides"
    target.mkdir()
    compiler = Path(__file__).with_name("guide_compile.lua")
    subprocess.run(["lua", str(compiler), str(addons), str(target)], check=True)
    source = addons / "Polestar_Guides" / "Polestar_Guides.toc"
    fields = source.read_text(encoding="utf-8-sig").splitlines()
    interface = next(line for line in fields if line.startswith("## Interface:"))
    version = next(line for line in fields if line.startswith("## Version:"))
    (target / "EZpex_Guides.toc").write_text("\n".join([
        interface, version, "## Title: EZpex — Guides Polestar",
        "## Author: Polestar, adaptation EZpex", "## X-License: GPL-3.0-only",
        "## LoadOnDemand: 1", "## Dependencies: EZpex", "Guides.lua", "",
    ]))
    for part in ("Guides", "Guides_Alliance", "Guides_Horde", "frFR"):
        shutil.copyfile(addons / ("Polestar_" + part) / "LICENSE-DATA.txt",
                        target / ("LICENSE-" + part + ".txt"))
    shutil.copyfile(addons / "Polestar" / "LICENSE", target / "LICENSE")
    shutil.copyfile(addons / "Polestar_frFR" / "CREDITS.md", target / "CREDITS-frFR.md")
