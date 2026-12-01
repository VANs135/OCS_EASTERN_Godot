extends RefCounted

## 条款：无（剧本 01 撤退判定与通规 §9.12 的一致性核对）
##
## 剧本 01 的撤退窗口早于通规撤退判据实现，`campaign_combat.gd` 里曾自己算过
## "敌占格禁入 / 进 ZOC 整堆 DG / 第二步 DG" 三条。现在这三条改为委托 `SeriesRetreat`，
## 本用例就是那次替换的护栏：同一批事实下，两边的结论必须逐组相等。

const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const SeriesRetreat := preload("res://scripts/rules/series/retreat.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_step_effects(expect)
	_test_hex_ok(expect)


static func _test_step_effects(expect: Callable) -> void:
	var mismatches: Array = []
	for combat_present in [true, false]:
		for second in [true, false]:
			for raw_zoc in [true, false]:
				var units: Array = [{"id": "a", "combat": combat_present, "disorganized": true},
					{"id": "b", "combat": combat_present, "disorganized": false}]
				var effects: Dictionary = CampaignCombat._retreat_step_effects(raw_zoc, second, units)
				var entered := SeriesRetreat.ezoc_takes_dg(raw_zoc, combat_present)
				var want := SeriesRetreat.hex_takes_dg(entered, 1 if second else 0, combat_present)
				if bool(effects.get("disorganize", false)) != want:
					mismatches.append("%s/%s/%s" % [str(raw_zoc), str(second), str(combat_present)])
				var candidates: Array = effects.get("lossCandidates", [])
				var want_candidates: Array = []
				if entered:
					for unit: Dictionary in units:
						if unit.get("combat") == true and unit.get("disorganized") == true:
							want_candidates.append(str(unit.get("id", "")))
				if candidates != want_candidates:
					mismatches.append("cs:%s/%s/%s" % [str(raw_zoc), str(second), str(combat_present)])
	expect.call(mismatches.is_empty(), "8 组 ZOC/DG 结论与 §9.12a/§9.12e 一致：%s" % str(mismatches))
	var no_combat: Dictionary = CampaignCombat._retreat_step_effects(true, true, [{"id": "t", "combat": false}])
	expect.call(not bool(no_combat.get("disorganize", false)), "堆内无战斗单位时进 ZOC 不 DG")
	expect.call(no_combat.get("lossCandidates", []).is_empty(), "无战斗单位就没有被迫损一步的候选")


static func _test_hex_ok(expect: Callable) -> void:
	var units := {
		"enemyCombat": {"hex": "h1", "side": "axis", "combat": true},
		"enemyTruck": {"hex": "h2", "side": "axis", "combat": false},
		"ownCombat": {"hex": "h3", "side": "soviet", "combat": true},
	}
	expect.call(not CampaignCombat._retreat_hex_ok(units, "h1", "soviet"), "敌方战斗单位所在的格禁入")
	expect.call(CampaignCombat._retreat_hex_ok(units, "h2", "soviet"), "敌方非战斗单位不禁止穿越")
	expect.call(CampaignCombat._retreat_hex_ok(units, "h3", "soviet"), "本方单位所在格不受限")
	expect.call(CampaignCombat._retreat_hex_ok(units, "h9", "soviet"), "空格不受限")
	expect.call(CampaignCombat._retreat_hex_ok(units, "h1", "soviet") == (not SeriesRetreat.entry_blocked(true)),
		"禁入结论取自 §9.12f 的同一条判据")
