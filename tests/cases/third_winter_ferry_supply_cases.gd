extends RefCounted

## TTW 1.4d：SP 也能渡赫松渡轮，与移动面单位共用同一跨、同一 3 RE 双向额度。
## 1 SP = 4 token；额度账改为浮点后，4 token 记 0.25 RE 级别（本例按整 SP 计价）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignKherson := preload("res://works/third-winter/rules/campaign_kherson_ferry.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "res://works/third-winter/data/packs/01-opening-data.json"
const WEST := "D14.3"
const EAST := "D15.3"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（SP 渡运）"))
	if not bundle.ok:
		return
	var data: Dictionary = (bundle.value as Dictionary).duplicate(true)

	# 1) 4 token（1 SP）从 D14.3 渡到 D15.3，扣 1 RE 额度。
	var crossed: Dictionary = CampaignMovement.apply(_state(), "axis",
		{"type": CampaignMovement.TYPE_FERRY_SUPPLY, "fromHex": WEST, "tokens": 4}, data)
	expect.call(crossed.ok, "SP 可以从 D14.3 渡到 D15.3：" + str(crossed.get("errorMessage", "")))
	if not crossed.ok:
		return
	var after: Dictionary = crossed.value
	expect.call(int(after.opening.dumps["supply:axis:%s" % WEST].tokens) == 4, "西岸扣 4 token")
	expect.call(int(after.opening.dumps["supply:axis:%s" % EAST].tokens) == 4, "东岸得 4 token")
	expect.call(CampaignKherson.used(after) == 1.0, "1 SP 记 1 RE 额度")

	# 2) 一次渡 4 SP（16 token）超出 3 RE 总额度。
	var over: Dictionary = CampaignMovement.apply(_state(), "axis",
		{"type": CampaignMovement.TYPE_FERRY_SUPPLY, "fromHex": WEST, "tokens": 16}, data)
	expect.call(not over.ok and str(over.get("errorCode")) == "movement_ferry_capacity",
		"超额 SP 渡运被拒")

	# 3) 冰封时不能渡 SP。
	var ice: Dictionary = CampaignMovement.apply(_state(true), "axis",
		{"type": CampaignMovement.TYPE_FERRY_SUPPLY, "fromHex": WEST, "tokens": 4}, data)
	expect.call(not ice.ok and str(ice.get("errorCode")) == "kherson_ice", "冰封不能渡 SP")

	# 4) 对岸敌 ZOC 时不能渡 SP。
	var zoc: Dictionary = CampaignMovement.apply(_state(false,
		{"e1": {"id": "e1", "side": "soviet", "kind": "land", "combat": true, "hex": "D14.2",
			"mode": "combat", "moveMode": false, "currentRe": 2, "allowance": 0, "mobility": "leg",
			"attackCapable": true}}), "axis",
		{"type": CampaignMovement.TYPE_FERRY_SUPPLY, "fromHex": WEST, "tokens": 4}, data)
	expect.call(not zoc.ok and str(zoc.get("errorCode")) == "kherson_zoc", "敌 ZOC 不能渡 SP")

	# 5) 不在渡轮两端的格不能发。
	var wrong: Dictionary = CampaignMovement.apply(_state(), "axis",
		{"type": CampaignMovement.TYPE_FERRY_SUPPLY, "fromHex": "C5.3", "tokens": 4}, data)
	expect.call(not wrong.ok and str(wrong.get("errorCode")) == "kherson_route", "非渡轮端格不能渡")

	# 6) 该格没有补给站时拒绝。
	var dry: Dictionary = CampaignMovement.apply(_state(false, {}, true), "axis",
		{"type": CampaignMovement.TYPE_FERRY_SUPPLY, "fromHex": WEST, "tokens": 4}, data)
	expect.call(not dry.ok and str(dry.get("errorCode")) == "kherson_supply", "断补不能渡")

	# 7) 1.4d：SP 必须在移动阶段开始时就在渡口一端。
	var start_four := _state()
	start_four.supplyDumps.axis[WEST] = 4
	start_four.opening.dumps["supply:axis:%s" % WEST].tokens = 4
	var first := CampaignMovement.apply(start_four, "axis",
		{"type": CampaignMovement.TYPE_FERRY_SUPPLY, "fromHex": WEST, "tokens": 4}, data)
	expect.call(first.ok, "4 token 从 D14.3 渡到 D15.3 成功")
	if first.ok:
		var arrived: Dictionary = first.value
		# 阶段中途又补进 4 token 到西岸：这些不是开始时就在西岸的 SP，不能继续渡。
		arrived.supplyDumps.axis[WEST] = int(arrived.supplyDumps.axis.get(WEST, 0)) + 4
		if arrived.opening.dumps.has("supply:axis:%s" % WEST):
			arrived.opening.dumps["supply:axis:%s" % WEST].tokens = int(arrived.opening.dumps["supply:axis:%s" % WEST].tokens) + 4
		var late := CampaignMovement.apply(arrived, "axis",
			{"type": CampaignMovement.TYPE_FERRY_SUPPLY, "fromHex": WEST, "tokens": 4}, data)
		expect.call(not late.ok and str(late.get("errorCode")) == "kherson_route",
			"阶段中途补进西岸的 SP 不能当成本阶段开始时就在渡口端")
		var east_back := CampaignMovement.apply(arrived, "axis",
			{"type": CampaignMovement.TYPE_FERRY_SUPPLY, "fromHex": EAST, "tokens": 4}, data)
		expect.call(not east_back.ok and str(east_back.get("errorCode")) == "kherson_route",
			"本阶段刚渡到东岸的 SP 不能再从东岸渡回")


## 西岸 D14.3 默认有 8 token；no_dump=true 时该格没有补给站。
static func _state(ice := false, units := {}, no_dump := false) -> Dictionary:
	var dumps := {}
	var by_hex := {}
	if not no_dump:
		dumps["supply:axis:%s" % WEST] = {"side": "axis", "tokens": 8, "location": "on-map", "hex": WEST}
		by_hex[WEST] = 8
	return {
		"turn": 1,
		"cursor": {"first": "axis", "phasing": "axis", "phase": "movement"},
		"movementSegment": "movement",
		"weather": {"ground": "dry"},
		"weatherHistory": {"ice": ice},
		"opening": {"units": units, "hexControl": {}, "airBases": [], "railheads": [], "dumps": dumps},
		"supplyDumps": {"axis": by_hex},
		"groundMovement": {"moved": [], "zocNegated": []},
	}
