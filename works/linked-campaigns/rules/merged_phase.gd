extends RefCounted

## L2（联动层）：合并阶段游标的「当前行动方」（#224 从 `runtime/merged_campaign.gd` 下移）。
##
## 为什么下移：`runtime/merged_fuel.gd` 要按行动方取燃料判据，原先 preload `merged_campaign.gd`
## 拿 `phase_actor`，这条边使 `merged_campaign` 不能反过来用燃料网（会成 preload 环）。
## `phase_actor` 只读阶段游标与 L1 `phase_order.gd`，属纯判定，放 rules 层后两端共用。

const Phase := preload("res://scripts/rules/series/phase_order.gd")


static func actor(game: Dictionary) -> String:
	if bool(game.get("over", false)):
		return ""
	var cursor_v: Variant = game.get("cursor", {})
	if not cursor_v is Dictionary or (cursor_v as Dictionary).is_empty():
		return ""
	var cursor: Dictionary = cursor_v
	var phase_name := str(cursor.get("phase", ""))
	if not Phase.is_phase(phase_name):
		return ""
	return Phase.conducted_by(phase_name, str(cursor.get("phasing", "")))


## 阶段开始时的战斗窗口重置（§9.1「每格每阶段至多一次攻击」+ §8.1「一起突袭的攻方
## 本阶段开始时就同在目标格」）。两个键都只按阶段活：`attacked` 记本阶段已攻的格，
## `phaseStartOrigins` 记各单位本阶段开始时的所在格。
##
## 放在本模块而不是 `merged_combat.gd`：`merged_campaign.gd::_set_cursor` 每次换阶段都要调，
## 若调战斗模块就成 `merged_campaign → merged_combat → merged_barrage → merged_campaign` 的
## preload 环；阶段窗口本身也只依赖游标，属纯判定。
static func begin_combat_window(game: Dictionary) -> void:
	game["attacked"] = {}
	var origins := {}
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	for raw_id: Variant in units.keys():
		var unit: Variant = units[raw_id]
		if not unit is Dictionary:
			continue
		var hex := str((unit as Dictionary).get("hex", ""))
		if hex == "":
			continue
		origins[str(raw_id)] = hex
	game["phaseStartOrigins"] = origins
