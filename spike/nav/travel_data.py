"""Bundle the pure Polestar journey planner without its UI, globals or event handlers."""

from pathlib import Path
import re
import shutil

from locales import TRANSLATED


def before(source, marker):
    if source.count(marker) != 1:
        raise ValueError(f"Unexpected Polestar planner format for {marker!r}")
    return source.partition(marker)[0]


def private_namespace(source):
    declaration = "local ADDON, ns = ..."
    before(source, declaration)
    return source.replace(declaration, "local ns = select(2, ...).JourneyPlanner")


def build_travel(addons, target):
    upstream = addons / "Polestar"
    source = (upstream / "Nav" / "Travel.lua").read_text()
    pure = before(source, "-- Character state: known flight masters")
    lift_marker = "local LIFT_SECONDS = "
    before(source, lift_marker)
    pure += lift_marker + before(source.partition(lift_marker)[2], "local CHOKE_TO =")
    defaults = 'ns.RegisterDefaults("nav", { travel = true, detourCaption = false })'
    before(pure, defaults)
    pure = private_namespace(pure.replace(defaults, ""))
    notice = "-- Bundled and adapted by EZpex from Polestar (GPL v3). See LICENSE-Polestar.txt.\n"
    # Limit the translations to captions the standalone planner actually formats.
    # Its tables of captions are built at load, so the client's language is
    # applied before the planner's code runs. English captions are the keys.
    keys = set(re.findall(r'L\[("(?:[^"\\]|\\.)*")\]', pure))
    tables = []
    for code in TRANSLATED:
        interface = (addons / f"Polestar_{code}" / "Interface.lua").read_text(encoding="utf-8")
        rows = ["\t[" + match[1] + "] = " + match[2] + "," for line in interface.splitlines()
                if (match := re.match(r'^L\[("(?:[^"\\]|\\.)*")\] = (".*")$', line)) and match[1] in keys]
        tables.append(f"{code} = {{\n" + "\n".join(rows) + "\n},")
    locale = ("-- Captions from the Polestar_<locale> packs by their translators and the Polestar authors, GPL v3.\n"
              "local L = select(2, ...).JourneyPlanner.L\n"
              "local captions = ({\n" + "\n".join(tables) + "\n})[GetLocale and GetLocale() or \"enUS\"]\n"
              "for key, text in pairs(captions or {}) do L[key] = text end\n")
    (target / "TravelPlanner.lua").write_text(notice + locale + pure)
    data = private_namespace((upstream / "Nav" / "TravelData.lua").read_text())
    (target / "TravelNetwork.lua").write_text(notice + data)
    shutil.copyfile(upstream / "LICENSE", target / "LICENSE-Polestar.txt")
    shutil.copyfile(Path(__file__).with_name("travel.lua"), target / "travel.lua")
    return ["travel.lua", "TravelPlanner.lua", "TravelNetwork.lua"]
