extends RefCounted

## TTW SR §2.3c D/E/G — Army Group HQ 的补给携带、战斗 DRM 与“被毁至重建”期间的全军惩罚。
##
## 2.3c D：AGS 可携带 1 SP 随其移动；战斗模式的 AGS 每回合一次，可把移动阶段开始时
## 已与 HQ 同格的 1 SP 放到投送范围内任意格，不需运输点，按 12.2a 视为“卸货”；
## 移动模式不能创建这种 special dump。
## 2.3c E：每游戏回合一次，AGS 可在掷战斗骰前宣告 +1 或 -1 DRM；参战双方至少
## 有一枚轴心单位在 AGS 投送范围内。该 DRM 只作用于战斗骰，不作用于 surprise 骰。
## 2.3c G：AGS 被毁后，在下一次轴心补员阶段免费重建；从被毁到重建完成期间，
## 轴心进攻 -1、防御 +1。重建落位由 `campaign_rebuild.gd` 清除这里的标记。

const Result := preload("res://scripts/core/result.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")

const ARMY_GROUP_KINDS := ["ags"]
const TYPE_LOAD_SUPPLY := "load-campaign-ags-supply"
const TYPE_PLACE_SUPPLY := "place-campaign-ags-supply"
const SP_TOKENS := 4


static func active(state: Dictionary) -> bool:
	var campaign_value: Variant = state.get("campaign", {})
	var campaign: Dictionary = campaign_value if campaign_value is Dictionary else {}
	return bool(campaign.get("agsDestroyed", false))


static func mark_destroyed(state: Dictionary) -> void:
	var campaign_value: Variant = state.get("campaign", {})
	var campaign: Dictionary = campaign_value if campaign_value is Dictionary else {}
	campaign["agsDestroyed"] = true
	state["campaign"] = campaign


static func clear_destroyed(state: Dictionary) -> void:
	var campaign_value: Variant = state.get("campaign", {})
	var campaign: Dictionary = campaign_value if campaign_value is Dictionary else {}
	campaign.erase("agsDestroyed")
	state["campaign"] = campaign


## 进攻方为 axis 时 -1；进攻方为 soviet（即轴心防御）时 +1。
static func combat_drm(state: Dictionary, attacker: String) -> int:
	if not active(state):
		return 0
	return -1 if attacker == "axis" else 1


## 校验一次 AGS DRM 宣告。返回 "" 表示合法；否则返回错误码。
## `value` 只接受 +1 / -1；0 表示不使用。
static func request_error(state: Dictionary, actor: String, value: int, attackers: Array,
		defenders: Array, units: Dictionary, data: Dictionary = {}) -> String:
	if value == 0:
		return ""
	if value != 1 and value != -1:
		return "combat_ags_drm_value"
	if actor != "axis":
		return "combat_ags_drm_side"
	var turn := int(state.get("turn", 1))
	var campaign_value: Variant = state.get("campaign", {})
	var campaign: Dictionary = campaign_value if campaign_value is Dictionary else {}
	if int(campaign.get("agsDrmTurn", -1)) == turn:
		return "combat_ags_drm_used"
	var involved: Array = attackers.duplicate()
	involved.append_array(defenders)
	var ags_entry := _army_group_hq(units)
	if ags_entry.is_empty():
		return "combat_ags_missing"
	var ags: Dictionary = ags_entry.get("unit", {})
	var ags_id := str(ags_entry.get("id", ""))
	var range_value := int((ags.get("headquarters", {}) as Dictionary).get("throwRange", 0))
	if range_value <= 0:
		return "combat_ags_range"
	var network: Variant = CampaignSupply.network_for(state, data, "axis") if not data.is_empty() else null
	for raw_id: Variant in involved:
		var unit: Dictionary = units.get(str(raw_id), {})
		if str(unit.get("side", "")) != "axis":
			continue
		var hex := str(unit.get("hex", ""))
		if network != null and network.in_throw_range(ags_id, hex):
			return ""
		if network == null and _within_range(data, str(ags.get("hex", "")), hex, range_value):
			return ""
	return "combat_ags_out_of_range"


## 按地图邻接 BFS 算投送范围，跨图接缝也走同一条 `neighbors`，不用印刷坐标的
## “跨图无格距”规则；否则 AGS 在 A 图、参战单位在 C/D 图时会被误判为超距。
static func _within_range(data: Dictionary, from_hex: String, to_hex: String, limit: int) -> bool:
	if from_hex == "" or to_hex == "":
		return false
	if from_hex == to_hex:
		return true
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var neighbors: Dictionary = graph.get("neighbors", {})
	if not neighbors.has(from_hex) or not neighbors.has(to_hex):
		return false
	var frontier := [from_hex]
	var seen := {from_hex: true}
	for _step in limit:
		var next_frontier := []
		for at: String in frontier:
			for raw: Variant in neighbors.get(at, []):
				var to := str(raw)
				if seen.has(to):
					continue
				if to == to_hex:
					return true
				seen[to] = true
				next_frontier.append(to)
		frontier = next_frontier
		if frontier.is_empty():
			break
	return false


## 2.3c D — 移动阶段开始时记下 AGS 格内可供携带的整 SP。规则要求这 1 SP 在
## 移动阶段开始时已与 HQ 同格；快照让“移动阶段中途运来的 SP”不能临时上车。
static func begin_movement(state: Dictionary) -> void:
	var campaign_value: Variant = state.get("campaign", {})
	var campaign: Dictionary = campaign_value if campaign_value is Dictionary else {}
	var start := {}
	var units: Dictionary = _units(state)
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("kind", "")) != "hq" \
				or str(unit.get("hqKind", "")) not in ARMY_GROUP_KINDS:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or unit.get("deadPile") == true:
			continue
		start[str(raw_id)] = SP_TOKENS if _dump_tokens(state, "axis", hex) >= SP_TOKENS else 0
	campaign["agsSupplyStart"] = start
	state["campaign"] = campaign


static func apply_supply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == TYPE_LOAD_SUPPLY:
		return _load_supply(state, actor, action)
	if kind == TYPE_PLACE_SUPPLY:
		return _place_supply(state, actor, action, data)
	return Result.failure("campaign_ags_supply_kind", "不是 AGS 补给命令")


## 2.3c D 前半：把 HQ 格内的 1 SP 装到 HQ 上；装车后随 HQ 的铁路移动一起走。
## 只能在本阶段尚未移动 HQ 时装车，且该格在移动阶段开始时已有整 SP。
static func _load_supply(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var phase_error := _supply_phase_error(state, actor)
	if phase_error != "":
		return Result.failure(phase_error, message(phase_error))
	var entry := _entry(state, str(action.get("unitId", "")))
	if entry.is_empty():
		return Result.failure("campaign_ags_supply_missing", message("campaign_ags_supply_missing"))
	var unit_id := str(entry.get("id", ""))
	var unit: Dictionary = entry.get("unit", {})
	if int(unit.get("carriedSpTokens", 0)) > 0:
		return Result.failure("campaign_ags_supply_carrying", message("campaign_ags_supply_carrying"))
	if _has_moved(state, unit_id):
		return Result.failure("campaign_ags_supply_moved", message("campaign_ags_supply_moved"))
	var campaign_value: Variant = state.get("campaign", {})
	var campaign: Dictionary = campaign_value if campaign_value is Dictionary else {}
	var start_tokens := int((campaign.get("agsSupplyStart", {}) as Dictionary).get(unit_id, 0))
	if start_tokens < SP_TOKENS:
		return Result.failure("campaign_ags_supply_not_start", message("campaign_ags_supply_not_start"))
	var hex := str(unit.get("hex", ""))
	if _dump_tokens(state, "axis", hex) < SP_TOKENS:
		return Result.failure("campaign_ags_supply_empty", message("campaign_ags_supply_empty"))
	var next := state.duplicate(true)
	if not CampaignSupply.debit_dump(next, "axis", hex, SP_TOKENS):
		return Result.failure("campaign_ags_supply_empty", message("campaign_ags_supply_empty"))
	var next_unit: Dictionary = _units(next)[unit_id]
	next_unit["carriedSpTokens"] = SP_TOKENS
	next_unit["agsSupplySource"] = hex
	next_unit["agsSupplyLoadedTurn"] = int(next.get("turn", 1))
	return Result.success(next)


## 2.3c D 后半：战斗模式的 AGS 每回合一次，把随身 1 SP 放到投送范围内任意格。
## 不扣运输点；按 12.2a 视为“卸货”。移动模式不能创建这种 special dump。
static func _place_supply(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary = {}) -> Dictionary:
	var phase_error := _supply_phase_error(state, actor)
	if phase_error != "":
		return Result.failure(phase_error, message(phase_error))
	var entry := _entry(state, str(action.get("unitId", "")))
	if entry.is_empty():
		return Result.failure("campaign_ags_supply_missing", message("campaign_ags_supply_missing"))
	var unit_id := str(entry.get("id", ""))
	var unit: Dictionary = entry.get("unit", {})
	if str(unit.get("mode", "combat")) != "combat":
		return Result.failure("campaign_ags_supply_mode", message("campaign_ags_supply_mode"))
	var carried := int(unit.get("carriedSpTokens", 0))
	var from_carry := carried >= SP_TOKENS
	if not from_carry and not _start_sp_available(state, unit_id, unit):
		return Result.failure("campaign_ags_supply_not_carrying", message("campaign_ags_supply_not_carrying"))
	var campaign_value: Variant = state.get("campaign", {})
	var campaign: Dictionary = campaign_value if campaign_value is Dictionary else {}
	var turn := int(state.get("turn", 1))
	if int(campaign.get("agsSupplyTurn", -1)) == turn:
		return Result.failure("campaign_ags_supply_used", message("campaign_ags_supply_used"))
	var target := str(action.get("hex", ""))
	if target == "":
		return Result.failure("campaign_ags_supply_target", message("campaign_ags_supply_target"))
	var units_now := _units(state)
	for other_id: String in units_now:
		var other: Dictionary = units_now[other_id]
		# 2.3c-D 原文是“any hex within its throw range”；12.3d 只禁止补给路径
		# 穿过/落入敌方战斗单位。敌方非战斗单位不构成禁格，SP 可以被其占据但随后夺取。
		if str(other.get("side", "")) != "axis" and CampaignSupply._is_combat_unit(other) \
				and str(other.get("hex", "")) == target and other.get("deadPile") != true:
			return Result.failure("campaign_ags_supply_enemy", message("campaign_ags_supply_enemy"))
	var range_value := int((unit.get("headquarters", {}) as Dictionary).get("throwRange", 0))
	var in_range := false
	if not data.is_empty():
		var network: Variant = CampaignSupply.network_for(state, data, "axis")
		in_range = network.in_throw_range(unit_id, target)
	else:
		in_range = range_value > 0 and _within_range(data, str(unit.get("hex", "")), target, range_value)
	if not in_range:
		return Result.failure("campaign_ags_supply_range", message("campaign_ags_supply_range"))
	var next := state.duplicate(true)
	var next_unit: Dictionary = _units(next)[unit_id]
	if from_carry:
		var left := int(next_unit.get("carriedSpTokens", 0)) - SP_TOKENS
		if left > 0:
			next_unit["carriedSpTokens"] = left
		else:
			next_unit.erase("carriedSpTokens")
			next_unit.erase("agsSupplySource")
			next_unit.erase("agsSupplyLoadedTurn")
	else:
		# 2.3c D：未装车时，直接消耗移动阶段开始时与 HQ 同格的 1 SP。
		if not CampaignSupply.debit_dump(next, "axis", str(unit.get("hex", "")), SP_TOKENS):
			return Result.failure("campaign_ags_supply_empty", message("campaign_ags_supply_empty"))
	CampaignSupply.credit_dump(next, "axis", target, SP_TOKENS)
	var next_campaign: Dictionary = next.get("campaign", {})
	next_campaign["agsSupplyTurn"] = turn
	next["campaign"] = next_campaign
	return Result.success(next)


static func _supply_phase_error(state: Dictionary, actor: String) -> String:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement":
		return "campaign_ags_supply_phase"
	if str(cursor.get("phasing", "")) != actor or actor != "axis":
		return "campaign_ags_supply_side"
	return ""


static func _entry(state: Dictionary, unit_id: String) -> Dictionary:
	var units: Dictionary = _units(state)
	if unit_id != "":
		var unit: Dictionary = units.get(unit_id, {})
		if str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "hq" \
				and str(unit.get("hqKind", "")) in ARMY_GROUP_KINDS \
				and str(unit.get("hex", "")) != "" and unit.get("deadPile") != true:
			return {"id": unit_id, "unit": unit}
		return {}
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "hq" \
				and str(unit.get("hqKind", "")) in ARMY_GROUP_KINDS \
				and str(unit.get("hex", "")) != "" and unit.get("deadPile") != true:
			return {"id": str(raw_id), "unit": unit}
	return {}


static func _has_moved(state: Dictionary, unit_id: String) -> bool:
	if (state.get("moved", []) as Array).has(unit_id):
		return true
	var progress_value: Variant = state.get("groundMovement", {})
	var progress: Dictionary = progress_value if progress_value is Dictionary else {}
	if (progress.get("moved", []) as Array).has(unit_id):
		return true
	var rail_value: Variant = state.get("railTransport", {})
	var rail: Dictionary = rail_value if rail_value is Dictionary else {}
	for raw: Variant in rail.get("moved", []):
		if raw is Dictionary and str((raw as Dictionary).get("unitId", "")) == unit_id:
			return true
	return false


static func _start_sp_available(state: Dictionary, unit_id: String, unit: Dictionary) -> bool:
	if _has_moved(state, unit_id):
		return false
	var campaign_value: Variant = state.get("campaign", {})
	var campaign: Dictionary = campaign_value if campaign_value is Dictionary else {}
	if int((campaign.get("agsSupplyStart", {}) as Dictionary).get(unit_id, 0)) < SP_TOKENS:
		return false
	return _dump_tokens(state, "axis", str(unit.get("hex", ""))) >= SP_TOKENS


static func _dump_tokens(state: Dictionary, side: String, hex: String) -> int:
	var dumps: Dictionary = state.get("supplyDumps", {})
	var by_hex: Dictionary = dumps.get(side, {}) if dumps.get(side) is Dictionary else {}
	return int(by_hex.get(hex, 0))


static func _units(state: Dictionary) -> Dictionary:
	var opening_value: Variant = state.get("opening")
	if opening_value is Dictionary:
		var nested: Variant = (opening_value as Dictionary).get("units")
		if nested is Dictionary:
			return nested
	var top_value: Variant = state.get("units")
	return top_value if top_value is Dictionary else {}


static func commit(state: Dictionary, turn: int) -> void:
	var campaign_value: Variant = state.get("campaign", {})
	var campaign: Dictionary = campaign_value if campaign_value is Dictionary else {}
	campaign["agsDrmTurn"] = turn
	state["campaign"] = campaign


static func message(code: String) -> String:
	match code:
		"combat_ags_drm_value":
			return "AGS 战斗 DRM 只能是 +1 或 -1"
		"combat_ags_drm_side":
			return "只有轴心可以宣告 AGS 战斗 DRM"
		"combat_ags_drm_used":
			return "本回合 AGS 战斗 DRM 已使用"
		"combat_ags_missing":
			return "盘面上没有可用的 Army Group HQ"
		"combat_ags_range":
			return "Army Group HQ 没有投送范围"
		"combat_ags_out_of_range":
			return "参战轴心单位都不在 Army Group HQ 投送范围内"
		"campaign_ags_supply_kind":
			return "不是 AGS 补给命令"
		"campaign_ags_supply_phase":
			return "AGS 补给携带只在移动阶段"
		"campaign_ags_supply_side":
			return "只有轴心行动方可以操作 AGS 补给"
		"campaign_ags_supply_missing":
			return "盘面上没有可用的 Army Group HQ"
		"campaign_ags_supply_carrying":
			return "AGS 已经携带 1 SP"
		"campaign_ags_supply_moved":
			return "AGS 本阶段已移动，不能在移动后再装车"
		"campaign_ags_supply_not_start":
			return "AGS 格在移动阶段开始时没有整 SP"
		"campaign_ags_supply_empty":
			return "AGS 格内没有 1 SP"
		"campaign_ags_supply_mode":
			return "只有战斗模式的 AGS 可以卸下 1 SP"
		"campaign_ags_supply_not_carrying":
			return "AGS 没有携带 1 SP"
		"campaign_ags_supply_used":
			return "本回合 AGS 已经卸下过 1 SP"
		"campaign_ags_supply_target":
			return "没有指定 AGS 卸货格"
		"campaign_ags_supply_range":
			return "卸货格不在 AGS 投送范围内"
		"campaign_ags_supply_enemy":
			return "AGS 不能在敌方战斗单位占据的格卸货"
	return "Army Group HQ 战斗 DRM 不满足"


static func _army_group_hq(units: Dictionary) -> Dictionary:
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "hq" \
				and str(unit.get("hqKind", "")) in ARMY_GROUP_KINDS and str(unit.get("hex", "")) != "":
			return {"id": str(raw_id), "unit": unit}
	return {}
