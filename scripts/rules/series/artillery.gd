extends RefCounted

## OCS v4.3 §13.4 — 炮兵通用资格（作品/剧本中立）。
## 只回答三件事：轰炸面是否存在、模式矩阵是否允许轰炸、防御战斗值是否为括号 1。
## §10.1a 的射程判定已上收；弹种、RE 费用与反应/追击/移动阶段的时点限定留在作品层。

## 13.4 — 轰炸面是作品数据里的 `artillery` 字典；没有轰炸面或写法不对返回 null。
static func barrage_face(unit: Dictionary) -> Variant:
	var face: Variant = unit.get("artillery")
	return face if face is Dictionary else null


## 13.4a — 有轰炸面且模式矩阵允许才可轰炸；预备/战略模式由 modes.gd 判 false。
## 13.4 允许移动后同阶段轰炸，因此本判定不看本阶段是否已移动。
static func can_barrage(unit: Dictionary, mode_effect: Dictionary) -> bool:
	return barrage_face(unit) != null and bool(mode_effect.get("canBarrage", true))


## 13.4b — 炮兵的防御战斗值按括号 1 计，与非炮兵区分开，供战斗层取用。
static func defense_strength(unit: Dictionary) -> float:
	return 1.0 if barrage_face(unit) != null else 0.0


## 10.1b — 一次火炮轰炸的补给消耗取轰炸表初始列的值；作品/剧本可对表值按比例修正，
## 并给出最低支付量。基础值为 0 表示没有轰炸，不收费用。
static func supply_cost(base_cost: int, factor: float = 1.0, minimum: int = 0) -> int:
	if base_cost <= 0:
		return 0
	return maxi(minimum, int(floor(float(base_cost) * factor)))
## 10.1a — 射程以格为单位，不受天气与地形影响；射程 3 的可打 1–3 格（不含同格）。
static func in_range(printed_range: int, distance: int) -> bool:
	if distance < 1:
		return false
	return distance <= printed_range


static func range_ignores_weather() -> bool:
	return true


static func range_ignores_terrain() -> bool:
	return true
