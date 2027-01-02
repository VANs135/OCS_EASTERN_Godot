"""Cross-check all five layouts and saved instances against the installed harness."""
import argparse
import gzip
import hashlib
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


def reviewed_cost(costs, source, target, lines):
    # Independent of the importer's Weights.pair. Compare the two destination
    # rates, then apply the two-way permission test separately in each mode.
    sides, roads = lines
    def step(start, end, mode):
        if "_void" in start or "_void" in end or (start == ["_water"] and not roads):
            return "blocked"
        rate = costs.step_kind(end, sides, roads, mode)
        assert rate is not None, (end, sides, roads)
        return rate if rate in ("all", "blocked") else float(rate)

    result = []
    for mode in ("foot", "track", "truck"):
        forward = step(source, target, mode)
        reverse = step(target, source, mode)
        result.append("blocked" if reverse == "blocked" else forward)
    return result


def compare_maps(atlas, module):
    from ma_cost import Costs
    costs = Costs(module, "dry")
    review = json.loads((ROOT / "vmod-review.json").read_text(encoding="utf8"))
    terrain = json.loads((ROOT / "terrain-readings.json").read_text(encoding="utf8"))
    terrain.update(review["terrain"])
    features = {r["hex"]: r for r in review["features"]}
    fixes = {(r["a"], r["b"]): r["lines"] for r in review["edges"]}
    assert (len(terrain), len(features), len(fixes)) == (66, 435, 557)
    estimates = {r["hex"]: r for r in review["estimatedTerrain"]}
    approx = {(r["a"], r["b"]): r for r in review["approximateEdges"]}
    assert len(estimates) == 1007 and len(approx) == 604
    changed = {p for p, v in estimates.items() if v["atlas"] != v["terrain"]}
    layers = read("map-layers")
    config = read("map-config")
    cells = {key(row): row for row in layers["hexes"]}
    assert len(cells) == len(layers["hexes"])
    printed = {v["printedHex"]: v for v in cells.values()}
    assert len(printed) == len(cells)
    assert {p for p, c in printed.items() if c.get("features", {}).get("status") == "reviewed"} == (
        set(features) | {p for p, c in estimates.items() if c.get("features")})
    for p, check in estimates.items():
        assert printed[p]["terrainKeys"] == check["terrain"]
        if "features" in check:
            assert printed[p]["features"]["value"] == check["features"]
            assert printed[p]["names"] == [check["name"]]
    assert printed["CB K54.03"]["port"] == "2" and printed["CB K47.23"]["port"] == "2T"
    for p, check in features.items():
        assert printed[p]["features"]["value"] == check["value"], p
        assert printed[p].get("names", []) == check.get("correctedNames", check["names"]), p
    assert printed["CB G13.27"]["port"] == "2"
    assert printed["EatG A30.22"]["city"]["level"] == "Major City"
    assert [len(v["hexes"]) for v in config["victoryLocations"] if v["name"] == "Moscow"] == [7]
    assert len(config["victoryLocations"]) == 37
    assert {p for p, c in printed.items() if c["source"] == "local_read"} == set(terrain)
    used, seen_approx = set(), set()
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
            name = target["printedHex"]
            if name in estimates:
                assert src["terrain"] == estimates[name]["atlas"] and src["source"] == "estimated", label
            else:
                assert target["terrainKeys"] == (src["terrain"] or terrain[name]), label
            assert target.get("atlasSource", target["source"]) == src["source"]
        pairs, filled, corrected = {}, 0, 0
        for edge in layers["edges"]:
            a, b = key(edge["a"]), key(edge["b"])
            if a not in chosen or b not in chosen:
                continue
            base = edge
            edge = overrides.get((a, b), edge)
            pair = cells[a]["printedHex"], cells[b]["printedHex"]
            if (a, b) in overrides:
                assert list(pair) in review["crimeaSeams"] and edge["reviewBasis"] == "vmod_and_full_seam"
                assert all(edge[k] == base[k] for k in ("lines", "ab", "ba"))
            elif edge.get("atlasApproximate"):
                assert edge["lines"] == approx[pair]["lines"] and edge["reviewBasis"] == "vmod_line_review"
                seen_approx.add(pair)
            elif pair in fixes:
                assert edge["lines"] == fixes[pair] and edge.get("reviewBasis")
                used.add(pair)
            elif "reviewBasis" in edge:
                assert edge["reviewBasis"] == "vmod_terrain_review" and any(p in changed for p in pair), pair
            col, row = a
            north = row + int(col % 2 == 0)
            adjacent = [(col, row+1), (col+1, north), (col+1, north-1),
                        (col, row-1), (col-1, north-1), (col-1, north)]
            assert adjacent[["N", "NE", "SE", "S", "SW", "NW"].index(edge["direction"])] == b, (a, b)
            for start, end, direction in [(a, b, "ab"), (b, a, "ba")]:
                k = chosen[start], chosen[end]
                assert k not in pairs, k
                values = [edge[direction][m] for m in ("leg", "track", "wheel")]
                assert all(v in ("all", "blocked") or (isinstance(v, (int, float)) and v > 0)
                           for v in values), (k, values)
                original = edge.get("atlasCosts", {}).get(direction)
                old = [original[m] for m in ("leg", "track", "wheel")] if original else values
                pairs[k] = (values, edge["verified"], edge.get("reviewBasis"), edge["lines"], old)
        print(lid, len(chosen), "cells", len(pairs), "directions")
        for a, ns in reference.adj.items():
            for b, cost, verified in ns:
                values, was_verified, basis, lines, old = pairs.pop((a, b))
                assert was_verified == verified
                if None in cost:
                    assert basis and cost == [None, None, None], (a, b)
                    filled += 1
                else:
                    assert cost == old, (a, b, cost, old)
                    if values != cost:
                        assert not verified and basis in ("vmod_line_review", "vmod_terrain_review")
                        corrected += 1
                if basis:
                    x, y = (printed[k.split("/")[-1]]["terrainKeys"] for k in (a, b))
                    assert values == reviewed_cost(costs, x, y, lines), (a, b, values)

        assert not pairs
        if lid == "layout-2":
            assert filled == 1114 and corrected == 2043
        if lid == "layout-1":
            assert filled == 166 and len(overrides) == 2
        print("  missing filled", filled, "estimated prices corrected", corrected)
    assert used == set(fixes) and seen_approx == set(approx)


def compare_slots(library, index):
    slots = {i["slot"]: i for i in read("counter-slots")["slots"]}
    metadata = library.parent / "maplib" / index["sourceProject"] / "module.json"
    module = library / json.loads(metadata.read_text(encoding="utf8"))["vmod_file"]
    with zipfile.ZipFile(module) as archive:
        images = {s[7:] for s in archive.namelist() if s.startswith("images/")}
        for slot in slots.values():
            for face in slot["faces"]:
                assert face["image"] in images, face
                assert hashlib.sha256(archive.read("images/" + face["image"])).hexdigest() == face["sha256"], face
    guns = {"1115": (16, 4, 4), "1121": (16, 4, 4), "1124": (None, 5, 5),
            "1126": (10, 4, None), "1128": (10, 4, None), "3037": (6, 2, None),
            "3726": (10, 4, 4), "3727": (10, 4, 4)}
    specials = set()
    for side in ("axis", "soviet"):
        for unit in read("units-" + side)["units"]:
            assert unit["images"]["front"] in images
            slot = unit["slot"]
            assert unit["status"] != "partial"
            if unit["status"] == "reviewed_special":
                specials.add(slot)
                assert unit["printedMA"]["move"] == "rr" and unit["mobilityByFace"]["move"] == "rail"
                a, b = unit["factors"]["combat"], unit["factors"]["move"]
                assert b["ma"] is None
                if slot in guns:
                    assert a["ma"] is None and (a["barrage"], a["range"], b["range"]) == guns[slot]
                    assert b["barrage"] == (0 if slot in ("3726", "3727") else None)
                    assert unit["canBarrageByFace"] == {"combat": True, "move": False}
                    if slot == "1124":
                        assert unit["railRules"]["cb"]["railCapRE"] == 1
                        assert not unit["railRules"]["crimea"]["canMove"]
                        assert unit["specialBarrage"]["column"] == [69, 116]
                else:
                    assert slot == "3709" and a["ma"] == 0
                    assert unit["throwRange"] == {"combatFace": 8, "moveFace": 4}
            for face, factor in unit["factors"].items():
                assert face in unit["mobilityByFace"]
                for field, val in factor.items():
                    assert isinstance(val, (int, float)) or (
                        val is None and slot in specials and field in ("ma", "barrage", "range"))
    assert specials == set(guns) | {"3709"}
    ships = {s["slot"]: s for s in read("ships")["ships"]}
    assert ships["3755"]["backMeaning"] == "quantity"
    assert ships["3755"]["factors"]["back"] == {"cargo": 2, "flak": 2, "ma": 20}
    for slot, strength, distance, protection in [("3756", 24, 4, 2), ("3757", 12, 3, 1)]:
        ship = ships[slot]
        assert ship["backMeaning"] == "damaged"
        for key, amount in (("front", strength), ("back", strength // 2)):
            f = ship["factors"][key]
            assert f["ma"] == (10 if slot == "3756" and key == "back" else 20)
            assert (f["barrage"], f["range"], f["protection"]) == (amount, distance, protection)
    assert len(slots) == index["counts"]["slots"]
    print(len(slots), "designs", sum(len(s["faces"]) for s in slots.values()), "face links")


def compare_setups(library, index):
    bindings = library / "build" / index["batch"] / "E05/pieces"
    ids = {i["setupMember"]: i["id"] for i in read("scenarios")["scenarios"]}
    entries = read("scenario-setup")["entries"]
    found = {(x["scenarioId"], x["instanceId"]): x for x in entries}
    assert len(found) == len(entries)
    aliases = [(x["scenarioId"], x["slot"], x["printedHex"], x["canonicalPrintedHex"])
               for x in entries if "canonicalPrintedHex" in x]
    assert sorted(aliases) == [
        ("gbii-5-1", "5145", "GB C57.01", "EatG A49.35"),
        ("gbii-5-2", "5145", "GB C57.01", "EatG A49.35"),
        ("gbii-5-3", "5145", "GB B51.35", "GB A51.01")]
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
    sys.path.insert(0, str(args.harness.resolve() / "maplib"))
    from startup import atlas

    index = json.loads((ROOT / "source-index.json").read_text(encoding="utf8"))
    library = args.harness / ".ocs-library"
    for name in ("missingTerrain", "candidates", "unknownCostDirections", "partialGround", "approximateEdges"):
        assert index["counts"][name] == 0, name
    compare_maps(atlas, index["sourceProject"])
    compare_slots(library, index)
    compare_setups(library, index)


if __name__ == "__main__":
    main()
