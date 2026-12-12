extends RefCounted

## 剧本 01 的单独单位燃料补给支付：TTW 6.1 / OCS 12.5c-C。
## 每枚机械化/轮式/履带单位付 1T，只从本方**具象补给站**取油；地图边缘补给源是
## 抽象 trace 源，不是可支付的补给站（12.3a/12.5c）。取油按 12.3a/12.3c/12.6f：
## 单位可直接拖取（5 MP 内或相邻），也可经本方 HQ 投递——HQ 自己从补给站拖，单位只需
## 在 HQ 当前面的投递距离内。编队/HQ 批量油和燃料补给阶段清理仍未迁移。

const Result := preload("res://scripts/core/result.gd")
const SeriesFuel := preload("res://scripts/rules/series/fuel.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const JansenFuel := preload("res://works/third-winter/rules/jansen_fuel.gd")

const TYPE_FUEL := "fuel-campaign-unit"
## TTW 4.2（可选规则）：整编队 1T 加油。
const TYPE_FORMATION_FUEL := "fuel-campaign-formation"
## 未选单位时列出全部具象站，只用于总览，不参与距离判定。
const DRAW_MOBILITY := "wheel"


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == TYPE_FORMATION_FUEL:
		return apply_formation(state, actor, action, data)
	if kind != TYPE_FUEL:
		return Result.failure("campaign_action_unavailable", "这项燃料补给操作尚未迁移")
	if not window_open(state, actor):
		return Result.failure("fuel_window", "只能在本方移动段、反应移动段或进击移动段加油")
	var unit_id := str(action.get("unitId", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return Result.failure("fuel_unit", "请选择本方的地面算子")
	if unit.get("combat") != true or str(unit.get("kind", "")) not in ["land", "hq"]:
		return Result.failure("fuel_unit", "只有地面战斗算子需要燃料补给")
	# OCS 12.5a：燃料按**当前面**的机动类型判，不按单位固定字段。战斗面是步行 MP 就
	# 不用油（高炮师、反坦克旅这类两面机动不同的单位常踩这条），翻到轮式/履带移动面才付。
	var profile := CampaignMovement.movement_profile(unit, data)
	if not UnitModel.is_fuel_mobility(profile.get("mobility", "leg")):
		return Result.failure("fuel_not_needed", "当前面的机动类型不需要燃料补给")
	if SeriesFuel.has_phase_fuel(state, unit) or _has_bulk(state, unit_id):
		return Result.failure("fuel_not_needed", "这枚算子已经加过油")
	var source_key := str(action.get("sourceKey", ""))
	if source_key.is_empty():
		return Result.failure("fuel_source", "请选择补给站")
	if not source_key.begins_with("dump:"):
		return Result.failure("fuel_source", "燃料补给只能从具象补给站取，不能用抽象补给源")
	var source_hex := source_key.substr("dump:".length())
	if not _drawable(state, data, actor, source_hex, unit, unit_id):
		return Result.failure("fuel_source", "该补给站不在单位的直接拖取范围，也不在任何本方 HQ 的投递距离内")
	var next: Dictionary = state.duplicate(true)
	if not CampaignSupply.debit_dump(next, actor, source_hex, SeriesFuel.single_unit_tokens()):
		return Result.failure("fuel_source", "该补给站没有足够的 T")
	next.opening.units[unit_id].fueled = true
	# OCS 12.5c-C：单独单位燃料补给只在当前阶段有效，进击/反应阶段要重新支付。
	next.opening.units[unit_id].fueledPhase = SeriesFuel.phase_key(state)
	return Result.success(next)


## 侧栏用：当前方所有可付油的具象补给站；给了 unit_id 时只留该单位直接拖取或经 HQ
## 投递拿得到的站。抽象边缘源不属于可支付来源，不在此列。
static func sources(state: Dictionary, data: Dictionary, side: String, unit_id := "") -> Array:
	var rows := []
	var unit_hex := ""
	var mobility := DRAW_MOBILITY
	var net: RefCounted = null
	if not unit_id.is_empty():
		var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
		if unit.is_empty() or str(unit.get("side", "")) != side:
			return rows
		unit_hex = str(unit.get("hex", ""))
		if unit_hex.is_empty():
			return rows
		mobility = _mobility(unit)
		net = CampaignSupply.network_for(state, data, side)
	var dumps: Dictionary = state.get("supplyDumps", {}).get(side, {})
	for hex: String in dumps:
		var tokens := int(dumps[hex])
		if tokens <= 0:
			continue
		if net != null and not net.can_use_dump(unit_hex, hex, mobility, unit_id):
			continue
		rows.append({"key": "dump:%s" % hex, "kind": "dump", "hex": hex, "tokens": tokens,
			"label": "补给站 %s（%dT）" % [hex, tokens]})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.key) < str(b.key))
	return rows


## OCS 12.5c 开头一句："在发生燃料消耗的任何阶段"都要在消耗时付款；12.5c-C 又限定
## 单独单位油只在本阶段有效。01–07 会发生地面燃料消耗的只有三个移动段：本方移动阶段、
## 反应阶段（非行动方）、进击阶段（行动方），所以只在这三段放行。
static func window_open(state: Dictionary, actor: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	if phase == "movement":
		return str(cursor.get("phasing", "")) == actor \
			and str(state.get("movementSegment", "")) == "movement"
	if phase == "reaction":
		return CampaignMovement.acting_side(cursor) == actor \
			and str(state.get("lateTurnSegment", "")) == "movement"
	if phase == "exploitation":
		return str(cursor.get("phasing", "")) == actor \
			and str(state.get("lateTurnSegment", "")) == "movement"
	return false


static func _drawable(state: Dictionary, data: Dictionary, side: String, dump_hex: String,
		unit: Dictionary, unit_id := "") -> bool:
	var unit_hex := str(unit.get("hex", ""))
	if dump_hex.is_empty() or unit_hex.is_empty():
		return false
	var dumps: Dictionary = state.get("supplyDumps", {}).get(side, {})
	if int(dumps.get(dump_hex, 0)) <= 0:
		return false
	var net := CampaignSupply.network_for(state, data, side)
	return net.can_use_dump(unit_hex, dump_hex, _mobility(unit), unit_id)


## 12.3a 的 5 MP 直接拖取按单位自身机动类型取（TS supply network 用 unit.mobility）。
static func _mobility(unit: Dictionary) -> String:
	var mobility := str(unit.get("traceDrawMobility", ""))
	if mobility.is_empty():
		mobility = str(unit.get("mobility", "leg"))
	return mobility


## TTW 4.2 Jansen（可选规则）：整编队付 1T。开关、窗口、战斗模式与邻敌都由 jansen_fuel 判，
## 本层只负责从具象补给站扣 1T、把成员标成 fueled（沿用 12.5c 的阶段戳），再记一笔 Jansen 戳记。
## 原文允许编队内混用：没被这次覆盖到的成员（不在拖取/投递范围、或在移动面）照旧走 12.5c 单枚法。
static func apply_formation(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var formation := str(action.get("formation", ""))
	var verdict := JansenFuel.validate(state, actor, formation, data)
	if not verdict.get("ok", false):
		return Result.failure(str(verdict.get("errorCode", "")), str(verdict.get("message", "")))
	var source_key := str(action.get("sourceKey", ""))
	if source_key.is_empty() or not source_key.begins_with("dump:"):
		return Result.failure("fuel_source", "燃料补给只能从具象补给站取，不能用抽象补给源")
	var source_hex := source_key.substr("dump:".length())
	var next: Dictionary = state.duplicate(true)
	var recipients := []
	for raw: Variant in verdict.get("members", []):
		var id := str(raw)
		var unit: Dictionary = next.opening.units.get(id, {})
		if unit.is_empty():
			continue
		if _drawable(next, data, actor, source_hex, unit, id):
			recipients.append(id)
	if recipients.is_empty():
		return Result.failure("fuel_source", "该补给站不在编队成员的拖取或投递范围")
	if not CampaignSupply.debit_dump(next, actor, source_hex, JansenFuel.COST_TOKENS):
		return Result.failure("fuel_source", "该补给站没有足够的 T")
	for raw: Variant in recipients:
		var id := str(raw)
		next.opening.units[id]["fueled"] = true
		next.opening.units[id]["fueledPhase"] = SeriesFuel.phase_key(state)
	JansenFuel.mark(next, actor, formation, recipients)
	return Result.success(next)


static func _has_bulk(state: Dictionary, unit_id: String) -> bool:
	for marker: Variant in state.get("formationFuel", []):
		if (marker as Dictionary).get("recipients", []).has(unit_id):
			return true
	for marker: Variant in state.get("headquartersFuel", []):
		if str((marker as Dictionary).get("id", "")) == unit_id:
			return true
		if ((marker as Dictionary).get("recipients", []) as Array).has(unit_id):
			return true
	return false
