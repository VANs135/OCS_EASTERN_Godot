extends RefCounted

## L3（东线联动层）：§13.3c 火车卸货格与 §12.7 延补队台账（#232）。
##
## 本模块只把合并盘面/单位的**印刷事实**汇成按方取用的台账，并把可直接接进补给网的两项事实
## （可卸车节点、在盘延补队 links）交给 `merged_fuel.gd::environment`；判定（哪格受控、能否
## 连回补给源、13.3h 的铁路路径）仍全部归 L1 `supply_network.gd`，本层不重写规则。
##
## 三作各自的可卸车格口径已在 #218/#223 对齐过：
## - TFB：`_detrainable_terrain` = 城市格（Village/Minor/Major）或在场方面军级 HQ（`type == "Front"`）；
## - 第三冬 1.2b / 3.3a-B：Minor/Major City + Railhead + 方面军 HQ（`stats.hqKind == "front"`），不含 Village；
## - 克里米亚：城市格（Village/Minor/Major）+ 赫尔松（已在合并地图库标成城市格）。
## 合并层统一取成员作品公开的最宽交集口径（与 `merged_campaign.gd::_detrainable_hex` 同源）：
## 在盘城市格（Village/Minor/Major）或本方在盘方面军 HQ 所在格。港口格不单列——三作均把港口
## 印在城市格上（合并库里 2/18 个港口格全是城市格），单列会超出成员作品自己的可卸车格集合。

const CITY_LEVELS := ["Village", "Minor City", "Major City"]
const FRONT_HQ_KIND := "front"
const FRONT_HQ_TYPE := "Front"
const FRONT_HQ_ABILITIES := ["front_hq", "creates_detrainable"]
const EXTENDER_CAPABLE := "extender_capable"

const MergedControl := preload("res://works/linked-campaigns/rules/merged_control.gd")


static func definitions(game: Dictionary) -> Dictionary:
	return game.get("openingUnitDefinitions", {}) \
		if game.get("openingUnitDefinitions") is Dictionary else {}


## 件的印刷 `stats`：定义表优先（与 `openingUnitDefinitions[*].stats` 同一份引用），件自带 stats 兜底。
static func stats_of(piece: Dictionary, game: Dictionary) -> Dictionary:
	var defs: Dictionary = definitions(game)
	var def: Variant = defs.get(str(piece.get("definitionId", "")), null)
	if def is Dictionary:
		var stats: Variant = (def as Dictionary).get("stats", null)
		if stats is Dictionary:
			return stats
	var own: Variant = piece.get("stats", null)
	return own if own is Dictionary else {}


## 在盘且未毁未灭的件（units 表 + markers 表）：[{id, piece, source}]。
## 盒内（status == "box" / "unplaced"）与无格号的件不进来。
static func on_map_pieces(game: Dictionary) -> Array:
	var out: Array = []
	var units_v: Variant = game.get("units", {})
	if units_v is Dictionary:
		for raw_id: Variant in (units_v as Dictionary).keys():
			var raw_unit: Variant = (units_v as Dictionary)[raw_id]
			if not raw_unit is Dictionary:
				continue
			var unit: Dictionary = raw_unit
			if bool(unit.get("destroyed", false)) or bool(unit.get("eliminated", false)):
				continue
			var hex := str(unit.get("hex", ""))
			if hex == "" or str(unit.get("status", "on-map")) != "on-map":
				continue
			out.append({"id": str(raw_id), "piece": unit, "source": "units"})
	var markers_v: Variant = game.get("markers", [])
	if markers_v is Array:
		for raw_marker: Variant in (markers_v as Array):
			if not raw_marker is Dictionary:
				continue
			var marker: Dictionary = raw_marker
			if bool(marker.get("destroyed", false)) or bool(marker.get("eliminated", false)):
				continue
			if str(marker.get("hex", "")) == "":
				continue
			out.append({"id": str(marker.get("id", "")), "piece": marker, "source": "marker"})
	return out


## 印面事实：该件是不是方面军级 HQ。只看印刷定义（不看番号文字，避免把「Sov 3 Ukr Front -
## 17th Air Army」这类空军司令部误算成方面军）：
## - 第三冬：`hqKind == "front"` 或印面能力 `front_hq`/`creates_detrainable`；
## - TFB：`type == "Front"`；
## - 克里米亚：`type` 为「HQ … Front」（如 `HQ Coastal Front`）。
static func is_front_hq(piece: Dictionary, game: Dictionary) -> bool:
	var stats: Dictionary = stats_of(piece, game)
	if str(stats.get("hqKind", "")) == FRONT_HQ_KIND:
		return true
	var kind := str(stats.get("type", ""))
	if kind == FRONT_HQ_TYPE or (kind.begins_with("HQ ") and kind.ends_with(" Front")):
		return true
	var abilities: Variant = stats.get("abilities", [])
	if abilities is Array:
		for ability: Variant in (abilities as Array):
			if str(ability) in FRONT_HQ_ABILITIES:
				return true
	return false


## 任意一方在盘方面军 HQ 所在格（`merged_campaign.gd::_front_hq_at` 与到达落点口径共用）。
static func front_hq_at(game: Dictionary, hex: String) -> bool:
	for raw: Variant in on_map_pieces(game):
		var piece: Dictionary = (raw as Dictionary).piece
		if str(piece.get("hex", "")) == hex and is_front_hq(piece, game):
			return true
	return false


## 该方在盘方面军 HQ 所在格集合（`{hex: true}`）。
static func front_hq_hexes(game: Dictionary, side: String) -> Dictionary:
	var out := {}
	for raw: Variant in on_map_pieces(game):
		var piece: Dictionary = (raw as Dictionary).piece
		if str(piece.get("side", "")) != side or not is_front_hq(piece, game):
			continue
		var hex := str(piece.get("hex", ""))
		if hex != "":
			out[hex] = true
	return out


## §13.3c 可卸车格**节点**（不看是否压铁路/受控/连回源）：
## 在盘城市格 + 本方在盘方面军 HQ 格。
static func detrainable_nodes(game: Dictionary, side: String) -> Dictionary:
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = raw.get("hexes", {}) if raw.get("hexes") is Dictionary else {}
	var out := {}
	for raw_hex: Variant in hexes.keys():
		var raw_cell: Variant = hexes[raw_hex]
		if not raw_cell is Dictionary:
			continue
		var cell: Dictionary = raw_cell
		if not bool(cell.get("on_map", true)):
			continue
		if str(cell.get("city_level", "")) in CITY_LEVELS:
			out[str(raw_hex)] = true
	for raw_hex: Variant in front_hq_hexes(game, side).keys():
		if hexes.has(str(raw_hex)):
			out[str(raw_hex)] = true
	return out


## 单格判据（给 `merged_fuel.gd` 的 `detrainable` 回调用；批量时应直接传 `detrainable_nodes` 的结果）。
static func is_detrainable_node(game: Dictionary, hex: String, side: String) -> bool:
	return detrainable_nodes(game, side).has(hex)


## 合并地图库的铁路格集（边有 `rail_present`；键 `hex_a|hex_b` 或 `a-b` 两种写法都认，同 `_rail_sets`）。
static func rail_hexes(game: Dictionary) -> Dictionary:
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var rows: Dictionary = raw.get("edges", {}) if raw.get("edges") is Dictionary else {}
	var out := {}
	for raw_key: Variant in rows.keys():
		var raw_edge: Variant = rows[raw_key]
		if not raw_edge is Dictionary:
			continue
		var edge: Dictionary = raw_edge
		if edge.get("rail_present", false) != true:
			continue
		var from := str(edge.get("hex_a", ""))
		var to := str(edge.get("hex_b", ""))
		if from == "" or to == "":
			var split := str(raw_key).split("|")
			if split.size() != 2:
				split = str(raw_key).split("-")
			if split.size() != 2:
				continue
			from = str(split[0])
			to = str(split[1])
		out[from] = true
		out[to] = true
	return out


## §13.3c 火车卸货格台账（每方一份，按格号排序）：
## 行 = 盘上同时具备「可卸车节点」与「压铁路」两事实的格；`controlled` 与 `unload` 分列，
## 让调用方/审查一眼看出是哪一条没满足（`unload` = 节点 ∧ 压轨 ∧ 本方控制；
## 能否沿铁路连回补给源与 13.3b-ZOC 由 L1 `supply_network.gd` 再判）。
static func train_unload_ledger(game: Dictionary, side: String) -> Array:
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = raw.get("hexes", {}) if raw.get("hexes") is Dictionary else {}
	var rail: Dictionary = rail_hexes(game)
	var hq_hexes: Dictionary = front_hq_hexes(game, side)
	var nodes: Dictionary = detrainable_nodes(game, side)
	var candidates: Array = []
	for raw_hex: Variant in nodes.keys():
		var hex := str(raw_hex)
		if rail.has(hex) and hexes.has(hex):
			candidates.append(hex)
	candidates.sort()
	var control: Dictionary = MergedControl.control_map(game, candidates)
	var rows: Array = []
	for raw_hex: Variant in candidates:
		var hex := str(raw_hex)
		var cell: Dictionary = hexes[hex] if hexes[hex] is Dictionary else {}
		var owner := str(control.get(hex, ""))
		var controlled: bool = owner == side
		rows.append({
			"hex": hex,
			"city": str(cell.get("city_level", "")),
			"frontHq": hq_hexes.has(hex),
			"owner": owner,
			"controlled": controlled,
			"unload": controlled,
		})
	return rows


## §13.3c 本方当前可卸车格（节点 ∧ 压铁路 ∧ 本方控制），按格号排序。
static func train_unload_hexes(game: Dictionary, side: String) -> Array:
	var out: Array = []
	for raw_row: Variant in train_unload_ledger(game, side):
		var row: Dictionary = raw_row
		if bool(row.get("unload", false)):
			out.append(str(row.hex))
	return out


## §12.7 延补队台账（每方一份，按格号、id 排序）：
## 在盘且带 `extender` 事实（`{range, kind|mobility, ste?}`）的本方件。
## 12.7d 运输点数翻面与 TTW 3.6 特殊卡车延补队池子的**动作**尚未接到合并层，
## 这里先如实汇总所有「已在盘」的延补队（动作落地后自动被这张表看见）。
static func extender_ledger(game: Dictionary, side: String) -> Array:
	var rows: Array = []
	for raw: Variant in on_map_pieces(game):
		var entry: Dictionary = raw
		var piece: Dictionary = entry.piece
		if str(piece.get("side", "")) != side:
			continue
		var extender_v: Variant = piece.get("extender", null)
		if not extender_v is Dictionary:
			continue
		var extender: Dictionary = extender_v
		var mobility := str(extender.get("kind", extender.get("mobility", "")))
		rows.append({
			"id": str(entry.id),
			"unitId": str(piece.get("unitId", "")),
			"ref": str(piece.get("ref", "")),
			"hex": str(piece.get("hex", "")),
			"range": float(extender.get("range", 0.0)),
			"mobility": mobility,
			"ste": bool(extender.get("ste", false)),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.hex) != str(b.hex):
			return str(a.hex) < str(b.hex)
		return str(a.id) < str(b.id))
	return rows


## §12.7a–c：给 L1 `supply_network.gd` 的 `extenders` 选项形状 `{id, hex, range, mobility}`。
## 印面缺投递距离或机动类型（`range <= 0` / 空类型）的件宁缺不猜，不进场。
static func extender_links(game: Dictionary, side: String) -> Array:
	var links: Array = []
	for raw_row: Variant in extender_ledger(game, side):
		var row: Dictionary = raw_row
		if float(row.range) <= 0.0 or str(row.mobility) == "" or str(row.hex) == "":
			continue
		links.append({"id": str(row.id), "hex": str(row.hex),
			"range": float(row.range), "mobility": str(row.mobility)})
	return links


## §12.7a/d 运输点数台账（每方一份，按格号、id 排序）：
## 在盘且印面能力含 `extender_capable` 的件，带印刷点数（`stats.transportPoints`）与延补队面
## 投递距离（`stats.extenderRange`，只有 5 点件印了该面，缺值给 0 表示不能翻面）。
## 编内卡车（`organic_truck`）单列 `organic` 标记——12.7a 永远不能组成延补队。
static func transport_point_ledger(game: Dictionary, side: String) -> Array:
	var rows: Array = []
	for raw: Variant in on_map_pieces(game):
		var entry: Dictionary = raw
		var piece: Dictionary = entry.piece
		if str(piece.get("side", "")) != side:
			continue
		var stats: Dictionary = stats_of(piece, game)
		var abilities: Variant = stats.get("abilities", [])
		if not abilities is Array or not (abilities as Array).has(EXTENDER_CAPABLE):
			continue
		rows.append({
			"id": str(entry.id),
			"unitId": str(piece.get("unitId", "")),
			"ref": str(piece.get("ref", "")),
			"hex": str(piece.get("hex", "")),
			"mobility": str(stats.get("mobility", "")),
			"allowance": float(stats.get("allowance", 0.0)),
			"points": int(stats.get("transportPoints", 0)),
			"extenderRange": float(stats.get("extenderRange", 0.0)),
			"organic": (abilities as Array).has("organic_truck"),
			"flippable": float(stats.get("extenderRange", 0.0)) > 0.0 \
				and not (abilities as Array).has("organic_truck"),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.hex) != str(b.hex):
			return str(a.hex) < str(b.hex)
		return str(a.id) < str(b.id))
	return rows
