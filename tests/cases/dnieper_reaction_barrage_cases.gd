extends RefCounted

## 条款：OCS 7.0 / 7.0a / 7.0b / 7.0c（反应阶段的轰炸窗口）
##
## 反应阶段里，非阶段玩家可以用"释放的预备火炮 + 激活的飞机"轰炸；阶段方自己的飞机与
## 未释放的预备单位都不许。01 的这条路径本来就接在 `campaign_combat` 上（`lateTurnSegment`
## 为 shooting 时由 `campaign_reaction` 转过去），但此前只有正向用例，越权一律没测。
## 本用例补的是"该拒的都拒"，防止哪天为了放行顺手把守卫抹平。

const CampaignReaction := preload("res://works/third-winter/rules/campaign_reaction.gd")
const Rng := preload("res://scripts/core/rng.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _data()

	# 7.0c：非阶段方（此局为 axis）的激活飞机可以宣告轰炸。
	var armed := _state()
	var allowed: Dictionary = CampaignReaction.apply(armed, "axis",
		{"type": "declare-campaign-barrage", "target": "t1", "aircraft": ["p1"]}, data)
	expect.call(allowed.ok, allowed.get("errorMessage", "7.0c：反应阶段非阶段方可空军轰炸"))
	expect.call(str(allowed.value.get("barrage", {}).get("kind", "")) == "air",
		"7.0b：反应阶段的轰炸按常规空军轰炸结算")

	# 阶段方不能借反应阶段用自己的飞机轰炸（这阶段的行动权属于非阶段方）。
	var wrong_side: Dictionary = CampaignReaction.apply(armed, "soviet",
		{"type": "declare-campaign-barrage", "target": "t1", "aircraft": ["q1"]}, data)
	expect.call(not wrong_side.ok and str(wrong_side.get("errorCode", "")) == "barrage_phase",
		"7.0：阶段方不能在反应阶段宣告轰炸")

	# 未激活的飞机不在 7.0c 的许可范围内。
	var inactive: Dictionary = CampaignReaction.apply(armed, "axis",
		{"type": "declare-campaign-barrage", "target": "t1", "aircraft": ["p2"]}, data)
	expect.call(not inactive.ok and str(inactive.get("errorCode", "")) == "barrage_aircraft",
		"7.0c：只有激活的飞机可以使用")

	# 7.0a：反应阶段能开炮的只有"已释放"的预备火炮。
	var reserve_art: Dictionary = CampaignReaction.apply(armed, "axis",
		{"type": "declare-campaign-barrage", "target": "t1",
			"batteries": [{"unitId": "a1"}]}, data)
	expect.call(not reserve_art.ok and str(reserve_art.get("errorCode", "")) == "barrage_reserve",
		"7.0a：预备火炮未释放不能轰炸")

	var released := armed.duplicate(true)
	released.opening.units.a1.erase("reserve")
	released.opening.units.a1["released"] = true
	# 射击段之前（反应移动段）轰炸不该落地，且要报"还没到射击段"而不是"未实现"。
	var moving := released.duplicate(true)
	moving.erase("lateTurnSegment")
	var still_off: Dictionary = CampaignReaction.apply(moving, "axis",
		{"type": "declare-campaign-barrage", "target": "t1",
			"batteries": [{"unitId": "a1"}]}, data)
	expect.call(not still_off.ok and str(still_off.get("errorCode", "")) == "barrage_segment",
		"7.0b：射击段之前轰炸不落地，且报射击段而非未实现")

	# 射击段就位后，释放的预备火炮可以正常宣告（这是 7.0a 的正向）。
	var shooting := released.duplicate(true)
	shooting["lateTurnSegment"] = "shooting"
	var artillery: Dictionary = CampaignReaction.apply(shooting, "axis",
		{"type": "declare-campaign-barrage", "target": "t1",
			"batteries": [{"unitId": "a1"}]}, data)
	# 越过 7.0a 两道门之后，下一关才是 OCS 10.2a 的初始列补给费——本夹具不带补给栈。
	expect.call(str(artillery.get("errorCode", "")) == "barrage_supply",
		"7.0a：释放的预备火炮已越过预备/反应两道门（下一关是补给费）")

	# 舰船：01 的盘面没有舰船，7.0c 那一半在数据里不成立——记成数据缺口而不是代码缺口。
	var ships := _ship_count(armed)
	expect.call(ships == 0, "01 盘面无舰船（7.0c 的舰炮分支属数据缺口）")


static func _ship_count(state: Dictionary) -> int:
	var count := 0
	for raw: Variant in state.get("opening", {}).get("units", {}).values():
		if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "ship":
			count += 1
	return count


## 反应阶段、射击段已就位；行动方 soviet，非阶段方 axis（反应权在 axis）。
static func _state() -> Dictionary:
	return {
		"opening": {
			"units": {
				"d1": {"side": "soviet", "combat": true, "hex": "t1", "kind": "land"},
				"q1": {"side": "axis", "combat": true, "hex": "t2", "kind": "land"},
				"a1": {"side": "axis", "combat": true, "kind": "artillery", "hex": "b0", "definition": "art1",
					"printedRe": 3, "currentRe": 3, "stepsLost": 0, "printedSteps": 3,
					"actionRating": 3, "range": 3, "reserve": true}},
			"pieces": [
				{"id": "p1", "kind": "aircraft", "side": "axis", "definition": "air1",
					"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": true},
				{"id": "p2", "kind": "aircraft", "side": "axis", "definition": "air1",
					"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": false},
				{"id": "q1", "kind": "aircraft", "side": "soviet", "definition": "air2",
					"location": {"kind": "hex", "hex": "b1"}, "reduced": false, "active": true}],
			"hexControl": {}},
		"cursor": {"first": "soviet", "phasing": "soviet", "phase": "reaction"},
		"movementSegment": "reaction",
		"lateTurnSegment": "shooting",
		"rng": Rng.create_rng_state(13.0),
		"supplyDumps": {"soviet": {}, "axis": {}},
		"weather": {"ground": "dry", "flight": "normal"},
		"campaign": {"vp": {}},
	}


static func _data() -> Dictionary:
	return {"view": {"mapGraph": {
		"neighbors": {"b0": ["t1", "t2"], "b1": ["t1", "t2"], "t1": ["b0", "b1"],
			"t2": ["b0", "b1"]},
		"terrains": {"t1": ["Open"], "t2": ["Open"]},
		"edges": {"b0|t1": {}, "b1|t1": {}, "b0|t2": {}, "b1|t2": {}}},
		"catalog": {"definitions": {
			"air1": {"kind": "aircraft", "side": "axis",
				"combatStats": {"bombing": 3, "range": 81},
				"moveStats": {"bombing": 2, "range": 81}},
			"air2": {"kind": "aircraft", "side": "soviet",
				"combatStats": {"bombing": 3, "range": 81},
				"moveStats": {"bombing": 2, "range": 81}},
			"art1": {"kind": "artillery", "side": "axis",
				"combatStats": {"barrage": 3, "range": 3},
				"moveStats": {"barrage": 3, "range": 3}}}}}}
