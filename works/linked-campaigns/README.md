# 两套联动的接入与验收

会话入口是 `scripts/session/linked_campaigns.gd`。`prepare(map_id, opening_id, seed)` 返回封版盘面、已编译规则和设置索引，`next_weather(state, date, prescribed)` 返回新的天气状态与按区记录的骰序。两套联动分别编译自己的 §4.1 作品层，戈梅利–基辅另叠剧本层。会话层组合各作服务。同一世界格可按任一作的印刷格查询，调用时注明地图组。空军任务的基地、目标格对应 baseGroup、missionGroup。飞机转场后以 originGroup 保留所属作品，任务资格仍按所属作品裁定。旧调用省略 originGroup 时沿用基地所属组。

术语及规则差异见 [三作专规对照](../../docs/ttw-规则资料.md)。

## 地图封版

| 装配 ID | 封版 | 几何核对 |
| --- | --- | --- |
| `tfb-ttw` | v1.11-202611301112，17,112 格、51,340 边 | TFB C10.1 与第三冬 A10.35 均为 M10.69。接缝只用实际格边。AGS 停用，AGN 保留，在实际外缘上才裁定图外补给。 |
| `ttw-crimea` | v1.4-202611301112，10,709 格、32,214 边 | 赫尔松 F6.34 与 D14.03 均为 M76.34，F7.34 对应的真实河障仍为第聂伯河。 |

克里米亚旧 `06-link-ttw/map_link.json` 的 216 对把重叠行反向。采用最新封版随格保存的原版来源，旧表仅作差异记录。当前数据保留封版的图内、图外、格边和地形字段，缺少正式初设时仍可核验独立事实。重建输入为本机原始封版目录。

```powershell
python works/linked-campaigns/data/import_maps.py 'D:/war game/OCS各作数据库'
```

## 已接入

- TFB＋第三冬以 TFB §4.1 为依据。验证编队留域、补员与 SP 归属、跨组铁路扣目的地图的铁路容量、战略铁路 10 RE 及城市损失折减、RVGK Ready 转运、独立天气和各自判胜。戈梅利–基辅依据 TFB 剧本册第 26–27 页，已录入首回合、编队跨组上限、航空队任务和炮兵轰炸留域、RVGK 停用及专项计分。06 联动回合机与专属判定已落在 `works/linked-campaigns/rules/gomel_kiev.gd` 与 `runtime/gomel_kiev_campaign.gd`（见下条），其余限制与时间表仍需接入盘面。
- `prepare("tfb-ttw", "gomel-kiev", seed)` 装配 284 条地面初设（含 3 枚面朝下放置的游击队）、38 架图上飞机、5 架图外飞机、9 枚死堆、2 枚航空集团军 HQ 标记 2nd/16th 与 5 枚留池游击队，以及剧本专属增援和目标。印刷 A/B 格号指第三冬，C/D 格号指 TFB。图上算子随初设记录保留地图组。
- 06「戈梅利–基辅攻势」联动后端已接（L3，仅 `works/linked-campaigns` 层，不改 L1/L2）：`rules/gomel_kiev.gd`（拼接世界格/印刷分图换算、可玩区 1,330 格（世界矩形列 58–95 行 52–86）、普里皮亚季河（TTW B6.33 至 TFB C58.14）西北目标区 97 格——以真实 major river 连通分量作阻断、沿 Map A 西缘洪泛出河西侧后截取 Bxx.33 行以北即世界行 ≥ 67、轴心装甲师死堆口径（排除 20 PG、炮兵与 Organic Truck）、到达渠道落点/目标（1 Ukr/1 Belo Front HQ 当前格、第三冬军级 HQ 或 Map A 西缘 A58.18–A58.35、任一苏军空军基地）、游击队奇数日期判定、胜负 facts 组装）；`runtime/gomel_kiev_campaign.gd`（在 `prepare` 结果上装配 284 地面/38 在盘飞机/5 图外/9 死堆/3 面朝下游击队/5 池/2 标记；14 处空军基地、10 处初设补给堆、8 条铁路端点、Map A 西缘 18 格；13 回合 1943-09-26 至 1943-11-05；方面军姿态第 3/6 回合与弹幕初始 Ready / Track 第 6 格、9 回合冷却；`end_player_turn` 按先手→后手→天气回调推进，姿态计时 +1、第 6 回合 1st Belorussian 弹幕就绪、第 9 回合 1943-10-22 撤编 `Sov 6 Gd AT Bde`、第 13 回合终局；到达结算按四渠道校验落点/容量并记 SP 与 Truck Point，到达算子按单调 `arrivalSeq` 分配唯一 id（撤编后不覆盖既有到达单位），缺本地定义的到达算子按占位落盘并标 `definitionMissing`；苏军两图组各 1D6÷3 送本组方面军 HQ、轴心两图组各 1D6 合计÷4 送 HQ/基辅/戈梅利；5 Oct/19 Oct/1 Nov 特殊补员记 2D6 并标 `tableLookupPending=true`；游击队在奇数日期回合可原地翻开 1 枚在盘未激活（面朝下）游击队（§3.7b，不从 5 枚留池生成或扣池）；基辅 5 格/Gomel 最后通过者、死堆装甲师 VP、8 战斗 step 西缘离场 VP、无苏军位于西北目标区 +1 VP 与净分三档终局，终局 `label` 按 `objectives.bands.level` 匹配（平局 `winner=draw`）。06 开局计分：苏军死堆 4 个装甲师 2 VP、轴心 Gomel 1 VP；初设面朝下的游击队落 D1.04（世界格 M63.72）位于西北目标区内，故轴心开局不得该 1 VP。
- 06 诚实遗留：06 目录保持 `locked`、无共享对局/动作链/UI 入口与 L3 投影（仅后端回合机，按克里米亚 06 先例）；苏军特殊补员 2D6→算子类别表与轴心可变补员表未编码（仅记录骰点/到期）；到达 ref 中 `Sov 193 Rifle Div`、`Sov 237 Rifle Div`、`Sov Yak.7b`、`Ge 2.Pz II-3 Pz Bn`、`Sov 68 Gd Rifle Div`、`Sov 1454 SU Bn` 等在 TFB `counters.json` 无精确定义，到达时以占位算子落盘并标 `definitionMissing`；图外空军基地（距西界 20 格/免费整备/无限容量/不可空战）、Kessel HQ、KG 标记、要塞单位、Truck Extenders、Reserve/Rail Cap、跨图组 MUF 与 Luftflotte 限制等目前仅作 runtime 配置/记账，不阻断共享动作层；轴心补给落点仅校验 HQ/Kiev/Gomel 格，未收窄到 Trace 或本方控制；`end_player_turn` 完整回合推进返回新状态（与 `january_campaign.gd` 同口径），未回写调用方旧字典。
- 第三冬＋克里米亚以 Crimea v1.1 §4.1 为依据。验证 1 月开局 A–D 与 F 的独立天气、第 17 集团军留域、三师转隶、赫尔松断补、敖德萨盒停用、塞港撤运配额与额外 VP。1 月 26 日装载合并稿的 1,068 条初设单位、120 条飞机初设及 146 个增援块。9 月 26 日仍待合并初设。
- 调用 `prepare("ttw-crimea", "january", seed)` 可读 `openingData`，内含初设、按日期索引的增援、胜负配置、初始控制与转入 F 图的单位。`crimea_opening.gd` 另载 `january_unit_values.json`（按 OCS v4.3 §3.2–3.3 及第三冬开场包/克里米亚源 profile 归一后的 `combat/re`）与 `january_initial_control.json`（第三冬 02 的 211 格开局控制，映射为世界格 `openingData.initialHexControl`）。`openings.json` 的 `ttw-crimea/january` 与 `tfb-ttw/gomel-kiev` 同口径登记 `scenarioId=06-sword-of-damocles`、`end=1944-04-26`、`turns=27`、`firstSide=soviet`；06 的独立剧本入口按 `linkedOnly` 返回 `crimea:linked-scenario`，不另配独立入口。固定格按当前封版拓扑投影。刻赤以已冻结状态开始，首回合使用预设天气。
- 06「达摩克利斯之剑」联动后端已接：`rules/sword_of_damocles.gd`（L3 纯判定：首回合禁补给/补员骰、UR 三旅与随行工兵/机枪旅的放置/移除/步损顺序、Regrouping+固有 Level-1 Hedgehog 防御收益、UR 被消灭后按 §12.8e 成功 Breakout 骰排未来回合轨、塞瓦斯托波尔双格 +2 VP 与 5.0/5.0b 终局）、`rules/january_victory.gd`（L3 第三冬 5.0a VP 来源台账：读取 `prepare` 注入的 `ttwScoring`，按 06 的 14 条 `vpSources` 记起始 2 VP/基辅预记、1 Feb 第聂伯河邻格与尼科波尔、地图边缘 4 RE 军级、五城终局控制（预记基辅失守扣回）、罗马尼亚投降、HQ 歼灭与可选 58 装甲军）、`rules/arrivals.gd`（L3 增援到达表：印刷 channel → 落盘类别、落点校验、未登记/需裁决 channel 的显式拒绝）与 `runtime/january_campaign.gd`（L3 回合机：在 `prepare` 结果上装配 1,068 地面/120 飞机/257 标记条目与空军基地/环形工事/13 个有效铁路端点/补给点/预备队计数，初始化双方铁路海运容量与塞港 4 点损伤、第四乌克兰 Regrouping 与滨海方面军首回合 Offensive、两栖/炮击准备/滩头标记，驱动先手→后手→整回合、天气回调、到达待办与到达结算、苏军回合末清整 VP 台账、终局控制 VP 结算、UR 随行旅回位/移除、突围返回到期队列与终局）。`prepare` 后的 `openingData` 与 `data-loaded` 保持数据层口径；06 仍未配独立入口与实盘动作/UI 接线。
- 项目回归自动加载 `tests/cases/linked_campaign_cases.gd`、`tests/cases/crimea_data_cases.gd` 与 `tests/cases/gomel_kiev_campaign_cases.gd`，验证格边、分区天气、1 月开局数据装配、06 联动回合机（含 27 回合确定性推进、专属事件与 14 条 VP 来源台账）及 TFB 06 联动回合机（1,330 格可玩区、97 格西北目标区、13 回合 1943-09-26→1943-11-05 推进、到达四渠道、补给骰、补员日期、游击队奇数日期激活、姿态/弹幕计时、撤编、计分与终局）。

## 正式开局验收

1. 补齐 TFB 两个大战役起点及第三冬—克里米亚 9 月开局的合并初设和到达。戈梅利–基辅已有初设记录，克里米亚 1 月已使用合并初设中确认的转隶位置。
2. 在两套联动的回合驱动中接入动作判定、区域运力台账、天气、各自的胜负结算和时序特例。06 已接回合机后端、分图天气回调、区域运力初值、增援到达结算、专属事件与第三冬 5.0a 14 条 VP 来源台账；06 的地面/空军动作接入（走动作链与 L3 投影）与可玩界面仍未接。

- 06 当前未接项：`january_campaign.gd` 做联动回合/事件状态机、增援到达结算与 VP 台账，尚不提供 06 的地面移动/战斗/空军/补给补员动作与 L3 投影；VP 台账已按 `objectives.vpSources` 逐项记起始 2 VP（预记基辅）、定时清整、终局城市、投降、HQ 损失、地图边缘与可选 58 装甲军，塞瓦斯托波尔双格 +2 在终局由 `hexControl` 折算；`set_victory_inputs` 保留为人工覆盖（manual）旧接口。06 的独立剧本入口按 `linkedOnly` 设计不另配，待在联动会话宿主开放其可玩界面。
- 06 增援到达口径（L3，`rules/arrivals.gd` + `arrival_blocks`/`settle_arrivals`）：印刷 channel 只决定落盘类别——`any front hq` 只认苏军**方面军级** HQ 格、`any army or army group hq` 只认轴心**集团军/集团军群级** HQ 格（级别按算子名 `hq_level` 判：军级/空军/合成司令部不合格；Hungarian maps A/B 变体另限 A/B 图上的 HQ 格，越图按 `link:06-arrival-panel` 拒）、`any airbase`/`any air base` 落本方空军基地格并按 §14.2a 等级 +4 查活跃机数、`available` 落预备队计数或离图待入场池、`rvgk 1 or 2` 由玩家指定 RVGK-1/2 盒、`Sevastopol` 落 F10.03/F10.04 且须本方控制、`add to dead pile` 直接进死亡堆、`withdraw` 按条目类别撤除同 ref 的在场条目并记撤离台账（地面：`units` 置 `hex=""`/`status="withdrawn"`；飞机：在盘 `aircraft` 同法、在池 `airPool` 移出池；标记：从盘面 `markers` 移除；1944-04-01 的 8th Air Army 块即第三冬苏军 OOA 第 3–4 页的 Withdraw 8th Air Army (4th Ukr) Air Units：8th Air Army HQ Marker + 6 IL.2 / 2 La.5 / 1 La.5 Gd / 3 Yak.7b / 1 Yak.9，撤盘面 marker 与池中 4 IL.2 / 2 La.5 / 1 La.5 Gd / 3 Yak.7b / 1 Yak.9 共 12 项，同 ref 余下条目（含死堆里 2 架 IL.2）记 `not-in-play`）；`variable`（1944-03-05 轴心 113 Inf Div/1 Mtn Div）与可选规则 4.1 的 `Lviv or within 10 hexes…` 块尚无裁决口径，结算时按 `link:06-arrival-variable` / `link:06-arrival-optional` 显式拒绝而不是静默落盘。条目按算子类别分流：`category=air` 走本方空军基地、落 `aircraft` 并计入 §14.2a 容量（只有飞机条目的块把 `hex` 直接当基地格，飞机+地面的混合块另由 `airHex` 指定基地格；给 HQ 或非本方基地格按 `link:06-arrival-airbase` 拒）；`category=special` 标记落盘面 `markers`、不进 `aircraft` 也不占基地容量（1 月到达表中已无此类条目：1944-04-01 的 8th Air Army HQ Marker 实为撤编，走 `withdraw`）；其余落 `units`。`inPlay` 只看同一 ref 是否已在**合并初设盘面**（`setupRefs`：初设地面单位 + 已落盘飞机，不含离图池），所以异日同 ref 的飞机再次到达是独立架次照常落盘（1944-02-05 IL.4、1944-02-19 与 1944-03-22 Yak.9、1944-02-08 与 1944-03-05 Li.2 均各落 1 架），基地容量也只计本块实际落盘的飞机条目；初设重叠的 89 个 ref 仍按「已由初设吸收」跳过并留痕。首回合 5 个撤离块所列 11 枚（77/137/193/279 Rifle Div、417 Rifle Div、238 Tk Bde、8/9/10/16/17 Gd Tk Bn）均不在合并初设盘面，结算为无操作并逐条记 `not-in-play`。06 尚无阶段机，到达只按「当前日期 + 当前行动方」放行，增援阶段硬闸门随阶段机一起补。
3. 分别验证 TFB 两个战役起点、戈梅利–基辅、克里米亚 1 月和 9 月起点的实盘首回合与存档。天气、初设与位置对照使用上表封版坐标。
