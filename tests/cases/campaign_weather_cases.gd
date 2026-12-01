extends RefCounted

## 作品层天气（`works/third-winter/rules/campaign_weather.gd`）：TTW 1.4b 的伏尔加级河流冰情
## 需要“第三个非冻结回合起解除”的时机参数；主流程若不传这个参数，回合推进会在
## 连续三次 Mud/Thaw/Dry 后以 `thaw-timing-required` 中断（01 第 50 回合曾据此失败）。

const CampaignWeather := preload("res://works/third-winter/rules/campaign_weather.gd")


static func _dry(_check: String) -> int:
	return 1


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_ice_forms(expect)
	_test_thaw_timing(expect)
	_test_missing_timing(expect)


## 连续三回合 Freeze 使下一回合开始为 Ice（冰情在下一回合起生效）。
static func _test_ice_forms(expect: Callable) -> void:
	var freeze := func(_check: String) -> int: return 5
	var history := CampaignWeather.initial_history()
	for index in range(3):
		var resolved: Dictionary = CampaignWeather.resolve({"month": 1, "day": 5 + index * 3},
			history, freeze, {}, CampaignWeather.THAW_TIMING)
		expect.call(resolved.get("ok") == true, "第 %d 次冻结判定可结算" % (index + 1))
		history = resolved.state
	expect.call(bool(history.get("iceNextTurn", false)) == true, "连续三次 Freeze 使下一回合成冰")
	expect.call(bool(history.get("ice", false)) == false, "成冰发生在下一回合开始，本回合仍是原状态")


## Ice 之后连续三回合非冻结：第三个回合起解除，下一回合恢复正常。
static func _test_thaw_timing(expect: Callable) -> void:
	var history := CampaignWeather.initial_history()
	history.ice = true
	history.iceNextTurn = true
	for index in range(2):
		var resolved: Dictionary = CampaignWeather.resolve({"month": 3, "day": 5 + index * 3},
			history, _dry, {}, CampaignWeather.THAW_TIMING)
		history = resolved.state
		expect.call(bool(history.get("ice", false)) == true, "第 %d 个非冻结回合仍有冰" % (index + 1))
	var third: Dictionary = CampaignWeather.resolve({"month": 3, "day": 11}, history, _dry, {},
		CampaignWeather.THAW_TIMING)
	expect.call(third.get("ok") == true, "第三个非冻结回合可按作品时机结算")
	expect.call(bool(third.state.get("ice", true)) == false, "第三个非冻结回合起解除冰情")
	expect.call(bool(third.state.get("iceNextTurn", true)) == false, "解除后下一回合不再有冰")


## 反面：不给时机时通用层必须拒绝，避免各作品悄悄用不同口径。
static func _test_missing_timing(expect: Callable) -> void:
	var history := CampaignWeather.initial_history()
	history.ice = true
	history.iceNextTurn = true
	history.thawRun = 2
	var missing: Dictionary = CampaignWeather.resolve({"month": 3, "day": 11}, history, _dry)
	expect.call(missing.get("ok") == false
		and str(missing.get("reason", "")) == "thaw-timing-required", "缺省时机时拒绝结算融雪")
