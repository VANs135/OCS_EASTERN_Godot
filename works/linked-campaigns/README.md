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

- TFB＋第三冬以 TFB §4.1 为依据。验证编队留域、补员与 SP 归属、跨组铁路扣目的地图的铁路容量、战略铁路 10 RE 及城市损失折减、RVGK Ready 转运、独立天气和各自判胜。戈梅利–基辅依据 TFB 剧本册第 26–27 页，已录入首回合、编队跨组上限、航空队任务和炮兵轰炸留域、RVGK 停用及专项计分。该开局的其他限制与时间表仍需接入盘面。
- `prepare("tfb-ttw", "gomel-kiev", seed)` 装配 281 条地面初设、38 架图上飞机、5 架图外飞机，以及剧本专属增援和目标。印刷 A/B 格号指第三冬，C/D 格号指 TFB。图上算子随初设记录保留地图组。
- 第三冬＋克里米亚以 Crimea v1.1 §4.1 为依据。验证 1 月开局 A–D 与 F 的独立天气、第 17 集团军留域、三师转隶、赫尔松断补、敖德萨盒停用、塞港撤运配额与额外 VP。1 月 26 日装载合并稿的 1,068 条初设单位、120 条飞机初设及 146 个增援块。9 月 26 日仍待合并初设。
- 调用 `prepare("ttw-crimea", "january", seed)` 可读 `openingData`，内含初设、按日期索引的增援、胜负配置、初始控制与转入 F 图的单位。`crimea_opening.gd` 另载 `january_unit_values.json`（按 OCS v4.3 §3.2–3.3 及第三冬开场包/克里米亚源 profile 归一后的 `combat/re`）与 `january_initial_control.json`（第三冬 02 的 211 格开局控制，映射为世界格 `openingData.initialHexControl`）。`openings.json` 的 `ttw-crimea/january` 与 `tfb-ttw/gomel-kiev` 同口径登记 `scenarioId=06-sword-of-damocles`、`end=1944-04-26`、`turns=27`、`firstSide=soviet`；06 的独立剧本入口按 `linkedOnly` 返回 `crimea:linked-scenario`，不另配独立入口。固定格按当前封版拓扑投影。刻赤以已冻结状态开始，首回合使用预设天气。
- 06「达摩克利斯之剑」联动后端已接：`rules/sword_of_damocles.gd`（L3 纯判定：首回合禁补给/补员骰、UR 三旅与随行工兵/机枪旅的放置/移除/步损顺序、Regrouping+固有 Level-1 Hedgehog 防御收益、UR 被消灭后按 §12.8e 成功 Breakout 骰排未来回合轨、塞瓦斯托波尔双格 +2 VP 与 5.0/5.0b 终局）、`rules/january_victory.gd`（L3 第三冬 5.0a VP 来源台账：读取 `prepare` 注入的 `ttwScoring`，按 06 的 14 条 `vpSources` 记起始 2 VP/基辅预记、1 Feb 第聂伯河邻格与尼科波尔、地图边缘 4 RE 军级、五城终局控制（预记基辅失守扣回）、罗马尼亚投降、HQ 歼灭与可选 58 装甲军）与 `runtime/january_campaign.gd`（L3 回合机：在 `prepare` 结果上装配 1,068 地面/120 飞机/257 标记条目与空军基地/环形工事/13 个有效铁路端点/补给点/预备队计数，初始化双方铁路海运容量与塞港 4 点损伤、第四乌克兰 Regrouping 与滨海方面军首回合 Offensive、两栖/炮击准备/滩头标记，驱动先手→后手→整回合、天气回调、到达待办、苏军回合末清整 VP 台账、终局控制 VP 结算、UR 随行旅回位/移除、突围返回到期队列与终局）。`prepare` 后的 `openingData` 与 `data-loaded` 保持数据层口径；06 仍未配独立入口与实盘动作/UI 接线。
- 项目回归自动加载 `tests/cases/linked_campaign_cases.gd` 与 `tests/cases/crimea_data_cases.gd`，验证格边、分区天气、1 月开局数据装配与 06 联动回合机（含 27 回合确定性推进、专属事件与 14 条 VP 来源台账）。

## 正式开局验收

1. 补齐 TFB 两个大战役起点及第三冬—克里米亚 9 月开局的合并初设和到达。戈梅利–基辅已有初设记录，克里米亚 1 月已使用合并初设中确认的转隶位置。
2. 在两套联动的回合驱动中接入动作判定、区域运力台账、天气、各自的胜负结算和时序特例。06 已接回合机后端、分图天气回调、区域运力初值、专属事件与第三冬 5.0a 14 条 VP 来源台账；06 的地面/空军动作接入（走动作链与 L3 投影）与可玩界面仍未接。

- 06 当前未接项：`january_campaign.gd` 只做联动回合/事件状态机与 VP 台账，尚不提供 06 的地面移动/战斗/空军/补给补员动作与 L3 投影；VP 台账已按 `objectives.vpSources` 逐项记起始 2 VP（预记基辅）、定时清整、终局城市、投降、HQ 损失、地图边缘与可选 58 装甲军，塞瓦斯托波尔双格 +2 在终局由 `hexControl` 折算；`set_victory_inputs` 保留为人工覆盖（manual）旧接口。06 的独立剧本入口按 `linkedOnly` 设计不另配，待在联动会话宿主开放其可玩界面。
3. 分别验证 TFB 两个战役起点、戈梅利–基辅、克里米亚 1 月和 9 月起点的实盘首回合与存档。天气、初设与位置对照使用上表封版坐标。
