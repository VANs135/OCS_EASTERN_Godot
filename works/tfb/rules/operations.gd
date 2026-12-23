extends RefCounted

## TFB §§1.6、2.2、2.4–2.5、3.2、3.7–3.10。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_names.gd")
const Weather := preload("res://works/tfb/rules/weather.gd")
const COMMAND_MISSIONS := ["barrage", "fighter-sweep", "trainbusting", "interdiction", "facility-barrage", "hip-shoot"]


static func air_refusal(facts: Dictionary) -> Variant:
	var bad: Variant = Weather.flight_refusal(facts)
	if bad != null:
		return bad
	return mission_refusal(facts)


## TFB §§2.2c、3.2c–d。联动把轴心 60 格的 HQ 选择交给 §4.1。
static func mission_refusal(facts: Dictionary, linked_axis_command := false) -> Variant:
	var kind := str(facts.get("kind", "")).replace("_", "-")
	var axis: bool = facts.get("side") == "axis"
	if kind == "hip-shoot" and (not axis or facts.get("aircraftType") not in ["Ju.87D", "Hs.129"]):
		return {"code": "tfb:hip-shoot", "message": "只有轴方 Ju.87D 与 Hs.129 可低空扫射"}
	if kind == "air-drop" and facts.get("groundCargo") == true:
		return {"code": "tfb:unit-airdrop", "message": "地面单位只能走勃兰登堡独立空投例外"}
	if facts.get("fighterNight") == true and kind == "fighter-sweep":
		return {"code": "tfb:night-sweep", "message": "夜间战斗机不能扫荡"}
	if facts.get("nation") == "hungarian" and kind not in ["refit", "interception"] \
			and (facts.get("baseInRestrictionArea") != true or facts.get("targetInRestrictionArea") != true):
		return {"code": "tfb:hungarian-air", "message": "匈牙利飞机的空军基地与任务格均须在限制区内"}
	if kind in COMMAND_MISSIONS:
		if facts.has("commandDistance") and not (axis and linked_axis_command) \
				and float(facts.get("commandDistance", INF)) > (60 if axis else 15):
			return {"code": "tfb:air-range", "message": "任务格超出合格指挥 HQ 的作战半径"}
		if not axis and facts.get("mixedAirArmies") == true:
			return {"code": "tfb:air-mixed", "message": "不同航空集团军不可执行同一空军任务"}
		# OCS v4.3 §14.8a：运输破坏查对设施轰炸表，TFB §3.2d 的守势限制不适用。
		var ordinary_barrage: bool = kind == "barrage" and facts.get("targetKind") != "air-base"
		if not axis and facts.get("regroupingAircraft") == true and (kind == "fighter-sweep" or ordinary_barrage):
			return {"code": "tfb:air-regrouping", "message": "守势方面军所属飞机不得执行战斗机扫荡或普通轰炸"}
	return null


static func movement_refusal(facts: Dictionary) -> Variant:
	if facts.get("activeGarrison") == true:
		return {"code": "tfb:garrison-static", "message": "已激活守备队不可移动或运输"}
	if facts.get("insideFortress") == true and facts.get("leavesFortress") == true:
		return {"code": "tfb:fortress-bound", "message": "要塞内轴军不得移出要塞城市"}
	if facts.get("nation") == "hungarian" and facts.get("intoHungarianRestrictedArea") == true:
		return {"code": "tfb:hungarian-area", "message": "匈牙利地面单位不得进入限制区"}
	if facts.get("rearArea") == true and ((facts.get("voluntary") == true \
			and facts.get("endsAdjacentAttackCapableSoviet") == true) or facts.get("overrun") == true):
		return {"code": "tfb:rear-unit", "message": "后方单位不得主动邻接苏攻击单位或执行突袭"}
	if facts.get("lithuanianBorder") == true and facts.get("activated") != true:
		return {"code": "tfb:lithuanian-border", "message": "立陶宛边境单位尚未激活"}
	return null


static func assault_engineer_ar(printed: int, attack: bool, favored_terrain: bool) -> int:
	return printed if attack and favored_terrain else printed - 1


static func artillery_division(printed: float, printed_re: float, current_re: float) -> Dictionary:
	if printed_re <= 0 or current_re < 0 or current_re > printed_re:
		return Result.failure("tfb:artillery-re", "炮兵师 RE 超出印刷数量")
	var per_re := printed / printed_re
	return Result.success({"defense": current_re, "barrage": current_re * per_re,
		"barragePerRE": per_re, "independentRE": current_re})


static func rail_unit(facts: Dictionary) -> Dictionary:
	if facts.get("forcedRetreat") == true:
		return Result.success({"eliminated": true})
	if facts.get("bothOnFriendlyRail") != true or facts.get("eitherInEnemyZoc") == true \
			or facts.get("routeValidated") != true:
		return Result.failure("tfb:rail-unit", "铁路机动单位须走己方轨距且起止格不在敌控区")
	return Result.success({"railCost": 0, "requiresDetrainable": false, "flipToRailFace": true})


static func garrison(facts: Dictionary) -> Dictionary:
	var active: bool = facts.get("active") == true or (facts.get("activate") == true \
		and float(facts.get("enemyDistance", INF)) <= 2)
	return {"active": active, "hedgehog": 1 if active else 0, "flakDrm": 2 if active else 0,
		"re": int(facts.get("steps", 0)) if active else 0, "canAttack": false,
		"forceOptionLosses": active, "lastLoss": active, "eliminateOnEnemyEntry": not active}


## TFB §2.4a：守方格中有 activated Garrison 时，全部 option 结果必须按 step loss 处理。
static func garrison_option_override(defenders: Array, _chosen_id: String,
		original_points: int) -> Variant:
	var has_active := false
	for raw: Variant in defenders:
		if raw is Dictionary and (raw as Dictionary).get("garrisonActive", false) == true:
			has_active = true
			break
	if not has_active:
		return null
	return {"losses": maxi(0, original_points), "retreat": 0, "ignoreBecauseAttackerRetreated": false}


## TFB §3.7c：tokens 为补给站 T 数（1 SP = 4T）；补给损失按整 SP 的 25% 向下取整。
static func partisan_disruption(target: String, die: int, tokens: int) -> Dictionary:
	if die < 1 or die > 6 or tokens < 0 or target not in ["rail", "airbase", "supply"]:
		return Result.failure("tfb:partisan-target", "破坏对象或掷骰无效")
	var lost_sp := floori(tokens / 16.0) if target == "supply" and die >= 5 else 0
	return Result.success({"blockRail": target == "rail" and die >= 4,
		"airStepsLost": 1 if target == "airbase" and die >= 5 else 0,
		"tokensLost": lost_sp * 4, "spLost": lost_sp})


static func cavalry_group(facts: Dictionary) -> Dictionary:
	var mounted: bool = facts.get("guardsCavalryCorps") == true and facts.get("sameCorpsDivisionInStack") == true
	return {"usesLegCosts": mounted, "needsFuel": not mounted, "retreatAsLeg": mounted}
