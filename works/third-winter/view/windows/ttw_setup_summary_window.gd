extends RefCounted

## 第三冬作品层窗口插件：初设摘要浮窗，使用通规集 SeriesWindow。

static func rebuild(host) -> void:
	if host._setup_summary == null:
		return
	host._setup_summary.visible = false
	var setup_now: Dictionary = host._setup_info()
	if setup_now.is_empty():
		return
	var pending_now: Dictionary = setup_now.get("pending", {})
	var pending_count := int(pending_now.get("ground", 0)) + int(pending_now.get("supply", 0)) \
		+ int(pending_now.get("air", 0))
	var scripted_now := bool(setup_now.get("scripted", false))
	var step_kind_now := str(setup_now.get("stepKind", ""))
	host._setup_summary.visible = pending_count == 0 and (not scripted_now or step_kind_now == "confirm")
	if not host._setup_summary.visible:
		return
	host._setup_summary.configure("初设", "", str(setup_now.get("rule", "5.7")), false)
	host._setup_summary.add_label("固定项 · 自动 %d 枚" % int(setup_now.get("fixedCount", 0)))
	host._setup_summary.add_label("地面与基地 %d" % int(pending_now.get("ground", 0)))
	host._setup_summary.add_label("SP 与运输点 %d" % int(pending_now.get("supply", 0)))
	host._setup_summary.add_label("飞机 %d" % int(pending_now.get("air", 0)))
	var reserve_now: Dictionary = setup_now.get("reserve", {})
	var limit_now := int(reserve_now.get("limit", 0))
	if limit_now > 0:
		host._setup_summary.add_label("预备标记 %d/%d" % [int(reserve_now.get("used", 0)), limit_now])
	var done: Button = host._setup_primary_button("完成初设", 28)
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done.pressed.connect(host._complete_setup_pressed.bind(str(setup_now.get("side", ""))))
	host._setup_summary.actions.add_child(done)
	host._setup_summary.finish()
	host._layout_work()