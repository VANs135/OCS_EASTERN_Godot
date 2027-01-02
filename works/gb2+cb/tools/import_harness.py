"""Build the GBII + Case Blue reference catalogue from a local OCS harness."""
import argparse
import gzip
import hashlib
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULE = "case-blue-gb-ii-6.25.0"
SHA = "81d372568bc2d906711019a0418daab5336f60e5179c59925f7546bd02eaf83c"
OLD = "e1fbe2105f494e57671f9fd499035d6c6d55cbefac0f183e4609c262ad6be421"
LEGEND = "case-blue-gb-ii-6.22.0"
WORK = "gb2+cb"


def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def rows(path):
    with (gzip.open if path.suffix == ".gz" else open)(path, "rt", encoding="utf8") as f:
        for line in f:
            if line.strip():
                yield json.loads(line)


def require(ok, note):
    if not ok:
        raise ValueError(note)


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1048576), b""):
            h.update(chunk)
    return h.hexdigest()


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"), allow_nan=False)


class Output:
    """Keep large lists diffable with one record per line."""

    def __init__(self, root):
        self.root = root
        self.hashes = {}

    def save(self, relative, doc):
        path = self.root / relative
        path.parent.mkdir(exist_ok=True, parents=True)
        with path.open("w", newline="\n", encoding="utf8") as f:
            f.write("{\n")
            for n, (key, val) in enumerate(doc.items()):
                if n:
                    f.write(",\n")
                f.write(compact(key) + ":")
                if isinstance(val, list) and val:
                    f.write("[\n")
                    for j, item in enumerate(val):
                        f.write((",\n" if j else "") + compact(item))
                    f.write("\n]")
                else:
                    f.write(compact(val))
            f.write("\n}\n")
        self.hashes[relative] = digest(path)

    def source(self, name, origin, **data):
        meta = dict(version="0.1.0", workId=WORK, module=MODULE, source=origin)
        self.save("data/source/" + name + ".json", dict(meta=meta, **data))


DIRECTIONS = {"N": (0, 2), "NE": (1, 1), "SE": (1, -1),
              "S": (0, -2), "SW": (-1, -1), "NW": (-1, 1)}
MODES = {"foot": "leg", "track": "track", "truck": "wheel"}


def coordinates(cells, edges):
    # Recover one doubled-height lattice from actual directions, including seams.
    adj = defaultdict(list)
    for a, b, e in edges:
        dx, dy = DIRECTIONS[e["dir"]]
        adj[a].append((b, dx, dy))
        adj[b].append((a, -dx, -dy))
    root = "gb-west/GB A1.01"
    todo = [root]
    pos = {root: (0, 0)}
    for a in todo:
        x, y = pos[a]
        for b, dx, dy in adj[a]:
            p = x + dx, y + dy
            if b in pos:
                require(pos[b] == p, "Inconsistent grid at " + b)
            else:
                pos[b] = p
                todo.append(b)

    # Isolated cells have no traversable or printed edges in this atlas. Anchor
    # each to two printed hexes on the same row. Do not infer new adjacency.
    anchors = {"cb-sw/CB J6.10": ("cb-sw/CB J4.10", "cb-sw/CB J8.10"),
               "gb-east-edge/GB D12.35": ("gb-east-edge/GB D10.35", "gb-east-edge/GB D14.35"),
               "gb-east-edge/GB D22.28": ("gb-east-edge/GB D20.28", "gb-east-edge/GB D26.28"),
               "gb-east-edge/GB D24.28": ("gb-east-edge/GB D20.28", "gb-east-edge/GB D26.28")}
    require(set(cells) - set(pos) == set(anchors), "Disconnected atlas changed")
    for key, (left, right) in anchors.items():
        x, y = pos[left]
        x2, y2 = pos[right]
        px, py = cells[key]["at"]
        lx, ly = cells[left]["at"]
        rx, ry = cells[right]["at"]
        require(y == y2 and py == ly == ry and lx < px < rx, key)
        pos[key] = x + round((px - lx) * (x2 - x) / (rx - lx)), y

    shift = 1 - min(x for x, y in pos.values())
    offset = (shift + 1) % 2
    low = min((y + offset) // 2 for x, y in pos.values())
    coords = {k: (x + shift, (y + offset) // 2 - low + 1) for k, (x, y) in pos.items()}
    require(len(coords) == len(set(coords.values())), "Duplicate map coordinates")
    return coords, list(anchors)


def point(pos):
    return {"col": pos[0], "row": pos[1]}


def hex_id(pos):
    return "%02d.%02d" % pos


def costs(edge, key):
    return {name: ("all" if mode in edge.get(key + "_all", []) else val)
            for (mode, name), val in zip(MODES.items(), edge[key])}


def edge_record(a, b, e, coords, seam=False):
    rec = dict(a=point(coords[a]), b=point(coords[b]), direction=e["dir"],
               ab=costs(e, "ab"), ba=costs(e, "ba"), lines=e["lines"],
               source=e["source"], verified=e["verified"])
    if seam:
        rec["seam"] = True
    for k in ("hq", "approximate", "seam_review"):
        if e.get(k):
            rec[k] = e[k]
    features = {f for half in e["lines"] for f in (half or [])}
    if features.intersection({"railroad_multi", "railroad_single"}):
        rec.update(rail=True, multiTrack="railroad_multi" in features, railType="multi" if "railroad_multi" in features else "single")
    if features.intersection({"secondary_road", "track"}):
        rec["road"] = "secondary" if "secondary_road" in features else "track"
    for river in ("volga_class", "major", "minor"):
        if river + "_river" in features:
            rec["river"] = river
            break
    if "lake_hexside" in features:
        rec["lakeHexside"] = True
    return rec


def terrain_name(key):
    return key.strip("_").replace("_", " ").title()


def layers(out, harness, boards, atlas, stats, review):
    folder = harness / "maplib/atlas"
    idx = atlas.index(folder)
    tiles = {i.get("board", i.get("layout")): i for group in ("boards", "layouts")
             for i in idx[group] if i["module"] == MODULE}
    full = atlas.load(folder, tiles["layout-2"])
    small = atlas.load(folder, tiles["layout-1"])
    cells, edges, names = {}, [], {}
    parts = []
    for board in boards["boards"]:
        bid = board["id"]
        data = atlas.load(folder, tiles[bid])
        meta = data["meta"]
        require(meta["module_sha"] == SHA and meta["costs"] == LEGEND and meta["condition"] == "dry", bid)
        prefix = bid + "/"
        names[board["name"]] = bid
        cells.update({prefix + k: v for k, v in data["cells"].items()})
        edges.extend((prefix + e["a"], prefix + e["b"], e) for e in data["edges"])
        parts.append({k: board[k] for k in ("id", "name", "image", "size", "map_edge", "zones")})
        parts[-1].update(imageSha256=meta["image_sha"], atlasSha256=tiles[bid]["sha256"])
    cells.update(full["cells"])
    edges.extend((e["a"], e["b"], e) for e in full["edges"])
    coords, isolated = coordinates(cells, edges)
    by_print = {k.split("/", 1)[1]: hex_id(v) for k, v in coords.items()}
    require(len(cells) == len(by_print), "Printed hex collision")
    hexes, hogs, victory = [], [], []
    readings = load(ROOT / "data/terrain-readings.json")
    # SMO uses a single primary movement terrain. Atlas ab/ba takes precedence
    # for mixed land/water cells, weather conditions and road movement.
    order = ["mountain", "swamp", "heavy_woods",
             "rough", "hills", "light_woods", "dry_lake", "open", "kerch_strait", "lake", "_water", "major_city", "minor_city", "village"]
    for k in sorted(cells, key=coords.get):
        cell = cells[k]
        board, printed = k.split("/", 1)
        feat = cell.get("features", {})
        known = feat.get("value", []) if feat.get("status") == "verified" else []
        raw = cell.get("terrain") or []
        if printed in readings:
            require(not raw, "Atlas now covers " + printed)
            raw = readings[printed]
            require(all(k in order for k in raw), printed)
        terrain = [terrain_name(key) for key in order if key in raw or key in known]
        primary = terrain_name(raw[0]) if printed in readings else (terrain[0] if raw else None)
        entry = dict(**point(coords[k]), printedHex=printed, board=board, zone=cell.get("zone"),
                     at=cell["at"], terrain=primary, movementTerrain=primary, terrainsPresent=terrain,
                     terrainKeys=raw, source=cell["source"], hq=cell["hq"])
        for extra in ("names", "seam", "approximate"):
            if extra in cell:
                entry[extra] = cell[extra]
        if printed in readings:
            entry.update(source="local_read", atlasSource=cell["source"])
            review["localTerrainReadings"].append(printed)
        if not raw:
            review["terrainMissing"].append(printed)
        if feat:
            entry["features"] = {s: feat[s] for s in ("status", "basis", "value", "candidate") if s in feat}
            if feat["status"] != "verified":
                review["featureCandidates"].append(printed)
        for item in known:
            feature, _, val = item.partition("=")
            if feature in ("major_city", "minor_city", "village"):
                entry["city"] = dict(name=cell.get("names", [None])[0], level=terrain_name(feature))
            elif feature == "hedgehog":
                hogs.append(dict(**point(coords[k]), level=int(val), permanent=True))
            elif feature == "victory_points":
                victory.append(dict(**point(coords[k]), printedHex=printed, points=int(val)))
            elif feature == "port":
                entry["port"] = val
        hexes.append(entry)

    require(len(review["localTerrainReadings"]) == len(readings), "Unknown local hex")
    edge_rows = [edge_record(a, b, e, coords, "/" in e["a"]) for a, b, e in edges]
    full_seams = {(e["a"], e["b"]): e for e in full["edges"]}
    overrides = []
    for e in small["edges"]:
        pair = e["a"], e["b"]
        if full_seams[pair] != e:
            overrides.append(edge_record(*pair, e, coords, True))
    layouts, scenario_boards = [], {}
    for layout in boards["layouts"]["Main Map"]:
        ids = [names[i[0]] for i in layout["boards"]]
        code = ids[0] if len(ids) == 1 else next(key for key in ("layout-1", "layout-2")
                                                if tiles[key]["boards"] == ids)
        layouts.append(dict(id=code, boards=ids, placement=layout["boards"]))
        for member in layout["from"]:
            scenario_boards[member] = code

    bounds = dict(colStart=1, colEnd=max(p[0] for p in coords.values()),
                  rowStart=1, rowEnd=max(p[1] for p in coords.values()))
    grid = parts[0]["zones"][0]["hex"]
    origin = ["harness startup.atlas", "maplib/" + MODULE + "/boards.json", "data/terrain-readings.json"]
    out.source("map-config", origin, orientation="flat", offset="even-q", bounds=bounds,
               geometry=dict(hexWidthPx=grid["dx"], hexHeightPx=grid["dy"],
                             originX=grid["dx"], originY=grid["dy"] * bounds["rowEnd"]),
               rowDecode={}, boards=parts, layouts=layouts, defaultLayout="layout-2",
               victoryLocations=victory, isolatedHexes=[k.split("/")[1] for k in isolated])
    out.source("map-layers", origin, hexes=hexes, edges=edge_rows, printedHedgehogs=hogs,
               costCondition="dry", layoutOverrides={"layout-1": dict(edges=overrides, cells=small["cells"])})
    stats.update(hexes=len(cells), edges=len(edges), boards=len(parts), seams=len(full["edges"]),
                 terrainSources=Counter(c["source"] for c in hexes),
                 missingTerrain=len(review["terrainMissing"]), candidates=len(review["featureCandidates"]),
                 unknownCostDirections=sum(None in row[d].values() for row in edge_rows for d in ("ab", "ba")),
                 approximateEdges=sum(bool(e.get("approximate")) for e in edge_rows),
                 verifiedEdges=sum(row["verified"] for row in edge_rows), printedHedgehogs=len(hogs))
    return by_print, scenario_boards


SUPPLY = [0.25, 0.5, 0.75, 1, 2, 3, 4, 5, 10, 15]
TRANSPORT = [1, 2, 3, 4, 5, 6, 7, 8, "extender"]
CRIMEA = [0.25, 0.5, 1, 2]
VALUES = {"21": [1, 2, 3], "335": SUPPLY, "336": SUPPLY,
          "3759": CRIMEA, "3760": CRIMEA + [3, 4, 5],
          **{s: [1, 2, 3, 4] for s in ("12", "13", "308", "434")},
          **{s: TRANSPORT for s in ("1230", "1231", "3194", "3195")}}
SIDES = {"Axis": "axis", "Soviet": "soviet", None: "neutral"}
PREFIX = {"axis": "ax", "soviet": "su", "neutral": "neutral"}
ECHELON = {"KG": "kg", "Grp": "grp", "I": "coy", "II": "bn", "III": "rgt", "X": "bde", "XX": "div"}
MOBILITY = {"truck": "wheel", "track": "track", "leg": "leg",
            "rail": "rail", "immobile": "immobile", "special": "special"}


def branch(slot, d):
    name = slot["name"]
    if slot["kind"] == "hq":
        return "hq"
    if "barrage" in d["front"]:
        return "artillery"
    if any("Breakdown" in p for p in slot["prototypes"]):
        return "breakdown"
    if any("RailRepair" in p for p in slot["prototypes"]):
        return "rail_repair"
    if "Replacement" in name:
        return "replacement"
    # Do not interpret a parent division's Pz/Tk abbreviation as its battalion type.
    text = re.sub(r"\s*(?:\([^)]*\)\s*)+$", "", name)
    for postfix, code in [
        (r"(?:Pz|Tiger|Tk) (?:Bn|Bde|Co|Rgt)", "tank"),
        (r"(?:Aufk|AC|Rec|Recon) (?:Bn|Co|Rgt)", "arm_rec"),
        (r"(?:PJ|AT) (?:Bn|Bde|Co|Rgt)", "anti_tank"),
        (r"(?:Flak|AA) (?:Bn|Grp|Rgt)", "anti_air"),
        (r"AG (?:Co|Bn)", "assault_gun"),
        (r"(?:Krd|MC) (?:Bn|Rgt|Co|Bde)", "motorcycle"),
        (r"(?:PG|Mech|Mot Inf|Mot|Mtr) (?:Rgt|Bde|Bn|Div)", "motorized"),
        (r"Cav (?:Rgt|Div|Bde|Bn)", "cavalry"),
        (r"UR (?:Bde|Rgt|Bn)", "fortified_region"),
        (r"(?:Mtn|Geb) (?:Div|RD|Bde|Rgt|Bn)", "mountain"),
        (r"(?:FJ|Abn|Para) (?:Rgt|Bde|Bn)", "airborne"),
        (r"(?:Sec|Police|Wach) (?:Div|Rgt|Bde|Bn)", "security"),
        (r"(?:Eng|Engr|Pio) (?:Rgt|Bde|Bn)", "engineer"),
        (r"MG (?:Bn|Co)", "machine_gun"),
        (r"Militia (?:Div|Bde)", "militia"),
        (r"(?:NKVD|Bdr) (?:Rgt|Bde|Bn|Div)", "nkvd_border"),
    ]:
        if re.search(r"\b" + postfix + "$", text):
            return code if code != "tank" else ("armor_pz" if slot["side"] == "Axis" else "armor_tk")
    unit_type = d.get("unit_type")
    if unit_type:
        return {"tank": "armor_pz" if slot["side"] == "Axis" else "armor_tk",
                "armored_car": "arm_rec", "armored_recon": "arm_rec", "recon": "arm_rec",
                "motorized_infantry": "motorized", "mechanized_infantry": "motorized"}.get(unit_type, unit_type)
    return "infantry" if re.search(r"\b(ID|RD|Inf|Jager|Rifle|Ost|Naval|Fld|Terr|School|Training|Student|Penal|Landesschutzen)\b", name) else "unclassified"


def combat_unit(x, d, rec):
    code = branch(x, d)
    n = x.get("steps", 1)
    size = ECHELON.get(d.get("size"))
    if not size and code not in ("hq", "replacement"):
        tokens = re.findall(r"\b(Co|Bn|Rgt|Bde|Div|RD|ID)\b", x["name"])
        if tokens:
            size = {"Co": "coy", "Bn": "bn", "Rgt": "rgt", "Bde": "bde",
                    "Div": "div", "RD": "div", "ID": "div"}[tokens[-1]]
    re_size = d.get("re")
    if re_size is None:
        re_size = 0.25 if code == "replacement" else {
            "coy": .25, "bn": .5, "div": n, "rgt": 1, "bde": 1}.get(size)
    factors, mobility = {}, {}
    for key, mode in (("front", "combat"), ("back", "move")):
        if key not in d:
            continue
        f = d[key]
        mobility[mode] = MOBILITY[f["move_type"]]
        factors[mode] = dict(attack=f["combat"], ar=f["action_rating"], ma=f["movement"])
        for field in ("barrage", "range"):
            if field in f:
                factors[mode][field] = f[field]
    defensive = code in ("hq", "artillery") or "printed_combat" in d["front"]
    cc = {0: "other", 1: "armor", 2: "mech"}.get(d.get("class"))
    if not cc and code in ("armor_pz", "armor_tk", "assault_gun", "arm_rec", "motorized"):
        # The type alone does not establish the printed background colour.
        cc = "unknown"
    rec.update(vassalName=x["name"], unitFamily="ground_combat", isCombat=True, unitKind="combat",
               noncombatKind=None, branch=code, attackCapable=not defensive, attackValueBracketed=defensive,
               classes=dict(combatClass=cc or "other", movementClass=mobility.get("move", mobility["combat"])),
               mobilityByFace=mobility, factors=factors, steps={"total": n}, reSize=re_size)
    if size:
        rec["echelon"] = size
    else:
        rec["echelonStatus"] = "not_applicable" if code in ("replacement", "hq") else "unresolved"
    if code == "hq":
        rec["throwRange"] = dict(combatFace=d["front"]["throw_range"], moveFace=d["back"]["throw_range"])
    if d.get("circled_ar"):
        rec["circledActionRating"] = True
    if "railPrint" in d:
        rec["printedBarrage"] = d["railPrint"]
    if "at" in d:
        rec["antiTank"] = d["at"]
    if code == "unclassified" or re_size is None or cc == "unknown" or any(
            i["ma"] is None or i.get("barrage", 0) is None for i in factors.values()):
        rec["status"] = "partial"


def support(x, d, rec, amount):
    name = x["name"]
    factors, mobility = {}, {}
    if x["kind"] == "transport":
        mv = MOBILITY[d["move_type"]]
        ma = d["movement"]
        if amount == "extender":
            code, kind, details = "extender", "supply_extender", {}
            ma = 20 if mv == "wheel" else 10
        else:
            code, kind = "transport", "transport_point"
            if d["organic"]:
                kind = "organic_truck" if "truck" in name.lower() else "organic_transport"
            details = dict(transport=amount if amount is not None else d["capacity"],
                           transportKind=mv, splittable=amount is not None)
        factors["combat"], mobility["combat"] = dict(ma=ma), mv
    elif x["kind"] == "supply":
        code, kind, details = "supply", "sp", dict(spValue=amount)
    elif x["slot"] == "21":
        code, kind, details = "airbase", "air_base", dict(level=amount)
    else:
        code, kind, details = "hedgehog", "hedgehog", dict(level=amount)
    rec.update(vassalName=name if amount is None else name + " " + str(amount),
               unitFamily="ground_noncombat", isCombat=False, unitKind="non_combat",
               noncombatKind=kind, branch=code, echelonStatus="not_applicable", attackCapable=False,
               attackValueBracketed=False, classes={"movementClass": mobility["combat"]} if mobility else {},
               mobilityByFace=mobility, factors=factors, noncombatDetails=details)
    if rec["side"] == "neutral":
        rec["side"] = "both"


def counters(out, slots, labels, stats, review, extra_cards):
    units = {"axis": [], "soviet": []}
    aircraft, naval, markers, cards, palette = [], [], [], [], []
    forms, links = {}, {}
    require(set(labels) == {x["slot"] for x in slots if x["kind"] in ("unit", "hq", "transport", "air", "ship")},
            "Annotation list does not match E05")
    for x in slots:
        slot, name, kind = x["slot"], x["name"], x["kind"]
        side = SIDES[x["side"]]
        lab = labels.get(slot, {})
        require(not lab or x["design"] == lab["design"], "Wrong design " + slot)
        vals = lab.get("values", {})
        form = x.get("formation")
        if form:
            forms.setdefault(form, dict(formationId=form, formationCode=form, side=side,
                                        subordinates=[], unitIds=[], byLocation={}, sources=[]))
            require(forms[form]["side"] == side, form)
        images = x["faces"]
        levels = next((layer for layer in x["layers"] if layer["role"] == "quantity"), None)
        default = levels["start"] if slot in VALUES else 1
        palette.append(dict(slot=slot, kind=kind, name=name, side=side, group=x["group"][2:],
                            prototypes=x["prototypes"], design=x["design"], defaultIndex=default,
                            faces=[{k: f[k] for k in ("face", "role", "image", "sha256")} for f in images],
                            layers=[v for v in x["layers"] if v["role"] in ("quantity", "variant", "load")]))
        if slot in VALUES:
            require(len(levels["images"]) == len(VALUES[slot]), "Wrong quantity count " + slot)
        for idx, amount in enumerate(VALUES.get(slot, [None]), 1):
            front = (x["base"] or images[0]["image"]) if amount is None else levels["images"][idx-1] or x["base"]
            back = images[1]["image"] if len(images) == 2 and amount is None else None
            base = PREFIX[side] + "-" + kind + "-" + slot
            uid = base + ("-q%d" % idx if amount is not None else "")
            rec = dict(side=side, slot=slot, images=dict(front=front, back=back),
                       status="valued" if lab else "indexed", basis=lab.get("source", "module"))
            if kind in ("unit", "air") and "back" not in vals:
                rec["images"]["back"] = None
            if form:
                rec["formation"] = form
            if slot in VALUES:
                rec["quantityIndex"] = idx
            if kind in ("unit", "hq", "transport") or slot in VALUES:
                family = "unit"
                rec["id"] = uid
                if kind in ("unit", "hq"):
                    combat_unit(x, vals, rec)
                    if rec["status"] == "partial":
                        review["partialGroundSlots"].append(slot)
                else:
                    support(x, vals, rec, amount)
                # SMO stores shared counters in one side file, with side=both.
                units[side if side != "neutral" else "axis"].append(rec)
                if form:
                    forms[form]["subordinates"].append(name)
                    forms[form]["unitIds"].append(uid)
            elif kind == "air" and "airBonus" not in vals:
                family = "aircraft"
                f, b = vals["front"], vals.get("back", {})
                rec.update(aircraftId=uid, name=name, aircraftType={"T/Tpt": "comb"}.get(vals["air_type"], vals["air_type"]),
                           airCombatRating=f["air_to_air"], airCombatRatingBack=b.get("air_to_air"),
                           barrageStrength=f["barrage"], barrageStrengthBack=b.get("barrage"),
                           rangeHexes=vals["range"], steps=2 if b else 1, transportCapacity=vals.get("transport_t"),
                           transportCapacityBack=vals.get("transport_t_back", b.get("transport_t")))
                if "passive" in vals:
                    rec["passive"] = vals["passive"]
                aircraft.append(rec)
            elif kind == "ship":
                family = "ship"
                rec.update(id=uid, name=name, printedNumbers=vals["printedNumbers"], status="partial")
                naval.append(rec)
            else:
                family = "marker"
                rec.update(id=uid, name=name, front=front, markerKind="formation" if form else kind)
                if "airBonus" in vals:
                    rec.update(markerKind="air_bonus", airBonus=vals["airBonus"])
                if slot == "3201":
                    rec.update(markerKind="leader")
                if form:
                    cards.append(dict(id=uid, name=name, formationId=form, front=front, image=front,
                                      boxKind="formation", side=side, regions=[]))
                    forms[form]["markerId"] = uid
                markers.append(rec)
            require((slot, idx) not in links, slot)
            links[slot, idx] = (uid, family, rec)
        links[slot, None] = links[slot, default]

    origins = ["harness E05", "data/annotations.json"]
    for side, entries in units.items():
        out.source("units-" + side, origins, side=side, units=entries)
    out.source("aircraft", origins, aircraft=aircraft)
    out.source("ships", origins, ships=naval)
    out.source("markers", origins, markers=markers)
    out.source("aux-cards", origins + ["VMOD BoardPicker"], cards=cards + extra_cards)
    out.source("counter-slots", ["harness E05"], slots=palette)
    stats.update(slots=len(slots), slotKinds=Counter(i["kind"] for i in slots),
                 labels=Counter(i["source"] for i in labels.values()),
                 groundUnits=sum(map(len, units.values())), formations=len(forms), markers=len(markers),
                 aircraft=len(aircraft), ships=len(naval), partialGround=len(review["partialGroundSlots"]))
    return links, forms


def make_setup(out, build, slots, links, forms, by_print, layouts, library, stats, review):
    e2 = build / "E02/boards"
    e5 = build / "E05/pieces"
    by_slot = {s["slot"]: s for s in slots}
    locations = {s["scenario_key"]: s for s in rows(e2 / "setups.jsonl") if s["module_sha"] == SHA}
    entries, scenarios, registry = [], [], []
    arrivals = {"axis": defaultdict(list), "soviet": defaultdict(list)}
    for st in rows(e5 / "setups.jsonl"):
        if st["module_sha"] != SHA:
            continue
        name = Path(st["member"]).stem
        sid = re.sub("[^a-z0-9]+", "-", name.lower()).strip("-")
        info = locations[st["scenario_key"]]
        bindings = rows(e5 / st["boards_file"])
        header = next(bindings)
        raw = rows(e2 / info["pieces_file"])
        layout = next(raw)
        require(st["source"] == "menu" and info["member"] == st["member"], name)
        require(header["setup_sha"] == st["setup_sha"] == layout["setup_sha"], name)
        require(header["columns"] == library.COLUMNS, "Wrong binding schema")
        xy, stacks = {}, {}
        for r in raw:
            if r["type"] == "piece":
                xy[r["id"]] = (r["x"], r["y"], r["stack"])
            elif r["type"] == "stack":
                stacks[r["id"]] = r["members"]
        start = len(entries)
        active_forms = set()
        counts = Counter()
        for record in bindings:
            r = dict(zip(header["columns"], record))
            instance, slot, state = r["id"], r["slot"], r["state"]
            require(r["match"] == "same", "Ambiguous slot " + slot)
            x = by_slot[slot]
            index = state.get("quantity", [None])[0] if slot in VALUES else None
            uid, family, unit = links[slot, index]
            kind = family
            if family == "unit":
                kind = {"airbase": "airbase", "supply": "sp", "hq": "hq", "hedgehog": "hedgehog",
                        "extender": "extender", "transport": "transport_point"}.get(unit["branch"], "unit")
            side = SIDES[r["side"]]
            if slot == "21":
                side = {1: "axis", 2: "soviet"}.get(state.get("variant", [None])[0], side)
            pos_x, pos_y, stack = xy.pop(instance)
            printed, sheet = r["hex"], r["map"]
            place = r["place"]
            key = by_print.get(printed) if place == "hex" else None
            area = library.sheet_of(sheet)
            if place == "hex":
                where = "hex" if key else "unresolved_hex"
            elif area == "dead":
                where = "dead_pile"
            else:
                where = area if area != "other" else place
            loc = key or printed or r["region"] or r["zone"] or sheet
            entry = dict(scenarioId=sid, instanceId=instance, side=side, groupLabel="hex " + printed if key else sheet,
                         kind=kind, count=1, raw=x["name"], placementType=place, locationKind=where,
                         locationHexes=[key] if key else [], location=loc, unitId=uid, unitIdKind=family,
                         linkBasis="vmod_slot", slot=slot, face=r["face"], state=state, map=sheet, at=[pos_x, pos_y])
            if r["steps_lost"] is not None:
                entry["stepsLost"] = r["steps_lost"]
            if r["zone"]:
                entry["zone"] = r["zone"]
            if r["region"]:
                entry["region"] = r["region"]
            if r["over_hex"]:
                entry["overHex"] = True
            if printed:
                entry["printedHex"] = printed
            if stack:
                entry.update(stackId=stack, stackIndex=stacks[stack].index(instance))
            if key:
                col, row = map(int, key.split("."))
                entry["locationRefs"] = [dict(col=col, row=row)]
            if where == "unresolved_hex":
                review["unresolvedPlacements"].append(dict(scenarioId=sid, instanceId=instance,
                                                           slot=slot, printedHex=printed, at=entry["at"]))
            if x.get("formation") and family == "unit":
                form = x["formation"]
                active_forms.add(form)
                if key:
                    lst = forms[form]["byLocation"].setdefault(key, [])
                    if x["name"] not in lst:
                        lst.append(x["name"])
            if where == "arrival":
                sheet_side = "axis" if "Axis" in sheet else "soviet"
                require(sheet_side == "axis" or "Soviet" in sheet, sheet)
                arrivals[sheet_side][sid, sheet].append(dict(instanceId=instance, unitId=uid, at=entry["at"]))
            counts[where] += 1
            entries.append(entry)
        require(not xy and len(entries) - start == st["pieces"], name)
        for f in active_forms:
            forms[f]["sources"].append(sid)
        scenarios.append(dict(id=sid, name=name, layout=layouts[st["member"]], setupMember=st["member"],
                              setupSha256=st["setup_sha"], counts=counts, pieces=st["pieces"], status="data_only"))
        registry.append(dict(scenarioId=sid, number=len(registry), title=name, setupSourceId=sid,
                             playable=False, dataStatus="data-pack", status="data_only"))
    require(len(layouts) == len({s["id"] for s in scenarios}) == len(scenarios), "Setup registry mismatch")
    origin = ["harness E02/boards", "harness E05/pieces"]
    out.source("scenarios", origin, scenarios=scenarios)
    out.source("scenario-setup", origin, entries=entries)
    out.source("formations", origin, formations=list(forms.values()))
    for side, groups in arrivals.items():
        blocks = [dict(scenarioId=sid, sheet=sheet, date=None, groups=[dict(label=sheet, units=group)])
                  for (sid, sheet), group in groups.items()]
        out.source("arrivals-" + side, origin, side=side, blocks=blocks)
    out.save("scenarios/registry.json", dict(schema="gb2+cb-scenario-registry-v1", workId=WORK, scenarios=registry))
    stats.update(setups=len(scenarios), entries=len(entries),
                 locations=Counter(e["locationKind"] for e in entries))


def read_cards(vmod, boards):
    import xml.etree.ElementTree as ET
    import zipfile
    with zipfile.ZipFile(vmod) as archive:
        build = next(i for i in archive.namelist() if i in ("buildFile", "buildFile.xml"))
        root = ET.fromstring(archive.read(build))
    panels = {b["map"]: b for b in boards["other_boards"]}
    cards = []
    for win in root.iter("VASSAL.build.module.Map"):
        name = win.get("mapName")
        if name not in panels or not panels[name].get("image"):
            continue
        panel = panels[name]
        regs = []
        for zone in win.iter():
            if zone.tag.endswith(".Zone") and zone.get("path"):
                path = [list(map(int, v.split(","))) for v in zone.get("path").strip(";").split(";")]
                regs.append(dict(id="box-%d" % (len(regs) + 1), label=zone.get("name"), path=path))
        side = "axis" if name.startswith("Axis") else "soviet" if name.startswith(("Allied", "Soviet")) else "both"
        box = "offboard" if "Offboard" in name else "dead_pile" if "Dead Pile" in name else "panel"
        if name == "Rail/Sea Cap":
            box = "capacity_track"
        w, h = panel["size"]
        cards.append(dict(id=re.sub("[^a-z0-9]+", "-", name.lower()).strip("-"), side=side, boxKind=box,
                          name=name, image=panel["image"], imageSize=dict(w=w, h=h), regions=regs))
    return cards


def attack_factor(raw):
    if raw == "P":
        return dict(kind="prohibited")
    if not raw or raw == "ot":
        return dict(kind="otherTerrain")
    ratio = re.fullmatch(r"[\[(]?x?(\d+)(?:/(\d+))?\*?[\])]?\*?", raw)
    if not ratio:
        return dict(kind="special", raw=raw)
    return dict(kind="multiplier", mult=[int(ratio[1]), int(ratio[2] or 1)],
                attackerOnly=raw.startswith("["), printed=raw)


def movement(text):
    if re.fullmatch(r"\+?\d+(?:/\d+)?", text):
        from fractions import Fraction
        return dict(kind="delta" if text.startswith("+") else "fixed", value=float(Fraction(text.lstrip("+"))))
    return {"P": dict(kind="prohibited"), "all": dict(kind="all"), "All": dict(kind="all"),
            "ot": dict(kind="otherTerrain"), "ne": dict(kind="noEffect")}.get(text, dict(kind="special", raw=text))


def effects(out, harness, boards, library, stats):
    legend = load(harness / "maplib" / LEGEND / "legend.json")
    features = []
    for section, kind in (("hex_terrain", "hex"), ("hexside_terrain", "hexside"), ("features", "feature")):
        for item in legend[section]:
            variants = []
            for row in item["rows"]:
                mp = {{"Track": "track", "Truck": "wheel", "Leg": "leg"}[k]: movement(v)
                      for k, v in (row.get("move") or {}).items()}
                rules = row.get("combat") or {}
                variants.append(dict(condition=row["condition"], mp=mp, combatLine=rules.get("line"),
                                     attackPrinted=rules.get("modifiers"), confidence=row.get("confidence")))
            feature = dict(feature=item["name"], kind=kind, key=item["base_key"],
                           table=item["table"], variants=variants)
            normal = next((v for v in variants if v["condition"] == "Normal"), None)
            if normal:
                modifiers = normal["attackPrinted"] or {}
                feature.update(mp=normal["mp"], combatLine=normal["combatLine"],
                               attack={k.lower(): attack_factor(modifiers.get(k)) for k in ("Armor", "Mech", "Other")})
            features.append(feature)
    out.source("charts-tec", ["maplib/" + LEGEND + "/legend.json"],
               tec=dict(id=WORK, name="GBII + Case Blue / Crimea", mobilityModes=["track", "wheel", "leg"],
                        attackerTypes=["armor", "mech", "other"],
                        combatLines=["Open", "Close", "Very Close", "Extremely Close"], features=features))
    panels = [dict(id="panel-%02d" % n, screen=library.sheet_of(b["map"]), title=b["name"] or b["map"],
                   map=b["map"], name=b["name"], image=b.get("image"), size=b["size"])
              for n, b in enumerate(boards["other_boards"], 1)]
    out.source("panel-scans", ["maplib/" + MODULE + "/boards.json"], scans=panels)
    stats.update(panels=len(panels), terrainFeatures=len(features))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--harness", type=Path, required=True)
    parser.add_argument("--batch", default="batch0-20261231")
    parser.add_argument("--out", type=Path, default=ROOT)
    args = parser.parse_args()
    harness = args.harness.resolve()
    sys.path.insert(0, str(harness))
    from startup import atlas, library_pieces

    build = harness / ".ocs-library/build" / args.batch
    md = harness / "maplib" / MODULE
    module = load(md / "module.json")
    require(module["vmod_sha256"] == SHA, "Wrong module")
    require(digest(harness / ".ocs-library" / module["vmod_file"]) == SHA, "VMOD changed")
    boards = load(md / "boards.json")
    palette = build / "E05/pieces/slots"
    slots = rows(palette / (SHA + ".jsonl.gz"))
    require(next(slots)["module_sha"] == SHA, "Slot source mismatch")
    slots = list(slots)
    annotations = ROOT / "data/annotations.json"
    labels = load(annotations)
    old = {x["slot"]: x for x in rows(palette / (OLD + ".jsonl.gz")) if x.get("slot")}
    current = {x["slot"]: x for x in slots}
    for i, lab in labels.items():
        if lab["source"] == "same_art_6.22":
            a, b = old[lab["referenceSlot"]], current[i]
            require([f["sha256"] for f in a["faces"]] == [f["sha256"] for f in b["faces"]], i)
        elif lab["source"] == "print_compared":
            reference = labels[lab["referenceSlot"]]["values"]
            for face in ("front", "back"):
                require(lab["values"].get(face) == reference.get(face), "Recheck factor group " + i)
    out = Output(args.out)
    if args.out.resolve() != ROOT:
        for path in (annotations, ROOT / "data/terrain-readings.json"):
            target = args.out / "data" / path.name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(path.read_bytes())
    stats, review = {}, defaultdict(list)
    extra_cards = read_cards(harness / ".ocs-library" / module["vmod_file"], boards)
    links, forms = counters(out, slots, labels, stats, review, extra_cards)
    effects(out, harness, boards, library_pieces, stats)
    by_print, layouts = layers(out, harness, boards, atlas, stats, review)
    make_setup(out, build, slots, links, forms, by_print, layouts, library_pieces, stats, review)
    out.save("data/review.json", dict(review))
    out.hashes["data/annotations.json"] = digest(annotations)
    out.hashes["data/terrain-readings.json"] = digest(ROOT / "data/terrain-readings.json")
    hashes = dict(sorted(out.hashes.items()))
    fingerprint = hashlib.sha256(compact(hashes).encode("utf8")).hexdigest()
    files = {Path(k).name: v for k, v in hashes.items() if k.startswith("data/source/")}
    additional = {k: v for k, v in hashes.items() if not k.startswith("data/source/")}
    out.save("data/source-index.json", dict(schemaVersion=1, workId=WORK, sourceProject=MODULE,
                                            sourceRevision=SHA, status="data_only", batch=args.batch,
                                            fingerprint="sha256:" + fingerprint, counts=stats,
                                            files=files, additionalFiles=additional))
    print(compact(stats))
    print("sha256", fingerprint)


if __name__ == "__main__":
    main()
