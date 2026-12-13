extends RefCounted

## TTW 2.4e — KG 标记：池（4 枚具名）、放置/收回、3 RE 加一连的容量、反应骰与 2T。
## 数据包已在 opening.kgMarkers 声明 4 枚空池标记；这里用合成盘面验规则层。

const CampaignKampfgruppe := preload("res://works/third-winter/rules/campaign_kampfgruppe.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Rng := preload("res://scripts/core/rng.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	expect.call(CampaignKampfgruppe.quota_from_roll(1) == 0, "2.4e：掷 1 取半为 0")
	expect.call(CampaignKampfgruppe.quota_from_roll(3) == 1, "2.4e：掷 3 取半为 1")
	expect.call(CampaignKampfgruppe.quota_from_roll(6) == 3, "2.4e：掷 6 取半为 3")
	var data := _data()
	# 标记池：未声明数据时按 4 枚具名标记在池。
	var pool := CampaignKampfgruppe.marker_table(_move_state())
	expect.call(pool.size() == 4 and str(pool["kg-balck"].hex) == "",
		"2.4e：缺省 4 枚 KG 标记都在池中")
	# 显式声明空池＝本剧本没有 KG 标记（09 原文无可用列表），不能回落到四枚。
	expect.call(CampaignKampfgruppe.marker_table({"opening": {"kgMarkers": {}}}).is_empty(),
		"2.4e：显式空 kgMarkers 表示本剧本没有 KG 标记")

	# 放置：轴心移动阶段，放到合格单位所在格。
	var state := _move_state()
	var placed := CampaignKampfgruppe.place(state, "axis", "kg-balck", "a0", data)
	expect.call(placed.ok, placed.get("errorMessage", "2.4e：可把标记放到轮式单位上"))
	if not placed.ok:
		return
	var table := CampaignKampfgruppe.marker_table(placed.value)
	expect.call(str(table["kg-balck"].hex) == "a0" and int(table["kg-balck"].turn) == 1,
		"2.4e：标记记下所在格与放下回合")
	var twice := CampaignKampfgruppe.place(placed.value, "axis", "kg-balck", "a0", data)
	expect.call(not twice.ok and twice.errorCode == "kampfgruppe_marker_placed",
		"2.4e：已在盘的标记不能再放")
	var leg := CampaignKampfgruppe.place(state, "axis", "kg-breith", "a3", data)
	expect.call(not leg.ok and leg.errorCode == "kampfgruppe_units",
		"2.4e：只有德军轮式/履带单位可承载 KG")
	var overload := CampaignKampfgruppe.place(state, "axis", "kg-hube", "a2", data)
	expect.call(not overload.ok and overload.errorCode == "kampfgruppe_re",
		"2.4e：KG 不得超过 3 RE 加一个连")
	var wrong_side := CampaignKampfgruppe.place(_move_state("soviet"), "axis", "kg-vorman", "a0", data)
	expect.call(not wrong_side.ok and wrong_side.errorCode == "kampfgruppe_wrong_side",
		"2.4e：只有轴心的移动阶段能放 KG 标记")

	# 容量：a0 的 2 RE 加一个 RE=1 的连。
	var cap := CampaignKampfgruppe.capacity(state, "a0", data)
	expect.call(bool(cap.ok) and int(cap.re) == 2 and bool(cap.company),
		"2.4e：3 RE 之外的第一个 RE=1 单位按连计")

	# 收回：只能在其后的轴心移动阶段。
	var same_turn := CampaignKampfgruppe.recall(placed.value, "axis", "kg-balck")
	expect.call(not same_turn.ok and same_turn.errorCode == "kampfgruppe_recall_turn",
		"2.4e：放下标记当回合不能收回")
	var recall_state: Dictionary = placed.value.duplicate(true)
	recall_state.cursor["turn"] = 2
	var recalled := CampaignKampfgruppe.recall(recall_state, "axis", "kg-balck")
	expect.call(recalled.ok, recalled.get("errorMessage", "2.4e：后续移动阶段可收回标记"))
	if recalled.ok:
		expect.call(str(CampaignKampfgruppe.marker_table(recalled.value)["kg-balck"].hex) == "",
			"2.4e：收回后标记回池")

	# 最后单位被消灭时立即回池。
	var killed: Dictionary = placed.value.duplicate(true)
	killed.opening.units.erase("g1")
	killed.opening.units.erase("g2")
	expect.call(str(CampaignKampfgruppe.marker_table(CampaignKampfgruppe.prune(killed, data))["kg-balck"].hex) == "",
		"2.4e：最后一个 KG 单位被消灭后标记立即回池")

	# 反应能力：掷 1 骰取半，按标记认领。
	var reaction := _reaction_state()
	var wrong := CampaignKampfgruppe.roll(_reaction_state("axis"), "axis")
	expect.call(not wrong.ok and wrong.errorCode == "kampfgruppe_wrong_side",
		"2.4e：轴心行动时不能掷 KG 反应骰")
	var rolled := CampaignKampfgruppe.roll(reaction, "axis")
	expect.call(rolled.ok, rolled.get("errorMessage", "KG 反应骰可掷"))
	if not rolled.ok:
		return
	var after: Dictionary = rolled.value
	var predicted := Rng.roll_die(reaction.rng)
	expect.call(int(after.kampfgruppeReaction.die) == int(predicted.value.value) \
		and int(after.kampfgruppeReaction.quota) \
			== CampaignKampfgruppe.quota_from_roll(int(predicted.value.value)),
		"2.4e：配额按本次骰面取半")
	var again := CampaignKampfgruppe.roll(after, "axis")
	expect.call(not again.ok and again.errorCode == "kampfgruppe_rolled",
		"2.4e：每个反应阶段只掷一次")
	# 骰面可能为 1（配额 0）；把配额抬到 2，分别测认领与重复认领。
	if int(after.kampfgruppeReaction.quota) < 2:
		var window: Dictionary = after.kampfgruppeReaction
		window["quota"] = 2
		after["kampfgruppeReaction"] = window
	var unplaced := CampaignKampfgruppe.claim(after, "axis", "kg-vorman", data)
	expect.call(not unplaced.ok and unplaced.errorCode == "kampfgruppe_marker_pool",
		"2.4e：池中的标记不能认领")
	var claimed := CampaignKampfgruppe.claim(after, "axis", "kg-balck", data)
	expect.call(claimed.ok, claimed.get("errorMessage", "在盘的 KG 可认领"))
	if claimed.ok:
		for unit_id: String in ["g1", "g2"]:
			var unit: Dictionary = claimed.value.opening.units[unit_id]
			expect.call(unit.get("released") == true and unit.get("fueled") == true,
				"2.4e：认领后按已释放预备并视为已加油")
		var claimed_again := CampaignKampfgruppe.claim(claimed.value, "axis", "kg-balck", data)
		expect.call(not claimed_again.ok and claimed_again.errorCode == "kampfgruppe_claimed",
			"2.4e：同一枚标记每阶段只认领一次")
		var placed_supply := CampaignKampfgruppe.place_supply(claimed.value, "axis", "kg-balck")
		expect.call(placed_supply.ok, placed_supply.get("errorMessage", "动过的 KG 可放 2T"))
		if placed_supply.ok:
			expect.call(int(placed_supply.value.supplyDumps.axis.get("a0", 0)) == 2,
				"2.4e：2T 放在 KG 标记所在格")
			var supply_twice := CampaignKampfgruppe.place_supply(placed_supply.value, "axis", "kg-balck")
			expect.call(not supply_twice.ok and supply_twice.errorCode == "kampfgruppe_supply_placed",
				"2.4e：每阶段只放一次 2T")
	var quota_state: Dictionary = after.duplicate(true)
	var quota_window: Dictionary = quota_state.kampfgruppeReaction
	quota_window["quota"] = 0
	quota_state["kampfgruppeReaction"] = quota_window
	var over := CampaignKampfgruppe.claim(quota_state, "axis", "kg-balck", data)
	expect.call(not over.ok and over.errorCode == "kampfgruppe_quota",
		"2.4e：配额用完后不能再认领")
	var idle_supply := CampaignKampfgruppe.place_supply(after, "axis", "kg-balck")
	expect.call(not idle_supply.ok and idle_supply.errorCode == "kampfgruppe_idle",
		"2.4e：没有认领的 KG 不放 2T")

	# 战役入口：KG 动作在阶段路由之前接管。
	var campaign: Dictionary = Campaign.create_record(_opening_facts(), 3.0, { "scenarioId": "01-dnepr-battles", "view": { "scenario": { "first": "soviet", "turns": 63 }, "firstTurn": { "date": "1943-09-26", "ground": "dry", "flight": "normal", "vp": 0 } } }).value
	campaign.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "reaction"}
	campaign.state.lateTurnSegment = "movement"
	campaign.state.weather = {"ground": "dry", "flight": "normal"}
	var routed := Campaign.submit(campaign, "axis", {"id": "kg-1",
		"expectedRevision": int(campaign.revision), "action": {"type": "roll-campaign-kampfgruppe"}},
		{"view": {"mapGraph": {"neighbors": {}, "terrains": {}, "edges": {}},
			"catalog": {"definitions": {}}}})
	expect.call(routed.ok, routed.get("errorMessage", "KG 反应骰经战役入口可执行"))


static func _data() -> Dictionary:
	return {"view": {"catalog": {"definitions": {
		"ger-truck-2": {"name": "Ge Test Truck 2", "side": "axis", "re": 2,
			"moveProfile": {"mobility": "wheel", "allowance": 6}},
		"ger-truck-1": {"name": "Ge Test Truck 1", "side": "axis", "re": 1,
			"moveProfile": {"mobility": "wheel", "allowance": 6}},
		"ger-truck-3": {"name": "Ge Test Truck 3", "side": "axis", "re": 3,
			"moveProfile": {"mobility": "wheel", "allowance": 6}},
		"ger-leg": {"name": "Ge Test Leg", "side": "axis", "re": 2,
			"moveProfile": {"mobility": "leg", "allowance": 4}},
		"rum-truck": {"name": "Rum Test Truck", "side": "axis", "re": 2,
			"moveProfile": {"mobility": "wheel", "allowance": 6}},
	}}}}


static func _units() -> Dictionary:
	return {
		"g1": {"side": "axis", "definition": "ger-truck-2", "mode": "move", "hex": "a0",
			"fueled": false},
		"g2": {"side": "axis", "definition": "ger-truck-1", "mode": "move", "hex": "a0",
			"fueled": false},
		"g3": {"side": "axis", "definition": "ger-truck-3", "mode": "move", "hex": "a2",
			"fueled": false},
		"g4": {"side": "axis", "definition": "ger-truck-2", "mode": "move", "hex": "a2",
			"fueled": false},
		"g-leg": {"side": "axis", "definition": "ger-leg", "mode": "move", "hex": "a3",
			"fueled": false},
		"r1": {"side": "axis", "definition": "rum-truck", "mode": "move", "hex": "a3",
			"fueled": false},
	}


static func _move_state(phasing := "axis") -> Dictionary:
	return {"opening": {"units": _units()},
		"cursor": {"phase": "movement", "phasing": phasing, "turn": 1},
		"movementSegment": "movement", "rng": Rng.create_rng_state(5.0),
		"supplyDumps": {"axis": {"a0": 0}, "soviet": {}}}


static func _reaction_state(phasing := "soviet") -> Dictionary:
	var state := _move_state(phasing)
	state["cursor"] = {"phase": "reaction", "phasing": phasing, "turn": 1}
	state["lateTurnSegment"] = "movement"
	state.opening["kgMarkers"] = {"kg-balck": {"name": "Balck", "hex": "a0", "turn": 0},
		"kg-breith": {"name": "Breith", "hex": "", "turn": 0},
		"kg-hube": {"name": "Hube", "hex": "", "turn": 0},
		"kg-vorman": {"name": "Vorman", "hex": "", "turn": 0}}
	return state


static func _opening_facts() -> Dictionary:
	return {"units": {"u1": {"side": "soviet", "combat": true, "allowance": 3,
			"mobility": "leg", "definition": "land:id:1", "hex": "D59.29", "printedRe": 1,
			"currentRe": 1, "stepsLost": 0, "printedSteps": 1, "actionRating": 2,
			"attackCapable": true, "kind": "land"}},
		"pieces": {}, "dumps": {}, "hexControl": {}, "weather": {"ground": "dry"}}
