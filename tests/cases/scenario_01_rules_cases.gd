extends RefCounted

## 条款：无（剧本 01 的专规清单与其实现落点的一致性核对）
##
## 剧本层最容易骗自己的地方：清单上写着"本剧本有 2.4a 要塞宣布"，代码里却没人实现，
## 或者实现被挪走了而清单没跟着改。B6 起清单住在数据包（`scenario.json.ruleClauses`），
## 本用例逐条比对清单与源码字面，让清单不能空转。

const JsonFile := preload("res://scripts/data/json_file.gd")

const SCENARIO_REL := "works/third-winter/scenarios/01-dnepr-battles"
const RULES_REL := "works/third-winter/rules"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var read: Dictionary = JsonFile.read("res://" + SCENARIO_REL + "/scenario.json")
	expect.call(read.ok, read.get("errorMessage", "01 scenario.json 可读"))
	if not read.ok:
		return
	var doc: Dictionary = read.value.document
	var clauses: Array = doc.get("ruleClauses", [])
	expect.call(clauses.size() >= 8, "01 专规清单至少八条")
	expect.call(_covers(clauses, "TTW 2.4a"), "清单能被条款号反查")
	expect.call(not _covers(clauses, "TTW S02 p.11"), "01 不含剧本 02 的首回合跳表条款")
	expect.call(not _covers(clauses, "TTW 9.9"), "未声明的条款反查为空")

	var duplicates: Array = []
	var seen := {}
	for entry: Dictionary in clauses:
		var clause := str(entry.get("clause", ""))
		if seen.has(clause):
			duplicates.append(clause)
		seen[clause] = true
		expect.call(str(entry.get("module", "")) != "", "每条都写明实现模块：" + clause)
		expect.call(str(entry.get("note", "")) != "", "每条都有一句说明：" + clause)
		expect.call(str(entry.get("probe", "")) != "", "每条都有源码探针：" + clause)
	expect.call(duplicates.is_empty(), "条款号不重复：%s" % str(duplicates))

	# 落点存在且源码里真的出现探针字面。
	var missing: Array = []
	var untraced: Array = []
	for entry: Dictionary in clauses:
		var module := str(entry.get("module", ""))
		var probe := str(entry.get("probe", ""))
		var path := "%s/%s.gd" % [RULES_REL, module]
		if not FileAccess.file_exists("res://" + path):
			missing.append("%s → %s" % [entry.get("clause"), module])
			continue
		var source := FileAccess.get_file_as_string("res://" + path)
		if not source.contains(probe):
			untraced.append("%s 在 %s.gd 里找不到「%s」" % [entry.get("clause"), module, probe])
	expect.call(missing.is_empty(), "清单里的实现模块都存在：%s" % str(missing))
	expect.call(untraced.is_empty(), "清单里的探针都能在源码里找到：%s" % str(untraced))

	var setup: Dictionary = doc.get("setup", {})
	expect.call(str(doc.get("scenarioId", "")) == "01-dnepr-battles", "声明档的剧本号对得上")
	expect.call((setup.get("firstTurnSkips", []) as Array).is_empty(), "01 首回合不跳补给/补员表")
	expect.call(str(setup.get("first", "")) == "soviet", "初设块声明苏军先手")
	expect.call(int(setup.get("turns", 0)) == 63, "初设块声明 63 回合")

	# B6 口径：剧本只做数据包，清单并入 scenario.json 后不再单留 rules.gd。
	expect.call(not FileAccess.file_exists("res://" + SCENARIO_REL + "/rules.gd"),
		"专规清单已并入数据包，01 目录没有 rules.gd")


static func _covers(clauses: Array, clause: String) -> bool:
	for entry: Variant in clauses:
		if str((entry as Dictionary).get("clause", "")) == clause:
			return true
	return false
