"""Build the standalone EZpex addon and its on-demand packs."""

import argparse
from hashlib import sha256
import json
from pathlib import Path
import shutil
import tempfile
from xml.etree import ElementTree
from services_data import build_services_data
from journal_data import build_journal_data, build_lang_names
from locales import TRANSLATED, localized_notes
from media_data import build_media
from merge import merge
from questie_sources import complete as complete_sources
from travel_data import build_travel


ADDONS = Path("/Applications/World of Warcraft/_forever_/Interface/AddOns")
HERE = Path(__file__).resolve().parent
UPSTREAM = "Polestar_Nav"
PARTS = ("EK", "Kalimdor")


def scripts(toc):
    for line in toc.read_text(encoding="utf-8-sig").splitlines():
        line = line.strip().replace("\\", "/")
        if not line or line.startswith("#"):
            continue
        path = toc.parent / line
        if path.suffix.lower() == ".xml":
            for script in ElementTree.parse(path).findall(".//{*}Script"):
                yield path.parent / script.attrib["file"]
        elif path.suffix.lower() == ".lua":
            yield path
        else:
            raise ValueError(f"Unsupported TOC entry {line} in {toc}")


def import_lua(source, dest, relative):
    # Keep binary Lua strings and upstream authorship notices byte-for-byte.
    # Each source chunk binds upstream global names to our own storage.
    data = source.read_bytes()
    bindings = []
    if b"PolestarPathData" in data:
        bindings.append("local PolestarPathData = EZpexNavTerrain.maps")
    if b"PolestarNavChokepoints" in data:
        bindings.append("local PolestarNavChokepoints = EZpexNavTerrain.chokepoints")
    if relative == Path("Routing/Path.lua"):
        bindings.append("local Polestar = select(2, ...)")
    elif relative == Path("Routing/Costs.lua"):
        bindings.append("local Polestar_NavCosts")
    elif relative == Path("API.lua"):
        bindings.append("local Polestar_NavEngine")

    for map_id, part in enumerate(PARTS):
        if relative == Path(f"Nav/Nav{map_id}.lua"):
            old = f'\tpart = "Polestar_Nav_{part}",'.encode()
            if data.count(old) != 1:
                raise ValueError(f"Cannot locate continent package name in {source}")
            data = data.replace(old, f'\tpart = "EZpex_Nav_{part}",'.encode())

    dest.parent.mkdir(parents=True, exist_ok=True)
    if bindings:
        header = "-- Adapted by EZpex for its private navigation data and namespace.\n"
        data = (header + "\n".join(bindings) + "\n").encode() + data
    dest.write_bytes(data)


def build(addons, stage):
    nav = addons / UPSTREAM
    # The source manifest covers the original map bytes before remapping.
    pack = json.loads((nav / "PACK.json").read_bytes())
    terrain_files = {
        (addons if name.startswith(UPSTREAM + "_") else nav) / name: checksum
        for name, checksum in pack["files"].items()
    }

    main = stage / "EZpex"
    main.mkdir()
    for name in ("LICENSE", "CREDITS.md", "PACK.json"):
        shutil.copyfile(nav / name, main / name)
    (main / "terrain.lua").write_text("EZpexNavTerrain = { maps = {}, chokepoints = {} }\n")

    for suffix in ("", *(f"_{part}" for part in PARTS)):
        upstream = UPSTREAM + suffix
        name = "EZpex" if not suffix else "EZpex_Nav" + suffix
        target = stage / name
        target.mkdir(exist_ok=True)
        toc = addons / upstream / (upstream + ".toc")
        interface = next(line for line in toc.read_text().splitlines() if line.startswith("## Interface:"))
        license_id = "GPL-3.0-or-later" if suffix else "GPL-3.0-only"
        entries = [interface, f"## Title: {name}", f"## X-License: {license_id}"]
        if suffix:
            entries += ["## LoadOnDemand: 1", "## Dependencies: EZpex"]
            # Each terrain module ships with the GPL text and the credits of its data.
            for notice in ("LICENSE", "CREDITS.md"):
                shutil.copyfile(nav / notice, target / notice)
        else:
            entries += ["## SavedVariablesPerCharacter: EZpexCharacter", *localized_notes(),
                        "## Version: 0.4.11"]
            entries.append("terrain.lua")
        for source in scripts(toc):
            checksum = terrain_files.pop(source, None)
            if checksum and sha256(source.read_bytes()).hexdigest() != checksum:
                raise ValueError(f"Upstream terrain checksum mismatch: {source}")
            relative = source.relative_to(toc.parent)
            import_lua(source, target / relative, relative)
            entries.append(str(relative).replace("/", "\\"))
        if not suffix:
            # The interface texts load first: every module below reads them.
            shutil.copyfile(HERE / "locale.lua", target / "locale.lua")
            entries.append("locale.lua")
            ids = build_journal_data(addons, target)
            entries.append("journal-data.lua")
            # The vendors' and trainers' names come translated with the journal's.
            ids["npc"] |= build_services_data(addons, target)
            entries.append("services-data.lua")
            for code in TRANSLATED:
                build_lang_names(addons, stage, code, ids, interface)
            entries.extend(build_travel(addons, target))
            build_media(target)
            for name_local in ("navigation.lua", "journal.lua", "tracker.lua", "trackeroptions.lua", "trackermenu.lua", "style.lua", "minimap.lua", "arrow.lua", "mapbuttons.lua", "nameplates.lua", "client.lua"):
                shutil.copyfile(HERE / name_local, target / name_local)
                entries.append(name_local)
        (target / (name + ".toc")).write_text("\n".join(entries) + "\n", encoding="utf-8")
    if terrain_files:
        raise ValueError(f"Terrain file omitted by the package TOCs: {next(iter(terrain_files))}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--addons", type=Path, default=ADDONS)
    args = parser.parse_args()
    dest, addons = args.destination.resolve(), args.addons.resolve()
    if any(dest == root or root in dest.parents for root in (addons, ADDONS.resolve())):
        parser.error("Choose an output directory outside the installed AddOns directory")
    if dest.exists() and (not dest.is_dir() or any(dest.iterdir())):
        parser.error(f"Destination must be absent or empty: {dest}")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".ezpex-build-", dir=dest.parent) as temporary:
        stage = Path(temporary) / "addons"
        stage.mkdir()
        build(addons, stage)
        merge(stage)
        # Polestar keeps 8 droppers per item; QuestieDB brings back the others.
        complete_sources(stage / "EZpex", addons)
        stage.replace(dest)
    print(dest)


if __name__ == "__main__":
    main()
