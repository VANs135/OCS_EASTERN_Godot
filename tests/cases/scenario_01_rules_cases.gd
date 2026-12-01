extends RefCounted

## 条款：无（剧本 01 的专规清单与其实现落点的一致性核对）
##
## 剧本层最容易骗自己的地方：清单上写着"本剧本有 2.4a 要塞宣布"，代码里却没人实现，
## 或者实现被挪走了而清单没跟着改。这里逐条比对清单与源码字面，让清单不能空转。

const Rules01 := preload("res://works/third-winter/scenarios/01-dnepr-battles/rules.gd")

const RULES_REL := "works/third-winter/rules"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var clauses: Array = Rules01.clauses()
	expect.call(clauses.size() >= 9, "01 专规清单至少九条")
	expect.call(not clauses.is_empty() and Rules01.covers("TTW 2.4a"), "清单能被条款号反查")
	expect.call(not Rules01.covers("TTW 9.9"), "未声明的条款反查为空")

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

	var surfaces: Dictionary = Rules01.declared_surfaces()
	expect.call(str(surfaces.get("scenarioId", "")) == "01-dnepr-battles", "声明档的剧本号对得上")
	expect.call((surfaces.get("firstTurnSkips", []) as Array).size() == 2, "声明了 S02 p.11 的两张跳表")
	expect.call(FileAccess.file_exists("res://works/third-winter/scenarios/01-dnepr-battles/scenario.json"),
		"01 有 scenario.json")
	expect.call(FileAccess.file_exists("res://works/third-winter/scenarios/01-dnepr-battles/opening.gd"),
		"01 有 opening 模块")
