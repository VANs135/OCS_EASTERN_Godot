extends RefCounted

## 09 的开档烟测：它不走 `Campaign`，有自己的初设执行器（放置 → 抽警戒营 → 双方确认）。
## 这条用例只钉住"真实数据包能喂进 09 的初设器"，不重做 `scenario_09_work_cases`
## 里那些逐步流程（那本用的是手写 setup 字面，验的是流程本身）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const KirovogradOpening := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/opening.gd")
const KirovogradView := preload("res://scripts/view/kirovograd_view.gd")

const SCENARIO := "09-kirovograd-armor-defense"
const BUNDLE_REL := "works/third-winter/data/packs/09-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, "09 数据包可读：%s" % bundle.get("errorMessage", ""))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := KirovogradOpening.create_record(data.opening, 20261201.0, data)
	expect.call(record.ok, "09 可开档：%s" % record.get("errorMessage", ""))
	if not record.ok:
		return
	var state: Dictionary = record.value.state
	expect.call(str(state.get("kind", "")) == "setup", "09 开档停在初设态")
	var setup_state: Dictionary = state.get("setup", {})
	var pack_setup: Dictionary = data.get("setup", {})
	expect.call(setup_state.get("order", []) == pack_setup.get("order", []),
		"09 初设顺序取自数据包")
	expect.call(int(setup_state.get("stepIndex", -1)) == 0, "09 从第 0 步开始")
	expect.call((setup_state.get("steps", []) as Array).size() == (pack_setup.get("steps", []) as Array).size(),
		"09 初设步骤数与数据包一致（%d）" % (pack_setup.get("steps", []) as Array).size())
	var opening: Dictionary = state.get("opening", {})
	expect.call(str(opening.get("kirovogradHex", "")) == str(pack_setup.get("kirovogradHex", "")),
		"09 目标城格取自数据包")
	expect.call(str(opening.get("first", "")) == str(data.view.scenario.first),
		"09 先手方取自数据包")
	expect.call((opening.get("units", {}) as Dictionary).size() > 0, "09 初设带地面算子")
	expect.call((opening.get("alertPool", []) as Array).size() > 0, "09 初设带警戒营池")

	var frame := KirovogradView.project(record.value, {}, data, "axis")
	expect.call(not frame.is_empty(), "09 初设视图可投影")
	expect.call(str(frame.get("phaseId", "")) == "setup", "09 视图停在初始部署")
	expect.call(not (frame.get("roster", []) as Array).is_empty(), "09 视图带可放置名册")
	var setup_info: Dictionary = frame.get("setupInfo", {}) if frame.get("setupInfo") is Dictionary else {}
	expect.call(bool(setup_info.get("scripted", false)) and str(setup_info.get("stepKind", "")) == "place",
		"09 初设视图给出脚本化当前步骤")
	expect.call(not (frame.get("frame", {}).get("targets", []) as Array).is_empty(),
		"09 初设视图在地图给出候选放置格")
	var other := KirovogradView.project(record.value, {}, data, "soviet")
	expect.call(other.get("setupInfo", {}).is_empty(), "09 初设视图只给当前方窗口")
