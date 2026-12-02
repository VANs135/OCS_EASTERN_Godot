extends RefCounted

## 母版派生烟测：01 之外的战役家族剧本（02/03/04/05/06/07）各自用真实数据包开档，
## 并从初设一路推到预回合天气判定。
##
## 这不是"打到清理"的完整对局——它验证的是：数据包能不能喂饱同一套 L2 引擎，
## 即 create_record 的装配、两方初设收口、预回合天气三步都不需要任何剧本专属代码。
## 任何一本在共用层里偷偷依赖 01 的数据形状，这条用例会先炸。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")

const SCENARIOS := [
	{"id": "02-gotterdammerung", "bundle": "works/third-winter/data/packs/02-opening-data.json"},
	{"id": "03-red-thunder", "bundle": "works/third-winter/data/packs/03-opening-data.json"},
	{"id": "04-mansteins-fire-brigade", "bundle": "works/third-winter/data/packs/04-opening-data.json"},
	{"id": "05-ii-ss-pz-corps-strike", "bundle": "works/third-winter/data/packs/05-opening-data.json"},
	{"id": "06-rumanian-finish", "bundle": "works/third-winter/data/packs/06-opening-data.json"},
	{"id": "07-hubes-pocket", "bundle": "works/third-winter/data/packs/07-opening-data.json"},
]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for spec: Dictionary in SCENARIOS:
		_check(spec, expect)


static func _check(spec: Dictionary, expect: Callable) -> void:
	var scenario: String = str(spec.id)
	var bundle := ScorpionData.read_for(str(spec.bundle), scenario)
	expect.call(bundle.ok, "%s 数据包可读：%s" % [scenario, bundle.get("errorMessage", "")])
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var opened := Campaign.create_record(data.opening, 20261201.0, data)
	expect.call(opened.ok, "%s 可开档：%s" % [scenario, opened.get("errorMessage", "")])
	if not opened.ok:
		return
	var record: Dictionary = opened.value
	var state: Dictionary = record.state
	expect.call(str(state.get("kind", "")) == "campaign", "%s 记录是战役态" % scenario)
	expect.call(int(state.get("turn", 0)) == 1, "%s 从第 1 回合开档" % scenario)
	expect.call(str(state.get("when", {}).get("date", "")) == str(data.view.firstTurn.date),
		"%s 起始日期取自数据包" % scenario)
	expect.call(str(state.get("opening", {}).get("seat", "")) == str(data.view.scenario.first),
		"%s 先手方取自数据包" % scenario)
	expect.call(str(state.get("cursor", {}).get("phase", "")) == "setup",
		"%s 开档停在初设" % scenario)

	var first := str(data.view.scenario.first)
	var second := "axis" if first == "soviet" else "soviet"
	for side: String in [first, second]:
		var closed := _submit(record, side, {"type": "complete-campaign-setup"}, data)
		expect.call(closed.ok, "%s %s 初设可收口：%s" % [scenario, side, closed.get("errorMessage", "")])
		if not closed.ok:
			return
		record = closed.value.record
	var cursor: Dictionary = record.state.cursor
	expect.call(str(cursor.get("phase", "")) == "pre-turn" and str(cursor.get("segment", "")) == "weather",
		"%s 两方收口后进入预回合天气" % scenario)

	var weather := _submit(record, first, {"type": "determine-campaign-weather"}, data)
	expect.call(weather.ok, "%s 预回合可判定天气：%s" % [scenario, weather.get("errorMessage", "")])
	if not weather.ok:
		return
	record = weather.value.record
	var resolved: Dictionary = record.state.get("weather", {})
	expect.call(not resolved.is_empty() and str(resolved.get("ground", "")) != "",
		"%s 天气判定写回地面状态" % scenario)
	expect.call(str(record.state.cursor.get("segment", "")) != "weather",
		"%s 天气判定后离开天气段（下一段：%s）" % [scenario, record.state.cursor.get("segment", "")])
	expect.call(int(record.revision) > 0, "%s 提交后版本号递增" % scenario)


static func _submit(record: Dictionary, seat: String, action: Dictionary, data: Dictionary) -> Dictionary:
	return Campaign.submit(record, seat, {
		"id": "smoke:%s:%d" % [seat, int(record.revision)],
		"expectedRevision": int(record.revision),
		"action": action,
	}, data)
