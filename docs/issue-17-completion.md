# Issue #17 完成说明（SMO-15 复用地图选站与付款交互，接通三种燃料补给方式）

- 基线：`5348c40`（main，含 #16），Godot `4.7.2`。
- 对照：Web `91ddd26f` 的 `src/components/fuel/FuelPanel.vue`、`src/stores/workbench-fuel.ts`、
  `tests/stores/fuel-three-paths-flow.test.ts`、`fuel-payment-chain.test.ts`、`formation-fuel-coverage.test.ts`。
- 原 Godot 入口：`works/smolensk/view/table.gd` 的 `_open_fuel`/`_fuel_drawer`/`_batch_fuel_drawer`/`_payment_lines`、
  `works/smolensk/runtime/bulk_fuel.gd`、`scripts/view/series_ui/series_payment_ui.gd`。

## 同局面复现

统一夹具（`tests/cases/smolensk_ui_flow_cases.gd::_fuel_fixture`，截图脚本同用）：

- 剧本 `00-vitebsk`，seed `1977`，推进到移动阶段（phasing=`axis`）。
- `05.27` 有两份轴方补给：`axis:hex:05.27`（20T）与 `axis:hex:05.27b`（6T）；`03.25` 另有 `land-19` 编队卡车（4T）。
- `land-13`/`land-14` 等属 `12 Pz Div`（履带战斗单位，均未供油）；`land-20` 为 `Ge HQ 39th Corps`（`hq`，投送距离 7/10）；
  另在 `05.27` 增独立单位 `ind-1`（无编队、RE 1.0）与编队单位 `att-1`（`9 Pz Div`）。

复现步骤（界面，三法逐条）：

1. **单单位法**：右键 `03.25` 的 `land-13`，菜单只列「供油 1T」「编队加油 1SP」；点「供油 1T」打开专注
   「供油」窗，费用 1T，来源清单三行；点地图 `05.27` 因同格两站提示「该格有 2 个来源，请在来源清单中选定一项」，
   清单中以 `#1/#2` 区分；点 `03.25` 单站直接选中；改选任一来源后余额同步变化；取消不扣费。
2. **编队法**：右键同一单位点「编队加油 1SP」打开「编队加油」窗，费用 4 SP；点 `05.27` 同格多源提示显式选择；
   选定 `05.27b`（#2）后覆盖 6 枚（名单含 `12 Pz Div` 全部战斗成员，不含 `att-1`/`ind-1`），付后 2 T；改选 `05.27`
   后余额同步为 16 T；确认只扣一次所选来源 4 T，覆盖成员得到 `bulkFuel=formation`，暂停/重复命令均被拒。
3. **指挥部法**：右键 `land-20` 只列「供油 1T」「指挥部加油 1SP」；指挥部窗费用 4 SP，来源 2 行；选定来源后
   覆盖 `land-20`、`land-21`、`land-30`（独立单位）与 `ind-1`，不含编队单位 `att-1`；确认只扣一次所选来源 4 T，
   `hqFuelPaid=true`，`att-1` 仍保留单单位法。
4. **批量入口**：多选 `land-13`/`land-14` → Ctrl+U 打开「批量供油」窗（2 T），共同来源 3 条；点单站格/清单改选后
   覆盖 2 枚与余额同步；确认一次扣 2 T 并给两枚加单阶段油标；按 U 撤回恢复库存与两枚油标。

## 实现

- 共享付款交互扩展：`scripts/view/series_ui/series_payment_ui.gd`
  - `create` 新增可选 `autoSelect`（缺省 `true`，燃料传 `false`，进入窗不替玩家默认选来源）与
    `commandMode`（缺省 `payment` 保持整备命令带 `hex/aircraftIds`；`custom` 只输出 `commandExtra + source`）。
  - 既有 `click_hex/map_marks/same_hex_groups/select_source/confirm_command/cancel/reopen` 不变，供燃料模型内部复用。
- 共享燃料交互模型：新增 `scripts/view/series_ui/series_fuel_ui.gd`
  - 输入运行时投影：`method`（single/batch/formation/hq）、`cost/costUnit`、`subject`、`targets` 与
    `sources[{id,hex,tokens,subject,covered}]`；来源按「`tokens >= cost` 且有覆盖对象」在共享层筛可用。
  - 复用 `PaymentUI` 处理同格多源、候选高亮、地图点击消费与确认防重；自身处理方式标题/说明、覆盖列表与余额、
    无来源（`no-source`）、余额不足（`insufficient`）、无覆盖（`no-coverage`）、未选来源（`no-selection`）、
    已付款/重复确认（`fuel:paid`）与取消不扣费。
  - `click_hex` 在无来源/无覆盖/余额不足时仍消费点击并给原因；同格多源要求清单显式选定；`select_source` 拒绝
    不足/无覆盖/清单外来源且不改选择；`confirm_command` 只回传 `{type:"fuel",...基础字段, source}` 意图，
    同一状态只放行一次，`reopen` 供运行时拒绝后回滚。
  - 不引用作品或会话、不写权威状态。
- 运行时投影（资格、费用与覆盖判据留在运行时）：`works/smolensk/runtime/match.gd`
  - 新增 `fuel_methods(unit_id)`：需油单位才列方式；单单位法要求本阶段需油、未行动且可移动；编队/指挥部法沿用
    `BulkFuel` 窗口；右键菜单与单位窗只消费此列表。非行动方/反应阶段非行动单位/非战斗运输队不列方式。
  - 新增 `fuel_projection(unit_id, method)`：单枚/编队/指挥部统一投影，来源逐项给出可付额与运行时算定的覆盖对象；
    已付款方式返回 `paid=true` 供共享窗只显示已付款。
  - 新增 `fuel_batch_targets(ids)` / `fuel_batch_projection(ids)`：批量入口按当前可逐枚供油单位过滤，费用=N×1T，
    来源取各枚均可达且足额的交集，覆盖对象为整批受供单位。
  - `works/smolensk/runtime/bulk_fuel.gd`：编队法补记「同编队已有任何成员获得编队油后不得再以另一来源重复支付编队法」，
    与 12.5c-A「不同来源只能走单独单位法」口径一致。
- 斯摩棱斯克视图接线：`works/smolensk/view/table.gd`
  - 移除 `_fuel_method`、`_payment_selected`（燃料路径）、`_batch_fuel_drawer` 与私有 `_payment_lines` 燃料分支；
    新增 `_fuel_state`（共享 FuelUI 态）、`_fuel_context_from_projection`、`_open_fuel`、`_open_batch_fuel`、
    `_fuel_map_click`、`_fuel_select_source`、`_confirm_fuel_pay`、`_fuel_drawer`。
  - 右键菜单与单位窗改由 `_game.fuel_methods` 驱动；地图点击在 `_pick_hex` 中优先交 `FuelUI.click_hex`；
    `_render` 投影 `FuelUI.map_marks/highlight_hexes` 与选中来源格；取消/关闭/切方/加载/撤销同步清理 `_fuel_state`。
  - 批量供油入口 `_supply_selected` 改走 `_open_batch_fuel`，`_fuel_targets` 改读运行时 `fuel_batch_targets`。
  - `works/smolensk/README.md` 更新加油界面现状说明。

## 验收对照

- 三法复核、只有合法方式进右键菜单、窗口专注当前方式：
  运行时 `fuel_methods`（真实接入①）、右键菜单标签断言（编队单位/指挥部/独立单位/运输队/已付款后）、
  共享 `_fuel_flow`（方式标题/菜单标签）与浏览器三张窗口截图。
- 地图点选来源、同格多源区分、改选同步覆盖与余额、取消不扣费、付款后不可重复支付：
  共享 `_fuel_flow`（`click_hex/select_source/summary/confirm_command` 与余额/覆盖断言）与
  `smolensk_ui_flow_cases.gd::_fuel_three_paths_flow`（②③④⑤ 的真实库存/油标/修订断言）。
- 批量供油与撤销不回退：真实接入⑤（`_supply_selected` 批量窗确认 2T 扣费、`undo()` 恢复库存与两枚油标）、
  既有 `smolensk_counter_controls_cases.gd` 批量供油与撤回用例、`fuel_menu_cases.gd`。
- 第二套来源模型独立测试不引用本作单位、站名及补给结构：
  共享 `_fuel_flow` 使用 `obj-* / K1.01 / 站点甲/乙` 与 `bolt-9 / T7.07 / 北库/南库` 两套抽象来源模型，
  验证编队/单单位/批量、同格多源、无来源/无覆盖/余额不足、已付款与取消。
- 共享 UI 不引用作品或会话、不写权威状态：`series_ui_cases.gd::_shared_boundary`、
  `series_ui_flow_cases.gd::_boundary`、`smolensk_ui_flow_cases.gd::_source_guards` 与手工禁用词扫描。

## 验证

- 共享独立用例：`series_ui_flow_cases.gd::_fuel_flow`（包含第二套来源模型、已付款、无来源、取消、批量）。
- 真实接入：`smolensk_ui_flow_cases.gd::_fuel_three_paths_flow`（单单位 / 编队 / 指挥部 / 批量与撤销）；
  `_source_guards` 增加燃料共享模型/接入/运行时投影守卫。
- 共享层文件清单：`series_ui_cases.gd` 登记 `series_fuel_ui.gd`（共享 UI 文件数 21）。
- 用例结果：
  - `series_ui_cases.gd`：`266/266`
  - `series_ui_flow_cases.gd`：`724/724`
  - `smolensk_ui_flow_cases.gd`：`615/615`
  - 合并回归批次（23 个用例文件：共享 UI、斯摩棱斯克 UI/运行时/规则/初设供油/控件/存读档/初设/堆叠/机场/重建/修订流程/掷骰回执、会话集成、会话、空军任务、战雾、补给网络、动作规划、战斗补给、燃料菜单、后勤）：`4028/4028`
- 语法检查：改动脚本 `--check-only` 全部 exit 0；`git diff --check` 通过。
- 共享 UI 手工扫描：`scripts/view/series_ui/*.gd` 作品引用 / 会话引用 0 违规。
- 对照截图（同一 `_fuel_fixture` 局面，`docs/ui-preview/`）：
  - `issue17-fuel-single.png`：单单位供油窗（供油 1T，同格双站 #1/#2，选中 05.27 来源，地图高亮 05.27/03.25）。
  - `issue17-fuel-formation.png`：编队加油窗（4 SP，改选 05.27b 来源，覆盖 6 枚 12 Pz Div，付后 2 T）。
  - `issue17-fuel-hq.png`：指挥部加油窗（4 SP，改选 05.27b 来源，覆盖 4 枚独立单位，不含编队单位）。
- 说明：全量 21441 条未整跑；未录制短录屏，以 3 张同局面静态截图替代。

## 提交

- 本次改动随提交推送到 `origin/main`，提交信息含 `Closes #17`。
