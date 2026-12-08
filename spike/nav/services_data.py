"""Build EZpex's service places from Polestar: the ammunition vendors of its
Codex (Polestar_Codex) and its class trainers (Polestar/Core/ClassTrainers.lua),
plus the hunters' pet trainers below."""

import re
from pathlib import Path

from journal_data import literal

# Bit flags of what a vendor sells, read by journal.lua (ns.NearestAmmoVendor).
ARROWS, BULLETS = 1, 2
ROLES = {"sells:arrows": ARROWS, "sells:bullets": BULLETS}

_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"', "'": "'", "\n": "\n"}


def lua_strings(text):
    """The double-quoted Lua string literals of a pack file, unescaped."""
    out = []
    for match in re.finditer(r'"((?:[^"\\]|\\.)*)"', text, re.S):
        raw, chars, i = match.group(1), bytearray(), 0
        while i < len(raw):
            c = raw[i]
            if c != "\\":
                chars += c.encode("utf-8")
                i += 1
                continue
            nxt = raw[i + 1]
            digits = re.match(r"\d{1,3}", raw[i + 1:])
            if digits:
                chars.append(int(digits.group()))
                i += 1 + len(digits.group())
            elif nxt == "x":
                chars.append(int(raw[i + 2:i + 4], 16))
                i += 4
            else:
                chars += _ESCAPES.get(nxt, nxt).encode("utf-8")
                i += 2
        out.append(chars.decode("utf-8"))
    return out


def registered(codex, group):
    """Names and records of a Codex group: {id: name}, {id: record}."""
    names, records = {}, {}
    marker = f'C.Register("{group}"'
    for path in sorted(Path(codex).glob("*.lua")):
        text = path.read_text(encoding="utf-8")
        at = text.find(marker)
        if at < 0:
            continue
        strings = lua_strings(text[at:])
        # strings[0] is the group, then the names blob and the records blob.
        for line in strings[1].split("\n")[1:]:
            ident, _flags, name = line.split("\t", 2)
            names[ident] = name
        if len(strings) > 2:
            for line in strings[2].split("\n")[1:]:
                ident, record = line.split("\t", 1)
                records[ident] = record
    return names, records


def vendor_spawns(record, frames):
    """An NPC record's spawns as EZpex packed spots, or None when it is no
    reliable shop: inside an instance, a rare spawn, seen only by the dead,
    selling only after a quest, or a profession trainer.

    Record: level;levelMax;faction;flags;instance;roles;loot;spawn groups...
    [;z<heights>][;t<title>][;v<quest>], a spawn group being
    "uiMap,frame,x,y,x,y..." with x and y in tenths of a percent and frame
    "e" for the Era map frame or empty for the live map."""
    fields = record.split(";")
    tail = fields[7:]
    if any(f.startswith("v") for f in tail):
        return None, None
    _level, _level_max, faction, flags, instance, roles = fields[:6]
    if instance or set(flags) & set("rsg") or any(r.startswith("trainer") for r in roles.split(",")):
        return None, None
    spots = []
    for group in tail:
        if not group[:1].isdigit():
            continue
        parts = group.split(",")
        zone, frame = int(parts[0]), parts[1]
        if frame == "e" and zone not in frames:
            continue  # journal.lua places Era points with the quest database's frames only
        for k in range(2, len(parts) - 1, 2):
            x, y = int(parts[k]) / 10, int(parts[k + 1]) / 10
            spots.append(f"{zone},{0 if frame == 'e' else 1},{x:g},{y:g}")
    return faction, " ".join(spots)


def ammo_vendors(addons, frames):
    """{npc: [name, side, sells, spots]} from the Codex's "sells:" roles."""
    codex = Path(addons) / "Polestar_Codex"
    # A role's line is "role, no flags, its NPC ids" in the names blob.
    roles, _ = registered(codex, "role")
    sells = {}
    for role, bit in ROLES.items():
        for ident in roles.get(role, "").split(","):
            if ident:
                sells[ident] = sells.get(ident, 0) | bit
    if not sells:
        raise ValueError("Polestar Codex lists no ammunition vendor")
    names, records = registered(codex, "npc")
    vendors = {}
    for ident, kinds in sells.items():
        if ident not in records:
            continue
        faction, spots = vendor_spawns(records[ident], frames)
        if spots:
            vendors[int(ident)] = [names.get(ident, ""), faction or "", kinds, spots]
    return vendors


_TRAINER = re.compile(r'^\t\{ npc = (\d+), npcName = "((?:[^"\\]|\\.)*)", map = (\d+), x = ([\d.]+), y = ([\d.]+)'
                      r'(?:, z = ([-\d.]+))?(?:, f = "(\w*)")?, faction = "(\w*)", classes = \{ ([^}]*) \} \},$', re.M)


def class_trainers(addons, frames):
    """{npc: [name, side, classes, spot, z or nil, top or nil]} from Polestar's
    class trainers: one per town and class, with its spawn height (the walk
    then reaches its floor) and, for the starting areas', the highest level
    it teaches."""
    text = (Path(addons) / "Polestar" / "Core" / "ClassTrainers.lua").read_text(encoding="utf-8")
    tops = {}
    if "RegisterClassTrainerTops" in text:
        block = text.split("RegisterClassTrainerTops", 1)[1].split("})", 1)[0]
        tops = {int(npc): int(top) for npc, top in re.findall(r"\[(\d+)\] = (\d+)", block)}
    trainers = {}
    for npc, name, zone, x, y, z, frame, faction, classes in _TRAINER.findall(text):
        zone = int(zone)
        if frame == "e" and zone not in frames:
            continue  # journal.lua places Era points with the quest database's frames only
        spot = f"{zone},{0 if frame == 'e' else 1},{float(x):g},{float(y):g}"
        trainers[int(npc)] = [lua_strings(f'"{name}"')[0], faction, " ".join(re.findall(r'"(\w+)"', classes)),
                              spot, float(z) if z else None, tops.get(int(npc))]
    if len(trainers) < 50:
        raise ValueError(f"Only {len(trainers)} class trainers read from Polestar")
    return trainers


# The pet trainers of Classic and Forever, as Questie lists them for hunters
# (Questie/Modules/QuestieMenu/ClassTrainers.lua), spawns from QuestieDB
# (GPL-3.0), in the live map frame: {npc: (name, side, spots)}.
PET_TRAINERS = {
    543: ("Nalesette Wildbringer", "A", "1448,1,62.2,24.37"),
    2878: ("Peria Lamenur", "A", "1426,1,46.68,54 1426,1,71.04,38.03"),
    2879: ("Karrina Mekenda", "A", "1453,1,67.32,36.81"),
    3306: ("Keldas", "A", "1438,1,56.79,59.78"),
    3545: ("Claude Erksine", "A", "1432,1,82.22,62.84"),
    3620: ("Harruk", "H", "1411,1,52.03,43.55"),
    3622: ("Grokor", "H", "1435,1,47.35,52.89"),
    3624: ("Zudd", "H", "1434,1,31.11,28.94"),
    3688: ("Reban Freerunner", "H", "1412,1,46.84,59.69"),
    3698: ("Bolyun", "A", "1440,1,17.98,60.04"),
    3702: ("Alanndarian Nightsong", "A", "1439,1,37.69,40.66"),
    4320: ("Caelyb", "A", "1440,1,49.72,66.97"),
    10086: ("Hesuwa Thunderhorn", "H", "1456,1,54.09,83.99"),
    10088: ("Xao'tsu", "H", "1454,1,66.32,14.81"),
    10089: ("Silvaria", "A", "1457,1,42.47,9.17"),
    10090: ("Belia Thundergranite", "A", "1455,1,70.86,85.83"),
    254411: ("Quel'dora Quickgale", "AH", "2521,1,59.92,72.87"),
    258930: ("Isaac Chan", "A", "1429,1,41.79,66.37"),
}


def pet_trainers():
    """{npc: [name, side, "HUNTER", spots]}: the class trainers' shape, without height."""
    return {npc: [name, side, "HUNTER", spots] for npc, (name, side, spots) in PET_TRAINERS.items()}


def write_table(output, name, table):
    output.write(f"ns.{name} = {{\n")
    for ident, value in sorted(table.items()):
        output.write(f"[{ident}]={literal(value)},\n")
    output.write("}\n")


def build_services_data(addons, target):
    """Write services-data.lua; return the NPC ids it names (for the name packs)."""
    # The maps journal-data.lua has Era frames for (db.frames).
    frame_text = (Path(addons) / "Polestar_QuestDB" / "MapFrames.lua").read_text(encoding="utf-8")
    frames = {int(ident) for ident in re.findall(r'\[(\d+)\]\s*=\s*\{', frame_text)}
    vendors, trainers = ammo_vendors(addons, frames), class_trainers(addons, frames)
    pets = pet_trainers()
    target = Path(target)
    with (target / "services-data.lua").open("w", encoding="utf-8") as output:
        output.write("-- Service places adapted from Polestar (GPL-3.0): ammunition vendors from its Codex\n")
        output.write("-- (source notices: Services-Codex-LICENSE.txt), class trainers from Core/ClassTrainers.lua\n")
        output.write("-- (spawn heights: CMaNGOS classic-db, GPL-3.0, as facts).\n")
        output.write("-- English names; Lang/Names-<locale>.lua replaces them in the client's language.\n")
        output.write("local _, ns = ...\n")
        output.write("-- {name, side (A, H, AH or empty), sells (1 arrows, 2 bullets), spots}\n")
        write_table(output, "AmmoDB", vendors)
        output.write("-- {name, side, classes, spot, height, highest level taught (starting areas)}\n")
        write_table(output, "ClassTrainerDB", trainers)
        output.write("-- Hunters' pet trainers (Questie, QuestieDB: GPL-3.0): {name, side, classes, spots}\n")
        write_table(output, "PetTrainerDB", pets)
    (target / "Services-Codex-LICENSE.txt").write_bytes((Path(addons) / "Polestar_Codex" / "LICENSE-DATA.txt").read_bytes())
    return set(vendors) | set(trainers) | set(pets)
