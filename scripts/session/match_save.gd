extends RefCounted

## 斯摩棱斯克单槽本地存档：信封字段、原子写入、损坏/版本校验与数字归一。
## 数据格式、校验与写盘归会话层；共享 UI 只读取摘要，不直接接触文件。

const Result := preload("res://scripts/core/result.gd")

const FORMAT := "ocs-match-save"
const VERSION := 1
const WORK_ID := "smolensk"
const MAX_SAFE_INTEGER := 9007199254740991
const FORMS := ["advancing", "awaiting", "terminated"]


static func build_envelope(meta: Dictionary, record: Dictionary, saved_at := 0) -> Dictionary:
	var stamp := saved_at if saved_at > 0 else int(Time.get_unix_time_from_system())
	var float_paths: Array = []
	if record.get("state") is Dictionary:
		_collect_float_paths(record.state, [], float_paths)
	return {
		"format": FORMAT,
		"version": VERSION,
		"workId": WORK_ID,
		"scenarioId": str(meta.get("scenarioId", "")),
		"dataFingerprint": str(meta.get("dataFingerprint", "")),
		"savedAt": stamp,
		"meta": meta.duplicate(true),
		"record": record.duplicate(true),
		"stateFloatPaths": float_paths,
	}


## 原子写入：先写同目录临时文件再改名；失败删除临时文件且不触碰旧档。
static func write_slot(path: String, envelope: Dictionary) -> Dictionary:
	var dir := path.get_base_dir()
	if dir != "":
		var made := DirAccess.make_dir_recursive_absolute(dir)
		if made != OK and made != ERR_ALREADY_EXISTS:
			return Result.failure("save_io", "无法创建存档目录：%s" % dir)
	var pending := "%s/.match-save-%d-%d.tmp" % [dir, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return Result.failure("save_io", "无法写入存档临时文件：%s" % pending)
	file.store_string(JSON.stringify(envelope, "", false))
	file.flush()
	file.close()
	var renamed := DirAccess.rename_absolute(pending, path)
	if renamed != OK:
		DirAccess.remove_absolute(pending)
		return Result.failure("save_io", "无法落盘存档：%s" % path)
	return Result.success({"path": path, "savedAt": int(envelope.get("savedAt", 0))})


## 缺档读作 null；空文件、非 JSON、非对象均按损坏如实报错。
static func read_slot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return Result.success(null)
	var text := FileAccess.get_file_as_string(path)
	if text.strip_edges() == "":
		return Result.failure("save_parse", "存档文件为空或不是合法 JSON")
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Dictionary:
		return Result.failure("save_parse", "存档文件不是合法 JSON")
	var normalized: Dictionary = normalize_numbers(parser.data)
	_apply_state_floats(normalized)
	return Result.success(normalized)


## 信封校验：格式标识、版本、作品/剧本标识、指纹、时间、元数据与记录轨结构。
## 不通过时返回 {ok:false,errorCode,errorMessage,layer?,expected?,actual?}，绝不修改任何状态。
static func validate_envelope(document: Variant) -> Dictionary:
	if not document is Dictionary:
		return Result.failure("save_corrupt", "存档内容不是对象")
	var doc: Dictionary = document
	if str(doc.get("format", "")) != FORMAT:
		return Result.failure("save_corrupt", "存档格式标识无法识别")
	var raw_version: Variant = doc.get("version")
	if not _is_counter(raw_version):
		return Result.failure("save_corrupt", "存档版本号无法识别")
	var version := int(raw_version)
	if version != VERSION:
		var mismatch := Result.failure("save_version",
			"存档格式版本不符（期望 %d，实际 %d）" % [VERSION, version])
		mismatch["layer"] = "存档格式"
		mismatch["expected"] = VERSION
		mismatch["actual"] = version
		return mismatch
	if str(doc.get("workId", "")) != WORK_ID:
		return Result.failure("save_corrupt", "存档不属于本作")
	if str(doc.get("scenarioId", "")).strip_edges() == "":
		return Result.failure("save_corrupt", "存档缺少剧本标识")
	if str(doc.get("dataFingerprint", "")).strip_edges() == "":
		return Result.failure("save_corrupt", "存档缺少数据指纹")
	var saved_at: Variant = doc.get("savedAt")
	if not _is_counter(saved_at) or int(saved_at) <= 0:
		return Result.failure("save_corrupt", "存档写入时间无效")
	var meta: Variant = doc.get("meta")
	var record: Variant = doc.get("record")
	if not meta is Dictionary or not record is Dictionary:
		return Result.failure("save_corrupt", "存档缺少元数据或对局记录")
	if not _valid_meta(meta as Dictionary):
		return Result.failure("save_corrupt", "存档元数据不完整")
	var revision: Variant = (record as Dictionary).get("revision")
	var receipts: Variant = (record as Dictionary).get("receipts")
	if not _is_counter(revision) or int(revision) < 0 or not receipts is Array \
			or (receipts as Array).size() != int(revision):
		return Result.failure("save_corrupt", "存档的对局记录不完整")
	for index: int in range((receipts as Array).size()):
		var receipt: Variant = (receipts as Array)[index]
		if not receipt is Dictionary or int((receipt as Dictionary).get("revision", -1)) != index + 1:
			return Result.failure("save_corrupt", "存档的回执修订错序")
	var state: Variant = (record as Dictionary).get("state")
	if not state is Dictionary:
		return Result.failure("save_corrupt", "存档缺少盘面状态")
	if str((meta as Dictionary).get("scenarioId", "")) != str(doc.get("scenarioId", "")):
		return Result.failure("save_corrupt", "存档内外剧本不一致")
	return Result.success({"document": doc, "meta": meta as Dictionary, "record": record as Dictionary,
		"version": version, "savedAt": int(saved_at)})


static func _valid_meta(meta: Dictionary) -> bool:
	if not _is_counter(meta.get("seed")) or not _is_counter(meta.get("turn")):
		return false
	if int(meta.get("turn", 0)) < 1:
		return false
	for field: String in ["scenarioId", "scenarioName", "phase", "date", "form", "phasing"]:
		if not meta.get(field) is String or str(meta.get(field)).strip_edges() == "":
			return false
	if not str(meta.get("phasing", "")) in ["axis", "soviet"]:
		return false
	if not str(meta.get("form", "")) in FORMS:
		return false
	if not _is_counter(meta.get("drawCount")) or not _is_counter(meta.get("logEntries")):
		return false
	if not meta.get("options") is Dictionary:
		return false
	if not meta.get("outcome", "") is String:
		return false
	return true


## JSON 读回一律是 float，统一归一成 int（骰序、修订与牌数必须与内存记录同型）。
static func normalize_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		for key: Variant in value:
			value[key] = normalize_numbers(value[key])
	elif value is Array:
		for index: int in range((value as Array).size()):
			value[index] = normalize_numbers(value[index])
	elif value is float and is_finite(value) and absf(value) <= MAX_SAFE_INTEGER \
			and value == floorf(value):
		return int(value)
	return value


static func _is_counter(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 \
		and value == floor(value)

static func _collect_float_paths(value: Variant, path: Array, out: Array) -> void:
	if value is float:
		out.append(path.duplicate())
	elif value is Dictionary:
		for key: Variant in value:
			_collect_float_paths(value[key], path + [key], out)
	elif value is Array:
		for index: int in range((value as Array).size()):
			_collect_float_paths(value[index], path + [index], out)


## JSON 不区分整数与浮点；按保存时记录的浮点路径把整数值还原回 float，保证续档后同型可比。
static func _apply_state_floats(document: Dictionary) -> void:
	var paths: Variant = document.get("stateFloatPaths", null)
	if not paths is Array:
		return
	var record: Variant = document.get("record", null)
	if not record is Dictionary or not (record as Dictionary).get("state") is Dictionary:
		return
	var state: Dictionary = (record as Dictionary).state
	for raw_path: Variant in (paths as Array):
		if not raw_path is Array or (raw_path as Array).is_empty():
			continue
		var current: Variant = state
		var ok := true
		for index: int in range((raw_path as Array).size() - 1):
			var segment: Variant = (raw_path as Array)[index]
			if current is Dictionary and (segment is String) and (current as Dictionary).has(segment):
				current = (current as Dictionary)[segment]
			elif current is Array and (segment is int or segment is float):
				var at := int(segment)
				if at >= 0 and at < (current as Array).size():
					current = (current as Array)[at]
				else:
					ok = false
					break
			else:
				ok = false
				break
		if not ok or current == null:
			continue
		var last: Variant = (raw_path as Array)[(raw_path as Array).size() - 1]
		if current is Dictionary and (last is String) and (current as Dictionary).has(last):
			var value: Variant = (current as Dictionary)[last]
			if value is int or value is float:
				(current as Dictionary)[last] = float(value)
		elif current is Array and (last is int or last is float):
			var at := int(last)
			if at >= 0 and at < (current as Array).size():
				var value: Variant = (current as Array)[at]
				if value is int or value is float:
					(current as Array)[at] = float(value)

