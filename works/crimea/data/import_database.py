"""Import the verified Crimea JSON and January link snapshot into Godot."""

import argparse
import hashlib
import json
from datetime import datetime
from pathlib import Path


OUTPUT = Path(__file__).resolve().parents[1]
PROFILES = (
    "inf_div", "hq", "transport", "air", "air_army_hq",
    "luftflotte_hq", "formation", "naval", "markers",
)
SCENARIOS = (
    ("01-rite-of-passage", "dry"), ("02-tiger-by-the-tail", "freeze"),
    ("03-eviction-notice", "dry"), ("04-sturgeon-catch", "dry"),
    ("05-cross-of-iron", "dry"), ("06-sword-of-damocles", "freeze"),
    ("07-liberation-offensive", "dry"),
)
TURN_DAYS = (1, 5, 8, 12, 15, 19, 22, 26, 29)


def encode(document):
    return (json.dumps(document, ensure_ascii=False, indent=2) + "\n").encode("utf-8")


def require(condition, message):
    if not condition:
        raise ValueError(message)


class Source:
    def __init__(self, root):
        self.root = root
        self.hashes = {}

    def read(self, path):
        raw = (self.root / path).read_bytes()
        self.hashes[path] = hashlib.sha256(raw).hexdigest()
        return json.loads(raw.decode("utf-8-sig"))

    def optional(self, path, default):
        if not (self.root / path).is_file():
            return default
        return self.read(path)


def index(rows, key):
    result = {row[key]: row for row in rows}
    require(len(result) == len(rows), f"Duplicate {key} in source database")
    return result


def build_units(source):
    master = source.read("data/units.json")
    counters = index(master["pieces"], "id")
    names = index(master["pieces"], "name")
    profiles = []
    for name in PROFILES:
        document = source.read(f"data/units_{name}.json")
        profiles.extend(document["markers" if name == "markers" else "units"])
    stats = index(profiles, "id")
    require(master["count"] == len(counters) and counters.keys() == stats.keys(),
            "Master and profile IDs differ")
    pieces = []
    for key, counter in counters.items():
        profile = stats[key]
        require(counter["name"] == profile["name"], f"Unit name mismatch: {key}")
        pieces.append({**counter, "profile": profile})
    return {
        "pieces": pieces,
        "formations": source.read("data/formation_groups.json"),
        "unique": source.read("data/unique_units.json"),
        "manifest": source.read("data/units_manifest.json"),
    }, names


def turn_dates(start, end):
    result = []
    year, month = int(start[:4]), int(start[5:7])
    while f"{year:04}-{month:02}" <= end[:7]:
        for day in TURN_DAYS:
            date = f"{year:04}-{month:02}-{day:02}"
            if not (month == 2 and day == 29) and start <= date <= end:
                result.append(date)
        year, month = (year + 1, 1) if month == 12 else (year, month + 1)
    return result


def referenced_rows(value):
    if isinstance(value, dict):
        if "ref" in value:
            yield value
        for item in value.values():
            yield from referenced_rows(item)
    elif isinstance(value, list):
        for item in value:
            yield from referenced_rows(item)


def build_scenario(source, slug, ground, names):
    prefix = f"scenarios/{slug}/"
    meta = source.read(prefix + "meta.json")
    setup = source.read(prefix + "setup.json")
    arrivals = source.read(prefix + "reinforcements.json")
    conditional = source.optional(prefix + "reinforcements_conditional.json", {"blocks": []})
    optional = source.optional(prefix + "reinforcements_optional.json", {"blocks": []})
    unresolved = source.optional(prefix + "reinforcements_unresolved.json", {"unresolved": []})
    objectives = source.read(prefix + "objectives.json")
    require(meta["slug"] == slug and meta["scenario"] == int(slug[:2]), f"Bad scenario ID: {slug}")
    require(setup["totals"]["units"] == len(setup["units"]), f"Bad setup count: {slug}")
    require(not setup["unresolved"] and not unresolved["unresolved"], f"Unresolved source rows: {slug}")
    for row in referenced_rows([setup, arrivals, conditional["blocks"], optional["blocks"]]):
        require(row["ref"] in names, f"{slug}: unknown unit or marker {row['ref']}")
    linked_only = meta["turns"] is None
    dates = [meta["start"]] if linked_only else turn_dates(meta["start"], meta["end"])
    if not linked_only:
        require(len(dates) == meta["turns"] and dates[0] == meta["start"] and dates[-1] == meta["end"],
                f"Start/end/turn-track disagreement: {slug}")
        require(all(block["date"] in dates for block in arrivals), f"Off-calendar reinforcement: {slug}")
    for block in arrivals:
        require(block["date"] in turn_dates(block["date"][:7] + "-01", block["date"]),
                f"Invalid printed arrival date: {slug}, {block['date']}")
    pack = {
        "meta": meta, "setup": setup, "objectives": objectives, "turnDates": dates,
        "arrivals": arrivals, "conditional": conditional["blocks"], "optional": optional["blocks"],
        "arrivalNotes": unresolved,
    }
    declaration = {
        "schemaVersion": 1, "scenarioId": slug, "workId": "crimea", "name": meta["title"],
        "status": "declared", "seriesVersion": "4.3", "implementationVersion": 1,
        "requiredSeriesRules": ["ground.terrain-cost", "supply.trace"],
        "provides": ["opening", "map", "oob", "weather", "reinforcements", "victory"],
        "data": {"version": "crimea-verified-v1", "fingerprint": "sha256:" + hashlib.sha256(encode(pack)).hexdigest()},
    }
    if not linked_only:
        declaration["setup"] = {
            "first": setup["meta"]["first_player"], "turns": meta["turns"],
            "firstWeather": {"ground": ground, "flight": "normal"},
        }
    registry = {"scenarioId": slug, "number": meta["scenario"], "name": meta["title"],
                "linkedOnly": linked_only, "playable": False}
    return pack, declaration, registry


def build_january(source, crimea_pieces):
    prefix = "scenarios/06-sword-of-damocles/link_ttw/"
    meta = source.read(prefix + "meta.json")
    setup = source.read(prefix + "setup.json")
    arrivals = source.read(prefix + "reinforcements.json")
    definitions = source.read(prefix + "units_link.json")["pieces"]
    source_manifest = source.read(prefix + "link_manifest.json")
    by_name = index(definitions, "name")
    require(not setup["unresolved"], "January linked setup contains unresolved rows")
    require(len(setup["units"]) == source_manifest["composition"]["combined_units"], "January unit total mismatch")
    for row in setup["units"] + setup["air"]:
        require(row["ref"] in by_name, f"January setup: unknown unit {row['ref']}")
    ttw = source.read("../OCS第三个冬天/data/units.json")["pieces"]
    link_markers = source.read("../OCS克里米亚_第三个冬天联动/data/units_markers.json")["markers"]
    needed = dict.fromkeys(row["ref"] for row in referenced_rows([setup, arrivals]))
    for db, pieces in (("ttw", ttw), ("crm", crimea_pieces), ("linked", link_markers)):
        for piece in pieces:
            name = piece["name"]
            if name in needed and name not in by_name:
                by_name[name] = {**piece, "source_db": piece.get("source_db", db)}
    require(needed.keys() <= by_name.keys(), f"Missing linked references: {sorted(needed.keys() - by_name.keys())}")
    profiles = {row["id"]: row["profile"] for row in crimea_pieces}
    for piece in list(by_name.values()):
        if piece["source_db"] == "crm":
            profile = profiles.get(piece["id"])
            if profile is not None:
                by_name[piece["name"]] = {**piece, "profile": profile}
    index(list(by_name.values()), "id")
    start = datetime.strptime(meta["first_turn"], "%d %b %Y").date().isoformat()
    end = datetime.strptime(meta["last_turn"], "%d %b %Y").date().isoformat()
    dates = turn_dates(start, end)
    require(len(dates) == meta["turns"] and all(row["date"] in dates for row in arrivals),
            "January linked arrival dates disagree with the turn track")
    return {
        "meta": meta, "setup": setup, "arrivals": arrivals, "pieces": list(by_name.values()),
        "turnDates": dates,
        "objectives": source.read(prefix + "objectives.json"),
        "transfers": source_manifest["composition"]["transfer_refs"],
        "weather": source_manifest["weather"],
    }


def build(source):
    unit_data, names = build_units(source)
    out = {"data/source/units.json": unit_data}
    registry = []
    for slug, ground in SCENARIOS:
        pack, declaration, entry = build_scenario(source, slug, ground, names)
        out[f"scenarios/{slug}/scenario.json"] = declaration
        out[f"scenarios/{slug}/data.json"] = pack
        registry.append(entry)
    out["scenarios/registry.json"] = {"schema": "crimea-scenario-registry-v1", "workId": "crimea", "scenarios": registry}
    out["data/source/january-link.json"] = build_january(source, unit_data["pieces"])
    out["data/source-index.json"] = {"source": "OCS克里米亚", "files": source.hashes}
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="path to the OCS克里米亚 database")
    parser.add_argument("--check", action="store_true", help="compare without writing")
    args = parser.parse_args()
    files = build(Source(args.source))
    for name, document in files.items():
        path = OUTPUT / name
        data = encode(document)
        if args.check:
            require(path.is_file() and path.read_bytes().replace(b"\r\n", b"\n") == data, f"Import differs: {name}")
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
    print(f"{len(files)} Crimea files {'verified' if args.check else 'imported'}")


if __name__ == "__main__":
    main()
