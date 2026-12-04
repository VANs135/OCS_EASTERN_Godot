from pathlib import Path
import argparse
import hashlib
import json

RULES = ["phase.reaction"]
PROVIDES = ["opening", "reinforcements", "victory"]
SCENARIO_FILES = ("meta", "setup", "reinforcements", "objectives")
# The TFB scenario booklet assigns A/B to Third Winter and C/D to TFB.
LINKED_BOARDS = {"06-gomel-kiev-offensive": {
    "id": "tfb-ttw", "sources": {"A": "third-winter", "B": "third-winter", "C": "tfb", "D": "tfb"},
}}


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")


def index_counters(directory, source):
    definitions = {}
    marker_copies = []
    # A physical counter present in both the unit table and marker index keeps its unit definition.
    for file in sorted(directory.glob("units_*.json"), key=lambda path: (path.stem == "units_markers", path.name)):
        payload = read(file)
        for row in payload.get("units", payload.get("markers", [])):
            name, counter_id = row["name"], row["id"]
            old = definitions.get(name)
            if old:
                if old["definition"]["id"] != counter_id or file.stem != "units_markers":
                    raise ValueError(f"{source}: ambiguous counter reference {name}")
                marker_copies.append({"ref": name, "sourceFile": file.name, "definition": row})
                continue
            definitions[name] = {"sourceWork": source, "sourceFile": file.name, "definition": row}
    return definitions, marker_copies


def counter_references(setup, orders):
    opening = setup["units"] + setup.get("air_units", [])
    entries = opening + [row for group in orders for row in group["entries"]]
    return {row["ref"] for row in entries if row.get("ref")}


def main():
    parser = argparse.ArgumentParser(description="Import checked TFB data snapshots into the Godot project.")
    parser.add_argument("tfb_counter_library", type=Path)
    parser.add_argument("third_winter_counter_data", type=Path)
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    output = args.project / "works/tfb"
    tfb, marker_copies = index_counters(args.tfb_counter_library / "data", "tfb")
    ttw, _ = index_counters(args.third_winter_counter_data, "third-winter")
    registry = []
    borrowed = {}
    for source in sorted((args.tfb_counter_library / "scenarios").glob("0[1-7]-*")):
        if not source.is_dir():
            continue
        raw_files = {key: (source / (key + ".json")).read_bytes() for key in SCENARIO_FILES}
        docs = {key: json.loads(raw.decode("utf-8-sig")) for key, raw in raw_files.items()}
        meta = docs["meta"]
        missing = counter_references(docs["setup"], docs["reinforcements"]) - tfb.keys()
        if missing - ttw.keys():
            raise ValueError(f"{source.name}: missing counter refs {sorted(missing - ttw.keys())}")
        if missing:
            borrowed[source.name] = {name: ttw[name] for name in sorted(missing)}
        target = output / "scenarios" / source.name
        target.mkdir(parents=True, exist_ok=True)
        hashes = {}
        for key in SCENARIO_FILES:
            filename = key + ".json"
            raw = raw_files[key]
            (target / filename).write_bytes(raw)
            hashes[filename] = hashlib.sha256(raw).hexdigest()
        title = meta.get("title") or meta["name_zh"]
        manifest = {
            "scenarioId": source.name, "workId": "tfb", "name": title, "status": "data-ready",
            "seriesVersion": "4.3", "implementationVersion": 1,
            "requiredSeriesRules": RULES, "provides": PROVIDES, "data": {"sha256": hashes},
        }
        if source.name in LINKED_BOARDS:
            manifest["board"] = LINKED_BOARDS[source.name]
        write(target / "scenario.json", manifest)
        registry.append({"scenarioId": source.name, "number": meta["scenario"],
                         "status": "data-ready", "playable": False})
    if [row["number"] for row in registry] != list(range(1, 8)):
        raise ValueError("TFB scenarios 01–07 must all be present")
    formations = read(args.tfb_counter_library / "data/formation_groups.json")["groups"]
    write(output / "data/counters.json", {
        "version": 1, "definitions": tfb, "markerCopies": marker_copies,
        "formations": formations, "borrowedByScenario": borrowed,
    })
    write(output / "scenarios/registry.json", {"workId": "tfb", "scenarios": registry})


if __name__ == "__main__":
    main()
