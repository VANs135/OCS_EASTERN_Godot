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
