extends RefCounted

## 克里米亚 Playbook p26–p29 Random Event Table（OCS 1.11）。
## 只做纯查表：年代筛选、事件名与一次性/重复规则；实际结算由 L3 运行时写盘。

const TABLE := {
	"11": {"name": "Italian Patrol Boats", "title": "意大利巡逻艇出动", "era": "1941-42", "once": false},
	"12": {"name": "Supply Dump Found", "title": "发现补给堆", "era": "", "once": false},
	"13": {"name": "Naval Mines", "title": "海上水雷", "era": "", "once": false},
	"14": {"name": "BB Cannons Unloaded", "title": "战列舰主炮卸下", "era": "1941-42", "once": false},
	"15": {"name": "Geological Instability", "title": "地震与地质不稳", "era": "", "once": false},
	"16": {"name": "Axis Aerial Tramway", "title": "轴心空中索道", "era": "", "once": false},
	"21": {"name": "Soviet Fortification Effort", "title": "苏军筑垒作业", "era": "", "once": false},
	"22": {"name": "Soviet Air Reserves Deployed", "title": "苏军空军预备队投入", "era": "", "once": false},
	"23": {"name": "Naval Sinking in Port Yields Crews", "title": "港内舰艇沉没补充兵员", "era": "", "once": false},
	"24": {"name": "Activity outside Crimea", "title": "克里米亚以外战事", "era": "", "once": false},
	"25": {"name": "Luftwaffe Reserves", "title": "德国空军预备队", "era": "", "once": false},
	"26": {"name": "Inertia", "title": "惯性", "era": "", "once": false},
	"31": {"name": "Assault Boat Squadron 903", "title": "903 突击艇中队", "era": "1941-42", "once": true},
	"32": {"name": "Partisan Offensive", "title": "游击队攻势", "era": "", "once": false},
	"33": {"name": "Soviet Patrol Boat Raids", "title": "苏军巡逻艇袭扰", "era": "", "once": false},
	"34": {"name": "Extra Lend-Lease", "title": "额外租借物资", "era": "", "once": false},
	"35": {"name": "Partisans!", "title": "游击队！", "era": "1943-44", "once": false},
	"36": {"name": "Partisans!", "title": "游击队！", "era": "1943-44", "once": false},
	"41": {"name": "Partisans!", "title": "游击队！", "era": "1943-44", "once": false},
	"42": {"name": "Axis Unit Upgrade", "title": "轴心单位升级", "era": "1941-42", "once": false},
	"43": {"name": "Re-Roll Counter", "title": "重掷标记", "era": "", "once": true},
	"44": {"name": "Convoy Interdicted", "title": "护航运输受阻", "era": "", "once": false},
	"45": {"name": "Soviet Naval Sortie", "title": "苏军舰队出击", "era": "1943-44", "once": false},
	"46": {"name": "Partisan Attack", "title": "游击队袭击机场", "era": "", "once": false},
	"51": {"name": "Partisan Attack", "title": "游击队袭击铁路", "era": "", "once": false},
	"52": {"name": "Anti-Partisan Operations", "title": "反游击作战", "era": "", "once": false},
	"53": {"name": "Plentiful Ammo", "title": "弹药充足", "era": "", "once": false},
	"54": {"name": "Hero", "title": "战斗英雄", "era": "", "once": false},
	"61": {"name": "Coastal Artillery Emplaced", "title": "海岸炮兵就位", "era": "1941-42", "once": false},
	"62": {"name": "High Initiative", "title": "高主动性", "era": "", "once": false},
	"63": {"name": "Low Initiative", "title": "低主动性", "era": "", "once": false},
	"64": {"name": "Lend Lease", "title": "租借法案卡车", "era": "", "once": false},
	"65": {"name": "Soviet Submarines", "title": "苏军潜艇", "era": "1943-44", "once": false},
	"66": {"name": "Battlefield Salvage", "title": "战场回收", "era": "", "once": false},
}

const CODES := ["11", "12", "13", "14", "15", "16", "21", "22", "23", "24", "25", "26",
	"31", "32", "33", "34", "35", "36", "41", "42", "43", "44", "45", "46",
	"51", "52", "53", "54", "61", "62", "63", "64", "65", "66"]


static func entry(code: String) -> Dictionary:
	return (TABLE.get(code, {}) as Dictionary).duplicate(true)


static func era_of_date(date: String) -> String:
	var year := int(date.substr(0, 4)) if date.length() >= 4 and date.substr(0, 4).is_valid_int() else 0
	return "1943-44" if year >= 1943 else "1941-42"


## 1.11：第一骰 1–4 无事件，5–6 掷第二骰（有色骰为十位、白骰为个位）。
static func triggers(first_die: int) -> bool:
	return first_die >= 5


static func code_from_dice(tens_die: int, ones_die: int) -> String:
	return "%d%d" % [clampi(tens_die, 1, 6), clampi(ones_die, 1, 6)]


static func available_for_era(code: String, era: String) -> bool:
	var row := TABLE.get(code, {}) as Dictionary
	if row.is_empty():
		return false
	var required := str(row.get("era", ""))
	return required == "" or required == era