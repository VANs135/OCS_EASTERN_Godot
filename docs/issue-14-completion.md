# Issue #14 完成说明（SMO-11 右键选空军任务与分步决策点流程）

- 基线：`bbf62a6`（main，含 #13），Godot `4.7.2`。
- 对照：Web `91ddd26f` 的 `AirPanel.vue`、`tests/stores/air-mission-segment-choices.test.ts`、
  `tests/stores/air-mission-auto.test.ts`、`src/engine/rules/air-interaction.ts`、
  `src/stores/workbench-air.ts`、`workbench-air-barrage-chain.ts`。
- 范围：共享层菜单/选机/目标/决策点/应答/战果/返航模型 + 规则层任务种类/空战/拦截/防空/
  任务结算编排 + 斯摩棱斯克右键菜单、专用转场入口、地图点击锁定与环节切换。

## 复现步骤

1. 进入斯摩棱斯克移动阶段（例如用测试夹具或正式剧本），在含敌方地面单位的目标格右键：
   - 菜单只列移动环节任务（如「空军任务 · 低空扫射」），**不出现**「空军任务 · 轰炸」；
   - 「空军转场（14.11）」仍走独立专用入口；
   - 从顶栏「战况」菜单点「进入轰炸环节（10.0）」后再右键同一格，菜单只列「轰炸」/
     「铁路破坏」，**不出现**「低空扫射」。
2. 右键选择任务类型后窗口打开：任务类型只读显示，不能窗内切换；勾选参战飞机（默认上限
   4 架，扫射/扫荡 1 架）后点地图高亮合法目标格可改目标，非法格被拒且保留原目标。
3. 点「发起任务」：任务宣布，地图点击只服务当前决策点，不再改写任务类型/目标/参战飞机。
4. 无空战（目标无敌方基地或无双方激活机）且无合格拦截机时，防空自动掷骰并停在「任务结算」
   决策点；有空战时先停在「空战」决策点且不掷骰（骰序游标不变），点「结算空战并继续」才逐轮
   掷骰；若空战后对方仍有合格拦截机则停在「拦截应答」，可选不拦截/拦截并继续；随后自动防空
   并停在「任务结算」。
5. 点「结算任务」执行任务效果并进入返航：逐机显示出发基地/其他本方基地/图外机场候选，默认
   选中出发基地（来自图外盒的默认图外机场），切换后「已选」文本与状态立即变化；地图点合法
   基地为当前机改选，点非法格保留已选；「确认返航」后飞机回目标基地/图外盒并转非激活。
6. 转场专用窗口对目标基地满员（激活堆叠超 4+等级）时整组拒绝，两架飞机均不动、不掷骰、
   不耗修订；减到容量内的单机后成功。任务返航完成后再点地图只是普通选格，不恢复旧任务窗口。
7. 共享层独立用例可直接运行 `series_ui_flow_cases.gd::_air_flow` 验证菜单过滤、选机上限、
   锁定后点击、空战等待/防空/结算/拦截展示、返航候选与命令形状。

## 实现

- 规则层新增 `scripts/rules/series/actions/air_mission_flow.gd`：
  - `MOVEMENT_KINDS`（低空扫射/空运/空投/战斗扫荡）与 `BARRAGE_KINDS`（轰炸/铁路破坏），
    `segment_of/kinds_for_segment/kind_allowed/plane_limit` 按 14.2e / 10.0 / 14.2a / 14.7d 提供资格；
    转场与拦截不进入普通任务菜单。
  - `combat_preview` 按 14.3 判敌方基地 + 双方激活机 + 非括号空战值，并按 14.3c 定攻守角色；
  - `new_flow` 建立分步任务状态（类型/目标/参战/出动起点/在飞名单/决策点）；
  - `resolve_air_combat` 按 14.3e 逐轮掷 3 骰（2 骰 + 损失骰）结算空战，处理返航、步损/摧毁与
    在飞名单，输出 patch（骰序、死亡堆、单位与流程状态）并保留逐轮可展示明细。
  - 防空与任务效果继续复用 `air_mission_actions.gd` 的 `resolve_flak` / `execute`，不在新文件
    重复规则。
- 运行时 `works/smolensk/runtime/match.gd`：
  - 状态增加 `airSegment`（移动/轰炸环节，随阶段切换复位）与 `airMissionFlow`（当前分步任务）；
  - `set_air_segment/air_segment/air_menu_kinds/air_mission_plane_limit`：环节切换、右键候选
    （本环节允许 ∩ 至少一架激活机 `plan` 通过）与机数上限；
  - `air_mission_begin`：校验环节与 `plan` 后宣布；空战 → 停 `airCombat`；否则按拦截候选决定
    停 `interception` 或自动防空并停 `resolveMission`；
  - `air_mission_continue`：空战决策点调规则逐轮结算并接续拦截/防空；拦截决策点接收
    `declared/interceptorId/defenderId`，不拦截直接防空，拦截调现有 `execute_air_interception`，
    任务中止则转 `resolveMission` 并保留中止结果；
  - `air_mission_settle`：防空/任务效果在此落地（轰炸/扫射/运输破坏走 `execute`，扫荡记录已结算
    空战结果，不二次掷骰），无可返航机则结束，否则进入 `returnToBase`；
  - `air_return_options / air_mission_return`：按规则层航程筛选本方基地与图外机场候选，逐机
    原子校验基地归属/航程后落位并转非激活，清空任务流程；
  - `advance` 在任务未完成时拒绝；原有原子 `execute_air_mission` 保持兼容（既有直接调用用例不变）。
- 会话 `scripts/session/match_session.gd`：
  - 命令白名单与分发新增 `air-mission-begin / air-mission-continue / air-mission-settle /
    air-mission-return / air-segment`，并把这些命令的回执纳入 `report` 与掷骰回执；
  - `roll_feedback.gd` 为分步空军命令展示任务名、防空/空战掷骰行。
- 共享层新增 `scripts/view/series_ui/series_air_ui.gd`（不引用作品或会话、不写权威状态）：
  - `menu_items/kind_label/segment_label`：展示规则层给出的可用菜单；
  - `create_selection/toggle_plane/set_target/click_selection_map/roster_rows/selection_summary/
    announce_command/lock`：选机上限、目标候选、宣布前可改目标、宣布后点击锁定；
  - `step_view/checklist/combat_lines/interception_view/flak_lines/outcome_lines/report_lines/
    step_actions/continue_command/interception_command/settle_command`：分步决策点、对方应答、
    空战逐轮、防空、战果与命令形状；
  - 返航模型 `create_return/return_default_all/return_set_current/return_choose_box/
    return_choose_base/return_click_hex/return_rows/return_candidate_hexes/return_summary/
    return_command`：逐机候选、已选状态、非法点保留与确认命令。
- 斯摩棱斯克视图 `works/smolensk/view/table.gd`：
  - 右键菜单改按 `air_menu_kinds` + `AirUI.menu_items` 按环节列任务，并保留「空军转场（14.11）」
    专用入口；任务进行中右键只提供「继续当前任务」。
  - 窗口改为只读任务类型 + 共用选机/目标/计划预览；`_pick_hex` 在宣布前用于改合法目标，在任务
    进行中按决策点消费（返航时地图点基地为当前机选落点），不再改写任务；`
    air-segment-toggle` 从战况菜单切移动/轰炸环节。
  - 决策点窗按 `AirUI.step_view` 展示步骤条与 `AirUI.report_lines`；空战点「结算空战并继续」，
    拦截点可选拦截机/应战机或不拦截继续，任务结算点「结算任务」，返航点逐机选基地/图外盒并显示
    「未选/基地 xx（出发基地）/基地 xx/图外机场」与已选计数；确认返航后清空全部空军瞬态。
  - 转场窗口固定 `base-transfer`，发起走原子命令并保留整组容量拒绝；新增测试守卫。

## 验收对照

- 移动环节不出现普通轰炸、轰炸环节不出现低空扫射：
  `series_ui_flow_cases.gd::_air_flow`（菜单过滤/任务名/环节名）、
  `smolensk_ui_flow_cases.gd::_air_flow_no_combat`（真实右键 `_context_requested` 菜单、会话
  切环节、绕过菜单宣布低空扫射被 `smolensk:air-segment` 拒）、
  `series_air_mission_cases.gd::_test_flow_primitives`（规则层种类互斥与空战资格）。
- 选机后地图选目标、任务宣布后不被普通选格改写：
  `_air_flow_no_combat`（改合法目标/拒非法目标/宣布后 `_pick_hex` 保留目标）、
  `_air_flow_combat`（等待空战时点图不改写任务）、共享 `click_selection_map` 锁定断言。
- 无空战自动防空停在任务结算；有空战先等待，点结算空战并继续后推进：
  `_air_flow_no_combat`（`flak.dice`、骰序游标增加、`step=resolveMission`）、
  `_air_flow_combat`（`step=airCombat` 不掷骰 → `_air_flow_continue` 逐轮结算/防空 → `resolveMission`）、
  `_air_flow_interception`（空战后拦截应答，不拦截继续到任务结算）。
- 结算任务后选返航基地/图外盒、已选清楚；转场超容量整组拒绝；结束后点图不恢复旧任务：
  `_air_flow_no_combat`（默认出发基地、改其他基地、改图外机场、非法点保留、地图点基地改选、
  确认后落盒非激活、结束后普通选格）、`_air_transfer_capacity`（两架超限整组拒绝且不动/不掷骰，
  单机成功）、共享 `return_*` 断言。
- 共享 UI 不引用作品或会话、不写权威状态：共享源扫描 0 违规（17 个共享 UI 文件，含未列入
  `SERIES_FILES` 的辅助模块），`series_ui_cases.gd` / `series_ui_flow_cases.gd::_boundary`。

## 验证

- 合并回归批次（共享 UI、共享空军规则、斯摩棱斯克 UI 接入、运行时、规则、基地、堆叠、
  流程、掷骰回执、存读档、会话、整备、初设/供油、控件与补给需求）：`2426/2426`
  （含新增规则原语与接入用例）
- `series_air_mission_cases.gd`：`86/86`
- 共享 UI 禁用词/作品/会话引用扫描：0 违规（17 个共享 UI 文件）
- 脚本语法检查（`table.gd`、`match.gd`、`match_session.gd`、`roll_feedback.gd`、
  `air_mission_flow.gd`、`series_air_ui.gd`、相关测试）：通过
- 真实场景窗口截图（`docs/ui-preview/`）：
  - `issue14-air-combat.png`：右键选轰炸 + 选机后发起，敌方基地与激活机同格 → 停在「空战」决策点
    （展示「空战：发生」与「结算空战并继续」）。
  - `issue14-air-return.png`：无空战局自动防空 → 任务结算 → 返航，逐机展示已选（Probe Bomber
    → 基地 05.28；Probe Fighter → 图外机场）与基地/图外机场候选。
- 说明：全量 21441 条未整跑；未录短录屏，以两张同局面窗口截图替代。

## 提交

- 本次改动随提交推送到 `origin/main`，提交信息含 `Closes #14`。
