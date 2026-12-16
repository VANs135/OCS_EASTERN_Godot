extends RefCounted

## 通规 §15.1 · TTW 2.1b / 3.1b · 06 p.43（离图盒免费整补）。
## 整备阶段的判据一律取自 `scripts/rules/series/airbase.gd`：每座基地每阶段一次、
## 费用固定 1T、名额 = 等级×2（简易机场 1 架）、未被抵消的敌方 ZOC 内不得整备、天气从不禁止。
## 本文件只做战役态的读写：基地取 `opening.airBases`（06 另加离图盒）、飞机取 `opening.pieces`、
## 费用取具象补给（`CampaignSupply.debit_dump`，1 token = 1T）。

const Result := preload("res://scripts/core/result.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignOffmapAir := preload("res://works/third-winter/rules/campaign_offmap_air.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")
const SupplyPosition := preload("res://works/third-winter/rules/supply_position.gd")

const TYPE := "refit-campaign-aircraft"
const BOX_KEY := "off-map-air:east"
const RUMANIA_BOX_KEY := "off-map-air:rumania"


## 本阶段的整备账；换回合或换行动方自动重开，不需要额外清理。
static func _book(state: Dictionary, actor: String) -> Dictionary:
	var book: Variant = state.get("campaignAirRefit")
	if book is Dictionary and int((book as Dictionary).get("turn", -1)) == int(state.get("turn", 0)) \
			and str((book as Dictionary).get("side", "")) == actor:
		return book
	return {"turn": int(state.get("turn", 0)), "side": actor, "paid": {}, "counts": {}, "ids": []}


## 该基地本阶段已整备的架数。
static func refitted(state: Dictionary, actor: String, key: String) -> int:
	return int((_book(state, actor).get("counts", {}) as Dictionary).get(key, 0))


## 该基地本阶段是否已付过 1T。
static func paid(state: Dictionary, actor: String, key: String) -> bool:
	return (_book(state, actor).get("paid", {}) as Dictionary).has(key)


## 可选基地：图上本方空军基地（等级>0 或简易机场）＋剧本声明的离图盒。
static func bases(state: Dictionary, side: String, data: Dictionary) -> Array:
	var result := []
	for raw: Variant in (state.get("opening", {}).get("airBases", []) as Array):
		if not raw is Dictionary:
			continue
		var base: Dictionary = raw
		if str(base.get("side", "")) != side:
			continue
		var hex := str(base.get("hex", ""))
		if hex == "":
			continue
		var level := int(base.get("level", 0))
		var strip_value: Variant = base.get("strip", null)
		var strip := false
		if strip_value is String:
			strip = strip_value != ""
		elif strip_value is bool:
			strip = strip_value
		var is_airstrip := strip and level <= 0
		var capacity := Airbase.refit_capacity(level, is_airstrip)
		if capacity <= 0:
			continue
		result.append({"key": hex, "kind": "hex", "hex": hex, "level": level,
			"capacity": capacity, "free": base.get("freeRefit") == true,
			"blocked": blocked(state, side, hex, data)})
	if CampaignOffmapAir.usable({"kind": "off-map-air", "box": "east"}, side, data):
		result.append({"key": BOX_KEY, "kind": "off-map-air", "hex": "", "box": "east",
			"level": CampaignOffmapAir.level(data),
			"capacity": CampaignOffmapAir.refit_capacity(data),
			"free": CampaignOffmapAir.free_refit(data), "blocked": false})
	# TTW 1.3：轴心罗马尼亚空军盒容量 4，驻盒免费整备。
	if RumaniaAirBox.configured(data) and RumaniaAirBox.usable_by(side):
		result.append({"key": RUMANIA_BOX_KEY, "kind": "off-map-air", "hex": "",
			"box": RumaniaAirBox.NAME, "level": 0, "capacity": RumaniaAirBox.LIMIT,
			"free": RumaniaAirBox.refit_free(), "blocked": false})
	return result


static func base_at(state: Dictionary, side: String, data: Dictionary, key: String) -> Dictionary:
	for entry: Dictionary in bases(state, side, data):
		if str(entry.get("key", "")) == key:
			return entry
	return {}


## 15.1C：未抵消的敌方 ZOC 内不得整备；同格本方战斗单位抵消该格敌 ZOC。
static func blocked(state: Dictionary, side: String, hex: String, data: Dictionary) -> bool:
	if hex == "":
		return false
	var zoc: Array = SupplyPosition.enemy_zoc(state.get("opening", {}).get("units", {}), side, data)
	if not zoc.has(hex):
		return false
	for id: String in (state.get("opening", {}).get("units", {}) as Dictionary):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == side and unit.get("combat") == true \
				and str(unit.get("hex", "")) == hex:
			return false
	return true


## 该处待整备（非 Active）的飞机：图上基地按格、离图盒按盒。
static func pending(state: Dictionary, side: String, entry: Dictionary) -> Array:
	var ids := []
	var kind := str(entry.get("kind", ""))
	var hex := str(entry.get("hex", ""))
	for raw: Variant in (state.get("opening", {}).get("pieces", []) as Array):
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("side", "")) != side or str(piece.get("kind", "")) != "aircraft":
			continue
		if piece.get("active") == true:
			continue
		var location: Dictionary = piece.get("location", {})
		if kind == "hex":
			if str(location.get("kind", "")) != "hex" or str(location.get("hex", "")) != hex:
				continue
		elif kind == "off-map-air":
			var entry_box := str(entry.get("box", "east"))
			var location_box := str(location.get("box", ""))
			if location_box != "":
				if location_box != entry_box:
					continue
			elif entry_box == "east" or not RumaniaAirBox.is_box(location):
				# 老存档的无 box 离图位只归罗马尼亚盒。
				continue
		else:
			continue
		ids.append(str(piece.get("id", "")))
	return ids


## 本阶段还能整备几架。
static func remaining(state: Dictionary, actor: String, entry: Dictionary) -> int:
	return maxi(0, int(entry.get("capacity", 0)) - refitted(state, actor, str(entry.get("key", ""))))


## 这一架要不要付 1T（同一基地本阶段只付一次；离图盒与包内标 freeRefit 的基地免付）。
static func cost(state: Dictionary, actor: String, entry: Dictionary) -> int:
	if entry.get("free") == true or paid(state, actor, str(entry.get("key", ""))):
		return 0
	return Airbase.refit_cost()


static func _window_error(state: Dictionary, actor: String) -> String:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "aircraft-refit":
		return "campaign_air_refit_phase"
	if str(cursor.get("phasing", "")) != actor:
		return "campaign_air_refit_side"
	return ""


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window := _window_error(state, actor)
	if window != "":
		return Result.failure(window, "只能在飞机整备阶段整备本方飞机")
	var key := str(action.get("base", ""))
	var entry := base_at(state, actor, data, key)
	if entry.is_empty():
		return Result.failure("campaign_air_refit_base", "请选择本方空军基地")
	if bool(entry.get("blocked", false)):
		return Result.failure("campaign_air_refit_zoc", "空军基地处于未被抵消的敌方 ZOC，不能整备（15.1C）")
	if remaining(state, actor, entry) <= 0:
		return Result.failure("campaign_air_refit_capacity", "该空军基地本阶段整备名额已满（15.1B）")
	var piece_id := str(action.get("pieceId", ""))
	if not pending(state, actor, entry).has(piece_id):
		return Result.failure("campaign_air_refit_piece", "该飞机不在此处或已处于 Active")
	var next: Dictionary = state.duplicate(true)
	var charge := cost(state, actor, entry)
	if charge > 0:
		var hex := str(entry.get("hex", ""))
		var have := int(((next.get("supplyDumps", {}) as Dictionary).get(actor, {}) as Dictionary).get(hex, 0))
		if have < charge:
			return Result.failure("campaign_air_refit_supply", "该基地格没有 %dT 可支付整备费用（15.1B）" % charge)
		if not CampaignSupply.debit_dump(next, actor, hex, charge):
			return Result.failure("campaign_air_refit_supply", "该基地格没有补给可付整备费")
	var pieces: Array = (next.get("opening", {}).get("pieces", []) as Array).duplicate(true)
	for raw: Variant in pieces:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == piece_id:
			(raw as Dictionary)["active"] = true
	next.opening["pieces"] = pieces
	var book := _book(next, actor)
	var paid_map: Dictionary = book.get("paid", {})
	var counts: Dictionary = book.get("counts", {})
	if charge > 0:
		paid_map[key] = true
	counts[key] = int(counts.get(key, 0)) + 1
	book["paid"] = paid_map
	book["counts"] = counts
	var ids: Array = book.get("ids", [])
	ids.append(piece_id)
	book["ids"] = ids
	next["campaignAirRefit"] = book
	return Result.success(next)