# Issue #18 完成说明（SMO-16 对齐炮兵轰炸的宣告、付款、目标方选损与航空轰炸结果）

- 基线：`cc3a37f`（main，含 #17），Godot `4.7.2`。
- 对照：Web `91ddd26f` 的 `src/components/barrage/BarragePanel.vue`、`barrage-interaction.ts`、
  `workbench-barrage.ts`，以及 `tests/stores/barrage-panel-chain.test.ts`、
  `barrage-panel-split.test.ts`、`barrage-loss-inputs.test.ts`。
- 原 Godot 入口：`scripts/view/series_ui/series_barrage_ui.gd`（以 `draw(model)` 渲染为主）、
  `works/smolensk/view/table.gd` 的 `_barrage_*` 局部状态与 `_barrage_loss_drawer`、
  `works/smolensk/runtime/match.gd` 的 `artillery_barrage_preview/fire/allocate_losses`。

## 同局面复现

真实夹具（`tests/cases/smolensk_ui_flow_cases.gd::_barrage_fixture`，截图脚本同用）：

- 剧本 `00-vitebsk`、seed `1977`，推进后置于战斗阶段（phasing=`axis`）。
- 轴方炮兵候选：`land-28`（`20 Pz 92 Arty`，10.29，轰炸 20、射程 3）等 4 门；补给站 `05.27`（20T）、
  同格第二站 `05.27b`（6T）与编队卡车 `land-29`（10.29，4T）。
- 目标格 `11.32`：苏军 `land-0`（1 步）与 `sov-2`（2 步）；另在 `12.31` 放敌方 2 级空军基地与 1 架敌机。
- 将 RNG 首掷固定为 `6+6`（战斗单位目标 2 骰）或 `6`（设施目标 1 骰），确保确定复现「1 步损」与设施结果。

复现步骤（界面）：

1. 右键 `land-28` →「炮击」：进入共享炮兵窗选择步，地图只高亮合法目标格（如 `11.32`）。
2. 未宣布时点其它炮兵格或再点一次：已选清单与「已选 N 门」同步增减；点「取消」或 Esc 退出整次选择——
   修订不变、补给站余额不变、炮兵未标已行动、目标格未占炮击额度。
3. 点地图 `11.32`：同窗进入付款/结算步（目标锁定）。此时再点其它目标格只给「目标已锁定」提示，
   参炸单位与目标类别也不能改写；取消/「返回」只关闭本次炮击，不扣费。
4. 付款：地图高亮 `05.27` 与 `10.29`；点 `05.27` 因同格两站提示「2 个来源」并在清单以 `#1/#2` 区分，
   点 `10.29` 直接切换到卡车来源；改弹药缓存档（0/1/2）同步剩余费用与来源（抵满后无需来源）。
5. 开火（`deferLosses`）：扣 3T、占格与炮兵额度；炮兵窗清空，只显示「炮击损失」窗（目标方苏军）。
   目标格两名苏军可选；未分配或分不满时「确认损失」被拒；分 1 步给 `sov-2` 后确认只记一次修订并落步损；
   重复确认不再结算；再次对 `11.32` 宣布会被运行时「本阶段该格已轰炸」拒绝。
6. 设施目标：切「空军基地」类别后地图只高亮敌方基地 `12.31`；宣布后显示基地 2 级、设施表费用 2T；
   开火只结算设施结果（基地降为 1 级），不进入步兵损窗。
7. 空军任务：切到空军轰炸环节，任务机对 `19.28` 执行「空军任务·轰炸」，结果只出现在空军任务结果行与
   返航流中；炮兵窗状态保持为空。

## 实现

- 共享层扩展：`scripts/view/series_ui/series_barrage_ui.gd`（保留原 `draw/select/pay/loss` 渲染接口与静态命令形状）
  - 新增有状态模型：`create / stage_of / toggle_unit / set_selection / set_target_kind / declare_target /
    refresh_projection / set_re / set_shells / select_source / click_hex / fire_order / reopen / cancel / summary /
    select_model / pay_model`。
  - 未宣布时选子/取消实时改清单；`declare_target` 接受运行时投影并在同窗进入付款，同时锁定目标、类别与参炸单位；
    此后改写单位/类别/再宣布均返回 `barrage:declared`，点击目标格由 `click_hex` 恒消费并只做「目标已锁定」提示。
  - 来源选站复用 `series_payment_ui.gd`（与整备/燃料/补给同一套 `PaymentUI`）：地图高亮、同格多源槽位、
    地图点击选站、清单精确选源；改弹药档时保留仍合法的来源；运行时投影失效（`refresh_projection` 失败）只标 `stale`、
    保留已宣布目标且仍禁止改写；运行时拒绝后 `reopen` 只回滚开火确认标记，同一状态只产出一次 `fire_order` 命令。
  - 新增目标方选损模型：`create_loss / loss_key / loss_add / loss_remove / loss_clear / loss_summary /
    loss_confirm / loss_reopen / loss_model`；候选取运行时投影，`required` 以可用步数封顶；未分满、等待方、
    已确认都拒绝提交；合法确认只生成一次 `barrage-allocate` 命令（side=目标方）。
  - 共享层不引用作品或会话、不写权威状态；不含空军任务/空军操作。
- 运行时投影（查表、费用、弹药与目标方判据留在规则/运行时）：`works/smolensk/runtime/match.gd`
  - `barrage_target_kinds()`：按盘面实况注入可选整体目标类别（战斗单位、敌方空军基地、敌方港口、有铁路时的运输破坏；
    本作 00 剧本给出 combat-units/airbase/trainbusting，不列无实际对象的 port）。
  - `barrage_projection(unit_ids, target, options)`：校验并返回预览、列/横移、独立炮兵发射 RE 候选、21.10 弹药缓存档
    （每档给出剩余费用与该费用下的共同足额来源及主题名）、设施基地/港口说明；来源含同一阵营共用的
    `BarrageActions.payment_sources_for` 只读投影。
  - `barrage_loss_projection()`：把 `pending`（`barrage-losses`）投影为目标方（`pending.side`）在该格的战斗单位候选、
    可用步数与封顶后的所需步损、去重 pairKey。
  - `artillery_candidates()` 明确排除空军算子。
- 规则层小修：`scripts/rules/series/actions/barrage_actions.gd`
  - 同一批参炸名单出现重复单位时立即以 `barrage-battery`「参炸单位重复」拒绝（不再重复累计轰炸值）。
  - 暴露只读辅助 `payment_sources_for / has_friendly_hq / adjusted_cost` 供 UI 投影复用，不改变落盘逻辑。
- 斯摩棱斯克视图：`works/smolensk/view/table.gd`
  - 移除 `_barrage_units/_barrage_target/_barrage_preview/_barrage_source/_barrage_kind/_barrage_re/_barrage_shells/
    _barrage_alloc/_barrage_alloc_key` 局部状态，改由 `_barrage_state`（共享炮击态）与 `_barrage_loss_state`（共享选损态）承载。
  - `_start_barrage` 校验候选并注入电池/目标类别/选项；`_pick_hex` 未宣布时用 `_game.barrage_projection` + `declare_target`，
    已宣布时交 `BarrageUI.click_hex`；`_render` 选择步高亮目标格、付款步高亮来源并列选中来源；所有清理点同步复位。
  - `_barrage_fire` 消费 `fire_order` 命令并在成功清窗（有挂起则只显示选损窗）；选损窗按 `barrage_loss_projection` 建共享态，
    `_add/_clear/_confirm_barrage_loss` 改走共享模型；开火/选损失败均 `reopen/loss_reopen` 后提示运行时反馈。
  - 右键「炮击」条件补射程与排除空军；`works/smolensk/README.md` 更新炮击交互说明。

## 验收对照

- 未宣布时选中/取消一枚炮、清单同步变化、取消整次不付款：
  共享 `_barrage_flow`（`toggle_unit/set_selection/cancel`）与真实接入 `_barrage_ui_flow`（① 选/取消/整次取消、修订与库存不变）。
- 宣布后同窗进入结算、过期选择不能改写目标：
  共享 `_barrage_flow`（`declare_target` 锁定、`click_hex` 点其它目标被拒、`refresh_projection` 失效只标 stale）与
  真实接入（宣布后切单位/改类别/点其它格均被拒；运行时状态漂移后刷新失败仍不能改写目标；恢复后可继续选源）。
- 战斗单位与设施两类目标：
  共享 `_barrage_flow`（设施模型/开火命令 targetKind=airbase）与真实接入（③ 战斗目标步损挂起；④ 空军基地设施表费用/
  基地降级、不进选损窗）。
- 步损交正确一方选择、选不足不可提交、合法确认只结算一次：
  共享 `_barrage_flow`（选损候选/未分满/超上限/等待方/重复确认/回滚）与真实接入（target-side=soviet、
  非目标方运行时拒绝、未分满共享与运行时均拒、足额只落一次且重复确认不再结算）。
- 重复单位或重复目标按运行时反馈处理：
  共享/真实接入（重复单位预览与命令返回 `barrage-battery` 反馈；重复目标返回 `barrage-hex` 反馈），规则层补重复单位拒绝。
- 航空轰炸结果只出现在所属任务、普通炮兵窗不混入空军操作：
  真实接入（⑤ 切空军轰炸环节执行任务轰炸，结果进入 `AirUI.outcome_lines` 与任务流，炮兵态始终为空）、
  共享边界/源码守卫（共享炮击模型不含 AirUI/空军操作；炮兵候选排除 aircraft）。
- 共享 UI 不引用作品或会话、不写权威状态：`series_ui_cases.gd`、`series_ui_flow_cases.gd::_boundary`、
  `smolensk_ui_flow_cases.gd::_source_guards` 与手工扫描。

## 验证

- 共享独立用例：`series_ui_flow_cases.gd::_barrage_flow`（选子/锁定/选站付款/弹药档/RE 刷新/取消/设施/目标方选损）。
- 真实接入：`smolensk_ui_flow_cases.gd::_barrage_ui_flow`（真实 00-vitebsk 战斗阶段：选子、宣布锁定、地图选源、
  同格双站、弹药缓存、状态漂移、真实掷骰步损与目标方分配、设施基地、空军轰炸分离）；`_source_guards` 追加炮击守卫。
- 用例结果：
  - `series_ui_cases.gd`：`266/266`
  - `series_ui_flow_cases.gd`：`768/768`
  - `smolensk_ui_flow_cases.gd`：`663/663`
  - 合并回归批次（24 个用例文件：共享 UI、斯摩棱斯克 UI/运行时/规则/修订流程/初设供油/控件/存读档/初设/堆叠/机场/
    重建/掷骰回执、会话集成/会话、空军任务、战雾、补给网络、动作规划、战斗补给、通规轰炸、燃料菜单、后勤）：`4173/4173`
- 语法检查：改动脚本 `--check-only` 均通过；`git diff --check` 通过。
- 共享 UI 手工扫描：`scripts/view/series_ui/*.gd` 作品/会话引用 0 违规。
- 对照截图（同一 `_barrage_fixture` 局面，`docs/ui-preview/`）：
  - `issue18-barrage-pay.png`：宣布后付款窗（目标 11.32、强度/列位/费用/修正、弹药缓存档、同格双站 #1/#2 与卡车来源选中）。
  - `issue18-barrage-loss.png`：开火后目标方选损窗（`Ru 2nd −1`、已分配 1/1、确认可用），左上保留掷骰回执。
  - `issue18-barrage-facility.png`：设施目标（空军基地 12.31、基地 2 级、设施表费用 2T、地图只高亮基地）。
- 说明：全量 21441 条未整跑；未录制短录屏，以 3 张同局面静态截图替代。

## 提交

- 本次改动随提交推送到 `origin/main`，提交信息含 `Closes #18`。
