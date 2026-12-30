"""Export adjudication fields from verified local OCS map snapshots."""
from pathlib import Path
import hashlib
import json
import sys

ROOT = Path(__file__).resolve().parents[3]
HEX_FIELDS = ("hex_id", "panel", "col", "row", "print_row", "col_world", "row_world", "center_px",
              "on_map", "state", "seam_twin", "terrains_present", "terrain", "movement_terrain",
              "city_level", "city_name", "city_role", "entry_letter", "supply_source", "printed_facility",
              "blocked_kind", "kerch_ice_move", "sivash_class", "merge_weak_src",
              # 2026-12-30 起 2in1 源库带印面格内要素（港口/渡轮/场点），原样导出：
              # 港口容量按印面 token(T) 记（port_capacity_t），年代差异走 *_by_era；
              # 渡轮按两格成对（ferry_pair 已是该库格号）；场点只 AEP/NRP 两种。
              "port_hex", "port_capacity_t", "port_capacity_sp", "port_capacity_t_by_era",
              "port_capacity_sp_by_era", "port_status", "port_basis", "port_pano",
              "ferry_hex", "ferry_pair", "ferry_status", "ferry_basis", "ferry_pano",
              "sea_mark", "sea_mark_box", "sea_mark_mileage", "sea_mark_rule",
              "sea_mark_status", "sea_mark_basis")
BOOL_HEX_FIELDS = ("port_hex", "ferry_hex")
EDGE_FIELDS = ("edge_key", "hex_a", "hex_b", "dir_a", "dir_b", "edge_terrain", "blocked_kind",
               "river_class", "road_present", "road_subclass", "rail_present", "rail_class",
               "bridge", "road_mp", "river_mp", "spit", "seam_edge")

PACKS = {
    "tfb": ("OCS被遗忘的战役", "定稿封版.json", "works/tfb/data/map.json"),
    "tfb-ttw": ("OCS_TFB_TTW_合并", "定稿封版.json", "works/linked-campaigns/data/tfb-ttw-map.json"),
    "ttw-crimea": ("OCS_TTW_克里米亚_合并", "封版.json", "works/linked-campaigns/data/ttw-crimea-map.json"),
}
WORK_IDS = {"TFB": "tfb", "TTW": "third-winter", "Crimea": "crimea"}


def read_snapshot(directory, seal, part, map_id):
    source = directory / f"map_{part}.json"
    raw = source.read_bytes()
    document = json.loads(raw)
    expected = seal["md5"][part]
    if not hashlib.md5(raw).hexdigest().startswith(expected):
        # Some exports acquired a metadata-only patch after their seal.
        matching = [
            f for f in directory.glob(f"map_{part}_*.json")
            if hashlib.md5(f.read_bytes()).hexdigest().startswith(expected)
        ]
        if not matching or json.loads(matching[0].read_bytes())["items"] != document["items"]:
            raise ValueError(f"{map_id} {source.name}: differs from sealed records")
    return document, hashlib.sha256(raw).hexdigest()


def pick(row, fields):
    return {key: row[key] for key in fields if row.get(key) is not None}


def hex_row(row, map_id):
    result = pick(row, HEX_FIELDS)
    for key in BOOL_HEX_FIELDS:
        if key in result and not result[key]:
            del result[key]
    if map_id == "tfb":
        return result
    sources = row.get("src", row.get("merge_src", []))
    result["sources"] = [
        {"work": WORK_IDS[s.get("game", s.get("db"))], "hex": s.get("hex_id", s.get("hex"))}
        for s in sources
    ]
    return result


def write_pack(source, map_id, entry):
    folder, seal_name, output_name = entry
    directory = source / folder / "地图判读" / "out"
    seal = json.loads((directory / seal_name).read_bytes())
    if seal["status"] != "CLOSED":
        raise ValueError(f"{map_id}: map seal is not closed")
    hexes, hex_hash = read_snapshot(directory, seal, "hexes", map_id)
    edges, edge_hash = read_snapshot(directory, seal, "edges", map_id)
    hex_rows = [hex_row(row, map_id) for row in hexes["items"]]
    edge_rows = [pick(row, EDGE_FIELDS) for row in edges["items"]]
    routes = list(hexes.get("ferry_routes") or [])
    marks = list(hexes.get("sea_marks") or [])
    header = {
        "id": map_id, "source": folder + "/地图判读/out", "version": seal.get("version", seal.get("ver")),
        "sha256": {"hexes": hex_hash, "edges": edge_hash},
        "hexCount": len(hex_rows), "edgeCount": len(edge_rows),
    }
    if routes:
        header["ferryRouteCount"] = len(routes)
    if marks:
        header["seaMarkCount"] = len(marks)
    output = ROOT / output_name
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("w", encoding="utf-8", newline="\n") as file:
        dump = lambda row: json.dumps(row, ensure_ascii=False, separators=(",", ":"))
        file.write('{"snapshot":' + dump(header) + ',\n"hexes":[\n')
        file.write(",\n".join(map(dump, hex_rows)))
        file.write('\n],\n"edges":[\n')
        file.write(",\n".join(map(dump, edge_rows)))
        file.write("\n]")
        # 顶层渡口航线与场点汇总表只在含它们的库里出现（刻赤航线、AEP/NRP 汇总），
        # 格级数据在 hexes 行内，顶层表是给「按箱找入场点」「按航线查端点」用的索引。
        if routes:
            file.write(',\n"ferry_routes":[\n')
            file.write(",\n".join(map(dump, routes)))
            file.write("\n]")
        if marks:
            file.write(',\n"sea_marks":[\n')
            file.write(",\n".join(map(dump, marks)))
            file.write("\n]")
        file.write("}\n")
    print(map_id, len(hex_rows), len(edge_rows), len(routes), len(marks), output.stat().st_size)


if __name__ == "__main__":
    source_root = Path(sys.argv[1])
    for identifier, pack in PACKS.items():
        write_pack(source_root, identifier, pack)
