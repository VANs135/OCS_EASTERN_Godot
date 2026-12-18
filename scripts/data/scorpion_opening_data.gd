extends RefCounted

const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const TRANSPORT_LIBRARY := "res://works/third-winter/data/transport.json"
const RVGK_UNITS_LIBRARY := "res://works/third-winter/data/rvgk-units.json"
const SPECIAL_RULES := "res://works/third-winter/data/special-rules.json"
const SPECIAL_RULES_SCHEMA := "ttw-special-rules-v1"
const AIR_ARMY_HQ_LIBRARY := "res://works/third-winter/data/air-army-hq.json"
const AIR_STRIPS_LIBRARY := "res://works/third-winter/data/air-strips.json"
const ALERT_UNITS_LIBRARY := "res://works/third-winter/data/alert-units.json"
const BREAKDOWNS_LIBRARY := "res://works/third-winter/data/breakdowns.json"
const BREAKDOWNS_SCHEMA := "ttw-breakdowns-v1"
const AIR_ARMY_HQ_KIND := "air-army-hq"
const AIR_ARMY_MARKER_SUFFIX := "Air Army HQ Marker"
const AIR_ARMY_NAME_PATTERN := "(\\d+)(?:st|nd|rd|th)?\\s+Air\\s+Army"


static func read(path: String) -> Dictionary:
	return read_for(path, "08-korsun-pocket")


## 同一个校验器服务所有剧本：调用方给出剧本号，字段契约保持一致。
static func read_for(path: String, scenario_id: String) -> Dictionary:
	var result := JsonFile.read(path)
	if not result.ok:
		return result
	var document: Variant = result.value.document
	if not document is Dictionary or document.get("version") != 1 or document.get("workId") != "third-winter" \
			or document.get("scenarioId") != scenario_id or not document.get("rulesVersion") is String:
		return Result.failure("opening_data_version", "%s 初设数据的剧本或版本不符" % scenario_id)
	var fingerprint: Variant = document.get("fingerprint")
	var hex_ids: Variant = document.get("hexIds")
	var opening: Variant = document.get("opening")
	if not fingerprint is String or fingerprint.length() != 64 or not fingerprint.is_valid_hex_number(false) \
			or not hex_ids is Array or hex_ids.is_empty() or not opening is Dictionary:
		return Result.failure("opening_data_shape", "%s 初设数据缺少有效指纹、格网或初设" % scenario_id)
	var hexes: Dictionary = {}
	for hex: Variant in hex_ids:
		if not hex is String or hex.is_empty() or hexes.has(hex):
			return Result.failure("opening_data_hex", "%s 初设格网含有空值或重复格号" % scenario_id)
		hexes[hex] = true
	for key: String in ["units", "dumps"]:
		if not opening.get(key) is Dictionary:
			return Result.failure("opening_data_shape", "%s 初设缺少 %s" % [scenario_id, key])
	# lossChoices 只有战役家族（走 Campaign）用；09 的初设器不带这一步，缺省即空表。
	if not opening.get("pieces") is Array:
		return Result.failure("opening_data_shape", "%s 初设缺少 pieces" % scenario_id)
	if opening.has("lossChoices") and not opening.get("lossChoices") is Array:
		return Result.failure("opening_data_shape", "%s 初设的 lossChoices 不是数组" % scenario_id)
	# 池子两种叫法：08 用 pool，01–07/09 用 alertPool（抽的是警戒营）。至少有一个，且是数组。
	if not opening.has("pool") and not opening.has("alertPool"):
		return Result.failure("opening_data_shape", "%s 初设缺少 pool/alertPool" % scenario_id)
	for key: String in ["pool", "alertPool"]:
		if opening.has(key) and not opening.get(key) is Array:
			return Result.failure("opening_data_shape", "%s 初设的 %s 不是数组" % [scenario_id, key])
	for unit: Variant in opening.units.values():
		if not unit is Dictionary:
			return Result.failure("opening_data_unit_hex", "%s 初设地面算子引用了无效格号" % scenario_id)
		# TTW 3.5：开局就在 RVGK 盒里的单位不在盘面上，没有格号是正确的（02/03 的盒内容）。
		if str(unit.get("rvgkBox", "")) != "":
			continue
		if not hexes.has(unit.get("hex")):
			return Result.failure("opening_data_unit_hex", "%s 初设地面算子引用了无效格号" % scenario_id)
	if document.has("deployment") and not _valid_deployment(document.deployment, opening, hexes):
		return Result.failure("opening_deployment_shape", "%s 部署数据的空军基地、Alert 档案或控制点引用无效" % scenario_id)
	var rvgk_units := _assemble_rvgk_units(document)
	if not rvgk_units.ok:
		return rvgk_units
	var alert_units := _assemble_alert_units(document)
	if not alert_units.ok:
		return alert_units
	var breakdowns := _assemble_breakdowns(document)
	if not breakdowns.ok:
		return breakdowns
	var transport := _assemble_transport(document, hexes)
	if not transport.ok:
		return transport
	var markers := _assemble_map_markers(document, hexes)
	if not markers.ok:
		return markers
	var special := attach_special_rules(document)
	if not special.ok:
		return special
	var strips := _assemble_airstrips(document)
	if not strips.ok:
		return strips
	return Result.success(document)


## TTW 2.2h：Air Strip 1–6 标记为全作共用军械库，01–07/09 的战役包原包只带
## 自己用到的标记名；统一由共享库补上 view.airstrips（08 包已有且相同）。
static func _assemble_airstrips(document: Dictionary) -> Dictionary:
	if not document.get("campaign") is Dictionary:
		return Result.success(true)
	var view_value: Variant = document.get("view")
	if not view_value is Dictionary:
		return Result.failure("opening_airstrips", "战役包缺少 view 容器")
	var view: Dictionary = view_value
	if view.get("airstrips") is Array and not (view.get("airstrips") as Array).is_empty():
		return Result.success(true)
	var loaded := JsonFile.read(AIR_STRIPS_LIBRARY)
	if not loaded.ok:
		return loaded
	var library: Variant = loaded.value.document
	var strips: Variant = (library as Dictionary).get("airstrips") if library is Dictionary else null
	if not strips is Array or (strips as Array).is_empty():
		return Result.failure("opening_airstrips", "简易跑道共享库格式无效")
	view["airstrips"] = (strips as Array).duplicate(true)
	return Result.success(true)


## 专规集公共盘面事实：罗马尼亚国境线不再由 01 剧本私存，统一从 data/special-rules.json 注入。
## 只注入带 campaign 容器的战役包；08/09 的战术/独立包不创建 campaign 键，避免改变其入口语义。
## 公开给 LocalSession 等直接解析 JSON 的入口复用，保证生产会话与数据校验器看到同一份边界。
static func attach_special_rules(document: Dictionary) -> Dictionary:
	var campaign_value: Variant = document.get("campaign")
	if not campaign_value is Dictionary:
		return Result.success(true)
	var loaded := JsonFile.read(SPECIAL_RULES)
	if not loaded.ok:
		return loaded
	var rules: Variant = loaded.value.document
	if not rules is Dictionary or rules.get("schema") != SPECIAL_RULES_SCHEMA:
		return Result.failure("opening_special_rules", "专规集公共数据版本不符")
	var border_value: Variant = rules.get("borders")
	if border_value == null:
		return Result.success(true)
	if not border_value is Dictionary:
		return Result.failure("opening_special_rules", "专规集 borders 须为对象")
	var campaign: Dictionary = campaign_value
	var existing_value: Variant = campaign.get("borders")
	var merged: Dictionary = existing_value.duplicate(true) if existing_value is Dictionary else {}
	var border_table: Dictionary = border_value
	for name: Variant in border_table:
		if not name is String or str(name).is_empty():
			return Result.failure("opening_special_rules", "专规集边界条目无效")
		var entry_value: Variant = border_table[name]
		if not entry_value is Dictionary:
			return Result.failure("opening_special_rules", "专规集边界条目无效")
		var entry: Dictionary = entry_value
		if not _valid_border(entry):
			return Result.failure("opening_special_rules", "专规集边界 %s 结构无效" % str(name))
		# 专规集是权威来源；同名的剧本私存边界被覆盖，避免两处漂移。
		merged[str(name)] = entry.duplicate(true)
	campaign["borders"] = merged
	return Result.success(true)


static func _valid_border(entry: Dictionary) -> bool:
	for key: String in ["edge", "line", "inside"]:
		if not entry.get(key) is Array or (entry[key] as Array).is_empty():
			return false
	for key: String in ["edges", "insideHexes", "seaBlock"]:
		if entry.has(key) and not entry[key] is Array:
			return false
	for key: String in ["edge", "edges", "line", "inside", "insideHexes", "seaBlock"]:
		if not entry.has(key):
			continue
		for item: Variant in entry[key]:
			if not item is String or item.is_empty():
				return false
	if entry.has("edgeOwner"):
		var owner_value: Variant = entry.get("edgeOwner")
		if not owner_value is String:
			return false
	return true


## TTW 3.5：RVGK 盒内算子的目录定义单独放共享库（剧本 01/05/06 的包里只存盒内单位），
## 读取时并进各剧本 catalog，与 transport.json 同一套做法，避免九包重复维护同一批定义。
static func _assemble_rvgk_units(document: Dictionary) -> Dictionary:
	var catalog: Variant = document.get("view", {}).get("catalog")
	if not catalog is Dictionary or not catalog.get("definitions") is Dictionary:
		return Result.success(true)
	var loaded := JsonFile.read(RVGK_UNITS_LIBRARY)
	if not loaded.ok:
		return loaded
	var library: Dictionary = loaded.value.document
	var definitions: Variant = library.get("definitions")
	if not definitions is Dictionary:
		return Result.failure("opening_rvgk_units", "RVGK 盒内算子目录格式无效")
	catalog.definitions.merge(definitions)
	return Result.success(true)


## TTW 2.4b：三枚警戒营（VASSAL sourceId 4011–4013）全作共用，02–07 的包里只带了自己抽得到的那几条。
## 读取时按缺失补齐，package 已带的条目以包内为准（08 自带旧版精简条目，不被覆盖）。
static func _assemble_alert_units(document: Dictionary) -> Dictionary:
	var catalog: Variant = document.get("view", {}).get("catalog")
	if not catalog is Dictionary or not catalog.get("definitions") is Dictionary:
		return Result.success(true)
	var loaded := JsonFile.read(ALERT_UNITS_LIBRARY)
	if not loaded.ok:
		return loaded
	var library: Dictionary = loaded.value.document
	var definitions: Variant = library.get("definitions")
	if not definitions is Dictionary:
		return Result.failure("opening_alert_units", "警戒营目录共享库格式无效")
	catalog.definitions.merge(definitions)
	return Result.success(true)


## TTW 1.6e / OCS 20.0 — 拆分单位共享库：13 个拆分单位定义、正反两面前值、拆分卡印量（breakdownRows）
## 与各师拆分池（breakdownParents）由共享库注入 01–07/09 包；08 的包自带剧本拆分数据，不覆盖。
static func _assemble_breakdowns(document: Dictionary) -> Dictionary:
	var view_value: Variant = document.get("view")
	if not view_value is Dictionary:
		return Result.success(true)
	var view: Dictionary = view_value
	var catalog_value: Variant = view.get("catalog")
	if not catalog_value is Dictionary or not (catalog_value as Dictionary).get("definitions") is Dictionary:
		return Result.success(true)
	if view.get("breakdownRows") is Array and not (view.get("breakdownRows") as Array).is_empty():
		return Result.success(true)
	var loaded := JsonFile.read(BREAKDOWNS_LIBRARY)
	if not loaded.ok:
		return loaded
	var library_value: Variant = loaded.value.document
	if not library_value is Dictionary or str((library_value as Dictionary).get("schema", "")) != BREAKDOWNS_SCHEMA:
		return Result.failure("opening_breakdowns", "拆分单位共享库格式无效")
	var library: Dictionary = library_value
	var definitions: Variant = library.get("definitions")
	var counters: Variant = library.get("counters")
	var faces: Variant = library.get("faces")
	var rows: Variant = library.get("rows")
	if not definitions is Dictionary or not counters is Dictionary or not faces is Dictionary or not rows is Array:
		return Result.failure("opening_breakdowns", "拆分单位共享库缺少定义、面值或库存")
	var catalog: Dictionary = catalog_value
	# 包内已有的拆分单位定义保留原样（01 的 4009 等），缺的从共享库补齐。
	(catalog.get("definitions") as Dictionary).merge(definitions as Dictionary, false)
	var catalog_counters: Dictionary = catalog.get("counters", {}) if catalog.get("counters") is Dictionary else {}
	catalog_counters.merge((counters as Dictionary).duplicate(true))
	catalog["counters"] = catalog_counters
	var catalog_faces: Dictionary = catalog.get("faces", {}) if catalog.get("faces") is Dictionary else {}
	catalog_faces.merge((faces as Dictionary).duplicate(true))
	catalog["faces"] = catalog_faces
	view["breakdownRows"] = (rows as Array).duplicate(true)
	var parent_pool: Dictionary = {}
	var parents: Variant = library.get("parents")
	if parents is Dictionary:
		var known: Dictionary = catalog.get("definitions", {})
		for definition: Variant in (parents as Dictionary):
			if known.has(definition):
				parent_pool[definition] = (parents as Dictionary)[definition]
	view["breakdownParents"] = parent_pool
	# 拆分卡印面盒位（辅助卡标定）：按卡分 side，供视图摆剩余拆分单位与余量徽标。
	view["breakdownCards"] = (library.get("cardBoxes", {}) as Dictionary).duplicate(true) if library.get("cardBoxes") is Dictionary else {}
	return Result.success(true)


## 实盘入口（原生桥直接读包 JSON）不经过 read_for 的校验装订，但共享库必须并进同一份文档：
## RVGK 盒内算子定义、警戒营定义、运输印值与初设、空军集团军标记、专规边界、简易跑道。
## 与 read_for 共用同一批 _assemble_* 实现，题库与实盘看到同一份数据；可重复调用（幂等）。
static func attach_shared_libraries(document: Dictionary) -> Dictionary:
	if not document.get("view") is Dictionary or not document.get("opening") is Dictionary:
		return Result.success(true)
	var hexes: Dictionary = {}
	for hex: Variant in document.get("hexIds", []):
		if hex is String:
			hexes[hex] = true
	var rvgk_units := _assemble_rvgk_units(document)
	if not rvgk_units.ok:
		return rvgk_units
	var alert_units := _assemble_alert_units(document)
	if not alert_units.ok:
		return alert_units
	var breakdowns := _assemble_breakdowns(document)
	if not breakdowns.ok:
		return breakdowns
	var transport := _assemble_transport(document, hexes, true)
	if not transport.ok:
		return transport
	var markers := _assemble_map_markers(document, hexes)
	if not markers.ok:
		return markers
	var special := attach_special_rules(document)
	if not special.ok:
		return special
	return _assemble_airstrips(document)


## 运输印值共用，初设点数由各剧本核对稿给出。旧存档读回自己的已落子状态。
## `allow_existing` 给运行时装订用：已装订过的文档（read_for 产物）跳过已落的运输初设，不报错。
static func _assemble_transport(document: Dictionary, hexes: Dictionary, allow_existing: bool = false) -> Dictionary:
	var catalog: Variant = document.get("view", {}).get("catalog")
	if not catalog is Dictionary or not catalog.get("definitions") is Dictionary:
		return Result.success(true)
	var loaded := JsonFile.read(TRANSPORT_LIBRARY)
	if not loaded.ok:
		return loaded
	var library: Dictionary = loaded.value.document
	catalog.definitions.merge(library.definitions)
	var ste: Array = library.specialExtenders.get(document.scenarioId, [])
	if not ste.is_empty():
		if not ste.all(func(hex: String) -> bool: return hexes.has(hex)):
			return Result.failure("opening_transport", "特殊卡车延补队初设格无效：%s" % document.scenarioId)
		document.opening["steHexes"] = ste.duplicate()
	var issued: Array = library.initialPlacements.get(document.scenarioId, {}).get("units", [])
	var units: Dictionary = document.opening.units
	for index in issued.size():
		var row: Dictionary = issued[index]
		var definition: Dictionary = catalog.definitions.get(row.definition, {})
		var id := "transport:setup:%d" % (index + 1)
		if definition.get("kind") != "transport" or not hexes.has(row.hex):
			return Result.failure("opening_transport", "运输初设的印值、格号或编号无效：%s %s" % [document.scenarioId, row.hex])
		if units.has(id):
			if allow_existing:
				continue
			return Result.failure("opening_transport", "运输初设的印值、格号或编号无效：%s %s" % [document.scenarioId, row.hex])
		units[id] = {"side": definition.side, "definition": row.definition, "hex": row.hex,
			"kind": "transport", "combat": false, "attackCapable": false, "mode": "move",
			"allowance": definition.moveProfile.allowance,
			"mobility": UnitModel.normalize_mobility(definition.moveProfile.mobility),
			"printedRe": 0, "currentRe": 0, "printedSteps": 0, "stepsLost": 0,
			"actionRating": 0, "strength": 0, "combatClass": "other", "antiTank": 0,
			"abilities": definition.abilities, "transportCargoTokens": 0}
	_normalize_transport_units(units, catalog.definitions)
	return Result.success(true)


## TTW 3.2b/3.2c：Air Army HQ Marker 印的是标记不是算子（无步数、无战斗力），
## 但 3.2b 允许它在移动阶段拾取放置、3.2c 拿它的格算 15 格任务距离，所以按
## `air-army-hq` 形态落进 units。印值与方面军配对放共享库（4 枚：1/2/3/4 乌克兰方面军
## 对应第 2/5/17/8 空军集团军），各剧本只按 opening.mapMarkers 给格号；01 的包里本来
## 就带这三枚，按 definition 去重不重复落。
static func _assemble_map_markers(document: Dictionary, hexes: Dictionary) -> Dictionary:
	var catalog: Variant = document.get("view", {}).get("catalog")
	if not catalog is Dictionary or not (catalog as Dictionary).get("definitions") is Dictionary:
		return Result.success(true)
	var definitions: Dictionary = catalog.definitions
	var opening: Dictionary = document.opening
	var markers: Variant = opening.get("mapMarkers")
	if not markers is Array:
		return Result.success(true)
	var loaded := JsonFile.read(AIR_ARMY_HQ_LIBRARY)
	if not loaded.ok:
		return loaded
	var library: Variant = loaded.value.document.get("definitions")
	if not library is Dictionary:
		return Result.failure("opening_map_marker", "空军集团军标记库格式无效")
	definitions.merge(library)
	var units: Dictionary = opening.units
	var placed := {}
	for raw_id: Variant in units:
		placed[str((units[raw_id] as Dictionary).get("definition", ""))] = true
	var regex := RegEx.new()
	regex.compile(AIR_ARMY_NAME_PATTERN)
	for entry: Variant in markers:
		if not entry is Dictionary:
			continue
		var row: Dictionary = entry
		var ref := str(row.get("ref", ""))
		if not ref.contains(AIR_ARMY_MARKER_SUFFIX):
			continue
		var found := regex.search(ref)
		if found == null:
			return Result.failure("opening_map_marker", "空军集团军标记读不出编号：%s" % ref)
		var army := int(found.get_string(1))
		var hex := str(row.get("hex", ""))
		var side := str(row.get("side", "soviet"))
		if army <= 0 or not hexes.has(hex) or side != "soviet":
			return Result.failure("opening_map_marker", "空军集团军标记的编号或格号无效：%s %s" % [document.scenarioId, ref])
		var definition_id := _air_army_definition(library, army)
		if definition_id == "":
			return Result.failure("opening_map_marker", "标记库缺第 %d 空军集团军：%s" % [army, document.scenarioId])
		if placed.has(definition_id):
			continue
		placed[definition_id] = true
		units["air-army-hq:setup:%s" % definition_id.get_slice(":", 2)] = {
			"side": side, "kind": AIR_ARMY_HQ_KIND, "definition": definition_id, "hex": hex,
			"combat": false, "attackCapable": false, "mobility": "leg", "allowance": 0,
			"printedRe": 0, "currentRe": 0, "printedSteps": 1, "stepsLost": 0,
			"actionRating": 0, "strength": 0, "combatClass": "other", "antiTank": 0,
			"fueled": false}
	return Result.success(true)


## 按印名里的 “Nth Air Army” 找定义（库内四枚各对应一个空军集团军）。
static func _air_army_definition(library: Dictionary, army: int) -> String:
	var regex := RegEx.new()
	regex.compile(AIR_ARMY_NAME_PATTERN)
	for key: Variant in library:
		var entry: Variant = library[key]
		if not entry is Dictionary:
			continue
		var found := regex.search(str((entry as Dictionary).get("name", "")))
		if found != null and int(found.get_string(1)) == army:
			return str(key)
	return ""


## 包里自带的运输点（01 的 `01-fixed-transport:*` / `01-optional:setup:transport:*`）只写了
## 印值与格号，缺移动模式、移动力与机动方式。OCS 5.5c/5.6b：运输点没有战斗面、不能进战斗模式，
## 6.x 的移动力与机动方式按印值补，缺项才补，不覆盖存档里已经落好的状态。
static func _normalize_transport_units(units: Dictionary, definitions: Dictionary) -> void:
	for raw_id: Variant in units:
		var unit: Variant = units[raw_id]
		if not unit is Dictionary or str((unit as Dictionary).get("kind", "")) != "transport":
			continue
		var counter: Dictionary = unit
		var definition: Variant = definitions.get(str(counter.get("definition", "")))
		if not definition is Dictionary or str((definition as Dictionary).get("kind", "")) != "transport":
			continue
		var profile: Variant = (definition as Dictionary).get("moveProfile")
		var move_profile: Dictionary = profile if profile is Dictionary else {}
		counter["combat"] = false
		counter["attackCapable"] = false
		if str(counter.get("mode", "")) == "":
			counter["mode"] = "move"
		if int(counter.get("allowance", 0)) <= 0:
			counter["allowance"] = int(move_profile.get("allowance", 0))
		if str(counter.get("mobility", "")) == "":
			counter["mobility"] = UnitModel.normalize_mobility(str(move_profile.get("mobility", "leg")))
		if not counter.has("transportCargoTokens"):
			counter["transportCargoTokens"] = 0


static func _valid_deployment(data: Variant, opening: Dictionary, hexes: Dictionary) -> bool:
	# 三作通用：只有 airBases 必填。控制点、方面军线、警戒营档案不是每本剧本都有，
	# 09 的部署块里连键都没有——缺项按空表处理，不按"数据坏了"处理。
	if not data is Dictionary or not data.get("airBases") is Array:
		return false
	var profiles: Dictionary = {}
	for source: Variant in [data.get("alertProfiles", {}), opening.get("alertProfiles", {})]:
		if source is Dictionary:
			profiles.merge((source as Dictionary).duplicate(true), true)
	var sites: Array = data.get("controlSites", []) if data.get("controlSites") is Array else []
	var front: Dictionary = data.get("frontControl", {}) if data.get("frontControl") is Dictionary else {}
	var bases: Dictionary = {}
	for base: Variant in data.airBases:
		if not base is Dictionary or not hexes.has(base.get("hex")) or bases.has(base.hex) \
				or base.get("side") not in ["axis", "soviet"] or not base.get("level") is int or base.level not in [1, 2, 3]:
			return false
		bases[base.hex] = true
	# 警戒池有两种历史写法：08 用 pool，09/01–07 用 alertPool。
	# 01–07 的 opening.pool 是飞机池，不能拿 alertProfiles 去逐条对表。
	var alert_pool: Variant = opening.get("alertPool", opening.get("pool", []))
	if not alert_pool is Array:
		return false
	if not profiles.is_empty():
		for alert: Variant in alert_pool:
			if not alert is Dictionary or not alert.get("definition") is String:
				return false
			var profile: Variant = profiles.get(alert.definition)
			if not profile is Dictionary or profile.get("definition") != alert.definition or profile.get("side") != "axis" \
					or not (profile.get("printedRe") is int or profile.get("printedRe") is float) or profile.get("stepsLost") != 0:
				return false
	for hex: Variant in sites:
		if not hex is String or not hexes.has(hex):
			return false
	for hex: String in front:
		if not hexes.has(hex) or front[hex] not in ["axis", "soviet"]:
			return false
	return true
