extends RefCounted

## 第三冬专规堆叠覆盖点。
## TTW SR 未修改 OCS v4.3 §4.8a 的 10 RE 上限与超堆叠判定，因此本层不写数值，全部委托通规。
## 若将来专规或剧本要覆盖，只在此处加覆盖点，不在调用方写死。

const SeriesStacking := preload("res://scripts/rules/series/stacking.gd")
const Result := preload("res://scripts/core/result.gd")

const TYPE_REDUCE := "reduce-overstack"


static func limit() -> int:
	return SeriesStacking.limit()


static func overstacked_hexes(state: Dictionary, side: String) -> Array:
	return SeriesStacking.overstacked_hexes(state, side)


static func assert_phase_stacking(state: Dictionary, side: String) -> Dictionary:
	return SeriesStacking.assert_phase_stacking(state, side)


## OCS v4.3 §4.8a — 超堆叠拥有者自选消灭单位。增援阶段按 13.6 无超堆叠限制，不能借此消灭。
static func reduce_overstack(state: Dictionary, side: String, action: Dictionary) -> Dictionary:
	var cursor_value: Variant = state.get("cursor")
	if cursor_value is Dictionary and str((cursor_value as Dictionary).get("phase", "")) == "reinforcement":
		return Result.failure("reinforcement_stacking", "增援阶段没有超堆叠限制，不能执行超堆叠消灭")
	var raw_ids: Variant = action.get("unitIds", action.get("units", []))
	if raw_ids is String:
		raw_ids = [raw_ids]
	if not (raw_ids is Array):
		return Result.failure("overstack_units", "消灭单位列表无效")
	var unit_ids: Array = raw_ids as Array
	return SeriesStacking.reduce(state, side, str(action.get("hex", "")), unit_ids)
