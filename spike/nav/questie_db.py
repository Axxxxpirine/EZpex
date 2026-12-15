"""Read the facts QuestieDB bakes into its TOC metadata (installed addon).

QuestieDB stores each entity as CBOR rows in `## X-<Type>-<id>-<field>` TOC
lines, base64-encoded; long values are split into `~N~` chunks. The ID list
and the localization blocks are zlib-compressed CBOR. See QuestieDB's
src/read/baked.lua and src/l10n/overlay.lua.
"""

import base64
import re
import struct
import zlib
from pathlib import Path


def cbor(data):
    """Decode one CBOR item (the subset QuestieDB writes)."""
    value, end = _item(data, 0)
    return value


def _length(data, pos, info):
    if info < 24:
        return info, pos
    size = {24: 1, 25: 2, 26: 4, 27: 8}.get(info)
    if size is None:
        return None, pos  # indefinite
    return int.from_bytes(data[pos:pos + size], "big"), pos + size


def _item(data, pos):
    head = data[pos]
    pos += 1
    major, info = head >> 5, head & 31
    if major == 7:
        if info == 20:
            return False, pos
        if info == 21:
            return True, pos
        if info in (22, 23):
            return None, pos
        if info == 25:
            return _half(data[pos:pos + 2]), pos + 2
        if info == 26:
            return struct.unpack(">f", data[pos:pos + 4])[0], pos + 4
        if info == 27:
            return struct.unpack(">d", data[pos:pos + 8])[0], pos + 8
        raise ValueError(f"Unsupported CBOR simple value {info}")
    n, pos = _length(data, pos, info)
    if major == 0:
        return n, pos
    if major == 1:
        return -1 - n, pos
    if major in (2, 3):
        if n is None:
            parts = []
            while data[pos] != 0xFF:
                part, pos = _item(data, pos)
                parts.append(part)
            raw = b"".join(p if isinstance(p, bytes) else p.encode() for p in parts)
            pos += 1
        else:
            raw, pos = bytes(data[pos:pos + n]), pos + n
        return (raw.decode("utf-8") if major == 3 else raw), pos
    if major == 4:
        out = []
        while (n is None and data[pos] != 0xFF) or (n is not None and len(out) < n):
            value, pos = _item(data, pos)
            out.append(value)
        return out, pos + (1 if n is None else 0)
    if major == 5:
        out, count = {}, 0
        while (n is None and data[pos] != 0xFF) or (n is not None and count < n):
            key, pos = _item(data, pos)
            out[key], pos = _item(data, pos)
            count += 1
        return out, pos + (1 if n is None else 0)
    if major == 6:
        return _item(data, pos)
    raise ValueError(f"Unsupported CBOR major type {major}")


def _half(raw):
    h = int.from_bytes(raw, "big")
    sign, exp, frac = (h >> 15) & 1, (h >> 10) & 31, h & 1023
    if exp == 0:
        value = frac * 2 ** -24
    elif exp == 31:
        value = float("inf") if frac == 0 else float("nan")
    else:
        value = (1 + frac / 1024) * 2 ** (exp - 15)
    return -value if sign else value


def lua_list(value):
    """A CBOR array, or a map with integer keys 1..n, as a Python list."""
    if isinstance(value, list):
        return value
    if isinstance(value, dict):
        return [value[k] for k in sorted(value) if isinstance(k, int)]
    return []


def text(value):
    """QuestieDB stores names as CBOR byte strings."""
    if isinstance(value, bytes):
        value = value.decode("utf-8", "replace")
    return value if isinstance(value, str) and value else None


class QuestieDB:
    def __init__(self, addons):
        folder = Path(addons) / "QuestieDB"
        self.folder = folder
        toc = next(folder.glob("QuestieDB*.toc"))
        self.meta = {}
        for line in toc.read_text(encoding="utf-8").splitlines():
            if line.startswith("## "):
                key, sep, value = line[3:].partition(":")
                if sep:
                    self.meta[key.strip()] = value.strip()
        self._ids = {}

    def stored(self, key):
        value = self.meta.get(key)
        if value is None:
            return None
        match = re.fullmatch(r"~(\d+)~", value)
        if not match:
            return value
        return "".join(self.meta[f"{key}-{i}"] for i in range(1, int(match.group(1)) + 1))

    def _decode(self, key, compressed=False):
        text = self.stored(key)
        if text is None:
            return None
        raw = base64.b64decode(text)
        return cbor(zlib.decompress(raw) if compressed else raw)

    def ids(self, kind):
        if kind not in self._ids:
            # Kept in stored order: the localization columns follow it.
            self._ids[kind] = [int(i) for i in lua_list(self._decode(f"X-{kind}-IDS", True))]
        return self._ids[kind]

    def row(self, kind, ident):
        return self._decode(f"X-{kind}-{ident}-S") or {}

    def field(self, kind, ident, index):
        """A table field (spawns, drops...) of one entity, or None."""
        return self._decode(f"X-{kind}-{ident}-{index}")

    def npc_name(self, ident):
        return text(self.row("Npc", ident).get(1))

    def npc_spawns(self, ident):
        """{areaId: [(x, y), ...]} in percent of the live zone map."""
        spawns = self.field("Npc", ident, 7) or {}
        if isinstance(spawns, list):  # a Lua table keyed 1..n: zones 1, 2...
            spawns = {i + 1: v for i, v in enumerate(spawns) if v is not None}
        out = {}
        for zone, points in spawns.items():
            pts = []
            for point in lua_list(points):
                point = lua_list(point)
                if len(point) >= 2 and point[0] is not None and point[1] is not None and point[0] >= 0:
                    pts.append((float(point[0]), float(point[1])))
            if pts:
                out[int(zone)] = pts
        return out

    def item_npc_drops(self, ident):
        return [int(n) for n in lua_list(self.field("Item", ident, 2))]

    def localized(self, locale, kind, field=1):
        """{id: text} of one translated field, if the block exists."""
        block = self._decode(f"X-l10n-{locale}-{kind}", True)
        if block is None:
            return {}
        column = lua_list(block)[field - 1] if isinstance(block, (list, dict)) else None
        ids = self.ids(kind)
        out = {}
        if isinstance(column, dict):
            for key, value in column.items():
                if isinstance(key, int) and text(value) and 1 <= key <= len(ids):
                    out[ids[key - 1]] = text(value)
        elif isinstance(column, list):
            for i, value in enumerate(column):
                if text(value) and i < len(ids):
                    out[ids[i]] = text(value)
        return out

    def drop_rates(self):
        """{itemId: {npcId: percent}} from the Wowhead drop table QuestieDB ships."""
        out = {}
        for path in sorted((self.folder / "support").glob("*/DropTables/classicItemDrops.lua")):
            text = path.read_text(encoding="utf-8")
            for item, body in re.findall(r"\n\s*\[(\d+)\] = \{[^\n]*\n((?:\s*\[\d+\] = [\d.eE+-]+,?[^\n]*\n)*)", text):
                rates = out.setdefault(int(item), {})
                for npc, rate in re.findall(r"\[(\d+)\] = ([\d.eE+-]+)", body):
                    rates[int(npc)] = float(rate)
        return out

    def area_to_uimap(self):
        """{areaId: uiMapId} from QuestieDB's zone tables."""
        out = {}
        for path in sorted((self.folder / "support").glob("*/Zones/areaIdToUiMapId.lua")):
            for area, ui in re.findall(r"\[(\d+)\]\s*=\s*(\d+)", path.read_text(encoding="utf-8")):
                out[int(area)] = int(ui)
        return out
