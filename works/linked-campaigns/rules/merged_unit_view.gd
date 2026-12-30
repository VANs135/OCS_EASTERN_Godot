extends RefCounted

## L2（联动层）：合并件的归一单位视图（#224 从 `runtime/merged_movement.gd` 下移）。
##
## 为什么要下移到 rules：CRM 05 ②档的「追溯补给」要在 rules 侧（`merged_crimea_victory.gd`）
## 判「该格有无追溯补给」，而 `merged_fuel.gd::environment` 的 ZOC / 司令部投送都按**归一单位**
## 取数。若直接 preload runtime 侧的 `merged_movement.gd`，会形成
## `movement → campaign → victory → crimea_victory → movement` 的 preload 环；把归一逻辑放到
## rules 层后，runtime 侧与 rules 侧共用同一份实现，`merged_movement.gd::unit_view` 保留同名转调。
##
## 两套印面方言：
##   `stats.front/back`（TFB 与克里米亚的 VASSAL 印面）→ 走 `counter_movement.gd::ground`，
##     机动类型由 MA 底色（白/黑/红/黄）折算，MA 取当前面；合并快照丢了底色，
##     由会话层注入的 `mergedUnitColors`（按 `stats.id` 索引）补回，补不回就让 `mobility` 留空；
##   平字段（第三冬的生成方言：`attack/move/mobility/allowance`）→ 直接落同名字段。

const Counter := preload("res://scripts/data/counter_movement.gd")


## 全部在册件归一成通规形状 `{id: unit}`（与 `merged_movement.gd::state_view().units` 同一口径）。
static func units_of(game: Dictionary) -> Dictionary:
	var units := {}
	var defs: Dictionary = game.get("openingUnitDefinitions", {}) \
		if game.get("openingUnitDefinitions") is Dictionary else {}
	var colors: Dictionary = game.get("mergedUnitColors", {}) \
		if game.get("mergedUnitColors") is Dictionary else {}
	var pieces: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	for raw_id: Variant in pieces.keys():
		var piece: Variant = pieces[raw_id]
		if not piece is Dictionary:
			continue
		var definition: Variant = defs.get(str((piece as Dictionary).get("definitionId", "")), {})
		var unit := unit_view(piece, definition if definition is Dictionary else {}, colors)
		unit["id"] = str(raw_id)
		units[str(raw_id)] = unit
	return units


static func unit_view(piece: Dictionary, definition: Dictionary = {},
		colors: Dictionary = {}) -> Dictionary:
	var unit: Dictionary = piece.duplicate(true)
	var stats: Variant = definition.get("stats", piece.get("stats", {}))
	# 视图是只读契约（`state_view` 本身不回灌）：`openingUnitDefinitions[*].stats` 与
	# `openingData` 里的同一批 stats 是共享引用，而 `openingData` 会随存档落盘
	# （`merged_save.gd::SKIP_KEYS` 只剔 `openingUnitDefinitions`），所以补 `ma_color` 必须在副本上做。
	# 直接写共享字典会把注入色写进存档（实测 1293 面、+56 KB），并把 `mergedUnitColors`
	# 变成「先到先得」——注入表日后修正色值也不再生效。
	var profile: Dictionary = (stats as Dictionary).duplicate(true) if stats is Dictionary else {}
	if not unit.get("stats") is Dictionary:
		unit["stats"] = profile
	if profile.has("front") or profile.has("back"):
		var def_id := str(profile.get("id", ""))
		var colored: Variant = colors.get(def_id, null)
		if colored is Dictionary:
			for face_name: String in ["front", "back"]:
				var face: Variant = profile.get(face_name, null)
				if not face is Dictionary or str((face as Dictionary).get("ma_color", "")) != "":
					continue
				var color := str((colored as Dictionary).get(face_name, ""))
				if color != "":
					(face as Dictionary)["ma_color"] = color
		var merged := Counter.ground(unit, profile)
		unit = merged
		unit["mobility"] = str(unit.get("mobility", ""))
	else:
		unit["combat"] = bool(unit.get("combat", false))
		unit["attackCapable"] = _num(profile.get("attack", 0)) > 0.0 and bool(unit.get("combat", false))
		unit["mode"] = str(unit.get("mode", "combat"))
		unit["moveMode"] = unit.get("mode") == "move"
		unit["mobility"] = str(profile.get("mobility", ""))
		unit["allowance"] = _num(profile.get("allowance", 0.0))
		var printed := _num(unit.get("re", profile.get("RE", 0.0)))
		if printed <= 0.0:
			printed = _num(unit.get("printedRe", 1.0))
		unit["printedRe"] = printed
	unit["id"] = str(unit.get("id", ""))
	unit["name"] = str(definition.get("name", unit.get("name", "")))
	unit["side"] = str(unit.get("side", ""))
	unit["hex"] = str(unit.get("hex", ""))
	unit["kind"] = str(unit.get("kind", "ground"))
	unit["movementSupported"] = unit.get("movementSupported", true)
	# §12.5c-A：编队归属是印面事实，`Counter.ground` 归一后仍按 piece 原值带回（不用 ref 前缀猜）。
	unit["formationLabel"] = str(piece.get("formationLabel", unit.get("formationLabel", "")))
	# §13.1b / §12.5c-B：司令部的投送距离是印刷值（战斗面 `dropRange`、移动面 `moveDropRange`）。
	# 这里只把印面事实归一成通规形状 `headquarters.throwRange/mobility`，判定仍归 L1 `hq.gd`/`fuel.gd`。
	# 司令部与该作印值同口径，不能只看 `kind`：合并件里第三冬写 `kind`，TFB/克里米亚只带 `combatCategory=="hq"`。
	var is_hq := str(profile.get("kind", "")) == "hq" or str(profile.get("combatCategory", "")) == "hq"
	if is_hq and str(profile.get("kind", "")) != "air-army-hq" and str(profile.get("kind", "")) != "luftflotte-hq":
		var throw_v: Variant = _drop_range(profile, str(unit.get("mode", "combat")))
		if throw_v != null:
			var kessel := str(profile.get("hqKind", "")) == "kessel"
			unit["headquarters"] = {"throwRange": float(throw_v),
				"mobility": "leg" if kessel else "wheel", "kessel": kessel}
	return unit


## 印面投送距离按当前面取：移动面优先 `moveDropRange`，战斗面优先 `dropRange`；
## 该面缺值时回落到另一面（只有一面有印值的司令部照样能投），两面都缺返回 null。
static func _drop_range(profile: Dictionary, mode: String) -> Variant:
	var combat_v: Variant = profile.get("dropRange")
	var move_v: Variant = profile.get("moveDropRange")
	var first: Variant = move_v if mode == "move" else combat_v
	var second: Variant = combat_v if mode == "move" else move_v
	if first is float or first is int:
		return float(first)
	if second is float or second is int:
		return float(second)
	return null


static func _num(value: Variant) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and (value as String).is_valid_float():
		return float(value)
	return 0.0
