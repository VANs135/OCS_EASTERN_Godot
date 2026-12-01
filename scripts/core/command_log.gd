extends RefCounted

## Counterpart of packages/match-core/src/command-log.ts.
## The session owns authenticated seat resolution and persistence.
## Records contain JSON-compatible data and published receipts are read-only to callers.
## 信封形状（id / expectedRevision / action.type）与回执形状由 `contracts/command.gd` 钉住，这里只做顺序与落库。

const Result := preload("res://scripts/core/result.gd")
const Command := preload("res://scripts/rules/series/contracts/command.gd")
const MAX_REVISION := 9007199254740991


static func create_record(state: Dictionary) -> Dictionary:
	return {"state": state.duplicate(true), "revision": 0, "receipts": []}


static func accept_command(record: Dictionary, seat: String, command: Dictionary, apply: Callable) -> Dictionary:
	var id := Command.command_id(command)
	if id.is_empty():
		return Result.failure("invalid_command_id", "命令 ID 无效")
	var seen: Variant = Command.acknowledged(record.receipts, seat, id)
	if seen != null:
		return _accepted(record, Command.revision_of(seen), true)
	if not Command.revision_ok(Command.expected_revision_of(command), record.revision):
		return Result.failure("stale_revision", "局面已更新，请重新选择")
	if Command.revision_exhausted(record.revision, MAX_REVISION):
		return Result.failure("revision_exhausted", "对局修订超出有效范围")
	var action: Dictionary = Command.action_of(command)
	if action.is_empty():
		return Result.failure("invalid_command_action", "无法识别此操作")
	var state: Dictionary = record.state.duplicate(true)
	var outcome: Dictionary = apply.call(state, seat, action)
	if not outcome.ok:
		return outcome
	var revision: int = record.revision + 1
	var receipts: Array = record.receipts.duplicate()
	receipts.append(Command.receipt_for(seat, id, action, revision))
	return _accepted({"state": outcome.value, "revision": revision, "receipts": receipts}, revision, false)


static func _accepted(record: Dictionary, revision: int, duplicate: bool) -> Dictionary:
	return Result.success({"record": record, "acknowledgedRevision": revision, "duplicate": duplicate})
