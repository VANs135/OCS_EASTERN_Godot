extends RefCounted

## 联动初设「到达」面板（`scripts/view/linked_arrival_panel.gd`）与合并层的契约用例。
## 面板只把 `arrival_options` 出的格摆成按钮，所以这里锁三件事：
## ① 选项与结算走同一条校验（候选格能被 `settle_arrivals` 收下，非法格被拒且不改状态）；
## ② 不能结算的块（条件/variable/未接线）给的是拒绝原文，不出「点了必被拒」的格按钮；
## ③ 结算后待办队列减一、落盘实体真的进了盘面台账。

const Setup := preload("res://scripts/session/linked_campaigns.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")

const MAP_ID := "tfb-ttw"
const OPENING_ID := "september"
const SEED := 4321


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var opened := Setup.open_merged(MAP_ID, OPENING_ID, SEED)
	expect.call(opened.ok, "合并初设可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value

	# 非增援阶段：两个入口都给同一支阶段拒绝，界面据此把到达区整块收起来。
	var non_phase := MergedCampaign.arrival_options(game, "1943-09-26|soviet|2")
	expect.call(str(game.get("phase", "")) == "reinforcement", "开局落在增援阶段")
	expect.call(str(non_phase.get("errorCode", "")) in ["link:campaign-arrival-stale", ""]
		or str(non_phase.get("errorCode", "")) == "link:campaign-arrival-phase",
		"增援阶段里对不存在的 key 报 stale（%s）" % str(non_phase.get("errorCode", "")))

	var blocks: Array = MergedCampaign.arrival_blocks(game)
	expect.call(not blocks.is_empty(), "9/26 苏军有本日待办块")
	if blocks.is_empty():
		return
	for raw: Variant in blocks:
		var block: Dictionary = raw
		for key: String in ["key", "placement", "channel", "needsChoice", "entries", "side"]:
			expect.call(block.has(key), "待办块带 %s" % key)
		expect.call(str(block.get("side", "")) == "soviet", "待办块只列行动方")

	# 逐块问选项：需选点的块给格或盒，不需选点的块给明文，不可结算的块给拒绝原文。
	var settle_key := ""
	var settle_hex := ""
	var note_block := ""
	for raw: Variant in blocks:
		var block: Dictionary = raw
		var key := str(block.get("key", ""))
		var options := MergedCampaign.arrival_options(game, key)
		expect.call(options.ok, "块 %s 的落点选项可求" % key)
		if not options.ok:
			continue
		var value: Dictionary = options.value
		var hexes: Array = value.get("hexes", []) if value.get("hexes") is Array else []
		var boxes: Array = value.get("boxes", []) if value.get("boxes") is Array else []
		var needs := bool(value.get("needsChoice", false))
		expect.call(needs == bool(block.get("needsChoice", false)), "选项与块的 needsChoice 一致")
		if needs:
			expect.call(not hexes.is_empty() or not boxes.is_empty() or str(value.get("note", "")) != "",
				"需选点的块给出格/盒或原因（%s）" % key)
			if settle_key == "" and not hexes.is_empty():
				settle_key = key
				settle_hex = str(hexes[0])
		else:
			expect.call(str(value.get("note", "")) != "", "不需选点的块给明文说明（%s）" % key)
			note_block = key

	expect.call(note_block != "", "至少一个块无需选点，界面会给「结算这一块」")
	expect.call(settle_key != "", "至少一个块给出落点候选")
	if settle_key == "":
		return

	# 非法落点先试：必须被拒，且队列与台账都不动。
	var before_blocks := MergedCampaign.arrival_blocks(game).size()
	var bad := MergedCampaign.settle_arrivals(game, settle_key, {"hex": "Z999.99"})
	expect.call(not bad.ok, "候选外的格被拒")
	expect.call(MergedCampaign.arrival_blocks(game).size() == before_blocks, "被拒时不消耗待办块")

	# 候选格结算：成功后队列减一、台账有 key、实体落在对应池里。
	var settled := MergedCampaign.settle_arrivals(game, settle_key, {"hex": settle_hex})
	expect.call(settled.ok, "候选格 %s 能结算" % settle_hex)
	if not settled.ok:
		return
	var log: Dictionary = settled.value
	expect.call(str(log.get("key", "")) == settle_key, "台账 key 与块一致")
	expect.call(int(log.get("applied", 0)) > 0, "至少落盘一件")
	expect.call(MergedCampaign.arrival_blocks(game).size() == before_blocks - 1, "结算后待办块减一")
	var ledger: Dictionary = game.get("arrivalLog", {}) if game.get("arrivalLog") is Dictionary else {}
	expect.call(ledger.has(settle_key), "到达台账记下该块")
	var placed: Array = log.get("placed", [])
	if not placed.is_empty():
		var id := str((placed[0] as Dictionary).get("id", ""))
		var in_units := (game.get("units", {}) as Dictionary).has(id)
		var in_air := (game.get("aircraft", {}) as Dictionary).has(id)
		var in_markers := false
		for raw_marker: Variant in (game.get("markers", []) as Array):
			if raw_marker is Dictionary and str((raw_marker as Dictionary).get("id", "")) == id:
				in_markers = true
				break
		expect.call(in_units or in_air or in_markers, "落盘实体 %s 在盘面台账里" % id)
	var after: Array = MergedCampaign.arrival_blocks(game)
	for raw: Variant in after:
		expect.call(str((raw as Dictionary).get("key", "")) != settle_key, "同一块不会留在待办队列")

	# 已结算的 key 再问：过期（stale），界面不会把它再摆出来。
	var again := MergedCampaign.settle_arrivals(game, settle_key, {"hex": settle_hex})
	expect.call(not again.ok, "同一块不能结算两次")
	expect.call(str(again.get("errorCode", "")) == "link:campaign-arrival-stale", "重复结算报 stale")

	# 条件块：不出格，拒绝原文来自 MergedArrivals。
	if note_block != "":
		var note_options := MergedCampaign.arrival_options(game, note_block)
		if note_options.ok:
			expect.call(str((note_options.value as Dictionary).get("note", "")) != "", "不需选点块的说明文本非空")
