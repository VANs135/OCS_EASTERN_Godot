extends RefCounted

## TTW 专规里的单位特例：
## - 1.6b 列车炮：仅战斗模式可轰炸、仅铁路移动、被迫撤退即毁；
## - 1.6c 苏军特种突击单位：印刷 AR 只在攻入城市/堡垒/环形工事/河流时使用；
## - 2.2e/2.2f 空军王牌与反坦克机；
## - 4.4 山地单位 AR+1（4.0 可选规则，需先启用）。

const Result := preload("res://scripts/core/result.gd")
const OptionalRules := preload("res://works/third-winter/rules/optional_rules.gd")

const RAILWAY_GUN_ABILITIES := ["railway_gun", "rail_gun", "railway-artillery"]
const ASSAULT_ABILITIES := ["assault_engineer", "assault_engineers", "flamethrower_tank"]
const MOUNTAIN_ABILITIES := ["mountain", "mountain_unit"]


static func definition(unit: Dictionary, definitions: Dictionary) -> Dictionary:
	var row: Variant = definitions.get(str(unit.get("definition", "")), {})
	return row if row is Dictionary else {}


static func unit_name(unit: Dictionary, definitions: Dictionary) -> String:
	return str(definition(unit, definitions).get("name", "")).to_lower()


static func has_ability(unit: Dictionary, definitions: Dictionary, ability: String) -> bool:
	var abilities: Variant = definition(unit, definitions).get("abilities", [])
	return abilities is Array and (abilities as Array).has(ability)


# ---------- 1.6b 列车炮 ----------

static func is_railway_gun(unit: Dictionary, definitions: Dictionary) -> bool:
	for ability: String in RAILWAY_GUN_ABILITIES:
		if has_ability(unit, definitions, ability):
			return true
	var name := unit_name(unit, definitions)
	return name.contains("karl") or name.contains("railway gun") or name.contains("rail gun")


## 仅战斗模式可轰炸；移动模式面不得宣告列车炮轰炸。
static func railway_gun_barrage_error(unit: Dictionary, definitions: Dictionary) -> String:
	if not is_railway_gun(unit, definitions):
		return ""
	if str(unit.get("mode", "combat")) != "combat":
		return "campaign_railway_gun_mode"
	return ""


## 只能沿铁路移动（不花铁路容量、起终点不需可卸车格由铁路运输模块处理）。
static func railway_gun_ground_move_blocked(unit: Dictionary, definitions: Dictionary) -> bool:
	return is_railway_gun(unit, definitions)


# ---------- 1.6c 苏军特种突击单位 ----------

static func is_assault_unit(unit: Dictionary, definitions: Dictionary) -> bool:
	if str(unit.get("side", "")) != "soviet":
		return false
	for ability: String in ASSAULT_ABILITIES:
		if has_ability(unit, definitions, ability):
			return true
	var name := unit_name(unit, definitions)
	# 01–09 数据把 21 个 Assault Bde 与 1890 喷火坦克营标成泛用 "assault"；
	# 31 Gd Flm Tk Bde 也有 "assault"+"guard"，但它不是 1.6c 的突击工兵旅。
	if has_ability(unit, definitions, "assault"):
		return name.contains("assault bde") or name.contains("1890 flm")
	return name.contains("1890 flm") or name.contains("asslt eng") or name.contains("assault eng")


static func is_flamethrower_1890(unit: Dictionary, definitions: Dictionary) -> bool:
	return unit_name(unit, definitions).contains("1890 flm")


## 1.6c：印刷 AR 仅用于攻入/跨过含城市、堡垒、环形工事、河流的格/边；
## 其他用途（含防御、损耗）AR-1；1890 喷火坦克营跨河攻击不吃这条加成。
static func assault_ar_penalty(unit: Dictionary, definitions: Dictionary, attacking: bool,
		terrain: String, has_city: bool, has_fortress: bool, has_hedgehog: bool, crossing_river: bool) -> int:
	if not is_assault_unit(unit, definitions):
		return 0
	if not attacking:
		return -1
	# 1890 喷火坦克营跨河时完全不吃印刷 AR 加成，即使目标同时是城市/堡垒/环形工事。
	if crossing_river and is_flamethrower_1890(unit, definitions):
		return -1
	var qualifying := has_city or has_fortress or has_hedgehog
	if crossing_river:
		qualifying = true
	return 0 if qualifying else -1


# ---------- 4.4 山地 ----------

static func is_mountain(unit: Dictionary, definitions: Dictionary) -> bool:
	for ability: String in MOUNTAIN_ABILITIES:
		if has_ability(unit, definitions, ability):
			return true
	return str(definition(unit, definitions).get("category", "")) == "mtn"


## TTW 4.4（4.0 可选规则）：山地单位在打进城/守山地时 AR+1；未启用时不计。
static func mountain_ar_bonus(state: Dictionary, unit: Dictionary, definitions: Dictionary,
		terrain: String) -> int:
	if not OptionalRules.enabled(state, OptionalRules.MOUNTAIN):
		return 0
	if not is_mountain(unit, definitions):
		return 0
	return 1 if terrain == "Mountain" else 0


# ---------- 2.2e / 2.2f 空军 ----------

static func air_combat_value(unit: Dictionary, definitions: Dictionary, fallback: int) -> int:
	if unit_name(unit, definitions).contains("hartmann"):
		return 6
	return fallback


static func is_tank_buster(unit: Dictionary, definitions: Dictionary) -> bool:
	if has_ability(unit, definitions, "tank_buster"):
		return true
	var name := unit_name(unit, definitions)
	return name.contains("hs.129") or name.contains("ju.87g")


## 2.2a：只有 Ju.87G 与 Hs.129 能执行低空扫射（14.7d）。
## 印本 2.2a 写的是 “Ju.87 and Hs.129”，按项目采用的勘误口径把 Ju.87 收紧成 Ju.87G：
## Ju.87D 与其它 Ju.87 变型都不具备低空扫射资格（2.2f 的坦克杀手也正是这两型）。
static func can_hip_shoot(unit: Dictionary, definitions: Dictionary) -> bool:
	if has_ability(unit, definitions, "hip_shoot"):
		return true
	var name := unit_name(unit, definitions)
	return name.contains("ju.87g") or name.contains("hs.129")


## 2.2f(B)：反坦克轰炸把 [1/2]、1/2、2、3 一律当 1（并保留 DG）。
static func tank_buster_loss(unit: Dictionary, definitions: Dictionary, code: String, loss: int) -> int:
	if not is_tank_buster(unit, definitions):
		return loss
	if code in ["[1/2]", "1/2", "2", "3"]:
		return 1
	return loss


## 反坦克机只能轰炸含黄色/红色符号（此处用 combatClass != other 代理）的格。
static func tank_buster_target_ok(state: Dictionary, target: String, defender: String) -> bool:
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != defender or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) == target and str(unit.get("combatClass", "other")) != "other":
			return true
	return false
