extends RefCounted

## OCS v4.3 §13.3d、§13.3f-B、§5.10e 铁路整格换轨判定（作品/剧本中立）。
## §13.3d：端头标记只随铁路修理单位的换轨工作移动，普通地面单位经过铁路格不改变端头位置；
## 本模块只判换轨本身，端头位置由轨距账本按换轨结果重算，故普通移动天然不影响端头。
## 只回答"这一步换轨是否允许"与"谁是换轨工兵"；图、轨距账本和 MA 计数由调用方给。

const RailTransport := preload("res://scripts/rules/series/rail_transport.gd")


## 顺序与 TS `railConversionRefusal` 一致：原始敌 ZOC → 战斗面（DG 例外）→ 换轨数量与 MA → 当回合接力。
## 13.3g D 的"最多 4 格、MA 不足取 MA"与 13.3g A 的"不得接力"用 rail_transport 同一份判据。
static func refusal(mode: Dictionary, current_ma: float, converted: int, raw_enemy_zoc: bool,
		used_newly_converted: bool) -> String:
	if raw_enemy_zoc:
		return "rail-conversion-enemy-zoc"
	var face := str(mode.get("face", ""))
	var marker_value: Variant = mode.get("marker")
	var marker := "" if marker_value == null else str(marker_value)
	if face != "combat" or (marker != "" and marker != "dg"):
		return "rail-conversion-combat-face-required"
	if not is_finite(current_ma) or converted + 1 > RailTransport.rail_repair_conversions(current_ma):
		return "rail-conversion-limit"
	if not RailTransport.rail_repair_relay_ok(used_newly_converted):
		return "rail-conversion-no-leapfrog"
	return ""


static func is_repair_unit(unit: Dictionary) -> bool:
	## 作品运行时同时保存 `ability`（specialized）与 `abilities`（specialAbilities）；
	## 夹具可能只给其中一个，两处都认，避免同一条 13.3g 判据在两套字段间漏接。
	var raw_a: Variant = unit.get("ability", [])
	if raw_a is Array and (raw_a as Array).has("rail_repair"):
		return true
	var raw_b: Variant = unit.get("abilities", [])
	return raw_b is Array and (raw_b as Array).has("rail_repair")
