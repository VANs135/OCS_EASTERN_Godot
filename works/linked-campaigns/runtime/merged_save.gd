extends RefCounted

## L3（东线联动层）：正式合并开局的状态快照（存档 / 续局）。
## 只做「状态存档」：把 `merged_campaign.gd::build` 产出的 `game` 里可变的键整体拍下来，
## 载入时贴在**同一开局**重建出的 `game` 上。动作日志的逐步回放不在本模块，剧本/地图数据由开局重建提供。
##
## 存档内容 = `game` 全部键，去掉五项由开局重建且体量大的数据：
##   `board`（封版地图，约 12 MB）、`openingUnitDefinitions`（算子定义表）、
##   `mergedTec`（三作地形表）、`mergedCombatTerrain`（三作战斗地形表）与
##   `mergedUnitColors`（各作印面机动色表），后四项在载入时 `prepare` 会按同一开局重新注入。
## 因此存档体积与开局无关地落在 3.5–5.5 MB（三开局实测），并保持「新增状态键自动进档」——
## 不靠白名单，后续批次加状态字段时不会漏存。
## 编码用 Godot 的 `var_to_str` / `str_to_var` 而不是 JSON：JSON 会把所有整数读成浮点，
## 落盘再载入后 `re`/`combat` 等会从 `3` 变 `3.0`，投影与文案随之漂移；`var_to_str` 保原类型。
const Result := preload("res://scripts/core/result.gd")

## 版本 2：#197 起地面单位新增 `formation`/`currentRe`/`printedRe`（5.0a 地图边缘军级 RE 的判据输入）。
## 版本 1 的档里这些键不存在，载入后 `corps_re_on_edge` 会静默算回 0，与「续玩=接着打」冲突，
## 因此按 `link:save-version` 整体拒绝，而不是让旧档在新规则下悄悄失效。
const VERSION := 2
const SKIP_KEYS := ["board", "openingUnitDefinitions", "mergedTec", "mergedCombatTerrain",
	"mergedUnitColors"]
## 状态主体的必备键：缺任一项说明档被截断/手改过，载入会让「存档里有的键」与「开局初值」混成一份
## 自相矛盾的状态（如 `phase=exploitation` 配开局 `cursor=reinforcement`），因此按格式错误整体拒绝，
## 而不是让 base 的初值静默顶上缺失的那部分。
const REQUIRED_KEYS := ["turn", "date", "phase", "phasing", "cursor", "firstSide", "activeSide",
	"groups", "turnDates", "objectives", "units", "unitsByRef", "hexControl", "markers",
	"markersByRef", "aircraft", "airPool", "arrivalLog", "historyLog"]


## 拍快照：`{"version", "mapId", "campaignId", "openingId", "turn", "date", "phase", "state"}`。
## 外层字段只为快速识别与列表展示，判据与状态都在 `state` 里。
static func capture(game: Dictionary) -> Dictionary:
	var state: Dictionary = game.duplicate(true)
	for key: String in SKIP_KEYS:
		state.erase(key)
	return {
		"version": VERSION,
		"mapId": str(game.get("mapId", "")),
		"campaignId": str(game.get("campaignId", "")),
		"openingId": str(game.get("openingId", "")),
		"turn": int(game.get("turn", 1)),
		"date": str(game.get("date", "")),
		"phase": str(game.get("phase", "")),
		"state": state,
	}


static func to_text(game: Dictionary) -> String:
	return var_to_str(capture(game))


## 只读外层识别字段（`mapId`/`openingId`/`turn`/`date`/`phase`），用于存档列表与
## 「先知道是哪个开局、再据此重建 `base`」的载入顺序。只做**廉价**校验：字面量是字典、版本相符、
## `state` 主体存在且非空——三样任一不过都当场拒，免得列表把读不了的档当正常档展示；
## 必备键（`REQUIRED_KEYS`）仍由 `restore` 校验，`peek` 不替代它。
static func peek(text: String) -> Dictionary:
	if text.strip_edges() == "":
		return Result.failure("link:save-format", "存档内容为空")
	var parsed: Variant = str_to_var(text)
	if not parsed is Dictionary:
		return Result.failure("link:save-format", "存档不是合法的状态字面量")
	var snapshot: Dictionary = parsed
	if int(snapshot.get("version", 0)) != VERSION:
		return Result.failure("link:save-version",
			"存档版本 %s 不受支持（当前 %d）" % [str(snapshot.get("version", "")), VERSION])
	var raw_state: Variant = snapshot.get("state", null)
	if not raw_state is Dictionary or (raw_state as Dictionary).is_empty():
		return Result.failure("link:save-format", "存档缺少状态主体")
	return Result.success({
		"version": VERSION,
		"mapId": str(snapshot.get("mapId", "")),
		"campaignId": str(snapshot.get("campaignId", "")),
		"openingId": str(snapshot.get("openingId", "")),
		"turn": int(snapshot.get("turn", 1)),
		"date": str(snapshot.get("date", "")),
		"phase": str(snapshot.get("phase", "")),
	})



## 把快照贴到 `base` 上（就地改写并返回 `base`）。`base` 必须是与存档同一开局重建出的 `game`：
## 存档不含 `board`/算子定义表，缺了它们任何落点/投影都无从解析。
static func restore(base: Dictionary, snapshot: Dictionary) -> Dictionary:
	if int(snapshot.get("version", 0)) != VERSION:
		return Result.failure("link:save-version",
			"存档版本 %s 不受支持（当前 %d）" % [str(snapshot.get("version", "")), VERSION])
	if str(snapshot.get("campaignId", "")) != str(base.get("campaignId", "")):
		return Result.failure("link:save-opening",
			"存档属于 %s，不能载入 %s" % [str(snapshot.get("campaignId", "")),
				str(base.get("campaignId", ""))])
	var raw_state: Variant = snapshot.get("state", null)
	if not raw_state is Dictionary or (raw_state as Dictionary).is_empty():
		return Result.failure("link:save-format", "存档缺少状态主体")
	var state: Dictionary = raw_state
	for key: String in REQUIRED_KEYS:
		if not state.has(key):
			return Result.failure("link:save-format", "存档缺少状态键 %s" % key)
	for key: String in state.keys():
		if SKIP_KEYS.has(key):
			continue
		var value: Variant = state[key]
		base[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	# 旧档没有 #206 的两枚盘面台账：缺则补默认形状（工事表按开局装配的 `markers` 已在 base 里，
	# 这里只保证 `barrageLedger` 三个子键齐全，读方不必再判空）。
	if not base.get("hedgehogs") is Dictionary:
		base["hedgehogs"] = {}
	var ledger: Dictionary = base.get("barrageLedger", {}) if base.get("barrageLedger") is Dictionary else {}
	for key: String in ["spent", "barraged"]:
		if not ledger.get(key) is Dictionary:
			ledger[key] = {}
	if not ledger.get("history") is Array:
		ledger["history"] = []
	base["barrageLedger"] = ledger
	# 旧档没有 #212/#214 的两本港口台账：缺则补 `{}`（读方 `merged_ports.gd` 已按空表容错，
	# 这里只保证键存在，免得「档里没有的键」与「开局默认值」在写回时混用两个字典）。
	if not base.get("portDamage") is Dictionary:
		base["portDamage"] = {}
	if not base.get("portOps") is Dictionary:
		base["portOps"] = {}
	# #240 的两个战斗窗口键（本阶段已攻格、阶段开始格）不属 `REQUIRED_KEYS`：版本 2 之前的档
	# 没有它们，补空表即可（空 `attacked` 等价「本阶段还没打」，空 `origins` 等价「没有同堆记录」，
	# 下一次换阶段时由 `merged_phase.gd::begin_combat_window` 重记）。
	if not base.get("attacked") is Dictionary:
		base["attacked"] = {}
	if not base.get("phaseStartOrigins") is Dictionary:
		base["phaseStartOrigins"] = {}
	return Result.success(base)


static func from_text(text: String, base: Dictionary) -> Dictionary:
	if text.strip_edges() == "":
		return Result.failure("link:save-format", "存档内容为空")
	var parsed: Variant = str_to_var(text)
	if not parsed is Dictionary:
		return Result.failure("link:save-format", "存档不是合法的状态字面量")
	return restore(base, parsed)
