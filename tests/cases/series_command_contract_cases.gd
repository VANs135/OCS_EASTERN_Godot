extends RefCounted

## 条款：无（命令/回执契约层用例，钉住 §2.2 阶段推进与各条玩家选择所共用的信封形状）。

const Command := preload("res://scripts/rules/series/contracts/command.gd")
const CommandLog := preload("res://scripts/core/command_log.gd")
const Result := preload("res://scripts/core/result.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_validate(expect)
	_test_accessors(expect)
	_test_receipt(expect)
	_test_log(expect)


static func _test_validate(expect: Callable) -> void:
	expect.call(Command.validate({"id": "c1", "expectedRevision": 2,
		"action": {"type": "ground-move"}}).ok, "完整信封通过")
	expect.call(not Command.validate({"id": "", "expectedRevision": 0,
		"action": {"type": "ground-move"}}).ok, "空 id 不通过")
	expect.call(not Command.validate("c1").ok, "命令必须是字典")
	var missing_action: Dictionary = Command.validate({"id": "c1", "expectedRevision": 0})
	expect.call(not missing_action.ok, "缺 action 不通过")
	expect.call(str(missing_action.violations[0].rule) == "action", "缺 action 的 rule 是 action")
	var no_type: Dictionary = Command.validate({"id": "c1", "expectedRevision": 0, "action": {"hex": "s10.01"}})
	expect.call(str(no_type.violations[0].rule) == "actionType", "缺 action.type 的 rule 是 actionType")
	expect.call(str(no_type.violations[0].path) == "action.type", "violation 指向 action.type")
	expect.call(not Command.validate({"id": "c1", "expectedRevision": "2",
		"action": {"type": "t"}}).ok, "期望修订必须是数字")
	expect.call(not Command.validate({"id": "c1", "expectedRevision": -1,
		"action": {"type": "t"}}).ok, "期望修订不能为负")
	expect.call(Command.validate({"id": "c1", "expectedRevision": 1.0,
		"action": {"type": "t"}}).ok, "JSON 读回来的浮点修订也认")


static func _test_accessors(expect: Callable) -> void:
	expect.call(Command.command_id({"id": "c7"}) == "c7", "id 原样取回")
	expect.call(Command.command_id({"id": ""}) == "", "空 id 返回空串")
	expect.call(Command.command_id({}) == "", "缺 id 返回空串")
	expect.call(Command.action_of({"action": {"type": "combat", "hex": "s10.01"}}).get("type") == "combat",
		"action 取回并带 type")
	expect.call(Command.action_of({"action": {"hex": "s10.01"}}).is_empty(), "缺 type 的 action 当无效")
	var original := {"action": {"type": "combat", "ids": ["a"]}}
	var copied := Command.action_of(original)
	copied["ids"].append("b")
	expect.call(original.action.ids.size() == 1, "action_of 返回副本")
	expect.call(Command.expected_revision_of({"expectedRevision": 4}) == 4, "期望修订原样带出")
	expect.call(Command.expected_revision_of({}) == null, "缺期望修订返回 null")


static func _test_receipt(expect: Callable) -> void:
	expect.call(Command.revision_ok(3, 3), "修订对得上")
	expect.call(not Command.revision_ok(2, 3), "被别人抢先")
	expect.call(not Command.revision_ok(null, 0), "没有期望修订不放行")
	expect.call(not Command.revision_ok(-1, 0), "负修订不放行")
	expect.call(Command.revision_exhausted(Command.ERROR_CODES.size(), 0) == true,
		"相等即耗尽（上限取闭区间）")
	expect.call(not Command.revision_exhausted(1, 3), "未到上限")
	var receipt := Command.receipt_for("soviet", "c1", {"type": "combat"}, 5)
	expect.call(Command.validate_receipt(receipt).ok, "回执形状合法")
	expect.call(str(receipt.get("side")) == "soviet" and Command.revision_of(receipt) == 5, "回执字段对")
	expect.call(Command.validate_receipt({"side": "soviet"}).violations.size() == 3, "缺三键各报一条")
	expect.call(Command.revision_of({}) == -1, "无修订返回 -1")
	expect.call(Command.revision_of("nope") == -1, "非字典返回 -1")
	expect.call(Command.acknowledged([receipt], "soviet", "c1") != null, "同席位同 id 认得出")
	expect.call(Command.acknowledged([receipt], "axis", "c1") == null, "换席位不算重放")
	expect.call(Command.error_code("id") == "invalid_command_id", "错误码映射 id")
	expect.call(Command.error_code("actionType") == "invalid_command_action", "错误码映射 actionType")
	expect.call(Command.error_code("bogus") == "", "未登记 rule 不给码")


static func _test_log(expect: Callable) -> void:
	var apply := func(state: Dictionary, _seat: String, action: Dictionary) -> Dictionary:
		var next := state.duplicate(true)
		next["mark"] = str(action.get("type", ""))
		return Result.success(next)
	var record := CommandLog.create_record({"mark": ""})
	var ok := CommandLog.accept_command(record, "soviet",
		{"id": "c1", "expectedRevision": 0, "action": {"type": "ground-move"}}, apply)
	expect.call(ok.ok and ok.value.record.state.mark == "ground-move", "首手被接受并落盘")
	var rec: Dictionary = ok.value.record
	expect.call(Command.revision_of(Command.acknowledged(rec.receipts, "soviet", "c1")) == 1,
		"回执记在第 1 修订")
	var replay := CommandLog.accept_command(rec, "soviet",
		{"id": "c1", "expectedRevision": 0, "action": {"type": "ground-move"}}, apply)
	expect.call(replay.ok and replay.value.duplicate, "同 id 重放按已确认返回")
	expect.call(CommandLog.accept_command(rec, "soviet",
		{"id": "c2", "expectedRevision": 0, "action": {"type": "combat"}}, apply).errorCode == "stale_revision",
		"旧修订被拒")
	expect.call(CommandLog.accept_command(rec, "soviet",
		{"id": "c3", "expectedRevision": 1, "action": {"hex": "s10.01"}}, apply).errorCode == "invalid_command_action",
		"动作缺 type 报 invalid_command_action")
	expect.call(CommandLog.accept_command(rec, "soviet",
		{"id": "", "expectedRevision": 1, "action": {"type": "combat"}}, apply).errorCode == "invalid_command_id",
		"空 id 报 invalid_command_id")
