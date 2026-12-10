extends RefCounted

## 剧本 01 HQ 投送：投递距离是印刷值且逐面不同（combat 10 / move 7），
## 战略模式的 HQ 不投送（12.3b-C），Kessel HQ 走 selfContained。
## HQ 自身从具象补给站拖取仍受 12.3a 的 5 MP/相邻限制。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignFuel := preload("res://works/third-winter/rules/campaign_fuel.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const FrontSupply := preload("res://works/third-winter/rules/campaign_front_supply.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"

## Sov HQ 44th Army：combatStats.dropRange 10 / moveStats.dropRange 7。
const HQ := "campaign-setup:661"
const HQ_HEX := "D50.11"
## D51.21 在 combat 面 10 格投送内、move 面 7 格外。
const FAR_UNIT := "campaign-setup:20"
const FAR_HEX := "D51.21"
## HQ 自己 5 MP 内可拖、远处单位只能靠 HQ 投递的具象站。
const THROUGH_DUMP := "D51.15"
## HQ 5 MP 拖不到的具象站。
const OUT_OF_DRAW := "D53.25"
## 直接拖取够不到、只能经 HQ 投递取油的履带单位与补给站。
const FUEL_UNIT := "campaign-setup:8"
const FUEL_HEX := "D55.25"
const FUEL_DUMP := "D51.15"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 HQ 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_facts(expect, data)
	_check_network(expect, data)
	_check_assigned_boundary(expect, data)
	_check_fuel(expect, data)
	_check_session(expect, data)


static func _check_facts(expect: Callable, data: Dictionary) -> void:
	var combat := CampaignSupply.facts(data, "soviet")
	var hq: Variant = _hq(combat, HQ)
	expect.call(hq != null and float(hq.get("throwRange", -1.0)) == 10.0,
		"战斗面 HQ 投送 10 格 · 实 %s" % str(hq.get("throwRange") if hq != null else null))
	var moving: Variant = _hq(_facts_with_mode(data, HQ, "move"), HQ)
	expect.call(moving != null and float(moving.get("throwRange", -1.0)) == 7.0,
		"移动面 HQ 投送 7 格 · 实 %s" % str(moving.get("throwRange") if moving != null else null))
	var strat := _facts_with_mode(data, HQ, "strat")
	expect.call(_hq(strat, HQ) == null, "战略模式 HQ 不进入投送清单")
	expect.call(strat.headquarters.size() == 26,
		"战略模式 HQ 清单 26 个 · 实 %d" % strat.headquarters.size())

	var axis := CampaignSupply.facts(data, "axis")
	var kessel: Variant = null
	for row: Dictionary in axis.headquarters:
		if row.get("kessel") == true:
			kessel = row
	expect.call(kessel != null and kessel.get("selfContained") == true,
		"Kessel HQ 标记 selfContained")
	expect.call(kessel != null and float(kessel.get("throwRange", -1.0)) == 2.0,
		"Kessel HQ 保持印刷投送 2 格")


static func _check_network(expect: Callable, data: Dictionary) -> void:
	var net := CampaignSupply.network(data, "soviet")
	expect.call(not net.can_draw(HQ_HEX, OUT_OF_DRAW, "wheel"),
		"HQ 5 MP 内拖不到 %s" % OUT_OF_DRAW)
	expect.call(net.can_draw(HQ_HEX, THROUGH_DUMP, "wheel"),
		"HQ 5 MP 内可拖 %s" % THROUGH_DUMP)
	expect.call(net.in_throw_range(HQ, FAR_HEX), "战斗面 %s 在 HQ 投送内" % FAR_HEX)
	expect.call(net.can_use_dump_via(HQ, FAR_HEX, THROUGH_DUMP),
		"战斗面 %s 经 HQ 使用 %s" % [FAR_HEX, THROUGH_DUMP])

	var units: Dictionary = (data.opening.units as Dictionary).duplicate(true)
	units[HQ]["mode"] = "move"
	var moving := CampaignSupply.network(data, "soviet", false, units)
	var moving_face: Variant = _hq(CampaignSupply.facts(data, "soviet", units), HQ)
	expect.call(moving_face != null and float(moving_face.get("throwRange", -1.0)) == 7.0,
		"换移动面后投送按 7 格重算")
	expect.call(not moving.in_throw_range(HQ, FAR_HEX), "移动面 %s 不在 7 格投送内" % FAR_HEX)
	expect.call(not moving.can_use_dump_via(HQ, FAR_HEX, THROUGH_DUMP),
		"移动面 %s 不能经 HQ 使用 %s" % [FAR_HEX, THROUGH_DUMP])

	units[HQ]["mode"] = "strat"
	var strat := CampaignSupply.network(data, "soviet", false, units)
	expect.call(not strat.in_throw_range(HQ, HQ_HEX), "战略模式 HQ 连自身格都不投送")
	expect.call(strat.can_draw_dump(HQ_HEX, THROUGH_DUMP, "wheel", HQ),
		"战略模式 HQ 作为战斗单位防守时可从补给站直接拖取")
	expect.call(not strat.can_use_dump_via(HQ, FAR_HEX, THROUGH_DUMP),
		"战略模式 HQ 不能投递补给")


## 3.3b-E：Assigned Army HQ 只能跨边界“具象 draw / throw”；trace 是抽象补给，不受边界限制。
static func _check_assigned_boundary(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	record.state["campaign"] = {
		"frontAssignments": {HQ: 1},
		"frontBoundaries": {"turn": 9, "ownership": {HQ_HEX: 1, THROUGH_DUMP: 1, FAR_HEX: 2}},
	}
	var net := CampaignSupply.network_for(record.state, data, "soviet")
	expect.call(net.can_use_dump_via(HQ, HQ_HEX, THROUGH_DUMP),
		"同边界内 HQ 可拖取并投到自身格")
	expect.call(not net.can_use_dump_via(HQ, FAR_HEX, THROUGH_DUMP),
		"Assigned HQ 不得把补给投到边界另一侧")
	expect.call(net.in_throw_range(HQ, FAR_HEX),
		"投送距离本身不受方面军边界截断（3.3b-C / 3.4a 仍看印刷距离）")
	expect.call(not net.can_use_dump_via(HQ, FAR_HEX, THROUGH_DUMP),
		"具象 throw 才受方面军边界限制")
	expect.call(net.can_draw_dump(HQ_HEX, THROUGH_DUMP, "wheel", HQ),
		"同边界源可由 Assigned HQ 直接拖取")
	expect.call(net.can_use_dump(HQ_HEX, THROUGH_DUMP, "wheel", HQ),
		"带单位 id 的 can_use_dump 同边界放行")
	# 12.3b-C 只禁止战略 HQ 投送，不禁止它 draw；3.3b-E 的 Assigned HQ 边界仍约束 draw。
	var strategic_state: Dictionary = record.state.duplicate(true)
	strategic_state.opening.units[HQ]["mode"] = "strat"
	var strategic := CampaignSupply.network_for(strategic_state, data, "soviet")
	expect.call(strategic.can_draw_dump(HQ_HEX, THROUGH_DUMP, "wheel", HQ),
		"战略 HQ 在同边界内仍可 draw")
	strategic_state.campaign.frontBoundaries.ownership[THROUGH_DUMP] = 2
	var strategic_across := CampaignSupply.network_for(strategic_state, data, "soviet")
	expect.call(not strategic_across.can_draw_dump(HQ_HEX, THROUGH_DUMP, "wheel", HQ),
		"战略 HQ 也不能跨方面军边界 draw")
	expect.call(_has_trace_via(net, FAR_HEX, HQ),
		"trace 不受边界影响，仍可把 Assigned HQ 当抽象源")

	record.state.campaign.frontBoundaries.ownership[THROUGH_DUMP] = 2
	expect.call(net.can_draw_dump(HQ_HEX, THROUGH_DUMP, "wheel", HQ),
		"边界重划不反向改写已建好的补给网络快照")
	var across := CampaignSupply.network_for(record.state, data, "soviet")
	expect.call(not across.can_draw_dump(HQ_HEX, THROUGH_DUMP, "wheel", HQ),
		"Assigned HQ 不得跨边界直接拖取具象源")
	expect.call(not across.can_use_dump_via(HQ, FAR_HEX, THROUGH_DUMP),
		"跨边界源也不能经 HQ 投送")
	expect.call(_has_trace_via(across, FAR_HEX, HQ),
		"具象源跨边界不改变抽象 trace")

	# 3.3b-B 允许 HQ 不在所属方面军边界内；3.3b-E 的基准是它的 assignedFront。
	# 界内 HQ：两端都须在界内；界外 HQ：两端都须在界外，不能拿当前相邻方面军冒充边界。
	var inside_hq := {"assignedFront": 1, "hex": "A",
		"frontOwnership": {"A": 1, "B": 2, "C": 2}}
	expect.call(FrontSupply.allows(inside_hq, "A"), "Assigned HQ 在界内时可取同界格")
	expect.call(not FrontSupply.allows(inside_hq, "B"), "Assigned HQ 在界内时不能跨到界外")
	var outside_hq := {"assignedFront": 1, "hex": "B",
		"frontOwnership": {"A": 1, "B": 2, "C": 2}}
	expect.call(FrontSupply.allows(outside_hq, "C"), "界外 HQ 可在界外同侧取补给")
	expect.call(not FrontSupply.allows(outside_hq, "A"), "界外 HQ 不能把补给拖回所属方面军")

	# 路径级：source/location 都在第 1 方面军，但目标被第 2 方面军的环围住。
	# 只看两个端点会误放行；逐格投送必须拒绝这条“绕出再绕回”的路径。
	var path_hex := "D50.21"
	var moat := {}
	for hex: String in data.view.mapGraph.neighbors:
		moat[hex] = 1
	for near: String in data.view.mapGraph.neighbors[path_hex]:
		moat[near] = 2
	moat[path_hex] = 1
	var moat_state: Dictionary = record.state.duplicate(true)
	moat_state.campaign.frontBoundaries.ownership = moat
	var all_hq := {}
	for row: Dictionary in CampaignSupply.facts(data, "soviet").headquarters:
		all_hq[str(row.id)] = 1
	moat_state.campaign.frontAssignments = all_hq
	var moat_net := CampaignSupply.network_for(moat_state, data, "soviet")
	expect.call(not moat_net.can_use_dump_via(HQ, path_hex, THROUGH_DUMP),
		"投送路径绕出方面军边界再绕回时被逐格拒绝")
	expect.call(not moat_net.can_use_dump(path_hex, THROUGH_DUMP, "wheel", FAR_UNIT),
		"单位经 HQ 使用补给也走逐格边界")


static func _has_trace_via(net: RefCounted, hex: String, hq_id: String) -> bool:
	for option: Dictionary in net.trace(hex):
		if str(option.get("headquarters", "")) == hq_id:
			return true
	return false


## 12.5c-C：具象站只能付油，但单位可在 HQ 投递距离内经 HQ 取油。
static func _check_fuel(expect: Callable, data: Dictionary) -> void:
	var fresh := _record(data)
	var net := CampaignSupply.network_for(fresh.state, data, "soviet")
	expect.call(not net.can_draw_dump(FUEL_HEX, FUEL_DUMP, "track"),
		"%s 不在 %s 的 5 MP 直接拖取内" % [FUEL_DUMP, FUEL_HEX])
	var sources := CampaignFuel.sources(fresh.state, data, "soviet", FUEL_UNIT)
	expect.call(_source_has(sources, "dump:%s" % FUEL_DUMP),
		"经 HQ 投递，%s 成为可付油来源" % FUEL_DUMP)
	var before := int(fresh.state.supplyDumps.soviet[FUEL_DUMP])
	var paid: Dictionary = Campaign.submit(fresh, "soviet",
		{"id": "hq-fuel", "expectedRevision": fresh.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": FUEL_UNIT,
				"sourceKey": "dump:%s" % FUEL_DUMP}}, data)
	expect.call(paid.ok, paid.get("errorMessage", "HQ 投递的具象站可付油"))
	if not paid.ok:
		return
	var after: Dictionary = paid.value.record
	expect.call(int(after.state.supplyDumps.soviet[FUEL_DUMP]) == before - 1,
		"经 HQ 取油从补给站扣 1T")
	expect.call(after.state.opening.units[FUEL_UNIT].fueled == true, "经 HQ 取油后标记 fueled")
	var view := DnieperView.project(fresh, {"unitId": FUEL_UNIT}, data, "soviet")
	expect.call(_has_fuel_key(view, "dump:%s" % FUEL_DUMP), "侧栏列出经 HQ 投递的补给站")


static func _check_session(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	expect.call(CampaignSupply.network_for(record.state, data, "soviet")
		.in_throw_range(HQ, FAR_HEX), "会话初设 HQ 仍按战斗面投送")
	var switched: Dictionary = Campaign.submit(record, "soviet",
		{"id": "hq-mode", "expectedRevision": record.revision,
			"action": {"type": "set-campaign-mode", "unitId": HQ, "mode": "move"}}, data)
	expect.call(switched.ok, switched.get("errorMessage", "HQ 可切到移动面"))
	if not switched.ok:
		return
	record = switched.value.record
	expect.call(record.state.opening.units[HQ].mode == "move", "会话记录写入 move 面")
	var net := CampaignSupply.network_for(record.state, data, "soviet")
	expect.call(not net.in_throw_range(HQ, FAR_HEX), "切面后会话投递距离同步收窄")
	expect.call(not net.can_use_dump_via(HQ, FAR_HEX, THROUGH_DUMP),
		"切面后远处单位失去该 HQ 的投递")


static func _source_has(sources: Array, key: String) -> bool:
	for row: Dictionary in sources:
		if str(row.get("key", "")) == key:
			return true
	return false


static func _has_fuel_key(view: Dictionary, key: String) -> bool:
	for row: Dictionary in view.get("actions", []):
		var actions: Array = row.get("actions", [])
		if actions.is_empty():
			continue
		var action: Dictionary = actions[0]
		if str(action.get("type", "")) == "fuel-campaign-unit" and str(action.get("sourceKey", "")) == key:
			return true
	return false


static func _facts_with_mode(data: Dictionary, id: String, mode: String) -> Dictionary:
	var units: Dictionary = (data.opening.units as Dictionary).duplicate(true)
	units[id]["mode"] = mode
	return CampaignSupply.facts(data, "soviet", units)


static func _hq(facts: Dictionary, id: String) -> Variant:
	for row: Dictionary in facts.headquarters:
		if str(row.get("id", "")) == id:
			return row
	return null


static func _record(data: Dictionary) -> Dictionary:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record
