extends RefCounted

## Crimea v1.1 §1.1d、§1.4c：海域许可、港口抽象补给与海运力。
const MapData := preload("res://works/crimea/data/map_data.gd")
const Result := preload("res://scripts/core/result.gd")
const NavalPorts := preload("res://scripts/rules/series/naval/ports.gd")
const RailTransport := preload("res://scripts/rules/series/rail_transport.gd")
const SP_T := NavalPorts.SP_T
const PORT_CAPACITY_T := {
	"21.05": [1, 4], "55.03": [2, 8], "10.04": [32, 8], "28.06": [1, 4],
}
## §1.1d：全套地图港口（Black Sea + Sea of Azov），与剧本 VP 计分港口表分开。
const PORT_HEXES: Array[String] = [
	"10.04", "10.13", "17.02", "21.05", "28.06", "33.08",
	"44.09", "45.10", "46.10", "48.08", "55.03", "55.09",
]
## §1.1d：亚速海港口（塔曼、捷姆留克）；安纳帕属黑海港口。
const AZOV_PORTS: Array[String] = ["48.08", "55.09"]
## §1.1d 地图印刷容量（SP）。普通港取自地图 Port Cap；Alushta/Sudak/Anapa 与塞瓦斯托波尔分年代。
const PORT_BASE_CAPACITY_SP := {
	"10.04": {"early": 8.0, "late": 2.0},
	"10.13": {"early": 1.0, "late": 1.0},
	"17.02": {"early": 1.0, "late": 1.0},
	"21.05": {"early": 0.25, "late": 1.0},
	"28.06": {"early": 0.25, "late": 1.0},
	"33.08": {"early": 1.0, "late": 1.0},
	"44.09": {"early": 0.5, "late": 0.5},
	"45.10": {"early": 2.0, "late": 2.0},
	"46.10": {"early": 0.25, "late": 0.25},
	"48.08": {"early": 1.0, "late": 1.0},
	"55.03": {"early": 0.5, "late": 2.0},
	"55.09": {"early": 1.0, "late": 1.0},
}


static func port_hexes() -> Array:
	return PORT_HEXES.duplicate()


static func era_of(date: String) -> String:
	return "1943-44" if _late_era(date) else "1941-42"


## §1.1d：开局港口状态（12 个地图港口）。塞瓦斯托波尔 1943–44 年起固定 8T（2SP）且不可修。
static func initial_ports(control: Dictionary, date: String, meta: Dictionary = {}) -> Dictionary:
	var late := _late_era(date)
	var hits := clampi(int(meta.get("sevastopol_port_hits", 0)), 0, 4)
	var ports := {}
	for hex: String in PORT_HEXES:
		var caps: Dictionary = PORT_BASE_CAPACITY_SP[hex]
		var row := {
			"hex": hex,
			"region": "azov" if AZOV_PORTS.has(hex) else "black-sea",
			"control": str(control.get(hex, "")),
			"active": true,
			"printedCapacitySp": float(caps["late" if late else "early"]),
			"hits": hits if hex == "10.04" else 0,
			"lstPort": false,
			"kerchStriped": hex == "46.10",
		}
		if hex == "10.04" and late:
			row["damageTrack"] = [8.0, 8.0, 8.0, 8.0, 8.0]
			row["fixedLate"] = true
		ports[hex] = row
	return ports


## 控制权以 state.control 为唯一来源：地面移动/战斗易手后把港口控制方同步过来。
static func synced_ports(ports: Dictionary, control: Dictionary) -> Dictionary:
	var out: Dictionary = ports.duplicate(true)
	for raw_hex: Variant in out.keys():
		var hex := MapData.normalize_hex(str(raw_hex))
		var row: Variant = out[raw_hex]
		if not row is Dictionary:
			continue
		var owner_now := str(control.get(hex, ""))
		if owner_now != "":
			(row as Dictionary)["control"] = owner_now
		## 1.1d：小港修理成本为当前受损容量（不足 1SP 按当前容量），通用层按 repairCostT 扣 T。
		var cap_t := NavalPorts.port_capacity_t(row)
		(row as Dictionary)["repairCostT"] = minf(4.0, cap_t) if cap_t > 0.0 else 4.0
	return out


## §2.1a + §1.1d：轴方港口补给源。须控制塞瓦斯托波尔（F10.04）才启用；
## 有效容量不足 1 SP 的港口（1941–42 的 Alushta/Sudak 1T、Anapa 2T）不算；
## 亚速海港口另须同时控制刻赤海峡两岸且海峡未结冰。
static func axis_supply_sources(control: Dictionary, date: String, facts: Dictionary = {}) -> Array:
	if str(control.get("10.04", "")) != "axis":
		return []
	var late := _late_era(date)
	var frozen: bool = facts.get("straitFrozen") == true
	var both_shores: bool = facts.get("controlsBothShores") == true
	var out: Array = []
	for raw_hex: String in PORT_HEXES:
		if str(control.get(raw_hex, "")) != "axis":
			continue
		if AZOV_PORTS.has(raw_hex) and (frozen or not both_shores):
			continue
		if not _capacity_at_least_1sp(raw_hex, late):
			continue
		out.append(raw_hex)
	return out


static func _late_era(date: String) -> bool:
	var year := int(date.substr(0, 4)) if date.length() >= 4 and date.substr(0, 4).is_valid_int() else 0
	return year >= 1943


static func _capacity_at_least_1sp(hex: String, late: bool) -> bool:
	if not PORT_CAPACITY_T.has(hex):
		return true
	var capacity_t: int = PORT_CAPACITY_T[hex][1 if late else 0]
	return capacity_t >= SP_T


## port 使用通规 printedCapacitySp/hits/damageTrack 形状，外加 hex/region/control/active。
## region 由地图场景提供，条纹港另传 kerchStriped。输出容量均为 T。
static func profile(port: Dictionary, facts: Dictionary) -> Dictionary:
	var era: Variant = facts.get("era")
	var side: Variant = facts.get("side")
	var region: Variant = port.get("region")
	if era not in ["1941-42", "1943-44"] or side not in ["axis", "soviet"] \
			or region not in ["black-sea", "azov"]:
		return Result.failure("crimea:port-context", "港口裁定须提供阵营、年代和所属海域")
	var damaged := _damaged_capacity(port, era == "1943-44")
	if not damaged.ok:
		return damaged
	var raw: int = damaged.value.capacityT
	var frozen: bool = facts.get("straitFrozen") == true
	var access: bool = port.get("control") == side and port.get("active") == true
	if side == "axis" and facts.get("controlsSevastopol") != true:
		access = false
	if region == "azov" and (frozen or facts.get("controlsBothShores") != true):
		access = false
	var ezoc: bool = facts.get("enemyZoc") == true
	var negated: bool = facts.get("zocNegated") == true
	var capacity := 0
	if access and (not ezoc or negated):
		capacity = ceili(raw / 2.0) if ezoc else raw
	var trace := "none"
	var limit: Variant = 0
	if capacity >= SP_T:
		trace = "full"
		limit = null
	elif capacity > 0 and side == "soviet":
		trace = "limited"
		limit = capacity * 2
	var trace_only: bool = frozen and port.get("kerchStriped") == true
	var can_repair: bool = not damaged.value.fixed and int(port.get("hits", 0)) > 0
	return Result.success({
		"damagedCapacityT": raw, "effectiveCapacityT": capacity,
		"shippingCapacityT": 0 if trace_only else capacity,
		"seaCapCostFactor": 2 if ezoc and negated else 1,
		"trace": trace, "traceLimitRE": limit, "repairable": can_repair,
		"repairCostT": mini(raw, int(SP_T)) if can_repair else null,
	})


## §1.1d：一般运输当量仍用通规。只有轴方单位的移动面为卡车/履带时翻倍。
static func sea_cargo_equivalent(cargo: Array, side: String) -> float:
	var total := 0.0
	for item: Dictionary in cargo:
		var equivalent := RailTransport.transport_equivalent(item)
		var heavy: bool = item.get("kind") == "unit" and item.get("mobility") in ["wheel", "track"]
		total += equivalent * (2.0 if side == "axis" and heavy else 1.0)
	return total


static func reduce_refusal(_facts: Dictionary) -> Dictionary:
	return {"code": "crimea:port-reduction", "message": "克里米亚禁止自愿降低港口容量"}


static func repair_refusal(facts: Dictionary) -> Variant:
	if facts.get("era") == "1943-44" and MapData.normalize_hex(str(facts.get("hex", ""))) == "10.04":
		return {"code": "crimea:sevastopol-repair", "message": "塞瓦斯托波尔港在 1943–44 年不可修理"}
	return null


static func sea_route_refusal(facts: Dictionary) -> Variant:
	if facts.get("side") == "axis" and facts.get("offMap") == true:
		return {"code": "crimea:axis-off-map-sea-cap", "message": "轴方 Sea Cap 只用于两个图上港口"}
	return null


static func _damaged_capacity(port: Dictionary, late: bool) -> Dictionary:
	var hex := MapData.normalize_hex(str(port.get("hex", "")))
	if hex == "10.04" and late:
		return Result.success({"capacityT": PORT_CAPACITY_T[hex][1], "fixed": true})
	if PORT_CAPACITY_T.has(hex):
		var rated_t: int = PORT_CAPACITY_T[hex][1 if late else 0]
		var rated := port.duplicate()
		rated["printedCapacitySp"] = rated_t / SP_T
		return Result.success({"capacityT": int(NavalPorts.port_capacity_t(rated)), "fixed": false})
	if not port.has("printedCapacitySp") and not port.has("damageTrack") and port.get("lstPort") != true:
		return Result.failure("crimea:port-capacity", "未列名的港口须提供印刷容量或伤害轨")
	return Result.success({"capacityT": int(NavalPorts.port_capacity_t(port)), "fixed": false})
