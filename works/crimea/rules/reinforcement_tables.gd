extends RefCounted

## Crimea 1.10a、2.1b 与辅助卡：轴心/苏军 Replacement、Supply 两张 2D6 表。
## 只负责印表结果，不决定落点、状态或当前回合是否允许掷骰。
const Result := preload("res://scripts/core/result.gd")

const PERIOD_SEP_4142 := "sep-1941-mar-1942"
const PERIOD_JUN_JUL_42 := "jun-jul-1942"
const PERIOD_SEP_43_MAY_44 := "sep-1943-may-1944"


## 辅助卡只列了三个时期列；剧本日期落在其余月份时视为无表可用。
static func period_for_date(date: String) -> String:
	var fields := date.split("-")
	if fields.size() != 3 or not fields[0].is_valid_int() \
			or not fields[1].is_valid_int() or not fields[2].is_valid_int():
		return ""
	var year := int(fields[0])
	var month := int(fields[1])
	if (year == 1941 and month >= 9) or (year == 1942 and month <= 3):
		return PERIOD_SEP_4142
	if year == 1942 and month in [6, 7]:
		return PERIOD_JUN_JUL_42
	if (year == 1943 and month >= 9) or (year == 1944 and month <= 5):
		return PERIOD_SEP_43_MAY_44
	return ""


## 2.1b：1941-42 轴心补给表所得 SP 至多 2T 可放 Constanta Box；1943-44 的 All SP→Constanta 尚未接入。
static func constanta_limit(side: String, period: String) -> int:
	if side == "axis" and period in [PERIOD_SEP_4142, PERIOD_JUN_JUL_42]:
		return 2
	return 0


## 1.10a：返回本次 2D6 补员结果。special 按未修正骰值 11-12 追加（Replacement 表脚注）。
static func replacement(side: String, period: String, total: int, unmodified_total: int) -> Dictionary:
	var out := {"pax": 0, "eq": [], "air": 0, "alert": 0, "special": 0}
	if period not in [PERIOD_SEP_4142, PERIOD_JUN_JUL_42, PERIOD_SEP_43_MAY_44]:
		return {}
	if side == "axis":
		match period:
			PERIOD_SEP_4142:
				if total >= 11:
					out["pax"] = 1
					out["eq"] = [5]
					out["air"] = 1
				elif total >= 10:
					out["pax"] = 1
					out["air"] = 1
				elif total >= 8:
					out["pax"] = 1
			PERIOD_SEP_43_MAY_44:
				if total >= 11:
					out["pax"] = 2
					out["eq"] = [4]
					out["air"] = 1
				elif total >= 10:
					out["pax"] = 1
					out["eq"] = [4]
					out["air"] = 1
				elif total >= 8:
					out["pax"] = 1
					out["alert"] = 1
				elif total >= 6:
					out["pax"] = 1
	elif side == "soviet":
		match period:
			PERIOD_SEP_4142:
				if total >= 11:
					out["pax"] = 1
					out["eq"] = [3]
					out["air"] = 1
				elif total >= 10:
					out["pax"] = 1
					out["air"] = 1
				elif total >= 8:
					out["pax"] = 1
			PERIOD_SEP_43_MAY_44:
				if total >= 11:
					out["pax"] = 2
					out["eq"] = [4]
					out["air"] = 1
				elif total >= 10:
					out["pax"] = 1
					out["eq"] = [4]
					out["air"] = 1
				elif total >= 8:
					out["pax"] = 1
					out["eq"] = [3]
				elif total >= 6:
					out["pax"] = 1
					out["air"] = 1
	else:
		return {}
	if unmodified_total in [11, 12]:
		out["special"] = 1
	return out


## 辅助卡 Supply 表：返回本次获得的补给点数，以 tokens 计（1 SP = 4 tokens，1T = 1 token）。
static func supply_tokens(side: String, period: String, total: int) -> Dictionary:
	if period not in [PERIOD_SEP_4142, PERIOD_JUN_JUL_42, PERIOD_SEP_43_MAY_44]:
		return Result.failure("crimea:supply-table", "该日期没有可用的补给表列")
	var tokens := 0
	if side == "axis":
		match period:
			PERIOD_SEP_4142:
				tokens = 2 if total <= 3 else (4 if total <= 7 else (6 if total <= 9 else 8))
			PERIOD_JUN_JUL_42:
				tokens = 16 if total <= 3 else (20 if total <= 9 else 24)
			PERIOD_SEP_43_MAY_44:
				tokens = 6 if total <= 7 else 8
	elif side == "soviet":
		match period:
			PERIOD_SEP_4142:
				tokens = 2 if total <= 3 else (4 if total <= 9 else 8)
			PERIOD_JUN_JUL_42:
				tokens = 12
			PERIOD_SEP_43_MAY_44:
				tokens = 4 if total <= 3 else (8 if total <= 7 else 12)
	else:
		return Result.failure("crimea:supply-table", "未知阵营：%s" % side)
	return Result.success(tokens)