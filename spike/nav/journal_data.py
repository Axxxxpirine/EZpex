"""Build EZpex's standalone journal index from Polestar's Forever quest facts."""

import json
import re
import shutil
from pathlib import Path
from urllib.parse import unquote


def records(path):
    for line in path.read_text(encoding="utf-8").splitlines():
        ident, tab, data = line.partition("\t")
        if tab and ident.isdecimal():
            yield int(ident), data.split(";")


def french_names(folder):
    result = {}
    source = folder / "Names.lua"
    if source.exists():
        kind = None
        for line in source.read_text(encoding="utf-8").splitlines():
            if line.startswith('R("'):
                kind = line.split('"')[1]
            elif line[:1].isdigit() and "\t" in line:
                ident, name = line.split("\t", 1)
                result[kind, int(ident)] = unquote(name)
    return result


def numbers(field):
    return [int(n) if n else None for n in field.lstrip("{").split(",")] if field else []


def literal(value):
    if value is None:
        return "nil"
    if isinstance(value, list):
        return "{" + ",".join(literal(v) for v in value) + "}"
    if isinstance(value, str):
        return json.dumps(value.replace("\n", " ").replace("\r", " "), ensure_ascii=False)
    return str(value)


def build_journal_data(addons, target):
    src = Path(addons) / "Polestar_QuestDB"
    fr = Path(addons) / "Polestar_frFR"
    frame_text = (src / "MapFrames.lua").read_text()
    if not re.search(r'\bschema=2\b', frame_text):
        raise ValueError("Unsupported Polestar quest database schema")
    translated = french_names(fr)

    def name(kind, ident, text):
        return translated.get((kind, ident)) or unquote(text.removeprefix("'"))

    frames = {}
    for ident, raw in re.findall(r'\[(\d+)\]\s*=\s*\{([^}]+)\}', frame_text):
        bounds = dict(field.split("=") for field in raw.split(","))
        frames[int(ident)] = [float(bounds[k]) for k in ("c", "top", "bottom", "left", "right")]

    # Forever redrew some Era zones. These bounds, also used by the travel
    # planner, cover zone maps even before the client can project the map art.
    travel = (Path(addons) / "Polestar" / "Nav" / "TravelData.lua").read_text()
    zones = travel.split("N.RegisterCrossings({", 1)[1].split("zones = {", 1)[1].split("\n\t},", 1)[0]
    live_frames = {}
    for ident, raw in re.findall(r'\[(\d+)\]\s*=\s*\{([^}]+)\}', zones):
        bounds = dict(re.findall(r'\b(c|top|bottom|left|right)\s*=\s*([-\d.]+)', raw))
        live_frames[int(ident)] = [float(bounds[k]) for k in ("c", "top", "bottom", "left", "right")]

    entities = {}
    for stem, kind, sign in [("Npcs", "npc", 1), ("Objects", "object", -1)]:
        for ident, fields in records(src / (stem + ".lua")):
            spots = []
            i = 1
            while i < len(fields):
                zone, frame, count = fields[i:i + 3]
                i += 3
                for _ in range(int(count)):
                    x, y, radius = fields[i:i + 3]
                    spots.append(",".join((zone, frame, x, y)))
                    i += 3
            entities[sign * ident] = [name(kind, ident, fields[0]), " ".join(spots)]

    items = {}
    for ident, fields in records(src / "Items.lua"):
        i = 1
        refs = []
        for sign in (1, -1):
            count = int(fields[i])
            i += 1
            for _ in range(count):
                ref, chance = int(fields[i]), float(fields[i + 1])
                refs.append((sign * ref, chance))
                i += 2
        # Exclude a recorded zero-rate drop when known sources exist. Vendors
        # and objects are viable objectives too (e.g. water sold in town).
        sources = [ref for ref, chance in refs if chance > 0]
        sources += [int(ref) for ref in fields[i:]]
        items[ident] = [name("item", ident, fields[0]), list(dict.fromkeys(sources or [r for r, _ in refs]))]

    quests = {}
    for ident, fields in records(src / "Quests.lua"):
        fields += [""] * max(0, 19 - len(fields))
        packed = numbers(fields[11])
        events = fields[13].lstrip("{").split(",")
        goals = []
        for k in range(0, len(packed), 3):
            kind, ref, count = (packed[k:k + 3] + [None, None])[:3]
            goal = [kind, ref, count]
            if kind == 4 and ref and ref > 0:
                start = 4 * (ref - 1)
                coords = events[start:start + 4]
                if len(coords) == 4 and all(coords):
                    goal.append(",".join(coords))
            goals.append(goal)
        quests[ident] = [name("quest", ident, fields[0]), int(fields[1] or 0), numbers(fields[7]), goals, int(fields[12]) if fields[12] else None]
        if not goals:
            # A present empty list identifies a verified, item-free hand-in.
            quests[ident].append(numbers(fields[18]))

    target = Path(target)
    with (target / "journal-data.lua").open("w", encoding="utf-8") as output:
        output.write("-- Quest facts adapted from Polestar. Source notices: Journal-QuestDB-LICENSE.txt.\n")
        if (fr / "Names.lua").exists():
            output.write("-- French names: Journal-frFR-LICENSE.txt and Journal-frFR-CREDITS.md.\n")
        output.write("local _, ns = ...\nlocal db = {}\nns.JournalDB = db\n")
        for key, table in (("frames", frames), ("liveFrames", live_frames), ("entities", entities), ("items", items), ("quests", quests)):
            output.write(f"db.{key} = {{\n")
            for ident, value in sorted(table.items()):
                output.write(f"[{ident}]={literal(value)},\n")
            output.write("}\n")
    shutil.copyfile(src / "LICENSE-DATA.txt", target / "Journal-QuestDB-LICENSE.txt")
    if (fr / "Names.lua").exists():
        shutil.copyfile(fr / "LICENSE-DATA.txt", target / "Journal-frFR-LICENSE.txt")
        shutil.copyfile(fr / "CREDITS.md", target / "Journal-frFR-CREDITS.md")
