"""Complete the item sources of an assembled EZpex with QuestieDB's drops.

Polestar keeps at most the eight best drop rates of an item, wherever the
mobs live: Turtle Meat lost the Snapjaws of Hillsbrad (29 %) to turtles of
Tanaris and the Hinterlands (40 %), so a player in Southshore was sent
elsewhere (15.12.2026). This pass adds QuestieDB's other droppers, with their
spawns, and fills the names the language files lack.

    python3 questie_sources.py <EZpex folder> [--addons <AddOns folder>]

Run it on a merged EZpex folder (journal-data.lua, Lang/Names-<locale>.lua).
It only adds: running it twice changes nothing.
"""

import argparse
import json
import re
from pathlib import Path

from questie_db import QuestieDB

ADDONS = Path("/Applications/World of Warcraft/_forever_/Interface/AddOns")

# A Wowhead rate under this is a stray drop, not a place to farm.
MIN_RATE = 5.0
# Without a rate, a dropper is kept only from a short list: long unrated
# lists are world drops (Healing Potion: 463 mobs, Silverleaf: 471).
MAX_UNRATED = 20

_decoder = json.JSONDecoder()


def parse_section(text, key):
    """The lines of `db.<key> = {` as {id: (name, rest)} and the section span."""
    start = text.index(f"db.{key} = {{\n")
    body = start + len(f"db.{key} = {{\n")
    end = text.index("\n}\n", body) + 1
    rows = {}
    for line in text[body:end].splitlines():
        match = re.match(r"\[(-?\d+)\]=\{", line)
        if not match:
            continue
        name, pos = _decoder.raw_decode(line, match.end())
        rows[int(match.group(1))] = (name, line[pos:])
    return rows, body, end


def write_section(rows, render):
    return "".join(f"[{ident}]={{{render(ident, row)}}},\n" for ident, row in sorted(rows.items()))


def quote(text):
    return json.dumps(text.replace("\n", " ").replace("\r", " "), ensure_ascii=False)


def spots_of(questie, npc, zones, area_map):
    """Packed live-frame spots ("zone,1,x,y ...") on the outdoor maps EZpex knows."""
    out = []
    for area, points in sorted(questie.npc_spawns(npc).items()):
        zone = area_map.get(area)
        if zone not in zones:
            continue
        for x, y in points:
            if 0 <= x <= 100 and 0 <= y <= 100:
                out.append(f"{zone},1,{round(x, 1):g},{round(y, 1):g}")
    return " ".join(dict.fromkeys(out))


def complete(ezpex, addons=ADDONS):
    ezpex, questie = Path(ezpex), QuestieDB(addons)
    path = ezpex / "journal-data.lua"
    text = path.read_text(encoding="utf-8")

    zones = set()
    for key in ("frames", "liveFrames"):
        _, body, end = parse_section(text, key)
        zones.update(int(z) for z in re.findall(r"^\[(\d+)\]=", text[body:end], re.M))
    area_map = questie.area_to_uimap()
    rates = questie.drop_rates()
    known_items = set(questie.ids("Item"))

    entities, _, _ = parse_section(text, "entities")
    entities = {ident: [name, json.loads(rest.split(",", 1)[1].rsplit("}", 1)[0])] for ident, (name, rest) in entities.items()}
    items_raw, _, _ = parse_section(text, "items")
    items = {}
    for ident, (name, rest) in items_raw.items():
        refs = re.match(r",\{([-\d,]*)\}\}", rest).group(1)
        items[ident] = [name, [int(r) for r in refs.split(",") if r]]

    spot_cache = {}

    def spots(npc):
        if npc not in spot_cache:
            spot_cache[npc] = spots_of(questie, npc, zones, area_map)
        return spot_cache[npc]

    added_sources = added_entities = filled = 0
    changed_items = []
    for ident, (name, refs) in items.items():
        if ident not in known_items:
            continue
        drops = questie.item_npc_drops(ident)
        table = rates.get(ident, {})
        candidates = list(dict.fromkeys(drops + sorted(table, key=lambda n: -table[n])))
        new = []
        for npc in candidates:
            if npc in refs:
                continue
            rate = table.get(npc)
            if rate is None and len(drops) > MAX_UNRATED:
                continue
            if rate is not None and rate < MIN_RATE:
                continue
            entity = entities.get(npc)
            if entity and entity[1]:
                new.append(npc)
                continue
            packed = spots(npc)
            if not packed:
                continue
            if entity:
                entity[1] = packed
                filled += 1
            else:
                entities[npc] = [questie.npc_name(npc) or f"NPC {npc}", packed]
                added_entities += 1
            new.append(npc)
        if new:
            refs.extend(new)
            added_sources += len(new)
            changed_items.append(ident)

    if changed_items or added_entities or filled:
        text = replace_section(text, "entities", write_section(entities, lambda i, r: f"{quote(r[0])},{quote(r[1])}"))
        text = replace_section(text, "items", write_section(items, lambda i, r: f"{quote(r[0])},{{{','.join(map(str, r[1]))}}}"))
        path.write_text(text, encoding="utf-8")

    names = fill_names(ezpex, questie, {i for i in entities if i > 0}, {-i for i in entities if i < 0})
    return {"items": len(changed_items), "sources": added_sources, "npcs": added_entities,
            "filled": filled, "names": names}


def replace_section(text, key, body_text):
    _, body, end = parse_section(text, key)
    return text[:body] + body_text + text[end:]


def fill_names(ezpex, questie, npcs, objects):
    """Add QuestieDB's translation of each NPC or object a language file lacks."""
    counts = {}
    for path in sorted((ezpex / "Lang").glob("Names-*.lua")):
        locale = path.stem.split("-", 1)[1]
        text = path.read_text(encoding="utf-8")
        added = 0
        for kind, ids, block in (("npc", npcs, "Npc"), ("object", objects, "Object")):
            start = text.find(f"\n{kind} = {{\n")
            if start < 0:
                continue
            body = start + len(f"\n{kind} = {{\n")
            end = text.index("\n}", body) + 1
            rows = {}
            for line in text[body:end].splitlines():
                match = re.match(r"\[(\d+)\]=", line)
                if match:
                    rows[int(match.group(1))] = line
            translated = questie.localized(locale, block)
            for ident in ids:
                if ident not in rows and translated.get(ident):
                    rows[ident] = f"[{ident}]={quote(translated[ident])},"
                    added += 1
            text = text[:body] + "".join(rows[i] + "\n" for i in sorted(rows)) + text[end:]
        if added:
            path.write_text(text, encoding="utf-8")
        counts[locale] = added
    return counts


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("ezpex", type=Path)
    parser.add_argument("--addons", type=Path, default=ADDONS)
    args = parser.parse_args()
    print(complete(args.ezpex, args.addons))


if __name__ == "__main__":
    main()
