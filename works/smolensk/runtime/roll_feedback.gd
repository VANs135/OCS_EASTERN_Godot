extends RefCounted

## 只读本次指令实际掷出的骰组。抽签、预览和被拒绝的命令均不产生投骰提示。
const ACTIONS := {
	"artillery-barrage": "炮击", "air-interception": "空中拦截", "combat-roll": "地面战斗",
	"overrun-roll": "突袭", "advance": "天气", "variable-repl": "可变增援",
	"special-repl": "特殊补员", "supply-choose": "补给损耗", "dump-blow": "销毁补给站",
	"move": "移动", "combat-advance": "战后推进", "combat-retreat": "撤退",
	"combat-settle": "战果结算", "extender-collapse": "延补队解散", "breakout": "突围"
}
const MISSIONS := {
	"hip-shoot": "低空扫射", "barrage": "轰炸", "interdiction": "空中遮断",
	"trainbusting": "运输破坏", "fighter-sweep": "战斗机扫荡", "air-drop": "空投",
	"base-transfer": "转场", "transport": "空运"
}


static func _numbers(faces: Array) -> String:
	if faces.size() == 2:
		return "%d + %d = %d" % [faces[0], faces[1], int(faces[0]) + int(faces[1])]
	return " / ".join(faces.map(func(n: Variant): return str(n)))


static func _outcome(report: Dictionary) -> String:
	var text := str(report.get("code", ""))
	if text == "-":
		return "无效果"
	if text == "flak":
		return "防空中止任务"
	if report.get("dg", false) and not text.contains("DG"):
		text = (text + "  DG").strip_edges()
	var losses := int(report.get("outcomeStepLosses", report.get("stepLosses", 0)))
	if losses > 0:
		text += "  损失 %d 步" % losses
	return text


static func describe(action: Dictionary, report: Dictionary, groups: Array) -> Dictionary:
	if groups.is_empty():
		return {}
	var type := str(action.type)
	var title := str(ACTIONS.get(type, "投骰"))
	var target := str(action.get("target", action.get("hex", "")))
	var labels: Array = []
	var flak: Dictionary = report.get("flak", {})
	var notes := {}
	if type in ["air-mission-begin", "air-mission-continue", "air-mission-settle", "air-mission-return"]:
		var flow: Dictionary = report.get("flow", {}) if report.get("flow", {}) is Dictionary else {}
		var staged_kind := str(action.get("kind", flow.get("kind", report.get("kind", ""))))
		target = str(action.get("target", flow.get("target", target)))
		if flow.get("flak", null) is Dictionary and (flow.get("flak", {}) as Dictionary).get("applies", false):
			flak = flow.get("flak", {})
		title = str(MISSIONS.get(staged_kind, "空军任务"))
		var staged_rounds: Variant = report.get("rounds", null)
		if not staged_rounds is Array and report.get("report", null) is Dictionary:
			staged_rounds = (report.get("report", {}) as Dictionary).get("rounds", null)
		if staged_rounds is Array and not (staged_rounds as Array).is_empty():
			for index in range(groups.size()):
				labels.append("空战" if groups.size() == 1 else "空战 %d" % (index + 1))
		elif flak.get("applies", false):
			labels.append("防空")
			var staged_modifier := int(flak.get("drm", 0))
			notes[0] = ("%+d 修正  " % staged_modifier if staged_modifier else "") + (
				"命中" if flak.get("hit", false) else "未命中")
			if int(flak.get("lossDie", 0)) > 0:
				labels.append("防空损失")
		else:
			labels.append(title)
		var staged_rows: Array = []
		for index in range(groups.size()):
			var label := str(labels[index]) if index < labels.size() else (
				"投骰" if groups.size() == 1 else "第 %d 组" % (index + 1))
			var line := "%s    %s" % [label, _numbers(groups[index])]
			if notes.has(index):
				line += "    " + str(notes[index])
			staged_rows.append(line)
		return {"title": (title + "  " + target).strip_edges(), "rows": staged_rows,
			"faces": groups, "outcome": _outcome(report)}
	if type == "air-mission":
		title = str(MISSIONS.get(action.get("kind", ""), "空军任务"))
		if flak.get("applies", false):
			labels.append("防空")
			var modifier := int(flak.get("drm", 0))
			notes[0] = ("%+d 修正  " % modifier if modifier else "") + ("命中" if flak.hit else "未命中")
			if int(flak.get("lossDie", 0)) > 0:
				labels.append("防空损失")
		if report.get("code") != "flak":
			labels.append(title)
			if action.get("kind") in ["hip-shoot", "barrage"]:
				labels.append("半步判定")
	elif type == "artillery-barrage":
		labels.append("炮击")
		if report.get("halfDie") != null:
			labels.append("半步判定")
	elif type in ["combat-roll", "overrun-roll"]:
		labels.append("奇袭")
		if groups.size() > 2:
			labels.append("奇袭移列")
		labels.append("战斗")
	elif type == "variable-repl":
		labels = ["补给", "补员"]
		if report.get("rolls", {}).has("exit"):
			labels.append("撤出")
		labels.append("随机事件")
	var rows: Array = []
	for index in range(groups.size()):
		var label := str(labels[index]) if index < labels.size() else ("投骰" if groups.size() == 1 else "第 %d 组" % (index + 1))
		var line := "%s    %s" % [label, _numbers(groups[index])]
		if notes.has(index):
			line += "    " + str(notes[index])
		rows.append(line)
	return {"title": (title + "  " + target).strip_edges(), "rows": rows,
		"faces": groups, "outcome": _outcome(report)}


static func history_line(feedback: Dictionary) -> String:
	var parts: Array = [feedback.title]
	parts.append_array(feedback.rows)
	if feedback.outcome != "":
		parts.append(feedback.outcome)
	return "  ·  ".join(parts)
