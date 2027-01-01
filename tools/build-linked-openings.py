#!/usr/bin/env python3
"""生成三套联动正式合并初设快照。

规则依据：
- TFB §4.1（与《第三个冬天》结合）：TFB 01（1943-09-26）/ TFB 02（1944-01-26）
  分别叠加 TTW 01（第聂伯河战役）/ TTW 02（诸神黄昏）。
- Crimea v1.1 §4.1（与《第三个冬天》结合）：TTW 01 叠加 Crimea 05（铁十字，
  1943-09-26 开局）。

输出只落“初设 + 到达 + 初始控制 + 胜负配置”，不改写各作原始 OOA 条目；
合并规则造成的删/留与转隶记录在 meta.combinedChoices / transfers / knownIssues。
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "works/linked-campaigns/data/openings"
WORK_NAMES = {"ttw": "third-winter", "tfb": "tfb", "crimea": "crimea"}
HEX_RE = re.compile(r"^([A-Fa-f])(\d+)\.(\d+)$")
BOARD_SOURCES = {}
SEAM_TWINS = {}


def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def _hex_key(work, text):
    """按 board_topology._alias_key 的口径归一化印刷格号。"""
    raw = str(text).strip().upper()
    if not raw:
        raise ValueError(f"空格号（{work}）")
    panel = ""
    if raw[0] in "ABCDF":
        panel = raw[0]
        raw = raw[1:]
    fields = raw.split(".")
    if len(fields) != 2 or not fields[0].isdigit() or not fields[1].isdigit():
        raise ValueError(f"非法印刷格号 {text!r}（{work}）")
    if work == "crimea":
        if panel and panel != "F":
            raise ValueError(f"克里米亚格号必须为 F 图：{text!r}")
        panel = "F"
    elif panel not in "ABCD":
        raise ValueError(f"格号缺少 A-D 图号：{text!r}（{work}）")
    return (work, panel, int(fields[0]), int(fields[1]))


def _format_hex_key(key):
    work, panel, col, row = key
    return f"{panel}{col}.{row:02d}"


def _seam_twin(work, key):
    if work not in SEAM_TWINS:
        if work == "third-winter":
            path = ROOT / "works/third-winter/data/map/地图数据库/map_hexes.json"
            doc = read(path)
            rows = doc.get("items", [])
        elif work == "tfb":
            path = ROOT / "works/tfb/data/map.json"
            doc = read(path)
            rows = doc.get("hexes", [])
        else:
            rows = []
        table = {}
        for row in rows:
            if row.get("seam_twin"):
                try:
                    table[_hex_key(work, row["hex_id"])] = _hex_key(work, row["seam_twin"])
                except ValueError:
                    continue
        SEAM_TWINS[work] = table
    return SEAM_TWINS[work].get(key)


def load_board_sources(map_id):
    global BOARD_SOURCES
    path = ROOT / "works/linked-campaigns/data" / f"{map_id}-map.json"
    doc = read(path)
    BOARD_SOURCES = {}
    for row in doc["hexes"]:
        for source in row.get("sources", []):
            work = source.get("work")
            work = {"ttw": "third-winter"}.get(work, work)
            try:
                key = _hex_key(work, source.get("hex", ""))
            except ValueError:
                continue
            BOARD_SOURCES[key] = _format_hex_key(key)


def resolve_hex_key(work, text, context=""):
    """把印刷格投影到目标封版地图的实际来源格；接缝双生格归并到封版保留的一侧。"""
    try:
        key = _hex_key(work, text)
    except ValueError as exc:
        raise ValueError(f"{exc}（{context}）") from exc
    if key in BOARD_SOURCES:
        return key
    twin = _seam_twin(work, key)
    if twin and twin in BOARD_SOURCES:
        return twin
    raise ValueError(f"格号不在联动封版地图：{work} {text}（{context}）")


def canonical_hex(work, text, context=""):
    return _format_hex_key(resolve_hex_key(work, text, context))


def parse_hex(text, context="", work="third-winter"):
    if isinstance(text, dict) and {"map", "col", "row"} <= set(text):
        printable = f'{text["map"]}{int(text["col"])}.{int(text["row"])}'
    else:
        printable = str(text).strip()
    key = resolve_hex_key(work, printable, context)
    return {"map": key[1], "col": key[2], "row": key[3]}


def parse_re(value):
    if value is None:
        return 0.0
    text = str(value).strip()
    if not text:
        return 0.0
    return float(text)


def parse_int_opt(value):
    text = str(value).strip() if value is not None else ""
    if not text:
        return None
    try:
        return int(float(text))
    except ValueError:
        return None


AIR_FIELDS = ("A", "AR", "MA", "barrage", "range", "air_combat", "air_combat_paren",
              "bombing", "bombing_paren", "transport")


class Pieces:
    def __init__(self):
        self.rows = {}
        self.order = []

    def add(self, group, name, side="both", kind="unit", combat=False, re=0.0, stats=None):
        if not name:
            raise ValueError(f"{group} 空引用名")
        key = (group, name)
        if key in self.rows:
            row = self.rows[key]
            old_id = str(row.get("stats", {}).get("id", ""))
            new_id = str((stats or {}).get("id", ""))
            if old_id and new_id and old_id != new_id:
                raise ValueError(f"{group} 同名引用冲突 {name!r}: {old_id} vs {new_id}")
            return
        row = {"name": name, "side": side, "source_db": group,
               "sourceWork": WORK_NAMES[group], "kind": kind, "combat": bool(combat),
               "re": round(float(re or 0.0), 3), "stats": stats or {}}
        self.rows[key] = row
        self.order.append(key)

    def finish(self):
        result = []
        for index, key in enumerate(sorted(self.rows, key=lambda item: (item[0], item[1])), 1):
            row = self.rows[key]
            group = key[0]
            result.append({"id": f"{group}:{index:04d}", **row})
        return result


# ---------- TTW ----------

def ttw_catalog(pack):
    defs = dict(pack["view"]["catalog"]["definitions"])
    # 剧本包里的目录定义是精简版：运输件少了印刷点数（`transport`）与延补队面（`extenderProfile`），
    # 从作品运输库按同一 def_id 补回（§12.7a/d / §13.3c 合并层台账要读的印刷值）。
    transport_path = ROOT / "works/third-winter/data/transport.json"
    if transport_path.exists():
        for def_id, defn in (read(transport_path).get("definitions") or {}).items():
            if def_id not in defs:
                continue
            for key in ("transport", "extenderProfile"):
                if key in defn and key not in defs[def_id]:
                    defs[def_id][key] = defn[key]
    rvgk_path = ROOT / "works/third-winter/data/rvgk-units.json"
    if rvgk_path.exists():
        for def_id, defn in read(rvgk_path).get("definitions", {}).items():
            defs.setdefault(def_id, defn)
    by_name = {}
    for def_id, defn in defs.items():
        by_name.setdefault(defn.get("name", ""), []).append((def_id, defn))
    return defs, by_name


def face_hq_range(face):
    """印面投送范围：`hq_range` 的整数值或“8-0”形式的前半（作品层 `_hq_throw_range` 同口径）。"""
    raw = str((face or {}).get("hq_range", "") or "").strip()
    if raw.isdigit():
        return int(raw)
    if "-" in raw:
        head = raw.split("-")[0].strip()
        if head.isdigit():
            return int(head)
    return None


def note_hq_range(face):
    """移动面的投送范围只在 `note` 留成“背面 5-10”，取“背面”后的首数（TFB 作品层同口径）。"""
    note = str((face or {}).get("note", "") or "")
    mark = note.find("背面")
    if mark < 0:
        return None
    head = note[mark + 2:].strip().split("-")[0].strip()
    return int(head) if head.isdigit() else None


def ttw_def_meta(def_id, defn, record=None):
    cs = defn.get("combatStats") or {}
    mv = defn.get("moveProfile") or {}
    combat = bool(record.get("combat")) if record is not None else cs.get("attack") is not None
    re = parse_re(record.get("printedRe") if record is not None else defn.get("re"))
    stats = {
        "id": str(def_id),
        "kind": defn.get("kind"),
        "category": defn.get("category"),
        "combatClass": defn.get("combatClass"),
        "antiTank": defn.get("antiTank"),
        "attack": cs.get("attack"),
        "artRange": cs.get("artRange"),
        "move": cs.get("move"),
        "barrage": cs.get("barrage"),
        "range": cs.get("range"),
        "airCombat": cs.get("airCombat"),
        "bombing": cs.get("bombing"),
        "defensiveOnly": cs.get("defensiveOnly"),
        "mobility": mv.get("mobility"),
        "allowance": mv.get("allowance"),
        "hqKind": defn.get("hqKind"),
        "abilities": defn.get("abilities", []),
    }
    # §12.5c-B / §13.1b：司令部投送距离是印刷值，战斗面取 combatStats、移动面取 moveStats。
    # 只给确有印值的件写这两个键，缺值留空让运行层判「无投送距离」，不给整库加 null 噪声。
    drop_range = cs.get("dropRange")
    move_drop_range = (defn.get("moveStats") or {}).get("dropRange")
    if drop_range is not None or move_drop_range is not None:
        stats["dropRange"] = drop_range
        stats["moveDropRange"] = move_drop_range
    # §12.7a/d / §13.3c 合并层台账：运输点数印刷面额与延补队面投递距离（只有 5 点件印了延补队面）。
    # 原样抄印刷值；缺值不补 0，运行层按「无延补队面」处理。
    points = defn.get("transport")
    if isinstance(points, int) and points > 0:
        stats["transportPoints"] = points
    extender = defn.get("extenderProfile")
    if isinstance(extender, dict):
        reach = extender.get("range")
        if isinstance(reach, (int, float)) and reach > 0:
            stats["extenderRange"] = int(reach)
    return stats, combat, re, defn.get("kind", "land")


def use_ttw_def(pieces, defs, by_name, name, def_id=None, record=None, side="both", kind_hint=None):
    defn = defs.get(def_id) if def_id else None
    if defn is None:
        matches = by_name.get(name, [])
        if len(matches) == 1:
            def_id, defn = matches[0]
        elif len(matches) > 1:
            kinds = [item for item in matches if item[1].get("kind") == (record or {}).get("kind")]
            if len(kinds) == 1:
                def_id, defn = kinds[0]
    if defn is None:
        pieces.add("ttw", name, side=side, kind=kind_hint or (record or {}).get("kind") or "marker",
                   combat=False, re=0.0, stats={"synthetic": True})
        return False
    stats, combat, re, kind = ttw_def_meta(def_id, defn, record)
    if record is not None and record.get("side"):
        side = record["side"]
    pieces.add("ttw", name, side=side, kind=kind_hint or kind, combat=combat, re=re, stats=stats)
    return True


def ttw_units(pack, pieces):
    defs, by_name = ttw_catalog(pack)
    opening = pack["opening"]
    markers = opening.get("rvgkMarkers", {})
    rows = []
    for key, record in opening["units"].items():
        def_id = record.get("definition")
        defn = defs.get(def_id)
        if not defn:
            raise ValueError(f"TTW 初设单位缺少定义：{key} {def_id}")
        name = defn["name"]
        use_ttw_def(pieces, defs, by_name, name, def_id, record)
        row = {"side": record["side"], "ref": name, "source_db": "ttw"}
        notes = []
        if record.get("hex"):
            row["at"] = parse_hex(record["hex"], f"TTW unit {key}", work="third-winter")
        else:
            box = str(record.get("rvgkBox", ""))
            marker_key = box.lower()
            if marker_key not in markers:
                raise ValueError(f"TTW 盒内单位缺少 RVGK 标记落点：{key} {box}")
            # RVGK 盒内单位离图：保留结构化盒号，不把标记格写成盘面位置。
            row["rvgkBox"] = box
            notes.append(f"RVGK 盒 {box}（Ready）")
        if record.get("formation"):
            notes.append(f"编队: {record['formation']}")
        if notes:
            row["note"] = "；".join(notes)
        rows.append(row)
    return rows


def ttw_air(pack, pieces):
    defs, by_name = ttw_catalog(pack)
    opening = pack["opening"]
    rows = []
    for piece in opening.get("pieces", []):
        def_id = piece.get("definition")
        defn = defs.get(def_id)
        if not defn:
            raise ValueError(f"TTW 初设飞机缺少定义：{piece}")
        name = defn["name"]
        use_ttw_def(pieces, defs, by_name, name, def_id, {"side": piece["side"], "kind": "aircraft", "combat": False, "printedRe": None})
        loc = piece.get("location", {})
        if loc.get("kind") != "hex":
            raise ValueError(f"TTW 初设落盘飞机位置未知：{piece}")
        rows.append({"side": piece["side"], "ref": name, "entry": "hex",
                     "hex": canonical_hex("third-winter", loc["hex"], f"TTW air {name}"),
                     "reduced": bool(piece.get("reduced", False)),
                     "note": "初设落盘", "source_db": "ttw"})
    for piece in opening.get("pool", []):
        def_id = piece.get("definition")
        defn = defs.get(def_id)
        if not defn:
            raise ValueError(f"TTW 初设飞机池缺少定义：{piece}")
        name = defn["name"]
        use_ttw_def(pieces, defs, by_name, name, def_id, {"side": piece["side"], "kind": "aircraft", "combat": False, "printedRe": None})
        rows.append({"side": piece["side"], "ref": name, "entry": "pool",
                     "reduced": bool(piece.get("reduced", False)),
                     "note": "初设离图池", "source_db": "ttw"})
    return rows


def ttw_markers(pack, pieces):
    opening = pack["opening"]
    rows = []

    def add(ref, side, hex_text, count=1, note=None):
        pieces.add("ttw", ref, side=side, kind="marker", combat=False, re=0.0)
        row = {"ref": ref, "side": side, "at": parse_hex(hex_text, f"TTW marker {ref}", work="third-winter"), "source_db": "ttw"}
        if count != 1:
            row["count"] = int(count)
        if note:
            row["note"] = note
        rows.append(row)

    for base in opening.get("airBases", []):
        add(f"Airbase Strength {int(base['level'])}", base["side"], base["hex"])
    for hog in opening.get("hedgehogs", []):
        add(f"Hedgehog {int(hog['level'])}", hog["side"], hog["hex"])
    for dump in opening.get("dumps", {}).values():
        if dump.get("location") != "on-map":
            continue
        add("Supply Point", dump["side"], dump["hex"], count=int(dump.get("tokens", 1)))
    for railhead in opening.get("railheads", []):
        if isinstance(railhead, str):
            add("Railhead", "soviet", railhead)
        else:
            add("Railhead", railhead["side"], railhead["hex"])
    for marker_id, hex_text in sorted(opening.get("rvgkMarkers", {}).items()):
        number = marker_id.rsplit("-", 1)[-1]
        add(f"RVGK-{number} Marker", "soviet", hex_text)
    return rows


def ttw_arrival_piece(pieces, defs, by_name, row, block_side):
    ref = row.get("ref")
    if not ref:
        return
    def_id = row.get("definition")
    defn = defs.get(def_id) if def_id else None
    if defn is None and not def_id:
        matches = by_name.get(ref, [])
        if len(matches) == 1:
            def_id, defn = matches[0]
    side = row.get("side") or block_side
    if defn is not None:
        stats, combat, re, kind = ttw_def_meta(def_id, defn, None)
        pieces.add("ttw", ref, side=side, kind=kind, combat=combat, re=re, stats=stats)
        return
    counter_kind = str(row.get("counterKind") or "").lower()
    markerish = counter_kind in {"marker", "supply", "transport", "air-army-hq"} or ref in {
        "Supply Point", "Sov Reserve", "Supply Extender - Truck 20MP", "4th Ukr Arty Ready",
        "8th Air Army HQ Marker",
    }
    if not markerish:
        raise ValueError(f"TTW 到达条目缺少定义且不是标记类：{ref!r} {def_id!r}")
    pieces.add("ttw", ref, side=side, kind="marker", combat=False, re=0.0, stats={"synthetic": True})


def ttw_arrivals(pack, pieces):
    defs, by_name = ttw_catalog(pack)
    schedule = pack["view"]["reinforcement"]["schedule"]
    groups = {}
    for turn_key, block in schedule.items():
        turn = int(turn_key)
        for side in ("axis", "soviet"):
            for row in block.get(side, []):
                ttw_arrival_piece(pieces, defs, by_name, row, side)
                op = row.get("operation") or {}
                phase = "withdraw" if op.get("kind") == "withdraw" or row.get("sourceChannel") == "withdraw" else "reinforce"
                channel = str(row.get("sourceChannel", ""))
                key = (turn, str(row.get("date", "")), side, channel, phase)
                if key not in groups:
                    groups[key] = {
                        "turn": turn, "phase": phase, "side": side, "channel": channel,
                        "date": str(row.get("date", "")), "raw_date": row.get("sourceDate"),
                        "entries": [], "source_db": "ttw",
                    }
                entry = {k: v for k, v in row.items()
                         if k not in {"turn", "side", "date", "sourceDate", "sourceChannel", "row", "id", "entry"}}
                groups[key]["entries"].append(entry)
    blocks = list(groups.values())
    blocks.sort(key=lambda b: (b["turn"], b["side"], b["channel"], b["phase"]))
    return blocks


# ---------- TFB ----------

def tfb_is_air(definition):
    front = definition.get("front") or {}
    return definition.get("combat_category") == "air" or front.get("air_combat") not in (None, "")


def tfb_meta(counter):
    definition = counter.get("definition", {})
    front = definition.get("front") or {}
    back = definition.get("back") or {}
    air = tfb_is_air(definition)
    stats = {
        "id": str(definition.get("id", "")),
        "type": definition.get("type"),
        "nation": definition.get("nation"),
        "number": definition.get("number"),
        "RE": definition.get("RE"),
        "front": {k: front.get(k) for k in AIR_FIELDS if k in front},
        "back": {k: back.get(k) for k in AIR_FIELDS if k in back},
        "abilities": list(definition.get("abilities", [])),
        "combatCategory": definition.get("combat_category"),
        "faction": definition.get("faction"),
        "air_type": definition.get("air_type"),
        "air_group": definition.get("air_group"),
        "carry_sp": definition.get("carry_sp"),
        "capacity": definition.get("capacity"),
        "sourceWork": counter.get("sourceWork", "tfb"),
    }
    # §12.5c-A：编队归属是印面事实（TFB counter 定义带 formation），只给有归属的件写键。
    formation = str(definition.get("formation", "") or "").strip()
    if formation:
        stats["formation"] = formation
    if air:
        stats["airCombat"] = parse_int_opt(front.get("air_combat"))
        stats["bombing"] = parse_int_opt(front.get("bombing"))
        stats["airCombatBack"] = parse_int_opt(back.get("air_combat"))
        stats["bombingBack"] = parse_int_opt(back.get("bombing"))
    combat = (not air) and front.get("A") is not None
    re = 0.0 if air else parse_re(definition.get("RE"))
    # §13.1b：司令部归一并补印面投送距离，口径与作品层 `works/tfb/runtime/match.gd::_hq_throw_range` 一致：
    #   方面军（type=="Front"）的 `command_radius` 是 10 格指挥半径（3.3a），不是普通投送范围，故不给印值；
    #   其余 HQ 战斗面取 `front.hq_range`、缺值回落 `command_radius`；移动面取 `back.hq_range`，
    #   缺值再读 `back.note` 的“背面 N-…”首数，最后回落 `command_radius`。
    if str(definition.get("combat_category", "")) == "hq":
        stats["kind"] = "hq"
        if str(definition.get("type", "")) != "Front":
            radius = definition.get("command_radius")
            fallback = int(radius) if isinstance(radius, (int, float)) and int(radius) > 0 else None
            combat_range = face_hq_range(front)
            if combat_range is None:
                combat_range = fallback
            move_range = face_hq_range(back)
            if move_range is None:
                move_range = note_hq_range(back)
            if move_range is None:
                move_range = fallback
            if combat_range is not None or move_range is not None:
                stats["dropRange"] = combat_range
                stats["moveDropRange"] = move_range
    return stats, combat, re, "aircraft" if air else "unit"


def use_tfb_ref(pieces, counters, name, side="both"):
    counter = counters.get(name)
    if not counter:
        raise ValueError(f"TFB 引用缺少算子定义：{name!r}")
    stats, combat, re, kind = tfb_meta(counter)
    pieces.add("tfb", name, side=side, kind=kind, combat=combat, re=re, stats=stats)


def load_tfb(slug):
    base = ROOT / "works/tfb/scenarios" / slug
    return {
        "meta": read(base / "meta.json"), "setup": read(base / "setup.json"),
        "reinforcements": read(base / "reinforcements.json"),
        "objectives": read(base / "objectives.json"), "runtime": read(base / "runtime.json"),
    }


def tfb_units(tfb, counters, pieces):
    rows = []
    for raw in tfb["setup"]["units"]:
        name = raw["ref"]
        use_tfb_ref(pieces, counters, name, raw.get("side", "both"))
        if not isinstance(raw.get("at"), dict):
            raise ValueError(f"TFB 初设单位缺 at：{name} {raw}")
        row = {"side": raw["side"], "ref": name, "at": parse_hex(raw["at"], f"TFB unit {name}", work="tfb"), "source_db": "tfb"}
        if raw.get("note"):
            row["note"] = raw["note"]
        if raw.get("src"):
            row["src"] = raw["src"]
        rows.append(row)
    return rows


def tfb_air(tfb, counters, pieces):
    rows = []
    for raw in tfb["setup"]["air_units"]:
        name = raw["ref"]
        use_tfb_ref(pieces, counters, name, raw.get("side", "soviet"))
        row = dict(raw)
        row["source_db"] = "tfb"
        rows.append(row)
    return rows


def tfb_markers(tfb, counters, pieces):
    setup = tfb["setup"]
    rows = []

    def add(ref, side, printed, count=1, note=None):
        pieces.add("tfb", ref, side=side, kind="marker", combat=False, re=0.0)
        row = {"ref": ref, "side": side, "at": parse_hex(printed, f"TFB marker {ref}", work="tfb"), "source_db": "tfb"}
        if count != 1:
            row["count"] = int(count)
        if note:
            row["note"] = note
        rows.append(row)

    features = setup.get("features", {})
    for key, value in features.items():
        if not isinstance(value, list):
            continue
        match_air = re.match(r"^(axis_)?level(\d+)_air_bases$", key)
        match_hog = re.match(r"^(axis_)?hogs_level(\d+)$", key)
        if match_air:
            side = "axis" if match_air.group(1) else "soviet"
            ref = f"Airbase Strength {int(match_air.group(2))}"
        elif match_hog:
            side = "axis" if match_hog.group(1) else "soviet"
            ref = f"Hedgehog {int(match_hog.group(2))}"
        else:
            continue
        for hex_text in value:
            add(ref, side, hex_text)
    supply = setup.get("supply", {})
    for hex_text in supply.get("railheads", []):
        add("Railhead", "axis", hex_text, note="TFB 初设铁路端头")
    marker = setup.get("markers", {})
    if marker.get("agn_marker"):
        pieces.add("tfb", "AGN Marker", side="axis", kind="marker", combat=False, re=0.0)
        rows.append({"ref": "AGN Marker", "side": "axis",
                     "at": parse_hex(marker["agn_marker"], "TFB AGN marker", work="tfb"), "source_db": "tfb"})
    # TFB 空军集团军 HQ 标记：印刷格固定落盘，写“任选/范围内”的留待玩家摆放（同 TFB opening.gd 口径）。
    pending_air = []
    raw_air = marker.get("air_army_markers", {})
    if isinstance(raw_air, dict):
        for army, spec in sorted(raw_air.items(), key=lambda item: str(item[0])):
            text = str(spec).strip()
            if HEX_RE.match(text):
                ref = f"{army} Air Army HQ Marker"
                pieces.add("tfb", ref, side="soviet", kind="air-army-hq", combat=False, re=0.0,
                           stats={"id": f"tfb-air-army-hq:{army}", "army": str(army),
                                  "label": f"{army} Air Army HQ", "sourceWork": "tfb"})
                rows.append({"ref": ref, "side": "soviet", "kind": "air-army-hq", "army": str(army),
                             "at": parse_hex(text, f"TFB air army HQ {army}", work="tfb"), "source_db": "tfb"})
            else:
                pending_air.append({"army": str(army), "placement": text, "reason": "player-choice"})
    return rows, pending_air


def tfb_setup_extras(tfb):
    """保留 TFB 初设中依赖运行时 seed/编成展开的条目，位置同步投影到联动封版。"""
    setup = tfb["setup"]
    alerts = []
    for raw in setup.get("random_alerts", []):
        row = dict(raw)
        row["source_db"] = "tfb"
        if isinstance(row.get("hex"), str) and row["hex"].strip():
            row["hex"] = canonical_hex("tfb", row["hex"], "TFB random alert")
        alerts.append(row)
    groups = []
    for raw in setup.get("formation_groups", []):
        row = dict(raw)
        row["source_db"] = "tfb"
        if isinstance(row.get("hex"), str) and row["hex"].strip():
            row["hex"] = canonical_hex("tfb", row["hex"], "TFB formation group")
        groups.append(row)
    return {
        "tfbRandomAlerts": json.loads(json.dumps(alerts)),
        "tfbFormationGroups": json.loads(json.dumps(groups)),
    }


def tfb_arrival_pieces(blocks, counters, pieces):
    for block in blocks:
        block_side = block.get("side") or "both"
        for entry in block.get("entries", []):
            ref = entry.get("ref")
            if isinstance(ref, str) and ref:
                use_tfb_ref(pieces, counters, ref, entry.get("side") or block_side)


def tfb_dead_pile(tfb, counters, pieces):
    rows = []
    for raw in tfb["setup"].get("dead_pile", {}).get("units", []):
        if not isinstance(raw, dict) or not raw.get("ref"):
            continue
        use_tfb_ref(pieces, counters, raw["ref"], raw.get("side", "both"))
        row = dict(raw)
        row["source_db"] = "tfb"
        rows.append(row)
    return rows


# ---------- Crimea ----------

def load_crimea():
    base = ROOT / "works/crimea/scenarios/05-cross-of-iron"
    return {"scenario": read(base / "scenario.json"), "data": read(base / "data.json"),
            "runtime": read(base / "runtime.json")}


def crm_side(piece):
    faction = str(((piece or {}).get("profile") or {}).get("faction", "")).upper()
    if faction == "SOV":
        return "soviet"
    if faction == "AXIS":
        return "axis"
    return "both"


def crm_is_air(piece):
    profile = piece.get("profile") or {}
    front = profile.get("front") or {}
    return (piece.get("category") == "air" or piece.get("combat_category") == "air"
            or profile.get("combat_category") == "air" or front.get("air_combat") not in (None, ""))


def crm_meta(piece):
    profile = piece.get("profile") or {}
    front = profile.get("front") or {}
    back = profile.get("back") or {}
    air = crm_is_air(piece)
    stats = {
        "id": str(profile.get("id", piece.get("id", ""))),
        "type": profile.get("type"),
        "nation": profile.get("nation"),
        "number": profile.get("number"),
        "RE": profile.get("RE"),
        "front": {k: front.get(k) for k in AIR_FIELDS if k in front},
        "back": {k: back.get(k) for k in AIR_FIELDS if k in back},
        "category": piece.get("category"),
        "combatCategory": piece.get("combat_category") or profile.get("combat_category"),
        "types": piece.get("types"),
        "abilities": list(profile.get("abilities", [])),
        "faction": profile.get("faction"),
        "air_type": profile.get("air_type"),
        "air_group": profile.get("air_group"),
        "defensiveOnly": profile.get("defensiveOnly"),
        "hq_kind": profile.get("hq_kind"),
        "carry_sp": profile.get("carry_sp"),
        "capacity": profile.get("capacity"),
    }
    # §12.5c-A：编队归属（克里米亚源库只有 22.Pz / 19.Tk 两个编队带此字段）。
    formation = str(profile.get("formation", "") or "").strip()
    if formation:
        stats["formation"] = formation
    if air:
        stats["airCombat"] = parse_int_opt(front.get("air_combat"))
        stats["bombing"] = parse_int_opt(front.get("bombing"))
        stats["airCombatBack"] = parse_int_opt(back.get("air_combat"))
        stats["bombingBack"] = parse_int_opt(back.get("bombing"))
    combat = (not air) and front.get("A") is not None
    re = 0.0 if air else parse_re(profile.get("RE"))
    # 司令部归一与投送印值，口径同作品层 `works/crimea/runtime/match.gd::_hq_throw_range`：
    #   战斗面取 `front.hq_range`（形如“8-0”，取前半）、移动面取 `back.hq_range`，缺值回落 `command_radius`。
    if str(stats.get("combatCategory") or "") == "hq":
        stats["kind"] = "hq"
        radius = profile.get("command_radius")
        fallback = int(radius) if isinstance(radius, (int, float)) and int(radius) > 0 else None
        combat_range = face_hq_range(front)
        if combat_range is None:
            combat_range = fallback
        move_range = face_hq_range(back)
        if move_range is None:
            move_range = fallback
        if combat_range is not None or move_range is not None:
            stats["dropRange"] = combat_range
            stats["moveDropRange"] = move_range
    return stats, combat, re, "aircraft" if air else "unit"


def crm_piece_lookup():
    doc = read(ROOT / "works/crimea/data/source/units.json")
    by_name = {}
    for piece in doc["pieces"]:
        by_name.setdefault(piece["name"], piece)
    return by_name


def use_crm_ref(pieces, lookup, name, side="both"):
    piece = lookup.get(name)
    if not piece:
        raise ValueError(f"CRIMEA 引用缺少算子定义：{name!r}")
    stats, combat, re, kind = crm_meta(piece)
    if side == "both":
        side = crm_side(piece)
    pieces.add("crimea", name, side=side, kind=kind, combat=combat, re=re, stats=stats)


def crm_units(crm, lookup, pieces, drop_refs=()):
    rows = []
    for raw in crm["data"]["setup"]["units"]:
        name = raw["ref"]
        if name in drop_refs:
            continue
        side = raw.get("side") or crm_side(lookup.get(name))
        use_crm_ref(pieces, lookup, name, side)
        row = {"side": side, "ref": name, "at": parse_hex(raw["at"], f"CRM unit {name}", work="crimea"),
               "source_db": "crimea"}
        if raw.get("note"):
            row["note"] = raw["note"]
        if raw.get("src"):
            row["src"] = raw["src"]
        rows.append(row)
    return rows


def crm_air(crm, lookup, pieces):
    rows = []
    for raw in crm["data"]["setup"]["air"]:
        name = raw["ref"]
        side = raw.get("side") or crm_side(lookup.get(name))
        use_crm_ref(pieces, lookup, name, side)
        row = dict(raw)
        row["side"] = side
        row["source_db"] = "crimea"
        rows.append(row)
    return rows


def crm_markers(crm, lookup, pieces):
    rows = []
    for raw in crm["data"]["setup"]["markers"]:
        name = raw["ref"]
        side = raw.get("side") or crm_side(lookup.get(name))
        lookup_piece = lookup.get(name)
        if lookup_piece:
            stats, _combat, _re, _kind = crm_meta(lookup_piece)
            pieces.add("crimea", name, side=side, kind="marker", combat=False, re=0.0, stats=stats)
        else:
            pieces.add("crimea", name, side=side, kind="marker", combat=False, re=0.0)
        row = dict(raw)
        row["side"] = side
        row["at"] = parse_hex(raw["at"], f"CRM marker {name}", work="crimea")
        row["source_db"] = "crimea"
        rows.append(row)
    return rows


def crm_pools(crm, lookup, pieces):
    pools = crm["data"]["setup"].get("pools", {})
    for section in ("alert", "air", "markers"):
        for raw in pools.get(section, []):
            name = raw.get("ref")
            if not name:
                continue
            side = raw.get("side") or crm_side(lookup.get(name))
            if section == "markers" and name not in lookup:
                pieces.add("crimea", name, side=side, kind="marker", combat=False, re=0.0)
            else:
                use_crm_ref(pieces, lookup, name, side)
    return json.loads(json.dumps(pools))


def crm_arrivals(crm, lookup, pieces):
    blocks = []
    for raw in crm["data"].get("arrivals", []):
        block = dict(raw)
        block["source_db"] = "crimea"
        for entry in block.get("entries", []):
            ref = entry.get("ref")
            if isinstance(ref, str) and ref:
                side = entry.get("side") or block.get("side") or crm_side(lookup.get(ref))
                use_crm_ref(pieces, lookup, ref, side)
        blocks.append(block)
    return blocks


def transfer_arrival_block(turn_dates, pieces, lookup, ref, side, date, raw_date, note, printed):
    """合并规则造成的转隶到达块：原表记在他作，本作只记「何时抵达何处」。

    channel 与 CRM 05/06 数据的塞瓦斯托波尔到达同为 `Sevastopol`，落点给印刷格 `at`（F 图），
    结算时仍由玩家在塞瓦斯托波尔两格中选一格；`steps_lost` 记印刷表的减一阶。
    """
    if date not in turn_dates:
        raise ValueError(f"转隶到达日期 {date} 不在回合日程：{ref}")
    use_crm_ref(pieces, lookup, ref, side)
    return {
        "turn": turn_dates.index(date) + 1,
        "phase": "reinforce",
        "side": side,
        "channel": "Sevastopol",
        "date": date,
        "raw_date": raw_date,
        "entries": [{"ref": ref, "note": note, "steps_lost": 1}],
        "source_db": "crimea",
        "at": parse_hex(printed, f"转隶到达 {ref}", work="crimea"),
    }


def assemble(title, opening_id, map_id, start, end, turns, first_side, setup_order, turn_dates,
             units, air, markers, arrivals, pieces, pieces_obj, initial_control, objectives,
             weather, transfers, choices, notes, known_issues, extras, scenario_refs, first_weather_meta):
    blocks = sorted(arrivals, key=lambda b: (str(b.get("date", "")), str(b.get("side", "")),
                                             str(b.get("source_db", "")), str(b.get("channel", "")),
                                             str(b.get("phase", ""))))
    # 校验到达块 turn 与统一回合日期一致
    index_by_date = {date: i + 1 for i, date in enumerate(turn_dates)}
    for block in blocks:
        date = str(block.get("date", ""))
        if date not in index_by_date:
            raise ValueError(f"{opening_id}: 到达日期 {date} 不在回合日程")
        if int(block.get("turn", index_by_date[date])) != index_by_date[date]:
            raise ValueError(f"{opening_id}: 到达块 turn {block.get('turn')} 与日期 {date} 不符")
        block["turn"] = index_by_date[date]
    setup = {
        "units": units, "air": air, "markers": markers,
        "notes": notes,
        "totals": {
            "units": len(units),
            "air": len(air),
            "markers": len(markers),
            "arrivalBlocks": len(blocks),
        },
    }
    setup.update(extras)
    meta = {
        "id": f"{map_id}/{opening_id}",
        "openingId": opening_id,
        "mapId": map_id,
        "title": title,
        "start": start,
        "end": end,
        "turns": turns,
        "firstSide": first_side,
        "setupOrder": setup_order,
        "scenarios": scenario_refs,
        "weather": first_weather_meta,
        "counts": {
            "units": len(units),
            "air": len(air),
            "markers": len(markers),
            "pieces": len(pieces),
            "arrivalBlocks": len(blocks),
        },
        "combinedChoices": choices,
        "knownIssues": known_issues,
    }
    return {
        "meta": meta,
        "setup": setup,
        "pieces": pieces,
        "arrivals": blocks,
        "turnDates": turn_dates,
        "initialControl": initial_control,
        "objectives": objectives,
        "transfers": transfers,
        "weather": weather,
    }


# ---------- TTW frames ----------

def load_ttw(scenario):
    base = ROOT / "works/third-winter/data/packs"
    if scenario == "01":
        return read(base / "01-opening-data.json")
    return read(base / "02-opening-data.json")


def ttw_turn_dates(pack):
    dates = pack["view"]["turnDates"]
    return [str(d) for d in dates]


def ttw_initial_control(pack):
    out = []
    for hex_text, side in pack["opening"].get("hexControl", {}).items():
        out.append({"work": "third-winter",
                    "hex": canonical_hex("third-winter", hex_text, "TTW hexControl"), "side": side})
    return out


def ttw_extras(pack):
    opening = pack["opening"]
    return {
        "ttwFortresses": json.loads(json.dumps(opening.get("fortresses", []))),
        "ttwRvgkMarkers": json.loads(json.dumps(opening.get("rvgkMarkers", {}))),
        "ttwKampfgruppeMarkers": json.loads(json.dumps(opening.get("kgMarkers", {}))),
        "ttwSetupChoices": json.loads(json.dumps(opening.get("setupChoices", []))),
    }


# ---------- 三个开局 ----------

def build_tfb_ttw_september():
    load_board_sources("tfb-ttw")
    ttw = load_ttw("01")
    tfb = load_tfb("01-red-army-resurgent")
    tt_dates = ttw_turn_dates(ttw)
    tfb_dates = [str(d) for d in tfb["runtime"]["turnDates"]]
    if tt_dates != tfb_dates:
        raise ValueError("TFB 01 与 TTW 01 回合日期不一致")
    counters_all = read(ROOT / "works/tfb/data/counters.json")["definitions"]
    counters = dict(counters_all)
    counters.update(read(ROOT / "works/tfb/data/counters.json").get("borrowedByScenario", {}).get("01-red-army-resurgent", {}))
    pieces = Pieces()
    units = ttw_units(ttw, pieces) + tfb_units(tfb, counters, pieces)
    air = ttw_air(ttw, pieces) + tfb_air(tfb, counters, pieces)
    tfb_marker_rows, tfb_pending_air = tfb_markers(tfb, counters, pieces)
    markers = ttw_markers(ttw, pieces) + tfb_marker_rows
    arrivals = ttw_arrivals(ttw, pieces) + [dict(b, source_db="tfb") for b in tfb["reinforcements"]]
    tfb_arrival_pieces(tfb["reinforcements"], counters, pieces)
    dead_tfb = tfb_dead_pile(tfb, counters, pieces)
    extras = ttw_extras(ttw)
    extras.update(tfb_setup_extras(tfb))
    extras.update({
        "tfbPendingAirMarkers": tfb_pending_air,
        "tfbMarkers": {k: v for k, v in tfb["setup"].get("markers", {}).items() if k not in ("ags_marker", "partisans_raw")},
        "tfbPartisanSetup": {
            "sites": tfb["setup"].get("markers", {}).get("partisans_hexes", []),
            "pool": tfb["setup"].get("markers", {}).get("partisan_pool", []),
            "faceDown": tfb["setup"].get("markers", {}).get("partisans_face_down", False),
            "activateOn": tfb["setup"].get("markers", {}).get("partisans_activate_on", []),
            "note": "TFB 3.7a/b：初设不预抽；运行时按 seed 无放回抽 6 枚面朝下放置",
        },
        "tfbSupply": json.loads(json.dumps(tfb["setup"].get("supply", {}))),
        "tfbAirUnresolved": json.loads(json.dumps(tfb["setup"].get("air_unresolved", []))),
        "tfbDeadPile": dead_tfb,
        "tfbPools": json.loads(json.dumps(tfb["setup"].get("pools", {}))),
        "tfbRvgkBoxes": json.loads(json.dumps(tfb["setup"].get("rvgk_boxes", {}))),
    })
    notes = [
        "TFB §4.1：TTW 地图置于 TFB 地图上方（M 接缝两印刷格号共享世界格）。",
        "TFB §4.1：不使用 AGS 标志，故 tfbMarkers 不保留 ags_marker；AGN 标记按 TFB 01 初设 B25.35 落盘。",
        "TFB §4.1：补员与 SP 留在各自地图集；各游戏分别结算胜负。",
        "TFB §4.1：每个地图集独立掷天气；首回合 TFB/TTW 均为 Dry / Normal Flight。",
        "TFB §4.1：游击队初设按 TFB 3.7a 运行时从算子池无放回抽 6 枚面朝下放置，不进入 setup.units 固定表。",
        "TFB §4.1：同名/同编号的 Ge HQ 54 Corps 等按各自作品初设各保留一份（规则未要求二选一）。",
    ]
    known = [
        "TFB 01 有 1 个 air_unresolved（见 tfbAirUnresolved）；不进入 setup.air。",
        "TFB §4.1 的跨图铁路、轴心战略铁路、RVGK 互转、航空队 60 格、天气分区与方面军边界规则由 rules/tfb_third_winter.gd 与后续回合驱动承接。",
    ]
    objectives = {
        "terminal": {"turn": 63, "date": "1944-04-26"},
        "tfb": tfb["objectives"],
        "thirdWinter": ttw["campaign"]["vp"],
        "result": "two-games",
        "note": "TFB §4.1：各游戏单独结算胜负；一局胜另一局负是可能的。",
    }
    weather = {
        "mode": "per-map",
        "note": "TFB §4.1：每地图集为独立天气区；首回合均不掷，使用剧本给定值。",
        "groups": {
            "tfb": {"maps": ["A", "B", "C", "D"], "roll": "separate",
                    "initial": {"ground": "dry", "flight": "normal"},
                    "note": "26 Sep 1943：Dry / Normal Flight（TFB 01 runtime.json）。"},
            "third-winter": {"maps": ["A", "B", "C", "D"], "roll": "shared",
                             "initial": {"ground": "dry", "flight": "normal"},
                             "note": "26 Sep 1943：Dry / Normal Flight（TTW 01）。"},
        },
    }
    return assemble(
        "1943-09-26 联合战役（红军再起 + 第聂伯河战役）", "september", "tfb-ttw",
        "1943-09-26", "1944-04-26", 63, "soviet", "axis", tt_dates,
        units, air, markers, arrivals, pieces.finish(), pieces,
        ttw_initial_control(ttw), objectives, weather, [], [],
        notes, known, extras,
        {"tfb": "01-red-army-resurgent", "third-winter": "01-dnepr-battles"},
        {"tfb": {"ground": "dry", "flight": "normal"}, "third-winter": {"ground": "dry", "flight": "normal"}},
    )


def build_tfb_ttw_january():
    load_board_sources("tfb-ttw")
    ttw = load_ttw("02")
    tfb = load_tfb("02-liberation-offensive")
    tt_dates = ttw_turn_dates(ttw)
    tfb_dates = [str(d) for d in tfb["runtime"]["turnDates"]]
    if tt_dates != tfb_dates:
        raise ValueError("TFB 02 与 TTW 02 回合日期不一致")
    counters_all = read(ROOT / "works/tfb/data/counters.json")["definitions"]
    counters = dict(counters_all)
    counters.update(read(ROOT / "works/tfb/data/counters.json").get("borrowedByScenario", {}).get("02-liberation-offensive", {}))
    pieces = Pieces()
    units = ttw_units(ttw, pieces) + tfb_units(tfb, counters, pieces)
    air = ttw_air(ttw, pieces) + tfb_air(tfb, counters, pieces)
    tfb_marker_rows, tfb_pending_air = tfb_markers(tfb, counters, pieces)
    markers = ttw_markers(ttw, pieces) + tfb_marker_rows
    arrivals = ttw_arrivals(ttw, pieces) + [dict(b, source_db="tfb") for b in tfb["reinforcements"]]
    tfb_arrival_pieces(tfb["reinforcements"], counters, pieces)
    dead_tfb = tfb_dead_pile(tfb, counters, pieces)
    extras = ttw_extras(ttw)
    extras.update(tfb_setup_extras(tfb))
    extras.update({
        "tfbPendingAirMarkers": tfb_pending_air,
        "tfbMarkers": {k: v for k, v in tfb["setup"].get("markers", {}).items() if k not in ("ags_marker", "partisans_raw")},
        "tfbPartisanSetup": {
            "sites": tfb["setup"].get("markers", {}).get("partisans_hexes", []),
            "pool": tfb["setup"].get("markers", {}).get("partisan_pool", []),
            "faceDown": tfb["setup"].get("markers", {}).get("partisans_face_down", False),
            "activateOn": tfb["setup"].get("markers", {}).get("partisans_activate_on", []),
            "note": "TFB 3.7a/b：初设按运行时抽取面朝下游击队",
        },
        "tfbSupply": json.loads(json.dumps(tfb["setup"].get("supply", {}))),
        "tfbAirUnresolved": json.loads(json.dumps(tfb["setup"].get("air_unresolved", []))),
        "tfbDeadPile": dead_tfb,
        "tfbPools": json.loads(json.dumps(tfb["setup"].get("pools", {}))),
        "tfbRvgkBoxes": json.loads(json.dumps(tfb["setup"].get("rvgk_boxes", {}))),
    })
    notes = [
        "TFB §4.1：TTW 地图置于 TFB 地图上方；1944-01-26 开局（TFB 02 + TTW 02）。",
        "TFB §4.1：不使用 AGS 标志；AGN 标记按 TFB 02 初设 B15.35 落盘。",
        "TFB §4.1：补员与 SP 留在各自地图集；各游戏分别结算胜负。",
        "TFB §4.1：每个地图集独立掷天气；首回合 TFB/TTW 均为 Freeze / No Flight，河流冻结。",
        "TFB 02 的 1st Belo 攻势第 3 回合、1st Baltic 第 4 回合，2nd Belo 与 Western 在 Ready 盒由 TFB 规则/到达数据承接。",
    ]
    known = [
        "TFB 02 的 1 个 air_unresolved 与 7 格 Heinrici 静态单位说明保留在 tfbMarkers/tfbAirUnresolved 与 meta。",
        "TFB §4.1 的跨图规则由 rules/tfb_third_winter.gd 与后续回合驱动承接。",
    ]
    objectives = {
        "terminal": {"turn": 27, "date": "1944-04-26"},
        "tfb": tfb["objectives"],
        "thirdWinter": ttw["campaign"]["vp"],
        "result": "two-games",
        "note": "TFB §4.1：各游戏单独结算；TTW 02 开局 VP=2，TFB 02 开局 VP=1。",
    }
    weather = {
        "mode": "per-map",
        "note": "TFB §4.1：每地图集为独立天气区；首回合均不掷，使用剧本给定值。",
        "groups": {
            "tfb": {"maps": ["A", "B", "C", "D"], "roll": "separate",
                    "initial": {"ground": "freeze", "flight": "none", "ice": True},
                    "note": "26 Jan 1944：Freeze / No Flight，河流 Ice（TFB 02 runtime.json）。"},
            "third-winter": {"maps": ["A", "B", "C", "D"], "roll": "shared",
                             "initial": {"ground": "freeze", "flight": "none"},
                             "note": "26 Jan 1944：Freeze / No Flight（TTW 02）。"},
        },
    }
    return assemble(
        "1944-01-26 联合战役（解放攻势 + 诸神黄昏）", "january", "tfb-ttw",
        "1944-01-26", "1944-04-26", 27, "soviet", "axis", tt_dates,
        units, air, markers, arrivals, pieces.finish(), pieces,
        ttw_initial_control(ttw), objectives, weather, [], [],
        notes, known, extras,
        {"tfb": "02-liberation-offensive", "third-winter": "02-gotterdammerung"},
        {"tfb": {"ground": "freeze", "flight": "none"}, "third-winter": {"ground": "freeze", "flight": "none"}},
    )


def build_ttw_crimea_september():
    load_board_sources("ttw-crimea")
    ttw = load_ttw("01")
    crm = load_crimea()
    lookup = crm_piece_lookup()
    tt_dates = ttw_turn_dates(ttw)
    crm_dates = [str(d) for d in crm["data"]["turnDates"]]
    if tt_dates[:len(crm_dates)] != crm_dates:
        raise ValueError("Crimea 05 回合日期与 TTW 01 前 36 回合不一致")
    drop_refs = {"Sov 6 Gd Tk Bde (yellow)"}
    pieces = Pieces()
    units = ttw_units(ttw, pieces) + crm_units(crm, lookup, pieces, drop_refs=drop_refs)
    air = ttw_air(ttw, pieces) + crm_air(crm, lookup, pieces)
    markers = ttw_markers(ttw, pieces) + crm_markers(crm, lookup, pieces)
    # Crimea 05 的 7 块 conditional 全为 4th Ukrainian arrival roll 流程，与 TTW 01 合用时按 §4.1 忽略
    ignored_conditional = crm["data"].get("conditional", [])
    arrivals = ttw_arrivals(ttw, pieces) + crm_arrivals(crm, lookup, pieces)
    # CRM Playbook p.16：111 师 1944-01-05 从第三冬撤出（撤出条目在 TTW 01 OOA），
    # 1944-01-29 抵达塞瓦斯托波尔并减一阶；CRM 05 数据没有这一块，只能在生成器里补。
    arrivals.append(transfer_arrival_block(
        tt_dates, pieces, lookup, "Ge 111 Inf Div", "axis", "1944-01-29", "29 Jan 1944",
        "src: 16-4-3 Inf Div (111, -1 step), appears in Sevastopol. (Transfers from The Third Winter)",
        "F10.04"))
    extras = ttw_extras(ttw)
    extras.update({
        "crimeaPools": crm_pools(crm, lookup, pieces),
        "crimeaNotes": json.loads(json.dumps(crm["data"].get("notes", []))),
        "crimeaRuntime": json.loads(json.dumps(crm["data"].get("runtime", {}))),
        "ignoredCrimeaConditional": {
            "count": len(ignored_conditional),
            "blocks": [{"title": b.get("title"), "channel": b.get("channel"), "note": b.get("note")} for b in ignored_conditional],
            "reason": "Crimea §4.1：与 TTW 合用时忽略所有 4th Ukrainian Front arrival rolls 及苏军 OOA 相关条目；4th Ukrainian 按 TTW 01 OOA。",
        },
    })
    notes = [
        "Crimea §4.1：克里米亚地图置于 TTW 地图 D 下方；消除 4th Ukrainian 以南地图边缘效应。",
        "Crimea §4.1：两图间铁路移动用目的地图集运力；敖德萨盒停用；塞瓦斯托波尔轴占时为轴心补给源。",
        "Crimea §4.1：73/111/336 师为 TTW 撤出单位，强制免费转隶克里米亚，三师均减一阶；到达日期按 CRM Playbook p.16：73 于 1943-12-08、336 于 1944-01-12、111 于 1944-01-29 抵达塞瓦斯托波尔（111 另在 TTW 01 OOA 1944-01-05 撤出）。",
        "Crimea §4.1：与 TTW 01 合用时忽略 CRM 05 的 4th Ukrainian Front arrival rolls 与 conditional（共 7 块），4th Ukrainian 按 TTW 01 OOA。",
        "Crimea §4.1：4-4-6 近卫坦克营(6) 在两游戏 1943-09-26 初设重复：本快照保留 TTW 版（D47.14），删除 CRM 05 版（F59.06）；二选一规则记入 combinedChoices。",
        "Crimea §4.1：胜利使用第三冬条件，另加苏军占领塞瓦斯托波尔两格（F10.04 / F11.05）+2 VP。",
        "Crimea §4.1：F 图单独掷天气，首回合 26 Sep 1943 为 Dry / Normal；与 TTW 天气分区独立。",
    ]
    known = [
        "111 师转隶按 CRM Playbook p.16 落 1944-01-29 抵达塞瓦斯托波尔（-1 step），撤出日 1944-01-05 只记在 TTW 01 OOA 撤出块与 transfers.withdrawalDate；三师的减一阶只写进到达条目 steps_lost 与 transfers.stepsLost，合并运行层尚无步损面状态，落盘不扣步。",
        "Crimea §4.1 的第 17 集团军区域限制、塞瓦斯托波尔撤运、Krim Luftflotte、5 个方面军 HQ/滨海方面军独立姿态与整编同步等由 rules/third_winter_crimea.gd 与后续回合驱动承接。",
        "CRM 05 的 1944-01-01 铁路端头前推与 4th Ukrainian 激活相关条件已由上一批 runtime/reinforcement 逻辑另行承接；本快照只存初始数据与到达表。",
    ]
    transfers = [
        {"division": "73", "fromGroup": "third-winter", "toGroup": "crimea", "mandatory": True,
         "movementCost": 0, "arrivalDate": "1943-12-08", "arrivalRef": "Ge 73 Inf Div",
         "stepsLost": 1, "note": "CRM 05 到达：16-4-3 Inf Div (73,-1 step) from The Third Winter"},
        {"division": "336", "fromGroup": "third-winter", "toGroup": "crimea", "mandatory": True,
         "movementCost": 0, "arrivalDate": "1944-01-12", "arrivalRef": "Ge 336 Inf Div",
         "stepsLost": 1, "note": "CRM 05 到达：14-3-3 Inf Div (336,-1 step) at Sevastopol"},
        {"division": "111", "fromGroup": "third-winter", "toGroup": "crimea", "mandatory": True,
         "movementCost": 0, "arrivalDate": "1944-01-29", "arrivalRef": "Ge 111 Inf Div",
         "stepsLost": 1, "withdrawalDate": "1944-01-05", "ttwWithdrawRef": "Ge 111 Inf Div",
         "note": "CRM Playbook p.16：29 Jan 1944 16-4-3 Inf Div (111,-1 step), appears in Sevastopol. (Transfers from The Third Winter)；TTW 01 OOA 1944-01-05 撤出第三冬"},
    ]
    choices = [{
        "type": "duplicate-unit",
        "rule": "Crimea §4.1：4-4-6 近卫坦克营(6) 出现在两游戏 1943-09-26 开局，二选一",
        "kept": {"group": "third-winter", "ref": "Sov 6 Gd Tk Bde", "hex": "D47.14"},
        "dropped": {"group": "crimea", "ref": "Sov 6 Gd Tk Bde (yellow)", "hex": "F59.06"},
        "default": "third-winter",
    }]
    objectives = {
        "terminal": {"turn": 63, "date": "1944-04-26"},
        "thirdWinter": ttw["campaign"]["vp"],
        "crimeaBonus": {"hexes": ["F10.04", "F11.05"], "vp": 2,
                        "note": "苏军同时控制塞瓦斯托波尔两格 +2 VP；基础胜负用第三冬条件。"},
        "crimeaStandalone": crm["data"].get("objectives", {}),
        "result": "third-winter-plus-sevastopol",
    }
    weather = {
        "mode": "per-map",
        "note": "Crimea §4.1：A-D 共用 TTW 战役天气；F 单独掷天气；首回合均不掷。",
        "groups": {
            "third-winter": {"maps": ["A", "B", "C", "D"], "roll": "shared",
                             "initial": {"ground": "dry", "flight": "normal"},
                             "note": "26 Sep 1943：Dry / Normal Flight（TTW 01）。"},
            "crimea": {"maps": ["F"], "roll": "separate",
                       "initial": {"ground": "dry", "flight": "normal"},
                       "note": "26 Sep 1943：Dry / Normal（CRM 05 meta）。"},
        },
    }
    return assemble(
        "1943-09-26 联合战役（第聂伯河战役 + 铁十字）", "september", "ttw-crimea",
        "1943-09-26", "1944-04-26", 63, "soviet", "axis", tt_dates,
        units, air, markers, arrivals, pieces.finish(), pieces,
        ttw_initial_control(ttw), objectives, weather, transfers, choices,
        notes, known, extras,
        {"third-winter": "01-dnepr-battles", "crimea": "05-cross-of-iron"},
        {"third-winter": {"ground": "dry", "flight": "normal"}, "crimea": {"ground": "dry", "flight": "normal"}},
    )


BUILDERS = {
    "tfb-ttw-september": build_tfb_ttw_september,
    "tfb-ttw-january": build_tfb_ttw_january,
    "ttw-crimea-september": build_ttw_crimea_september,
}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    names = sys.argv[1:] or list(BUILDERS)
    for name in names:
        data = BUILDERS[name]()
        path = OUT / f"{name}.json"
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        counts = data["meta"]["counts"]
        print(f"wrote {path.relative_to(ROOT)}: {counts}")


if __name__ == "__main__":
    main()