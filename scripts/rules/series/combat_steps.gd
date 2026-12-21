extends RefCounted

## 条款：§9.1a–§9.1g（战斗限制）、§9.2（流程总结）、§9.5–§9.13 正规战斗七步。状态写入、掷骰、损失落地与进击仍在作品/剧本层；这里只给"第几步、谁答、答什么"。
## 兼容说明：`STEPS` 是第三冬既有战斗状态机的 7 步旧序列（其状态仍直接写 step 字符串）；
## 新作品与斯摩棱斯克统一用 `NINE_STEPS` 的 §9.2 正规战斗九步状态机，旧序列仅保留给已有作品。

const STEPS := [
	"defender-supply", "attacker-rating", "defender-rating", "defender-terrain",
	"attacker-result", "defender-result", "advance",
]

const NINE_STEPS := [
	"declare", "combat-supply", "declare-ar", "defender-terrain", "surprise",
	"battle-dice", "losses", "options", "advance",
]

const NINE_RULES := {
	"declare": "9.2-1 / 9.3", "combat-supply": "9.2-2 / 9.5", "declare-ar": "9.2-3 / 9.6",
	"defender-terrain": "9.2-4 / 9.4", "surprise": "9.2-5..6 / 9.6 / 9.8",
	"battle-dice": "9.2-7 / 9.9", "losses": "9.2-8 / 9.10 / 9.11",
	"options": "9.2-8 / 9.10 / 9.12", "advance": "9.2-9 / 9.12g",
}

const NINE_ACTIONS := {
	"declare": "declare-combat", "combat-supply": "defend-combat",
	"declare-ar": "select-combat-rating", "defender-terrain": "choose-combat-terrain",
	"surprise": "roll-surprise", "battle-dice": "roll-combat",
	"losses": "apply-combat-losses", "options": "resolve-combat",
	"advance": "advance-after-combat",
}

const NINE_OWNERS := {
	"declare": "attacker", "combat-supply": "defender", "declare-ar": "attacker",
	"defender-terrain": "defender", "surprise": "attacker", "battle-dice": "attacker",
	"losses": "attacker", "options": "attacker", "advance": "attacker",
}

const NINE_LABELS := {
	"declare": "宣布", "combat-supply": "补给", "declare-ar": "行动值", "defender-terrain": "地形",
	"surprise": "奇袭", "battle-dice": "掷骰", "losses": "损失", "options": "选项", "advance": "推进",
}

## 旧 7 步到九步标准阶段的映射；未知 step 返回空串。
const LEGACY_TO_NINE := {
	"defender-supply": "combat-supply", "attacker-rating": "declare-ar", "defender-rating": "declare-ar",
	"defender-terrain": "defender-terrain", "attacker-result": "battle-dice",
	"defender-result": "options", "advance": "advance",
}

const ACTIONS := {
	"defender-supply": "defend-combat",
	"attacker-rating": "select-combat-rating",
	"defender-rating": "select-combat-rating",
	"defender-terrain": "choose-combat-terrain",
	"attacker-result": "resolve-combat",
	"defender-result": "resolve-combat",
	"advance": "advance-after-combat",
}

const OWNERS := {
	"defender-supply": "defender",
	"attacker-rating": "attacker",
	"defender-rating": "defender",
	"defender-terrain": "defender",
	"attacker-result": "attacker",
	"defender-result": "defender",
	"advance": "attacker",
}


static func initial() -> String:
	return STEPS[0]


## 下一步；`advance` 之后返回空串（战斗结束）。
static func next(step: String) -> String:
	var index := STEPS.find(step)
	return "" if index < 0 or index + 1 >= STEPS.size() else STEPS[index + 1]


static func is_step(step: String) -> bool:
	return STEPS.has(step)


## "attacker" / "defender"；未知步骤返回空串。
static func owner(step: String) -> String:
	return str(OWNERS.get(step, ""))


static func action(step: String) -> String:
	return str(ACTIONS.get(step, ""))


## §9.2 正规战斗九步状态机（窗口只读投影：step / index / owner / action / done）。
static func nine_initial() -> String:
	return NINE_STEPS[0]


static func nine_next(step: String) -> String:
	var index := NINE_STEPS.find(step)
	return "" if index < 0 or index + 1 >= NINE_STEPS.size() else NINE_STEPS[index + 1]


static func nine_index(step: String) -> int:
	return NINE_STEPS.find(step)


static func nine_owner(step: String) -> String:
	return str(NINE_OWNERS.get(step, ""))


static func nine_action(step: String) -> String:
	return str(NINE_ACTIONS.get(step, ""))


static func nine_rule(step: String) -> String:
	return str(NINE_RULES.get(step, ""))


static func nine_stage(step: String) -> String:
	if NINE_STEPS.has(step):
		return step
	return str(LEGACY_TO_NINE.get(step, ""))


## UI 步骤条标签列表（与 NINE_STEPS 等长）；作品只读取，不自行复制文案。
static func nine_labels() -> Array:
	return NINE_STEPS.map(func(step: String) -> String: return str(NINE_LABELS.get(step, step)))


static func flow_initial() -> Dictionary:
	return {"step": nine_initial(), "index": 0, "owner": nine_owner(nine_initial()),
		"action": nine_action(nine_initial()), "rule": nine_rule(nine_initial()), "done": false}


## 只按 §9.2 顺序推进；传错步骤返回 {ok:false, code:"combat-step-order"}，不修改原 flow。
static func flow_advance(flow: Dictionary, step_id: String) -> Dictionary:
	var current := str(flow.get("step", ""))
	if current == "" or bool(flow.get("done", false)):
		return {"ok": false, "code": "combat-step-order", "message": "战斗九步已结束"}
	if step_id != "" and step_id != current:
		return {"ok": false, "code": "combat-step-order",
			"message": "须按九步顺序执行：当前为 %s" % current}
	var next_step := nine_next(current)
	if next_step == "":
		return {"ok": true, "value": {"step": "", "index": NINE_STEPS.size(), "owner": "",
			"action": "", "rule": "", "done": true}}
	var index := nine_index(next_step)
	return {"ok": true, "value": {"step": next_step, "index": index,
		"owner": nine_owner(next_step), "action": nine_action(next_step),
		"rule": nine_rule(next_step), "done": false}}
