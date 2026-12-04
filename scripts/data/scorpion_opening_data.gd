extends RefCounted

const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")
const TRANSPORT_LIBRARY := "res://works/third-winter/data/transport.json"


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
	# 池子两种叫法：08/02–07 用 pool，09 用 alertPool（它抽的是警戒营）。至少有一个，且是数组。
	if not opening.has("pool") and not opening.has("alertPool"):
		return Result.failure("opening_data_shape", "%s 初设缺少 pool/alertPool" % scenario_id)
	for key: String in ["pool", "alertPool"]:
		if opening.has(key) and not opening.get(key) is Array:
			return Result.failure("opening_data_shape", "%s 初设的 %s 不是数组" % [scenario_id, key])
	for unit: Variant in opening.units.values():
		if not unit is Dictionary or not hexes.has(unit.get("hex")):
			return Result.failure("opening_data_unit_hex", "%s 初设地面算子引用了无效格号" % scenario_id)
	if document.has("deployment") and not _valid_deployment(document.deployment, opening, hexes):
		return Result.failure("opening_deployment_shape", "%s 部署数据的机场、Alert 档案或控制点引用无效" % scenario_id)
	var transport := _assemble_transport(document, hexes)
	if not transport.ok:
		return transport
	return Result.success(document)


## 运输印值共用，初设点数由各剧本核对稿给出。旧存档读回自己的已落子状态。
static func _assemble_transport(document: Dictionary, hexes: Dictionary) -> Dictionary:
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
		if definition.get("kind") != "transport" or not hexes.has(row.hex) or units.has(id):
			return Result.failure("opening_transport", "运输初设的印值、格号或编号无效：%s %s" % [document.scenarioId, row.hex])
		units[id] = {"side": definition.side, "definition": row.definition, "hex": row.hex,
			"kind": "transport", "combat": false, "attackCapable": false, "mode": "move",
			"allowance": definition.moveProfile.allowance, "mobility": definition.moveProfile.mobility,
			"printedRe": 0, "currentRe": 0, "printedSteps": 0, "stepsLost": 0,
			"actionRating": 0, "strength": 0, "combatClass": "other", "antiTank": 0,
			"abilities": definition.abilities, "transportCargoTokens": 0}
	return Result.success(true)


static func _valid_deployment(data: Variant, opening: Dictionary, hexes: Dictionary) -> bool:
	# 三作通用：只有 airBases 必填。控制点、方面军线、警戒营档案不是每本剧本都有，
	# 09 的部署块里连键都没有——缺项按空表处理，不按"数据坏了"处理。
	if not data is Dictionary or not data.get("airBases") is Array:
		return false
	var profiles: Dictionary = data.get("alertProfiles", {}) if data.get("alertProfiles") is Dictionary else {}
	var sites: Array = data.get("controlSites", []) if data.get("controlSites") is Array else []
	var front: Dictionary = data.get("frontControl", {}) if data.get("frontControl") is Dictionary else {}
	var bases: Dictionary = {}
	for base: Variant in data.airBases:
		if not base is Dictionary or not hexes.has(base.get("hex")) or bases.has(base.hex) \
				or base.get("side") not in ["axis", "soviet"] or not base.get("level") is int or base.level not in [1, 2, 3]:
			return false
		bases[base.hex] = true
	# 只有 08 那类"警戒营档案池"才做逐条对表：02–07 的 pool 是飞机池（definition 是机型 id），
	# alertProfiles 为空，拿它去查必然落空——不是数据有问题，是拿错了尺子。
	if not profiles.is_empty():
		for alert: Variant in opening.pool:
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
