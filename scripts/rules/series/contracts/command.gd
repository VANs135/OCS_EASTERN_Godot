extends RefCounted

## 条款：无（通规命令/回执契约层，服务 §2.2 阶段推进与各条"玩家选择"结算的入口形状）
## 会话层只认这里的信封：命令是"谁在第几修订上要做什么"，回执是"这一手被记成了哪一修订"。
## 本模块不读盘面、不判规则；它只固定键名、必填项与错误码词表，好让会话层与作品层不必各写一套。

## 命令信封必备键。
const REQUIRED := {
	"id": "string",
	"expectedRevision": "number",
	"action": "dictionary",
}
## action 里只钉一个键：type；其余载荷由各命令自己定义（作品层或剧本层）。
const ACTION_TYPE_KEY := "type"
## 回执必备键（会话层写进 record.receipts 的就是这一形）。
const RECEIPT_KEYS := ["side", "id", "action", "revision"]
## 会话层错误码词表：`code` 是回执/失败里对外的那一个；契约校验只报 `rule`。
const ERROR_CODES := {
	"id": "invalid_command_id",
	"expectedRevision": "stale_revision",
	"action": "invalid_command_action",
	"actionType": "invalid_command_action",
	"revisionExhausted": "revision_exhausted",
}


## 命令 id：合法返回原串，否则空串（会话层据此报 invalid_command_id）。
static func command_id(command: Variant) -> String:
	if not command is Dictionary:
		return ""
	var value: Variant = command.get("id")
	if not value is String or value.is_empty():
		return ""
	return value


## 命令 action：合法返回副本，否则空字典（会话层据此报 invalid_command_action）。
static func action_of(command: Variant) -> Dictionary:
	if not command is Dictionary:
		return {}
	var value: Variant = command.get("action")
	if not value is Dictionary:
		return {}
	var kind: Variant = value.get(ACTION_TYPE_KEY)
	if not kind is String or kind.is_empty():
		return {}
	return value.duplicate(true)


## 命令期望修订：原样返回，交给 revision_ok 判（不在这里报错）。
static func expected_revision_of(command: Variant) -> Variant:
	if not command is Dictionary:
		return null
	return command.get("expectedRevision")


## 命令信封校验：返回 {ok:bool, violations:[{path, rule, detail}]}。
## rule 取值就是错误码词表的键，会话层拿去换 code，不许另造。
static func validate(command: Variant) -> Dictionary:
	var violations: Array = []
	if not command is Dictionary:
		return _report([{"path": "command", "rule": "action", "detail": "命令必须是字典"}])
	var id: Variant = command.get("id")
	if not id is String or id.is_empty():
		violations.append({"path": "id", "rule": "id", "detail": "命令 ID 必须是非空字符串"})
	var expected: Variant = command.get("expectedRevision")
	if not (expected is int or expected is float):
		violations.append({"path": "expectedRevision", "rule": "expectedRevision",
			"detail": "expectedRevision 必须是整数"})
	elif int(expected) < 0:
		violations.append({"path": "expectedRevision", "rule": "expectedRevision",
			"detail": "expectedRevision 不能为负"})
	var action: Variant = command.get("action")
	if not action is Dictionary:
		violations.append({"path": "action", "rule": "action", "detail": "action 必须是字典"})
	else:
		var kind: Variant = action.get(ACTION_TYPE_KEY)
		if not kind is String or kind.is_empty():
			violations.append({"path": "action.type", "rule": "actionType",
				"detail": "action.type 必须是非空字符串"})
	return _report(violations)


## 只有一个问题要报时用它：把 violation 换成会话层错误码（找不到映射返回空串）。
static func error_code(rule: String) -> String:
	return str(ERROR_CODES.get(rule, ""))


## 命令是否落在可接受的修订上：期望修订必须等于当前修订（相等才算"没被别人抢先"）。
static func revision_ok(expected: Variant, current: int) -> bool:
	if not (expected is int or expected is float):
		return false
	return int(expected) == current and current >= 0


## 修订是否还有下一位可加（会话层的上限是 2^53-1）。
static func revision_exhausted(current: int, limit: int) -> bool:
	return current >= limit


## 回执形状：{side, id, action, revision}。action 随命令原样留档，便于回放。
static func receipt_for(side: String, id: String, action: Dictionary, revision: int) -> Dictionary:
	return {"side": side, "id": id, "action": action.duplicate(true), "revision": revision}


static func validate_receipt(receipt: Variant) -> Dictionary:
	var violations: Array = []
	if not receipt is Dictionary:
		return _report([{"path": "receipt", "rule": "action", "detail": "回执必须是字典"}])
	for key: String in RECEIPT_KEYS:
		if not receipt.has(key):
			violations.append({"path": "receipt." + key, "rule": "action",
				"detail": "回执缺少 %s" % key})
	if receipt.has("side") and not receipt["side"] is String:
		violations.append({"path": "receipt.side", "rule": "action", "detail": "side 必须是字符串"})
	if receipt.has("id") and not receipt["id"] is String:
		violations.append({"path": "receipt.id", "rule": "id", "detail": "id 必须是字符串"})
	if receipt.has("action") and not receipt["action"] is Dictionary:
		violations.append({"path": "receipt.action", "rule": "action", "detail": "action 必须是字典"})
	if receipt.has("revision") and not (receipt["revision"] is int or receipt["revision"] is float):
		violations.append({"path": "receipt.revision", "rule": "expectedRevision",
			"detail": "revision 必须是整数"})
	return _report(violations)


## 同一席位同一 id 的回执：重放时用它换"已确认"。
static func acknowledged(receipts: Array, side: String, id: String) -> Variant:
	for receipt: Variant in receipts:
		if not receipt is Dictionary:
			continue
		if str(receipt.get("side", "")) == side and str(receipt.get("id", "")) == id:
			return receipt
	return null


## 回执的修订号：非回执或没有修订返回 -1。
static func revision_of(receipt: Variant) -> int:
	if not receipt is Dictionary:
		return -1
	var value: Variant = receipt.get("revision")
	if not (value is int or value is float):
		return -1
	return int(value)


static func _report(violations: Array) -> Dictionary:
	return {"ok": violations.is_empty(), "violations": violations}
