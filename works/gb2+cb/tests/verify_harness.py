"""Cross-check all five layouts and saved instances against the installed harness."""
import argparse
import gzip
import json
import sys
import zipfile
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "data"
SOURCE = ROOT / "source"


def read(name):
    return json.loads((SOURCE / (name + ".json")).read_text(encoding="utf8"))


def key(point):
    return point["col"], point["row"]


def compare_maps(atlas, module):
    layers = read("map-layers")
    config = read("map-config")
    cells = {key(row): row for row in layers["hexes"]}
    assert len(cells) == len(layers["hexes"])
    for layout in config["layouts"]:
        lid = layout["id"]
        reference = atlas.Map(module, lid)
        delta = layers["layoutOverrides"].get(lid, {})
        overrides = {(key(e["a"]), key(e["b"])): e for e in delta.get("edges", [])}
        chosen = {}
        for pos, c in cells.items():
            tile = c["board"]
            name = c["printedHex"]
            if tile in layout["boards"]:
                chosen[pos] = name if len(layout["boards"]) == 1 else tile + "/" + name
            elif tile == "@seam" and (lid == config["defaultLayout"] or "@seam/" + name in delta.get("cells", {})):
                chosen[pos] = "@seam/" + name
        assert set(chosen.values()) == set(reference.cells), lid
        for pos, label in chosen.items():
            src, target = reference.cells[label], cells[pos]
            if src["terrain"]:
                assert target["terrainKeys"] == src["terrain"], label
            assert target.get("atlasSource", target["source"]) == src["source"]
        pairs = {}
        for edge in layers["edges"]:
            a, b = key(edge["a"]), key(edge["b"])
            if a not in chosen or b not in chosen:
                continue
            edge = overrides.get((a, b), edge)
            col, row = a
            north = row + int(col % 2 == 0)
            adjacent = [(col, row+1), (col+1, north), (col+1, north-1),
                        (col, row-1), (col-1, north-1), (col-1, north)]
            assert adjacent[["N", "NE", "SE", "S", "SW", "NW"].index(edge["direction"])] == b, (a, b)
            for start, end, direction in [(a, b, "ab"), (b, a, "ba")]:
                k = chosen[start], chosen[end]
                assert k not in pairs, k
                values = [edge[direction][m] for m in ("leg", "track", "wheel")]
                pairs[k] = (values, edge["verified"])
        print(lid, len(chosen), "cells", len(pairs), "directions")
        for a, ns in reference.adj.items():
            for b, cost, verified in ns:
                assert pairs.pop((a, b)) == (cost, verified), (a, b)
        assert not pairs


def compare_slots(library, index):
    slots = {i["slot"]: i for i in read("counter-slots")["slots"]}
    metadata = library.parent / "maplib" / index["sourceProject"] / "module.json"
    module = library / json.loads(metadata.read_text(encoding="utf8"))["vmod_file"]
    with zipfile.ZipFile(module) as archive:
        images = {s[7:] for s in archive.namelist() if s.startswith("images/")}
        for slot in slots.values():
            for face in slot["faces"]:
                assert face["image"] in images, face
    for side in ("axis", "soviet"):
        for unit in read("units-" + side)["units"]:
            assert unit["images"]["front"] in images
            for face, factor in unit["factors"].items():
                assert face in unit["mobilityByFace"]
                for val in factor.values():
                    assert isinstance(val, (int, float)) or (val is None and unit["status"] == "partial")
    assert len(slots) == index["counts"]["slots"]
    print(len(slots), "designs", sum(len(s["faces"]) for s in slots.values()), "face links")


def compare_setups(library, index):
    bindings = library / "build" / index["batch"] / "E05/pieces"
    ids = {i["setupMember"]: i["id"] for i in read("scenarios")["scenarios"]}
    entries = read("scenario-setup")["entries"]
    found = {(x["scenarioId"], x["instanceId"]): x for x in entries}
    assert len(found) == len(entries)
    arrivals = Counter(k for k, e in found.items() if e["locationKind"] == "arrival")
    sheets = Counter((b["scenarioId"], u["instanceId"]) for side in ("axis", "soviet")
                     for b in read("arrivals-" + side)["blocks"] for g in b["groups"] for u in g["units"])
    assert arrivals == sheets
    for line in (bindings / "setups.jsonl").read_text(encoding="utf8").splitlines():
        setup = json.loads(line)
        if setup["module_sha"] != index["sourceRevision"]:
            continue
        sid = ids.pop(setup["member"])
        with gzip.open(bindings / setup["boards_file"], "rt", encoding="utf8") as stream:
            columns = json.loads(next(stream))["columns"]
            for raw in stream:
                v = dict(zip(columns, json.loads(raw)))
                e = found.pop((sid, v["id"]))
                for key in ("slot", "map", "face", "state"):
                    assert e[key] == v[key], (sid, key)
                assert e.get("printedHex") == v["hex"]
                assert e.get("stepsLost") == v["steps_lost"]
    assert not ids and not found
    print(len(entries), "instances", len(arrivals), "arrival links")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--harness", type=Path, required=True)
    args = parser.parse_args()
    if not __debug__:
        raise RuntimeError("Tests require Python assertions")
    sys.path.insert(0, str(args.harness.resolve()))
    from startup import atlas

    index = json.loads((ROOT / "source-index.json").read_text(encoding="utf8"))
    library = args.harness / ".ocs-library"
    compare_maps(atlas, index["sourceProject"])
    compare_slots(library, index)
    compare_setups(library, index)


if __name__ == "__main__":
    main()
