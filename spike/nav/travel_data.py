"""Bundle the pure Polestar journey planner without its UI, globals or event handlers."""

from pathlib import Path
import re
import shutil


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
    # Limit the French strings to captions the standalone planner actually formats.
    interface = (addons / "Polestar_frFR" / "Interface.lua").read_text()
    keys = set(re.findall(r'L\[("(?:[^"\\]|\\.)*")\]', pure))
    translations = [line for line in interface.splitlines() if
                    (key := re.match(r'^L\[("(?:[^"\\]|\\.)*")\] = ', line)) and key[1] in keys]
    locale = ("-- French captions from Polestar_frFR by Yendi and the Polestar authors, GPL v3.\n"
              "local L = select(2, ...).JourneyPlanner.L\n" + "\n".join(translations) + "\n")
    (target / "TravelPlanner.lua").write_text(notice + locale + pure)
    data = private_namespace((upstream / "Nav" / "TravelData.lua").read_text())
    (target / "TravelNetwork.lua").write_text(notice + data)
    shutil.copyfile(upstream / "LICENSE", target / "LICENSE-Polestar.txt")
    shutil.copyfile(Path(__file__).with_name("travel.lua"), target / "travel.lua")
    return ["travel.lua", "TravelPlanner.lua", "TravelNetwork.lua"]
