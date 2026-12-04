"""Import the checked Third Winter transport faces and missing setup markers."""

import argparse
import copy
import hashlib
import json
from pathlib import Path

# Living scenario book pp. 5, 14, 16, 24 and 44–45. Use printed map coordinates.
SPECIAL_EXTENDERS = {
    "01-dnepr-battles": ["B18.15"],
    "02-gotterdammerung": ["B17.8", "A46.26"],
    "03-red-thunder": ["C41.25", "C27.25"],
    "06-rumanian-finish": ["C41.25", "C27.25"],
}


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Third Winter database directory")
    parser.add_argument("project", type=Path, help="Godot project directory")
    args = parser.parse_args()
    source = args.source / "data/units_transport.json"
    data = args.project / "works/third-winter/data"
    first = read(data / "packs/01-opening-data.json")
    definitions = first["view"]["catalog"]["definitions"]
    transport = {}
    faces = {}
    for row in read(source)["units"]:
        key = "transport:id:" + row["id"]
        side = {"AXIS": "axis", "SOV": "soviet"}[row["faction"]]
        kind = {"Truck": "truck", "Wagon": "leg"}[row["type"]]
        points = int(row["front"]["transport"])
        allowance = int(row["front"]["MA"])
        fallback = "transport:id:tp_003" if kind == "truck" else "transport:id:tp_001"
        counter = copy.deepcopy(definitions.get(key, definitions[fallback]))
        counter.update(name=row["name"], side=side, sourceId=row["id"], transport=points,
                       moveProfile={"mobility": kind, "allowance": allowance},
                       moveFaceProfile={"mobility": kind, "allowance": allowance},
                       faces={"combat": row["front"]["file"], "move": None})
        counter["combatStats"]["move"] = allowance
        counter["combatStats"]["transport"] = points
        transport[key] = counter
        faces[(side, kind, points)] = key

    openings = {}
    for folder in sorted((args.source / "scenarios").glob("0[2-7]-*")):
        path = folder / "setup.json"
        native = read(data / "packs" / f"{folder.name[:2]}-opening-data.json")
        board = set(native["hexIds"])
        units = []
        for row in read(path)["markers"]:
            kind = {"Truck Points": "truck", "Wagon Points": "leg"}.get(row["ref"])
            if kind is None:
                continue
            at = row["at"]
            hex_id = f"{at['map']}{at['col']}.{at['row']}"
            if hex_id not in board:
                raise ValueError(f"{folder.name}: transport outside map at {hex_id}")
            side = row["side"]
            remaining = int(row["count"])
            while remaining > 0:
                points = min(remaining, 5 if side == "axis" else 2)
                units.append({"definition": faces[(side, kind, points)], "hex": hex_id})
                remaining -= points
        openings[folder.name] = {"sha256": digest(path), "units": units}
    if len(openings) != 6:
        raise ValueError("expected setup markers for scenarios 02–07")

    with (data / "transport.json").open("w", encoding="utf-8", newline="\n") as output:
        json.dump({
            "source": {"library": "data/units_transport.json", "librarySha256": digest(source)},
            "definitions": transport, "initialPlacements": openings, "specialExtenders": SPECIAL_EXTENDERS,
        }, output, ensure_ascii=False, indent=2)
        output.write("\n")


if __name__ == "__main__":
    main()
