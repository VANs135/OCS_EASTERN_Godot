# Issue #10 完成说明（SMO-07 跟随撤退与逐堆额外损失）

- 基线：`0ef4823`（main，含 #9），Godot `4.7.2`。
- 对照：Web `91ddd26f` 的 `combat-interaction.ts::resolveRetreats`、`battle.ts::canJoinRetreat/resolveRetreat`、
  `CombatPanel.vue` 跟随与额外损失段、`workbench-combat-model.ts::combatTagalongCandidates/combatExtraLossPreview`。

## 实现

- 规则层 `scripts/rules/series/actions/combat_actions.gd`：
  - `retreat_plan(context)` 增加 `followers`：按 9.12d 列出当前待撤方**未参战战斗单位 / 编内卡车**
    （须与仍能走路的参战撤退单位同格；编内卡车须同格有战斗单位；飞机与非战斗运输点排除），
    各自给出合法落点与引擎后果；无合法落点标 `joinable=false`。
  - `retreat_extra_loss(context, paths, tagalongs)`：只读预演 9.12e。按**起始格堆叠**分组；
    只要该堆有任一撤退路径在进入敌方 ZOC 前已 DG，则该堆触发 1 点额外损失，列出该堆
    「撤退后仍 DG 且未被消灭」的合格承受者；无触发返回空组。
  - `_apply_retreat_work` 增加延后额外损失模式与 `extraLossTrigger` 统计（旧单件 `choose_retreat_path`
    保持原行为）。
  - `retreat_commit(context, paths, tagalongs, extraLossTakers)`：
    - 整方一次性校验参战单位 + 已加入跟随者；跟随者必须是规则层合法候选且可加入；任一未选齐/路线失效
      整方不落盘；已加入跟随者必须明确选自己的落点。
    - 校验每个触发堆叠都显式选择了合格承受者：缺失返回 `retreat-extra-loss`，选到错误方 / 非 DG /
      非本堆单位同样拒绝；整方在落盘前全部校验完。
    - 落盘后每堆只扣 1 步且只扣到所选承受者；无触发堆叠不扣步；重复确认在待办清空后不能再次落盘。
- 运行时与会话：`land_combat.gd` 增加 `retreat_extra_loss`，`retreat_paths` 透传 `tagalongs` 与
  `extraLossTakers`；`match_session.gd` 的 `combat-retreat-paths` 同样透传。
- 共享交互 `scripts/view/series_ui/series_retreat_ui.gd`：
  - 跟随者：候选名单、加入/退出、加入后成为当前选点单位并可走不同落点；
    不可跟随 / 无合法落点给拒绝反馈；`refresh` 移除失效跟随者并回报 `droppedFollowers`；
    退出时清其暂选。
  - 额外损失：`set_extra_loss` 按堆同步候选并清除失效承受者（回报 `cleared`）；
    `choose_extra_taker` 点选（错误方 / 非候选拒绝）；未选齐时 `validate`/`confirm_command`
    返回 `retreat-extra-loss` 并列出未选堆叠，绝不隐式取首枚；`extra_rows` 逐堆投影；
    无触发时整段为空、确认命令不带承受者。
  - 确认命令扩展为 `{type: "combat-retreat-paths", paths, tagalongs?, extraLossTakers?}`。
- 斯摩棱斯克 `works/smolensk/view/table.gd`：
  - 撤退窗加入「9.12d 可跟随单位」开关组与「9.12e 额外损失」逐堆承受者按钮组；
  - 跟随者加入/退出、落点选择、悬停预览与三色高亮沿用 #9 共享流程；
  - 每次选点/改点/改跟随名单后重算额外损失并自动清除失效承受者并提示；
  - 未选承受者确认被拒且不落盘；确认成功后一次落盘并清理旧状态。

## 验收对照

- 两名可跟随对象走不同落点：`series_ui_flow_cases.gd::_retreat_followers_extra`、
  `smolensk_ui_flow_cases.gd::_retreat_followers_flow`（fol-1 / fol-2 分别落不同格，编内卡车独立选点）。
- 两堆都触发各自列出承受者、同堆多名合格者点选、未选齐不可提交：
  `smolensk_ui_flow_cases.gd::_retreat_extra_two_stacks`（02.01 堆 3 名合格者、02.00 堆 1 名）；
  宿主移出已选承受者后重新校验见 `_retreat_followers_flow`。
- 无触发跳过、错误方 / 失效候选 / 重复确认不多扣步：`_retreat_attacker_multi`（无触发）、
  `_retreat_extra_two_stacks`（运行时错误方与重复确认）、`_retreat_followers_flow`（失效承受者）与
  `_retreat_rule_atomic` / `_retreat_stale_feedback`（#9 同流程联测）。

## 验证

- `series_ui_flow_cases.gd`：`298/298`；`smolensk_ui_flow_cases.gd`：`312/312`；`series_ui_cases.gd`：`239/239`
  （含动作规划/会话/运行时合并批次 `2058/2058`）
- 战斗/撤退/联动/堆叠批次：`790/790`
- 规则/流程/机场/供油/整备/地形批次：`1820/1820`
- 共享 UI 禁用词扫描 0 违规；`works/smolensk/view/table.tscn` 无头启动退出码 0。
- 说明：全量 21441 条未整跑；同局面对照截图/短录屏未产出。

## 提交

- 本次改动随提交推送到 `origin/main`，提交信息含 `Closes #10`。
