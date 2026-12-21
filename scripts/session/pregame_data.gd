extends RefCounted

## 开局前作品数据的通用读取层。
## 结构由各作自己的 pregame JSON 提供，本服务只校验形状、归一字段，不写作品名或规则语义。

const JsonFile := preload("res://scripts/data/json_file.gd")


static func for_work(work: Dictionary) -> Dictionary:
	var path := str(work.get("pregameData", ""))
	if path.is_empty():
		return {"options": {"title": "", "code": "", "items": []}, "scenarios": {}}
	if not path.begins_with("res://") or not FileAccess.file_exists(path):
		return {"options": {"title": "", "code": "", "items": []}, "scenarios": {},
			"error": "开局前数据不存在：%s" % path}
	var loaded := JsonFile.read(path)
	if not loaded.ok:
		return {"options": {"title": "", "code": "", "items": []}, "scenarios": {},
			"error": str(loaded.get("errorMessage", "开局前数据读取失败"))}
	var document: Variant = loaded.value.document
	if not document is Dictionary:
		return {"options": {"title": "", "code": "", "items": []}, "scenarios": {},
			"error": "开局前数据须为对象：%s" % path}
	var raw_options: Variant = (document as Dictionary).get("options", {})
	var option_items: Array = []
	if raw_options is Dictionary:
		for item: Variant in (raw_options as Dictionary).get("items", []):
			if not item is Dictionary:
				continue
			var id := str((item as Dictionary).get("id", ""))
			var label := str((item as Dictionary).get("label", ""))
			if id.is_empty() or label.is_empty():
				continue
			option_items.append({"id": id, "label": label})
	var scenarios: Dictionary = {}
	var raw_scenarios: Variant = (document as Dictionary).get("scenarios", {})
	if raw_scenarios is Dictionary:
		for scenario_id: Variant in raw_scenarios:
			if raw_scenarios[scenario_id] is Dictionary:
				scenarios[str(scenario_id)] = (raw_scenarios[scenario_id] as Dictionary).duplicate(true)
	var title := str((raw_options as Dictionary).get("title", "")) if raw_options is Dictionary else ""
	var code := str((raw_options as Dictionary).get("code", "")) if raw_options is Dictionary else ""
	return {"options": {"title": title, "code": code, "items": option_items}, "scenarios": scenarios}


static func scenario_meta(pregame: Dictionary, scenario_id: String) -> Dictionary:
	var scenarios: Variant = pregame.get("scenarios", {})
	if scenarios is Dictionary:
		var meta: Variant = (scenarios as Dictionary).get(scenario_id, {})
		if meta is Dictionary:
			return meta
	return {}


static func option_items(pregame: Dictionary) -> Array:
	return ((pregame.get("options", {}) as Dictionary).get("items", []) as Array).duplicate(true)


static func option_title(pregame: Dictionary) -> String:
	return str((pregame.get("options", {}) as Dictionary).get("title", ""))


static func option_code(pregame: Dictionary) -> String:
	return str((pregame.get("options", {}) as Dictionary).get("code", ""))