"""Import the Third Winter RVGK box contents (scenarios 01, 05, 06) into the packs.

Box composition comes from the scenario book, transcribed item by item into
``ttw-rvgk-box-plan.json`` next to this tool (same wording as
``data/rvgk_boxes.json#scenarios[*].boxes[*].raw``), and is verified here against
the printed ``unit_count`` before anything is written.

Two products:

* ``works/third-winter/data/rvgk-units.json`` — catalog definitions the three
  packs need but do not carry (mostly the eight missing formation markers, plus
  a few standalone divisions). ``scorpion_opening_data.gd`` merges them at read
  time, the same way the transport library is merged.
* the ``rvgkBox`` unit records inside the three packs, carrying no hex.

Scenario 02/03 already include their box contents in ``setup.units`` and are
left untouched.
"""

import argparse
import hashlib
import json
import math
import re
from pathlib import Path

PLAN = Path(__file__).with_name("ttw-rvgk-box-plan.json")
TARGETS = ("01", "02", "03", "05", "06")  # 02/03 read-only: verified, never rewritten
WRITE = ("01", "05", "06")

STUB_COMBAT = {
    "attack": None, "artRange": None, "move": None, "barrage": None, "range": None,
    "aaMod": None, "dropRange": None, "transport": None, "airCombat": None,
    "bombing": None, "defensiveOnly": False,
}

FORMATION_STYLE = {
    # units_formation.json 的 formation_kind -> (category, combatClass, antiTank)
    "tank_corps": ("armor", "armor", 2),
    "guards_tank_corps": ("armor", "armor", 2),
    "mech_corps": ("mech", "mech", 1),
    "guards_mech_corps": ("mech", "mech", 1),
    "cav_corps": ("cav", "other", 0),
    "guards_cav_corps": ("cav", "other", 0),
}


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def library_rows(source):
    rows = {}
    for path in sorted((source / "data").glob("units_*.json")):
        document = read(path)
        for row in document.get("pieces") or document.get("units") or []:
            if row.get("name"):
                rows.setdefault(row["name"], row)
    return rows


def formation_definition(name, row):
    kind = row.get("formation_kind", "")
    if kind not in FORMATION_STYLE:
        raise ValueError(f"{name}: unknown formation kind {kind!r}")
    category, combat_class, anti_tank = FORMATION_STYLE[kind]
    abilities = (["cavalry"] if category == "cav" else []) + (
        ["guard"] if row.get("base_color") == "guards" else []
    )
    return {
        "name": name, "side": "soviet", "kind": "formation", "re": None,
        "sourceId": str(row["id"]), "abilities": abilities, "category": category,
        "hqKind": None, "combatClass": combat_class, "antiTank": anti_tank,
        "combatStats": dict(STUB_COMBAT), "moveStats": dict(STUB_COMBAT),
        "moveProfile": None, "moveFaceProfile": None,
        "faces": {"combat": row["front"]["file"], "move": row["back"]["file"]},
    }


def unit_record(definition_id, definition, box, steps_lost, formation):
    stats = definition.get("combatStats") or {}
    move = definition.get("moveProfile") or {}
    printed_re = 0.0 if definition.get("re") is None else float(definition["re"])
    attack = stats.get("attack") or 0
    artillery = definition.get("kind") == "land" and stats.get("barrage") is not None
    hq = definition.get("kind") == "hq"
    if hq:
        strength = 5
    elif artillery:
        strength = 1  # 4.3 炮兵只按括号值（战斗面 A=(n)）
    else:
        strength = attack
    record = {
        "side": definition["side"], "definition": definition_id, "kind": definition["kind"],
        "combat": definition["kind"] in ("land", "hq"),
        "mobility": move.get("mobility", "leg"), "allowance": int(move.get("allowance") or 0),
        "printedRe": printed_re, "currentRe": printed_re - steps_lost,
        "printedSteps": max(1, math.ceil(printed_re)) if printed_re else 1,
        "stepsLost": steps_lost, "fueled": False,
        "actionRating": int(stats["artRange"]) if stats.get("artRange") is not None else 0,
        "strength": strength, "combatClass": definition.get("combatClass", "other"),
        "antiTank": int(definition.get("antiTank") or 0),
        "abilities": list(definition.get("abilities") or []),
        "attackCapable": bool(
            definition["kind"] == "land" and attack
            and stats.get("defensiveOnly") is not True and not artillery
        ),
        "rvgkBox": box,
    }
    if formation:
        record["formation"] = formation
    if hq:
        record["hqKind"] = definition.get("hqKind")
        record["traceDrawMobility"] = "wheel"
        if stats.get("dropRange") is not None:
            record["headquarters"] = {
                "throwRange": int(stats["dropRange"]), "mobility": "wheel", "kessel": False,
            }
    return record


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Third Winter database directory")
    parser.add_argument("project", type=Path, help="Godot project directory")
    args = parser.parse_args()

    plan = read(PLAN)
    boxes_source = read(args.source / "data/rvgk_boxes.json")["scenarios"]
    data = args.project / "works/third-winter/data"
    pack_paths = {p.stem[:2]: p for p in sorted(
        (args.project / "works/third-winter/data/packs").glob("0*-opening-data.json"))}
    packs = {key: read(pack_paths[key]) for key in TARGETS}
    rows = library_rows(args.source)

    # 1. 逐盒核对原文点数：清单枚数必须与 rvgk_boxes.json 的 unit_count 一致
    composed = {}
    for entry in plan["boxes"]:
        scenario, box, state = entry["scenario"], entry["box"], entry["state"]
        printed = [
            b for b in boxes_source[scenario]["boxes"] if b["box"] == box and b["state"] == state
        ]
        if len(printed) != 1:
            raise ValueError(f"{scenario} {box} {state}: {len(printed)} matching boxes")
        count = int(printed[0]["unit_count"])
        if len(entry["units"]) != count:
            raise ValueError(
                f"{scenario} {box} {state}: plan lists {len(entry['units'])}, book prints {count}")
        composed.setdefault(scenario[:2], []).append((box, entry["units"]))

    # 2. 目录定义：先用九包并集，缺的按 units_formation.json 重建
    union = {}
    for document in packs.values():
        for definition_id, definition in document["view"]["catalog"]["definitions"].items():
            union.setdefault(definition["name"], (definition_id, definition))
    built = {}
    for entries in composed.values():
        for _, names in entries:
            for name in names:
                if name in rows and name not in union:
                    definition = formation_definition(name, rows[name])
                    definition_id = "formation:id:" + str(definition["sourceId"])
                    union[name] = (definition_id, definition)
                    built[definition_id] = definition
                if name not in union:
                    raise ValueError(f"{name}: not in any pack catalog nor in units_formation.json")

    # 3. 三个包的盒内容：先删旧的 rvgkBox 记录，再按清单顺序重排编号写回
    for scenario in WRITE:
        document = packs[scenario]
        units = document["opening"]["units"]
        for unit_id in [k for k, u in units.items() if str(u.get("rvgkBox", "")) != ""]:
            del units[unit_id]
        numbers = [int(m.group(1)) for key in units
                   for m in [re.fullmatch(r"campaign-setup:(\d+)", key)] if m]
        next_id = max(numbers + [0]) + 1
        for box, names in composed.get(scenario, []):
            for name in names:
                definition_id, definition = union[name]
                units[f"campaign-setup:{next_id}"] = unit_record(
                    definition_id, definition, box, int(plan["stepsLost"].get(name, 0)),
                    str(rows.get(name, {}).get("formation") or ""))
                next_id += 1

    # 4. 共享目录库：只收盒内容实际引用的定义
    referenced = {}
    for entries in composed.values():
        for _, names in entries:
            for name in names:
                definition_id, definition = union[name]
                referenced[definition_id] = definition
    library = data / "rvgk-units.json"
    with library.open("w", encoding="utf-8", newline="\n") as output:
        json.dump({
            "source": {
                "plan": "tools/ttw-rvgk-box-plan.json",
                "boxes": "data/rvgk_boxes.json",
                "boxesSha256": digest(args.source / "data/rvgk_boxes.json"),
                "library": "data/units_formation.json",
                "librarySha256": digest(args.source / "data/units_formation.json"),
            },
            "definitions": referenced,
        }, output, ensure_ascii=False, separators=(",", ":"))
        output.write("\n")

    for scenario in WRITE:
        with pack_paths[scenario].open("w", encoding="utf-8", newline="\n") as output:
            json.dump(packs[scenario], output, ensure_ascii=False, separators=(",", ":"))
            output.write("\n")

    print(f"definitions {len(referenced)} (built {len(built)}), boxes "
          f"{sum(len(v) for v in composed.values())}, units "
          f"{sum(len(n) for v in composed.values() for _, n in v)}")


if __name__ == "__main__":
    main()