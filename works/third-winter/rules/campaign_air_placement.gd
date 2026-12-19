extends RefCounted

## TTW 2.1b / 3.1b：新到或重建的飞机「在任一处于补给追溯内的空军基地」以 Active 状态出现。
## 06/07 的飞机原文写 any air base，导出时只能进待放置池（`opening.pool`）；本模块把
## 池里的飞机按玩家选择落到图上空军基地或剧本声明的离图空军盒，落位即 Active。

const Result := preload("res://scripts/core/result.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignOffmapAir := preload("res://works/third-winter/rules/campaign_offmap_air.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")

const TYPE := "place-campaign-aircraft"
const TYPE_RETURN := "return-campaign-aircraft"
const SIDES := ["axis", "soviet"]
const TRACE_MOBILITY := "leg"


## 池里尚未落位的飞机：创建档案时从 `opening.pool` 抄入的 `state.airPool`。
static func pool(state: Dictionary) -> Array:
	var value: Variant = state.get("airPool")
	return (value as Array) if value is Array else []


static func pool_for(state: Dictionary, side: String) -> Array:
	return pool(state).filter(func(entry: Variant) -> bool:
		return entry is Dictionary and str((entry as Dictionary).get("side", "")) == side)


## 池里某型飞机还剩几架。
static func count_for(state: Dictionary, side: String, definition: String) -> int:
	var total := 0
	for entry: Dictionary in pool_for(state, side):
		if str(entry.get("definition", "")) == definition:
			total += 1
	return total


## 池里该型号的下一枚 id（按导出顺序，不重排）。
static func next_id_for(state: Dictionary, side: String, definition: String) -> String:
	for entry: Dictionary in pool_for(state, side):
		if str(entry.get("definition", "")) == definition:
			return str(entry.get("id", ""))
	return ""


## 该阵营可用的落位基地：地图上的本方空军基地 + 剧本声明的离图空军盒。
static func bases(state: Dictionary, side: String, data: Dictionary) -> Array:
	var result := []
	for entry: Dictionary in (state.get("opening", {}).get("airBases", []) as Array):
		if str(entry.get("side", "")) != side:
			continue
		var hex := HexGrid.hex_id(str(entry.get("hex", "")))
		if hex != "":
			result.append({"kind": "hex", "hex": hex})
	var east := {"kind": "off-map-air", "box": "east"}
	if CampaignOffmapAir.usable(east, side, data):
		result.append(east)
	# TTW 1.3：轴心的罗马尼亚空军盒也是可选落位处。
	if RumaniaAirBox.configured(data) and RumaniaAirBox.usable_by(side):
		result.append({"kind": "off-map-air", "box": RumaniaAirBox.NAME})
	return result


static func _rumania_count(state: Dictionary, side: String) -> int:
	var total := 0
	for raw: Variant in (state.get("opening", {}).get("pieces", []) as Array):
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("side", "")) != side or str(piece.get("kind", "")) != "aircraft":
			continue
		if RumaniaAirBox.is_box(piece.get("location")):
			total += 1
	return total


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "setup":
		return Result.failure("air_placement_closed", "飞机进驻只在初设阶段")
	var side := str(action.get("side", actor))
	if not (side in SIDES):
		return Result.failure("air_placement_side", "无法识别阵营")
	var done_value: Variant = state.get("setup", {}).get("done", {})
	var done: Dictionary = done_value if done_value is Dictionary else {}
	if bool(done.get(side, false)):
		return Result.failure("air_placement_closed", "%s初设已经结束" % ("苏军" if side == "soviet" else "轴心"))
	var piece_id := str(action.get("pieceId", ""))
	var entry := _entry(state, side, piece_id)
	if entry.is_empty():
		return Result.failure("air_placement_piece", "请选择本方待放置的飞机")
	var base := _normalize_base(action.get("base"))
	if base.is_empty():
		return Result.failure("air_placement_base", "请选择空军基地或离图空军盒")
	var checked := _base_error(state, side, base, data)
	if checked != "":
		var reason := RumaniaAirBox.error_message(checked) if checked.begins_with("rumania_") \
			else "该处不能进驻飞机"
		return Result.failure(checked, reason)
	var next: Dictionary = state.duplicate(true)
	var remaining := []
	for row: Variant in pool(next):
		if row is Dictionary and str((row as Dictionary).get("id", "")) == piece_id:
			continue
		remaining.append(row)
	next["airPool"] = remaining
	# 战役状态里飞机一律登记在 `state.opening.pieces`：作战/轰炸取机（campaign_combat._piece_index）、
	# 任务编组（campaign_air_mission._pieces）、罗马尼亚盒（rumania_air_box）、
	# 名册（scorpion_view._source）都只读这个键，写顶层 state.pieces 会让飞机在盘面上消失。
	var pieces: Array = (next.get("opening", {}).get("pieces", []) as Array).duplicate(true)
	pieces.append({
		"id": piece_id,
		"kind": "aircraft",
		"side": side,
		"definition": str(entry.get("definition", "")),
		"location": base,
		"stepsLost": 0,
		"reduced": entry.get("reduced") == true,
		"active": true,
		"setupPlaced": true,
		"setupOrder": int(entry.get("setupOrder", -1)),
	})
	next.opening["pieces"] = pieces
	return Result.success(next)


## 初设期把刚落到盘上/盒里的本方飞机放回待落位池（界面「点压暗卡回手」）。
static func return_to_pool(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "setup":
		return Result.failure("air_placement_closed", "飞机进驻只在初设阶段")
	var side := str(action.get("side", actor))
	if not (side in SIDES):
		return Result.failure("air_placement_side", "无法识别阵营")
	var done_value: Variant = state.get("setup", {}).get("done", {})
	var done: Dictionary = done_value if done_value is Dictionary else {}
	if bool(done.get(side, false)):
		return Result.failure("air_placement_closed", "%s初设已经结束" % ("苏军" if side == "soviet" else "轴心"))
	var piece_id := str(action.get("pieceId", ""))
	var pieces: Array = state.get("opening", {}).get("pieces", [])
	var found_index := -1
	for index in pieces.size():
		var raw: Variant = pieces[index]
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("id", "")) == piece_id:
			found_index = index
			break
	if found_index < 0:
		return Result.failure("air_placement_piece", "请选择本方待放置的飞机")
	var found: Dictionary = pieces[found_index]
	if str(found.get("side", "")) != side or str(found.get("kind", "")) != "aircraft" \
			or found.get("setupPlaced", false) != true:
		return Result.failure("air_placement_piece", "这架飞机不是初设中刚落位的")
	var next: Dictionary = state.duplicate(true)
	var next_pieces: Array = (next.opening.pieces as Array).duplicate(true)
	next_pieces.remove_at(found_index)
	next.opening["pieces"] = next_pieces
	var pool_value: Variant = next.get("airPool")
	var pool_next: Array = (pool_value as Array).duplicate(true) if pool_value is Array else []
	var returned := {"id": piece_id, "side": side, "definition": str(found.get("definition", "")),
		"reduced": found.get("reduced") == true}
	if found.has("setupOrder"):
		returned["setupOrder"] = int(found.get("setupOrder", -1))
	pool_next.append(returned)
	next["airPool"] = pool_next
	return Result.success(next)


static func _entry(state: Dictionary, side: String, piece_id: String) -> Dictionary:
	if piece_id == "":
		return {}
	for entry: Dictionary in pool_for(state, side):
		if str(entry.get("id", "")) == piece_id:
			return entry
	return {}


static func _normalize_base(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var kind := str((value as Dictionary).get("kind", ""))
	if kind == "hex":
		var hex := HexGrid.hex_id(str((value as Dictionary).get("hex", "")))
		return {"kind": "hex", "hex": hex} if hex != "" else {}
	if kind == "off-map-air":
		return {"kind": "off-map-air", "box": str((value as Dictionary).get("box", "east"))}
	return {}


static func _base_error(state: Dictionary, side: String, base: Dictionary, data: Dictionary) -> String:
	if str(base.get("kind", "")) == "off-map-air":
		if CampaignOffmapAir.usable(base, side, data):
			return ""
		if str(base.get("box", "")) == RumaniaAirBox.NAME:
			if not RumaniaAirBox.configured(data) or not RumaniaAirBox.usable_by(side):
				return "air_placement_base"
			if _rumania_count(state, side) >= RumaniaAirBox.LIMIT:
				return "rumania_air_box_limit"
			return ""
		return "air_placement_base"
	var hex := str(base.get("hex", ""))
	var friendly := false
	for entry: Dictionary in (state.get("opening", {}).get("airBases", []) as Array):
		if str(entry.get("side", "")) == side and HexGrid.hex_id(str(entry.get("hex", ""))) == hex:
			friendly = true
			break
	if not friendly:
		return "air_placement_base"
	if not CampaignSupply.network_for(state, data, side).has_trace(hex, TRACE_MOBILITY):
		return "air_placement_supply"
	return ""