# Issue #12 完成说明（SMO-09 整备付款优先命中补给站，退出后恢复普通选格）

- 基线：`4a9ff53`（main，含 #11），Godot `4.7.2`。
- 对照：Web `91ddd26f` 的 `src/stores/map-view.ts` L5973-L5992、
  `tests/stores/refit-pay-click.test.ts`、`tests/stores/aircraft-refit-single-entry.test.ts`。
- 原 Godot 入口：`works/smolensk/view/table.gd` 中 `_pick_hex` 的基地分支、`_open_refit`/`_refit_drawer`。

## 复现步骤（两端口径对照）

1. 进入飞机整备阶段，打开基地 A（回归夹具 `05.28`）的整备窗并勾选一架待整备飞机。
2. 确认选机进入付款步骤：地图铺出合法补给站高亮（整备基地 A 的 05.28 与含另一座基地 B 的 05.27）。
3. 点 05.27（同格有基地 B 与补给站）：Web 与现 Godot 都只把付款来源切到该站，基地 A 与已选飞机保持不变，
   不切到基地 B、不弹 B 的菜单。
4. 同格有两座补给站时：清单逐行可区分（槽位 `#1/#2`），地图点该格不默认取第一条，提示到清单选定。
5. 取消/返回选机退出付款后，再点 05.27 恢复普通选格（返回选机后再点则按普通基地切到 B）；取消不扣费。
6. 确认支付：只产生一次修订、只扣所选来源 1T，基地记为已整备并关闭窗口；再确认不产生第二次扣费。
7. 覆盖无来源（进入付款被拒、运行时报 `refit-supply`）、容量不足（选机上限、运行时 `refit-limit`、
   激活堆叠已满入口拒绝）、图外空军盒免费整备（不扣任何来源）。

## 实现

- 共享层新增 `scripts/view/series_ui/series_payment_ui.gd`（不引用作品或会话、不写权威状态）：
  - 付款选择态：`create/refresh/step_of/base_of/aircraft_ids/selected_source/selected_hex/is_payment_active`；
    接收调用方传入的基地、飞机、来源、费用、容量、免费标志与命令种类。
  - 选机：`toggle_aircraft` 按容量勾选/取消，名单外或超容量拒绝且不改选择；`enter_pay` 校验未选机、
    超容量、无来源/来源不足后进入付款；`back_to_select` 清来源退出付款。
  - 地图付款：`map_marks/highlight_hexes/same_hex_groups/sources_view/click_hex`。仅付款步骤且非免费时
    接管点击并恒消费；单站格切换付款来源且保持基地/飞机不变；非候选给“请选择高亮的补给站”反馈；
    同格多站返回 `choose` 并列出可付 id，不隐式取第一条；同格行标签带槽位可区分。
  - 来源清单：`select_source` 按 id 精确选定（含同格多站），清单外/不足拒绝。
  - 确认与取消：`confirm_command` 只在付款步骤/免费态放行，同一状态第二次返回 `payment:done`；
    取消 `cancel` 返回 `charged=false`、不产命令；`reopen` 供运行时拒绝后回滚确认标记；
    `summary` 汇总步骤、基地、飞机/容量、费用、来源行、阻挡原因与按钮可用性。
  - 免费整备：`free=true` 时无来源也可确认，不高亮地图、不接管地图点击、`charged=false`、命令不带来源字段。
- 斯摩棱斯克视图 `works/smolensk/view/table.gd`：
  - 新增 `_refit_state`；打开整备先进入「选机」步骤（`PaymentUI.create` 传入基地、空飞机名单、
    容量、运行时合格来源、费用 1T、`refit-base`）；选机确认走 `PaymentUI.enter_pay` 进入「付款」。
  - `_pick_hex` 在 `air-refit` 且共享付款态仍激活时**优先**走 `PaymentUI.click_hex`，消费点击并更新来源；
    取消/确认后共享态失效，同格恢复普通选格/基地处理。
  - `_refit_drawer` 两步步骤条：选机步骤勾机并“确认整备”；付款步骤显示已选机、费用、来源清单
    （同格多站逐行区分）、高亮提示、返回选机/取消/确认支付；确认成功清空整备态、记“整备完成”并关闭窗，
    基地刷新为本阶段已整备。
  - 所有既有清理点（`_dismiss`、`_inspect_hex`、`_show("")`、撤销、切换行动）同步清理 `_refit_state`；
    `_render` 投影共享付款高亮（候选格 `reach` + `payment_hexes`，选中来源格设为地图选中格）。
  - 图外空军盒 `_refit_air_box` 改用共享免费模型（`free=true`、`commandType="refit-air-box"`）确认后提交。
  - 运行时未改：来源合格性、容量、图外免费整备仍由 `refit_block_reason/refit_candidates/refit_capacity/
    refit_payment_sources/refit_base/refit_air_box` 判定。
- 测试：
  - `tests/cases/series_ui_flow_cases.gd::_payment_flow`：共享层独立用例（选机容量、进入付款、地图单站切换、
    同格多站显式选、非候选消费、确认一次/防重复、取消不扣费、返回选机、无来源、容量不足、来源不足、
    图外免费、两套夹具不同阵营/任意基地标识的通用来源模型、刷新回退）。
  - `tests/cases/smolensk_ui_flow_cases.gd::_refit_payment_flow`：真实接入（基地 A 与含基地 B 的补给格、
    同格多站清单区分、取消/返回选机后普通选格、无来源、容量不足与运行时拒绝、图外盒免费整备）；
    `_source_guards` 增加支付模型接线守卫。
  - `series_ui_cases.gd` / `series_ui_flow_cases.gd` 共享层文件清单加入 `series_payment_ui.gd`（共 14 个注册共享 UI 文件）。

## 验收对照

- 点含基地 B 的合法补给站只换付款来源、A 与已选机不变、不弹 B 菜单：
  `smolensk_ui_flow_cases.gd::_refit_payment_flow`（②）与共享 `_payment_flow`（单站点击）。
- 同格多站可区分；退出付款后同格按普通机场/普通选格处理；取消不扣费、确认只扣一次并刷新：
  共享 `_payment_flow`（同格分组/标签/choose/精确选）与真实接入 `_refit_payment_flow`（②③确认/取消）。
- 无来源、容量不足、图外免费整备；来源模型无需知道本作机场编号：
  共享 `_payment_flow`（⑤⑥⑦⑧）与真实接入 `_refit_payment_flow`（④⑤⑥）。
- 共享 UI 不引用作品或会话、不写权威状态：`series_ui_cases.gd::_shared_boundary`、
  `series_ui_flow_cases.gd::_boundary`、`smolensk_ui_flow_cases.gd::_source_guards` 与禁用词扫描。

## 验证

- `series_ui_cases.gd + series_ui_flow_cases.gd + smolensk_ui_flow_cases.gd`：`1086/1086`
- 合并回归批次（共享 UI、斯摩棱斯克运行时/规则/供油/堆叠/控件、整备规则）：`2800/2800`
- 脚本语法检查 `table.gd`、`series_payment_ui.gd`：exit 0、stderr 空
- 共享 UI 禁用词/引用扫描：0 违规（15 个共享 UI 文件）
- 真实场景无头冒烟：打开整备 → 选机 → 付款 → 点 05.27 切换来源 → 确认支付 → 退出后点同格回到普通选格，
  全程无脚本错误（`05.28` 飞机激活、`05.28` 来源未动、`05.27` 来源 -1T）
- 窗口模式同局面对照截图（`docs/ui-preview/`）：
  - `issue12-refit-pay.png`：付款步骤，整备窗显示步骤条/来源清单，地图高亮候选补给格，选中 05.27 来源。
  - `issue12-refit-exit.png`：退出付款后整备窗关闭，地图恢复普通选格态。
- 说明：全量 21441 条未整跑；未录制短录屏（以两张同局面截图替代）。

## 提交

- 本次改动随提交推送到 `origin/main`，提交信息含 `Closes #12`。
