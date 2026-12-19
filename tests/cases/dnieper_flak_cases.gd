extends RefCounted

## TTW 1.6a：战斗面高射炮单位的 Flak DRM——每格仅一个、营/团 +1、AA 师 +2。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const CampaignFlak := preload("res://works/third-winter/rules/campaign_flak.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 高射炮数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_drm(expect, data)
	_barrage(expect, data)


static func _drm(expect: Callable, data: Dictionary) -> void:
	var definitions: Dictionary = data.view.catalog.definitions
	var flak_rgt: Dictionary = data.opening.units["campaign-setup:439"]
	var aa_div: Dictionary = data.opening.units["campaign-setup:13"]
	expect.call(CampaignFlak.drm_of(flak_rgt, definitions) == 1, "Flak 团印值 +1")
	expect.call(CampaignFlak.drm_of(aa_div, definitions) == 2, "AA 师印值 +2")
	var foot := flak_rgt.duplicate(true)
	foot["definition"] = "land:id:4256"
	expect.call(CampaignFlak.drm_of(foot, definitions) == 0, "非高射炮单位没有 Flak DRM")
	var moved := flak_rgt.duplicate(true)
	moved["mode"] = "move"
	expect.call(CampaignFlak.drm_of(moved, definitions) == 0, "移动面无 Flak DRM")
	var reserved := flak_rgt.duplicate(true)
	reserved["reserve"] = true
	expect.call(CampaignFlak.drm_of(reserved, definitions) == 0, "预备标记不算战斗面")
	var strategic := aa_div.duplicate(true)
	strategic["strat"] = true
	expect.call(CampaignFlak.drm_of(strategic, definitions) == 0,
		"战略模式（strat 布尔）不给 Flak DRM")

	var state_hq := {"opening": {"units": {
		"hq": _at(data.opening.units["campaign-setup:659"], "D16.30")}}}
	expect.call(CampaignFlak.value_at(state_hq, data, "D16.30", "soviet") == 0,
		"HQ 的 Flak 已按 14.4e 的 HQ 条目计，不重复取 aaMod")

	var aa_axis := aa_div.duplicate(true)
	aa_axis["side"] = "axis"
	var state := {"opening": {"units": {
		"a": _at(flak_rgt, "D16.28"), "b": _at(aa_axis, "D16.28"), "c": _at(aa_div, "D16.29")}}}
	expect.call(CampaignFlak.value_at(state, data, "D16.28", "axis") == 2,
		"同格多门只取一个最高值 +2")
	expect.call(CampaignFlak.value_at(state, data, "D16.29", "soviet") == 2, "按指定方格取本方高射炮")
	expect.call(CampaignFlak.value_at(state, data, "D16.27", "axis") == 0, "无高射炮的格为 0")
	expect.call(CampaignFlak.value_at(state, data, "D16.28", "soviet") == 0, "敌方高射炮不计入本方")
	expect.call(CampaignFlak.value_in_units(state.get("opening", {}).get("units", {}),
		data, "D16.28", "axis") == 2, "单位表版本与战役层取值一致")


static func _barrage(expect: Callable, data: Dictionary) -> void:
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "exploitation"}
	record.state.lateTurnSegment = "shooting"
	record.state.volgaBridges = {}
	record.state.opening.units = {
		"campaign-setup:422": _at(data.opening.units["campaign-setup:422"], "D16.28"),
		"campaign-setup:439": _at(data.opening.units["campaign-setup:439"], "D16.28")}
	var plane := []
	var definition := ""
	for raw_pool: Variant in data.opening.get("pool", []):
		if raw_pool is Dictionary and str((raw_pool as Dictionary).get("id", "")) == "01-air:1":
			definition = str((raw_pool as Dictionary).get("definition", ""))
			break
	if definition != "":
		plane.append({"id": "01-air:1", "kind": "aircraft", "side": "soviet",
			"definition": definition, "location": {"kind": "hex", "hex": "D16.27"},
			"stepsLost": 0, "reduced": false, "active": true})
	record.state.opening.pieces = plane
	var declared: Dictionary = CampaignCombat.apply(record.state, "soviet", {"type": "declare-campaign-barrage",
		"target": "D16.28", "aircraft": ["01-air:1"]}, data)
	expect.call(declared.ok, declared.get("message", "空军轰炸可声明"))
	if declared.ok:
		expect.call(int(declared.value.barrage.get("flakDrm", -1)) == 1,
			"目标格 Flak 团使空军轰炸 Flak DRM 为 +1")

	var bare: Dictionary = record.state.duplicate(true)
	bare.opening.units = {"campaign-setup:422": _at(data.opening.units["campaign-setup:422"], "D16.28")}
	var clean: Dictionary = CampaignCombat.apply(bare, "soviet", {"type": "declare-campaign-barrage",
		"target": "D16.28", "aircraft": ["01-air:1"]}, data)
	expect.call(clean.ok, clean.get("message", "无高射炮目标也可轰炸"))
	if clean.ok:
		expect.call(int(clean.value.barrage.get("flakDrm", -1)) == 0, "目标格无高射炮时 Flak DRM 为 0")


static func _at(unit: Dictionary, hex: String) -> Dictionary:
	var copy: Dictionary = unit.duplicate(true)
	copy["hex"] = hex
	return copy
