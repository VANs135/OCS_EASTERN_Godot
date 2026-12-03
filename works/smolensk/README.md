# 斯摩棱斯克专规集

本目录使用 Smolensk Living Rules 1.1 与 OCS v4.3。规则表和用到的地图数据摘自旧版斯摩棱斯克数据库，来源文件与版本见 `data/rules.json` 的 `source`。以后更新时按来源文件核对相应数据，并跑同条款的回归用例。

## 原生入口

直接打开「斯摩棱斯克 · 维捷布斯克」原生场景，执行一个玩家回合。界面沿用旧项目 v32 的 44px 图标带、22px 状态底行、左上格信息盒和 52px 算子条。移动使用左侧浮窗，补给和战斗使用右侧方角玻璃窗。支持直接进入场景。

```powershell
& 'E:\godot\Godot_v4.7.2-stable_win64_console.exe' --path . 'res://works/smolensk/view/table.tscn'
```

- 选格查看堆叠，先选择算子再点目的地，确认后才落位和扣 MP。非腿机动战斗单位需从盘上补给或编内卡车付油。地图点选补给源后，按「支付完成」才扣点。
- 补给阶段显示追溯结果，断补堆叠可支付盘上补给或掷损耗。战斗可选相邻参战单位、双方行动值单位与补给源，按通规 CRT 结算并选择推进。
- 战斗判为撤退时可逐单位选择、预览和确认合法路线。补给阶段可用缓存临时覆盖首次断补 HQ 与其所及的合格单位。缓存弹药与普通补给混付支持按通规表降列，尚待接入炮击会话。已可用原生盘面核验飞机任务目标、出场航程和机型限制，火炮计划可结合通规炮击取表。空军出击、炮击落盘、撤退堆叠及随队例外、存档与其余七个原生剧本的回合驱动仍待接入。额外战斗步损当前按堆叠顺序分配。

## 接口

开局加载 `rules/ruleset.gd`，调用 `compile(options, scenario_overlay, series_tables)`。三个参数均可省略。成功结果的 `value` 可交给通规 `CompiledRuleset.veto`。作品数据及已确认的可选规则分别在 `value.provides["smolensk.ruleData"].value` 和 `value.provides["smolensk.options"].value`，装配后只读。

| 模块 | 管理的裁定 |
| --- | --- |
| `map_rules.gd` | §1.1–1.5、§2.1a 的安全边缘、轨距容量、工事、地图外盒、天气和补给源关闭 |
| `reinforcements.gd` | §1.6、§2.1、§3.1、§3.3c、§3.6 的掷表、落点、补员、撤收和随机事件 |
| `soviet_rules.gd` | §2.2、§3.2a 的空军任务，以及 §2.3–2.4 的边防团、前线预备队、炮兵和动员 |
| `axis_rules.gd` | §3.3–3.5 的治安、编队整编、装甲集群和一次性建造标记 |
| `options.gd` | §4 的可选规则和剧本首回合移动力修正 |
| `victory.gd` | §5 的控制、提前决胜、最终胜负及维捷布斯克入门剧本胜负 |

规则以 `axis`、`soviet` 为阵营键，日期用 `YYYY-MM-DD`，格号用 `NN.NN`。调用方提供轨道连通、地形、格邻接、补给追溯、行动阶段和单位属性。计算器返回裁定或计划，由调用方应用到盘面。装甲集群分界线和装甲集群补给可独立选择，默认值沿用旧版。

## 作品数据库

主工程的本机地图与算子素材放在 `local_assets/smolensk/`。运行时优先使用 `OCS_SMOLENSK_ASSETS` 指定的路径，其次查找主工程内的素材，再检查同级 Web 项目。

`data/source/` 保留旧项目 `src/data` 的 18 个 JSON，版本、整库指纹及各文件 SHA-256 见 `data/source-index.json`。旧版通规表也随源库保存以便校对，运行时结算使用 OCS 通规表。斯摩棱斯克专规所需的数值继续从整理后的 `data/rules.json` 读取。地图和算子从同级 Web 项目的 public 目录加载，沿用旧版格心标定和正反面图。Web 目录布置不同时，运行原生场景前用 OCS_SMOLENSK_ASSETS 指向该 public 目录。单个资源缺失时回退至原生绘制，源贴图仍保存在 Web 项目。

- `data/catalog.gd` 的 `load_catalog()` 读取地图、地形表、单位、到达卡、辅助卡和初设。返回值含单位及编队的 ID 索引，还有实有格、邻接、图内格边及地图边缘引入线。两方原表中的 14 项中性算子共用 ID，读取索引时沿用旧版的首条记录。
- 用 `scenario_data(catalog, scenario_id)` 读取一个剧本。剧本 ID 见 `scenarios/registry.json`。返回的 `scenario` 保留当前剧本设置，`setupEntries` 按旧库的初设继承和印表顺序给出，`sharedSetupScheme` 提供初设来源对缺省字段的设置。
- 地图索引使用 `NN.NN`，保留真 `.00` 边格。旧库格号可用 `data/map_data.gd` 的 `normalize_hex` 转换。入门剧本 `00-vitebsk` 沿用旧库列出的 267 个活动格。

## 接入对局时

- 剧本提供到达日程与初设、地图范围、起始天气、胜负配置及开局标记库存。战役用 `standard`，两个短剧本用 `short`，维捷布斯克用 `intro`。检查入门剧本小胜时传入苏方抽象补给追溯回调。
- 回合驱动在相应窗口调用模块。移动、战斗、铁路和炮击仍走 OCS 通规。补给缓存的 §1.7 初始数量与特殊补员来源已登记。维捷布斯克已接 Forage 续补，炮击的 Shells 结算可通过 rules/supply_cache.gd 核算。
- `tests/cases/smolensk_rules_cases.gd` 由项目回归入口自动加载。用例覆盖裁定、日期边界和数据装配。数据用例由同一入口自动加载。登记表的八个剧本均已导入。原生试运行从入门剧本包读取初设与范围。
