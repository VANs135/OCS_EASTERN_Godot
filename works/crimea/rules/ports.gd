extends RefCounted

## Crimea v1.1 §1.1d、§1.4c：海域许可、港口追溯与改写后的海运容量。
const MapData := preload("res://works/crimea/data/map_data.gd")
const Result := preload("res://scripts/core/result.gd")
const NavalPorts := preload("res://scripts/rules/series/naval/ports.gd")
const RailTransport := preload("res://scripts/rules/series/rail_transport.gd")
const SP_T := NavalPorts.SP_T
const PORT_CAPACITY_T := {
	"21.05": [1, 4], "55.03": [2, 8], "10.04": [32, 8], "28.06": [1, 4],
}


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
		var heavy: bool = item.get("kind") == "unit" and item.get("mobility") in ["truck", "track"]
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
