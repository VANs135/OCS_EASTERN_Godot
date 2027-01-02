# Issue #16 完成说明（SMO-13 对齐追溯补给、断补处置与损耗分配）

- 对照基线：Web `91ddd26f`（`SupplyPhasePanel.vue`、`SupplyPanel.vue`、`stores/supply-phase.ts`、`tests/stores/supply-phase-feeding-sources.test.ts`、`supply-phase-attrition-save.test.ts`）；Godot 基线 `a7bcf79`。
- 目标：按 Web 把「本阶段要做的补给处置」与「战况里的只读补给账本」分开；补给处置接入共享层，斯摩棱斯克用真实投影驱动，覆盖恢复、逐单位判定、断补付款、接受断补掷损耗与选损分配。

## 同局面复现与对照

统一夹具（`tests/cases/smolensk_ui_flow_cases.gd::_supply_fixture` / 截图脚本使用同一状态）：

- 剧本 00、seed 2，阶段直接置于 `supply`（phasing=`axis`），补给缓存 axis/soviet=2。
- 补给站：`05.27`（8T）、`05.28`（3T）、`05.27b`（同格第二座 3T）。
- 单位：`r1 @05.27`（Exhausted，需恢复 4T）、`u1/u2 @02.27`（断补但可吃图上补给）、`far @19.28`、`far2 @30.30`（无来源，需损耗）。

复现步骤（界面）：

1. 进入补给阶段：停在「恢复部队储备」，点「结算恢复」扣 4T；随后进入「补给检定」，面板显示判定统计：有补给 1、可支付 2、需损耗 2。
2. 点待处置项 `02.27`（或地图点该格）：地图定位 `02.27`，进入「断补处置」。
3. 点地图 `05.27`（同格两座站）：提示「该格有 2 个来源，请在来源清单中选定一项」，不改来源不扣费；点 `05.28`：只切换付款来源，不扣费、不推进修订。
4. 点「返回」（或 Esc）：回总览且不扣费、不丢待办；重新点 `02.27`、选 `05.28`，点「确认支付 1 T」：`05.28` 3T→2T，其他两站不动，`02.27` 标 `fed`，自动移到下一项 `19.28`。
5. `19.28` 点「确认接受断补（掷损耗）」：掷 2d6（seed 2 为 `[6,5]`，1 步损）并停在损耗分配；重绘不重掷。未分配时点确认 / 推进均被拒。
6. 选 `far` 1 步（可 `−1/+1/清空`）后点「确认损耗」：`far` 移入死亡堆，`19.28` 标 `cut`，自动移到下一项 `30.30`。
7. `30.30` 掷骰若为 0 步损则直接进入总览；全部处理完点「结束补给阶段」进入下一阶段。
8. 任意时刻从战况菜单开「补给账本」：只读显示缓存、补给站、待处理堆叠、储备恢复与断补损耗；按 Esc /「返回补给阶段」回到原待办，选损草稿、骰面与当前处置选择不变。

## 缺项对照与补齐

| 项 | Web（91ddd26f） | Godot 基线（a7bcf79） | 本次补齐 |
|---|---|---|---|
| 阶段处置与账本分开 | 地图会话 `SupplyPhasePanel` 做恢复/供养/损耗；战况 `SupplyPanel(only="ledger")` 只读账本 | 补给抽屉混在一起，账本入口只列缓存/补给站/堆叠数 | 新增共享 `series_supply_ui.gd` 统一阶段处置状态；战况补给账本改只读并保留当前待办 |
| 逐单位判定区分 | 逐单位 `inSupply / canEatOffTheMap / outOfSupply`，可支付与否则看供养计划 `affordable` | 仅 `Supply.assess` 原始状态，界面只列待处置堆叠 | 运行时投影 `flow`（有补给 / 可支付 / 需损耗），界面统计与逐单位列表直接展示；来源可用性决定 payable 或 attrition |
| 从待处置项定位地图 | 地图/清单联动 | 待处置行只在抽屉里，点单位不聚焦地图 | 共享 `select_entry/select_unit/click_hex` 返回格号；表格定位 `_map.selected` 并 `reveal`；有补给单位只定位不进入处置 |
| 地图选站与付款同一步 | 点高亮来源改选；确认时连同来源一次提交 | 付款窗用私有 `_payment` 列表，来源选中状态与取消口径分散 | 共享处置态统一维护候选来源、同格多源槽位、地图点击消费；改选/取消不产生命令；确认命令单次携带 `hex + source`（或子集 `unitIds + source`） |
| 断补处置二选一 | 12.6c 吃图上补给 / 12.6d 接受断补 | 仅「付补给」「掷损耗」两个按钮，无显式方式切换 | 共享 `set_disposition("feed"/"accept")`，无来源堆只可接受断补；切回/切走不扣费 |
| 损耗选损与流程 | 逐格骰面、逐单位选损、未分完拒绝退出、完成后下一项 | 只能 +1 与全清，无减量；无自动下一项 | 运行时候选骰面/步数进入投影；共享支持 `+1/−1/指定/清空`、分满校验、自动下一项；运行时推进仍以 pending 拒绝 |
| 能力隔离 | 无缓存作品不出现 Forage | 表格直接调用 `_game.forage_options` | 投影 `capabilities.supplyCache` 显式开关；无能力时共享返回空选项、隐藏整段缓存入口，账本也不列缓存行 |
| 账本只读且保待办 | 账本打开/关闭不改变待办 | 账本只读但打开关闭后当前处置选中丢失 | 共享 `open_ledger/close_ledger` 只切换标志；处置模式、来源、子集、损耗草稿与骰面全部保留；账本页只提供返回/关闭 |

## 实现

- 运行时只读投影：`works/smolensk/runtime/match.gd`
  - 新增 `supply_phase_projection()`：汇总 `Supply.recovery_duties`、`Supply.groups`、`Supply.assess`、`Supply.forage_options`、pending 损耗、缓存/补给站账本、能力与侧别；补齐 `payments` 的槽位/标签/费用/可付标记、`flow` 判定、行 `kind/modes/canFeed/canAccept` 与待损耗 `unitRows`。
  - 新增 `supply_eat_quote(unit_ids, source)`：仅报价不写状态，供子集供养时显示本批 T。
  - 不修改既有补给规则落盘逻辑。
- 共享交互模型：`scripts/view/series_ui/series_supply_ui.gd`
  - `create/sync`：本地状态保存模式、选中格/单位、处置方式、付款来源、供养子集、损耗草稿与账本开关。
  - `select_entry/select_unit/click_hex/back/cancel`：定位、选站、同格多源、取消不扣费。
  - `set_disposition/sources/select_source/toggle_unit/confirm_command`：12.6c/12.6d 命令形状；整堆 `supply-choose`、子集 `supply-eat`、接受断补 `supply-choose(source="")`。
  - `attrition_summary/adjust_loss/add_loss/remove_loss/set_loss/clear_attrition/attrition_command`：12.8b 选损与未分完拒绝。
  - `recovery_pending/recovery_command/forage_options/forage_command/advance_summary/finish_command`：恢复优先、缓存能力门禁、阶段结束门禁。
  - `map_marks/ledger_summary/open_ledger/close_ledger/summary`：只读地图高亮与只读账本，不引用作品或会话、不写权威状态。
- 斯摩棱斯克接线：`works/smolensk/view/table.gd`
  - 补给阶段抽屉改走共享模型：恢复、总览（统计 + 待处置项 + 逐单位判定）、断补处置（方式、来源清单/地图选站、单位子集、确认标签）、损耗分配（骰点、已分/须分、逐单位 ±、清空）。
  - 地图点击在补给处置态优先消费：总览点待处置格直接打开处置；付款步骤只服务选站；接受断补/损耗步骤消费点击但不改状态。
  - 战况补给账本改读共享只读摘要；Esc 分层（先退出处置回总览；账本关闭回原待办；损耗 pending 时不可退出）。
  - 结束补给阶段按钮与运行时推进均受门禁；成功处置后共享模型自动移到下一项，重绘只同步投影不重复派发。

## 验证

- 共享独立用例：`tests/cases/series_ui_flow_cases.gd::_supply_flow`
  - 无缓存能力作品不出现缓存选项/账本不列缓存；有缓存能力另一套投影才出现。
  - 有补给 / 可支付 / 需损耗状态、定位、地图选站、同格多源显式选择、改选/取消不扣费、子集与整堆命令形状。
  - 损耗未分完拒绝结束与确认、加减/清空、分满命令、合法完成自动下一项、全部完成可结束。
  - 账本打开/关闭与同步保留当前处置、来源、选损草稿。
- 斯摩棱斯克真实接入：`tests/cases/smolensk_ui_flow_cases.gd::_supply_phase_flow`
  - 真实恢复扣 4T → 真实可支付堆叠付款 1T（只扣所选 `05.28`）→ 自动下一项 → 真实掷骰（`[6,5]`，1 步损）→ 未分完推进/确认被拒 → 真实分配移入死亡堆 → 自动下一项 → 结束进入下一阶段。
  - 验证同一局面重绘不重复扣费/恢复/掷骰；账本只读打开关闭保留待办与草稿；Esc 回退不扣费。
  - `_source_guards` 增加共享模型/接入/运行时投影/无引用守卫。
- 共享层文件清单：`tests/cases/series_ui_cases.gd` 增至 20 个共享 UI 文件（含 `series_supply_ui.gd`）。
- 合并回归批次（共享 UI / 规则 / 斯摩棱斯克 UI / 运行时 / 规则 / 机场 / 堆叠 / 初设供油 / 修订流程 / 控件 / 掷骰回执 / 存读档 / 会话 / 补给规划与运输 / 空军 / 战雾 / 续档 / 整备，共 21 个用例文件）：`3631/3631`。
- 手工共享层扫描：25 个共享 UI 相关文件，作品引用/禁用词 0 违规。
- 语法检查：改动脚本 `--check-only` 通过。
- 对照截图（同夹具）：
  - `docs/ui-preview/issue16-supply-overview.png`：恢复后补给检定总览（判定统计、待处置项、逐单位判定）。
  - `docs/ui-preview/issue16-supply-dispose.png`：断补处置（方式切换、来源清单、选中替代来源）。
  - `docs/ui-preview/issue16-supply-attrition.png`：损耗分配（`[6,5]`、须分配 1 步、已选 1/1，确认可用）。
  - `docs/ui-preview/issue16-supply-ledger.png`：只读补给账本（保留 `19.28` 损耗待办与草稿，仅返回/关闭）。
- 说明：全量 21441 条未整跑；未录短录屏，以 4 张同局面静态截图替代。

## 复现与使用提示

- 直接运行测试：
  - `series_ui_cases.gd`、`series_ui_flow_cases.gd`、`smolensk_ui_flow_cases.gd`
  - 小节名：共享 `_supply_flow`；真实接入 `_supply_phase_flow`。
- 共享模型是纯状态字典：测试夹具可用任意侧别、单位名、来源与格号，不依赖斯摩棱斯克数据；作品接入只需按投影格式传入 `groups/assessments/pendingAttrition/ledger/capabilities`。
