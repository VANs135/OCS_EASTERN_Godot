# OCS v4.3 通规条款索引（由 tools/clause-coverage.ps1 生成，勿手改）

条款目录来自 `D:\war game\OCS各作数据库\通用规则PDF\OCSv43_Rules_CN.pdf` 的条文首行；
覆盖列由通规集 `scripts/rules/series/**/*.gd` 注释里的 `§` 引用实测得到。

条款 451 条，已引用 391 条，未引用 65 条。

| 条款 | 规则书标题 | 通规集模块 |
| --- | --- | --- |
| §1.0 | 比例 | — |
| §2.0 | 游戏流程 | — |
| §2.1 | 游戏回合 | — |
| §2.2 | 游戏流程概览 | exploitation_phase、fire_timing、ground_activity、reaction_phase |
| §2.3 | 游戏流程概述 | fire_timing |
| §2.4 | 同步操作回合 | ruleset、simulcast |
| §3.0 | 单位和标记 | — |
| §3.1 | 地面单位 | — |
| §3.1a | 移动类型。颜色表示地面单位的移动类型：步行 | — |
| §3.1b | 单位类型符号下，一个”轮子”表示半摩托化；两个” | — |
| §3.1c | 多单位编队(13.7)是指具有相同上级番号(如”第 | — |
| §3.1d | 一些地面单位的行动值下方有一个黄点。这些单位 | — |
| §3.2 | 战斗单位 | step_loss |
| §3.2a | 战斗类别。单位类型符号的颜色代表地面单位的战 | — |
| §3.2b | 战斗值在括号内的单位没有可攻击能力(见 | — |
| §3.2c | 行动值(AR)是对单位的领导力、训练、装备和凝聚 | — |
| §3.2d | 多军力战斗单位(通常是步兵师)的算子上印有团级 | step_loss |
| §3.2e | 系列规则所涵盖的特殊单位如下(具体游戏可能会 | — |
| §3.2f | 独立单位。任何既不属于多单位编队(3.1c)也不属于 | — |
| §3.3 | 非战斗单位 | airbase、ports、supply_dumps、transport_points |
| §3.3a | 补给点数(SP)代表位于某个地点的补给。一个 | supply_dumps |
| §3.3b | 运输点数有一个点数值，既显示其规模，也代表它 | transport_points |
| §3.3c | 港口、空军基地和环形工事无论规格如何，都可能 | airbase、ports |
| §3.4 | 舰船 | — |
| §3.5 | 飞机 | air |
| §3.6 | 游戏标记 | modes、step_loss |
| §3.6a | 补给标记。这些标记表示补给状态，如断补、部队 | — |
| §3.6b | 模式标记。它们分别代表预备模式、混乱模式、进 | modes |
| §3.6c | 天气标记。这些标记用于显示当前的天气条件、飞 | — |
| §3.6d | 回合和阶段标记。这些标记用来显示游戏当前的回 | — |
| §3.6e | 军力损失标记。用于显示多军力单位的军力损失 | step_loss |
| §3.6f | 编队标记。可使用这些标记来代替放置于地图外的 | — |
| §4.0 | 通用概念 | — |
| §4.1 | 取整规则 | rounding、ruleset |
| §4.2 | 小数 | rounding、ruleset |
| §4.3 | 效果的累计 | rounding、ruleset |
| §4.4 | 可攻击单位 | modes |
| §4.4a | 攻击单位(包括战斗和突袭)必须是可攻击单位 | modes |
| §4.4b | 处于战斗模式、且当前未标记为断补的可攻击单位 | modes |
| §4.5 | 控制区 | ruleset、zoc |
| §4.5a | 下列行动不可在一个敌方 | ruleset、zoc |
| §4.5b | 抵消 | zoc |
| §4.5c | ZOC | zoc |
| §4.6 | 团级当量 | stacking |
| §4.7 | 运输当量 | rail_transport、transport_points |
| §4.7a | RE | rail_transport |
| §4.7b | 如果一个单位在移动模式下的印刷 | rail_transport |
| §4.7c | 运输点数可以装载(并运输)与其点运输点数数值相 | rail_transport |
| §4.7d | 移动和运输。一个单位在同一个阶段内，不能使用 | transport_points |
| §4.8 | 堆叠 | constants、fog_of_war、reinforcement、ruleset、stacking |
| §4.8a | 超堆叠，是指在任何环节或阶段结束时，某一格内 | constants、reinforcement、ruleset、stacking |
| §4.8b | 堆叠顺序。一定程度上玩家可以按照自己的喜好以 | fog_of_war、ruleset、stacking |
| §4.8c | )。友方单位之间的国籍差异对堆叠没有影响(除非游 | stacking |
| §4.9 | 战雾 | fog_of_war、ruleset |
| §4.9a | 玩家永远不能检查敌方堆叠。然而，敌方玩家随时 | fog_of_war、ruleset |
| §4.9b | 在战斗中(包括常规战斗和突袭)，双方玩家都必须 | fog_of_war、ruleset |
| §4.9c | 在轰炸中，轰炸方玩家应展示其轰炸值的总值，并 | fog_of_war、ruleset |
| §4.9d | 在空战中，双方玩家应展示所有在场的飞机，以及 | fog_of_war、ruleset |
| §4.9e | 玩家通常会公开进行掷骰(例如”这是我的可变补员 | fog_of_war、ruleset |
| §5.0 | 模式 | modes |
| §5.1 | 受模式影响的单位 | modes |
| §5.2 | 模式限制概述 | modes |
| §5.3 | 主动与被动 | modes、reinforcement、replacement |
| §5.4 | 模式切换 | modes、reserve_markers、ruleset |
| §5.4a | 标记的限制。游戏专属规则中会对每一方可用的预 | modes、reserve_markers、ruleset |
| §5.5 | 战斗模式 | modes、replacement、ruleset |
| §5.5a | 战斗模式的单位无法使用铁路、空运和海运运输 | modes、ruleset |
| §5.5b | 单位必须在战斗模式下，才能转换铁路轨距(13.3f) | modes、ruleset |
| §5.5c | 补员单位和运输点数不能进入战斗模式 | modes、replacement、ruleset |
| §5.5d | 通过两栖登陆表(ALT，见 | modes、ruleset |
| §5.5e | 根据 | modes、ruleset |
| §5.6 | 移动模式 | modes、ruleset |
| §5.6a | 铁路、空运和海运运输均需采用移动模式。(例外 | modes、ruleset |
| §5.6b | 补员单位和运输点数的算子没有战斗模式的一面 | modes、ruleset |
| §5.6c | 通过两栖登陆表(见 | modes、ruleset |
| §5.7 | 预备模式 | ground_activity、modes、overrun、reaction_phase、reserve_markers、ruleset |
| §5.7a | 朝向。进入预备模式时，单位可以翻面，使算子的 | ground_activity、modes、overrun、reserve_markers、ruleset |
| §5.7b | 释放预备。被玩家”释放”的预备模式单位可在该玩 | ground_activity、modes、overrun、reaction_phase、reserve_markers、ruleset |
| §5.7c | 敌方 | ground_activity、modes、overrun、reserve_markers、ruleset |
| §5.7d | 接敌。在突袭或常规战斗中防御时，如果承受了任 | ground_activity、modes、overrun、reserve_markers、ruleset |
| §5.7e | 预备模式的单位不能使用铁路、空运和海运运输 | ground_activity、modes、overrun、reserve_markers、ruleset |
| §5.7f | 运输点数不允许进入预备模式。(例外：编内卡车可 | ground_activity、modes、overrun、reserve_markers、ruleset |
| §5.7g | 在任何移动环节结束时，处于预备模式内的单位都 | ground_activity、modes、overrun、reserve_markers、ruleset |
| §5.8 | 战略模式 | ground_activity、modes、ruleset |
| §5.8a | 敌方 | ground_activity、modes、ruleset |
| §5.8b | 补给。战略模式下的单位永远无法”吃图上补给” | ground_activity、modes、ruleset |
| §5.8c | 运输点数不能进入战略模式 | ground_activity、modes、ruleset |
| §5.8d | 战略模式的单位不能使用铁路、空运和海运运输 | ground_activity、modes、ruleset |
| §5.9 | 进击模式 | ground_activity、modes、overrun、ruleset |
| §5.9a | 获得进击标记的限制见 | ground_activity、modes、overrun、ruleset |
| §5.9b | 进击标记标有数字。这用于提醒玩家在堆叠内的单 | ground_activity、modes、overrun、ruleset |
| §5.9c | 获得进击标记后，单位如果有 | ground_activity、modes、overrun、ruleset |
| §5.10 | 混乱模式(DG) | ground_activity、modes、rail_conversion、ruleset |
| §5.10a | 进入 | ground_activity、modes、ruleset |
| §5.10b | DG | ground_activity、modes、ruleset |
| §5.10c | 运输点数不受 | ground_activity、modes、ruleset |
| §5.10d | DG | ground_activity、modes、ruleset |
| §5.10e | 工程兵与重建。铁路修理单位(13.3g)和具有工程 | ground_activity、modes、rail_conversion、ruleset |
| §6.0 | 地面移动 | — |
| §6.1 | 如何移动地面单位 | ground_activity、ruleset、terrain_cost、trace_path |
| §6.1a | 移动点数(MP)。根据地形移动效果表，每个单位每 | ground_activity |
| §6.1b | 移动力上限(MA)。一个单位的 | ground_activity |
| §6.1c | 如果在当前阶段内允许某个单位进行移动，即使该 | ground_activity |
| §6.1d | 某个单位能从 | ground_activity、ruleset、terrain_cost、trace_path |
| §6.1e | 堆叠中单位的 | ground_activity |
| §6.1f | 一个堆叠可以一起开始移动，然后在移动过程中 | ground_activity |
| §6.1g | 玩家不能让单位消耗一部分 | ground_activity |
| §6.1h | 某些模式中的单位 | ground_activity |
| §6.2 | 地形效果 | ground_terrain、ruleset、terrain_cost |
| §6.2a | 如果移动中的单位沿着一条连续的道路移动，则该 | ground_terrain、ruleset、terrain_cost |
| §6.2b | 根据地形表上的额外地形消耗(如”+3”)，将单位穿 | ground_terrain、ruleset、terrain_cost |
| §6.2c | 地面单位不能进入或穿越禁入的格和格边(除非使 | ground_terrain、ruleset、terrain_cost |
| §6.3 | 移动的限制 | overrun |
| §6.3a | 只有指定的玩家才能在给定的阶段中移动他的地 | overrun |
| §6.3b | 接敌。除非 | overrun |
| §7.0 | 反应阶段 | reaction_phase、ruleset |
| §7.0a | 在此阶段唯一可以行动的地面单位，是非阶段玩家 | reaction_phase、ruleset |
| §7.0b | 反应阶段中，轰炸和突袭的结算照常 | reaction_phase、ruleset |
| §7.0c | 非阶段玩家的舰船和激活的飞机均可在此阶段使 | reaction_phase、ruleset |
| §8.0 | 突袭 | overrun、reaction_phase、ruleset |
| §8.1 | 突袭的限制 | constants、overrun、ruleset |
| §8.1a | 移动中的单位每突袭一次便消耗 | constants、overrun、ruleset |
| §8.1b | 只有单位进入该格的 | overrun、ruleset |
| §8.1c | 单位不能使用道路或桥梁等地形来降低该格所需 | overrun、ruleset |
| §8.1d | 每次突袭都是对一个相邻的敌方格进行的。在 | overrun、ruleset |
| §8.1e | 无论战斗结果如何，任何单位在突袭时都不会获得 | overrun、ruleset |
| §8.1f | 如果攻击单位在突袭的战斗结果中，在一个或多个 | overrun、ruleset |
| §8.1g | 只有进行突袭的单位，才能与正在突袭中的堆叠一 | overrun、ruleset |
| §8.1h | 其他不进行突袭的友方单位可以位于进行突袭的 | overrun、ruleset |
| §9.0 | 地面战斗 | — |
| §9.1 | 战斗的限制 | combat_steps |
| §9.1a | 在战斗环节中，只有当前阶段玩家的单位才可以攻 | combat_steps |
| §9.1b | 攻击始终是自愿的，并且如果玩家愿意，他可以只 | combat_steps |
| §9.1c | 任何一个单位都不能拆分它的战斗值来攻击多个 | combat_steps |
| §9.1d | 攻击一个格时，将该格内的所有战斗单位视为一个 | combat_steps |
| §9.1e | 单位是否能攻击，取决于模式(处于战略模式和未 | combat_steps |
| §9.1f | 一个单位永远不能攻击移动规则(尤其见 | combat_steps |
| §9.1g | 当初始攻防比超出了战斗表范围，或者因横移导致 | combat_steps |
| §9.2 | 流程总结 | combat_steps |
| §9.3 | 地形与战斗表 | combat_terrain、ruleset |
| §9.3a | 单位必须能够移动进入被攻击的格。见 | combat_terrain、ruleset |
| §9.3b | 多种地形类型。有些格包含不止一种地形符号(如 | combat_terrain、ruleset |
| §9.3c | 地形对攻击和防御单位的效果，以及地形在战斗表 | combat_terrain、ruleset |
| §9.4 | 地形与单位的战斗值 | combat_terrain、compiled_ruleset、constants、ruleset |
| §9.4a | 对每个单位独立计算地形效果。(有些可能减半，有 | combat_terrain、compiled_ruleset、ruleset |
| §9.4b | 防御方玩家可以为每一个攻击中的堆叠选择一种 | combat_terrain、compiled_ruleset、ruleset |
| §9.4c | 防御方玩家还可以选择一种地形来修正防御堆叠 | combat_terrain、compiled_ruleset、ruleset |
| §9.4d | 如果地形效果有括号(如[x2]，等 | combat_terrain、compiled_ruleset、ruleset |
| §9.4e | 反坦克(AT)效果。攻击中的装甲或机械 | combat_terrain、compiled_ruleset、constants、ruleset |
| §9.5 | 补给与战斗 | combat_steps、combat_supply、combat_terrain、ruleset |
| §9.5a | 当被标记为断补时，拥有战斗补给的单位仍可攻击 | combat_steps、combat_supply、combat_terrain、ruleset |
| §9.5b | 战斗补给(见 | combat_steps、combat_supply、combat_terrain、ruleset |
| §9.6 | 行动值修正 | combat_steps、ruleset |
| §9.6a | 模式的修正。模式可能降低行动值 | combat_steps、ruleset |
| §9.7 | 确定攻防比 | combat_outcome、combat_rolls、combat_steps、ruleset |
| §9.7a | 战斗表中，每种地形类别都对应一个横行。玩家需 | combat_outcome、combat_rolls、combat_steps、ruleset |
| §9.7b | 攻防比仅限于战斗表中所列出的比值。如果攻防比 | combat_outcome、combat_rolls、combat_steps、ruleset |
| §9.8 | 奇袭 | combat_outcome、combat_rolls、combat_steps、ruleset |
| §9.9 | 战斗结算 | combat_outcome、combat_rolls、combat_steps、compiled_ruleset、crt、ruleset、table_loader |
| §9.10 | 结果与选项 | combat_outcome、combat_steps、ruleset |
| §9.10a | 选项结果中，可将撤退格数和损失军力数任意组 | combat_outcome、combat_steps、ruleset |
| §9.10b | 永远攻击方先结算，并在防御方决定要做什么之 | combat_outcome、combat_steps、ruleset |
| §9.10c | 如果攻击方已撤退，或无法完成所有选项，则防 | combat_outcome、combat_steps、ruleset |
| §9.10d | 当战斗结果同时包含选项和进击数字时，攻击方 | combat_outcome、combat_steps、ruleset |
| §9.11 | 军力损失 | combat_loss_order、combat_outcome、combat_steps、combat_terrain、ruleset、step_loss |
| §9.11a | 在 | combat_steps、ruleset |
| §9.11b | 以”L”开头，后加数字的战斗结果，必须作为军力 | combat_outcome、combat_steps、ruleset、step_loss |
| §9.11c | 军力损失的分配。在战斗中，AR | combat_loss_order、combat_steps、ruleset、step_loss |
| §9.11d | 军力损失的效果。损失了一点或多点军力的多军 | combat_steps、combat_terrain、ruleset、step_loss |
| §9.12 | 撤退及战后推进 | combat_steps、ruleset |
| §9.12a | 战斗表上的”DG”结果会强制所有防御单位立即进 | combat_steps、ruleset |
| §9.12b | MA | combat_steps、ruleset |
| §9.12c | 方向。双方玩家分别撤退自己的单位。撤退单位 | combat_steps、ruleset |
| §9.12d | 跟随。未参加战斗的战斗单位和编内卡车可以在 | combat_steps、ruleset |
| §9.12e | 敌方 | combat_steps、ruleset |
| §9.12g | 战后推进。如果所有防御方单位都被摧毁或撤退 | combat_steps、ruleset |
| §9.13 | 进击结果 | combat_outcome、combat_steps、ruleset |
| §9.13a | 被标记为进击的单位可以在之后的进击阶段(11.0) | combat_steps、ruleset |
| §9.13b | 在下列情况下忽略战斗表的进击结果 | combat_outcome、combat_steps、ruleset |
| §9.14 | 特殊战斗 | modes、ruleset、special_combat |
| §9.14a | 战斗值为零的单位。涉及战斗值为”零”的单位的战 | modes |
| §9.14b | 补给站。当敌方可攻击单位进入一个 | ruleset、special_combat |
| §9.14c | 运输点数。当敌方可攻击单位进入有 | ruleset |
| §9.14d | 延补队的崩溃。当一个可攻击单位进 | ruleset |
| §9.14e | 环形工事。当一个可攻击单位进入有敌方环形工 | ruleset |
| §9.14f | 空军基地。当敌方可攻击单位进入有空军基地的 | ruleset |
| §9.14g | 海军单位。当一个可攻击单位进入有敌方舰船的 | — |
| §9.14h | 港口。当一个可攻击单位进入有敌方港口的格时 | — |
| §10.0 | 轰炸 | barrage、barrage_resolution、fire_timing、ground_activity、ruleset、table_loader |
| §10.0a | 轰炸表。使用轰炸表对敌方战斗单位进行轰炸 | barrage、barrage_resolution、table_loader |
| §10.0b | 观察员的限制。”正确的观察员”，是指在目标格相 | barrage、barrage_resolution、ruleset、table_loader |
| §10.0c | 对设施轰炸表。使用此表对设施类的目标进行轰 | barrage、barrage_resolution、table_loader |
| §10.0d | 对混合目标格轰炸。一个格内通常会包含受不同 | barrage、barrage_resolution、table_loader |
| §10.0e | 轰炸限制和阶段。某些单位在特定阶段的轰炸有 | barrage、barrage_resolution、fire_timing、ground_activity、ruleset、table_loader |
| §10.1 | 火炮轰炸 | ruleset |
| §10.1a | 火炮轰炸的射程以格为单位计算。射 | — |
| §10.1b | 补给消耗。在进行一次火炮轰炸时需要消耗战斗 | ruleset |
| §10.2 | 空军轰炸 | — |
| §10.2a | 空军轰炸及阶段。在不同的轰炸环节 | — |
| §10.2b | 短程效果。如果执行轰炸的所有飞机都在它们基 | — |
| §10.2c | 空军轰炸没有补给消耗 | — |
| §10.3 | 海军轰炸 | — |
| §11.0 | 进击阶段 | exploitation_phase、ruleset |
| §11.0a | 此阶段中可以移动或战斗的地面单位，只有进击 | exploitation_phase、ruleset |
| §11.0b | 当前阶段玩家在此阶段中可以释放任何预备(5.7b) | exploitation_phase、ruleset |
| §11.0c | 在进击阶段中正常处理战斗(常规战斗、突袭或轰 | exploitation_phase、ruleset |
| §11.0d | 当前阶段玩家的舰船和激活飞机均可在此阶段使 | exploitation_phase、ruleset |
| §12.0 | 补给 | — |
| §12.1 | 补给点数 | supply_dumps |
| §12.1a | 操作的机制。玩家可以将同一格内的 | supply_dumps |
| §12.1b | 补给站。任何含有 | supply_dumps |
| §12.1c | 通用补给站。有些补给算子用字母代 | supply_dumps |
| §12.1d | 补给点数的拥有权。通用的 | supply_dumps |
| §12.2 | 补给的运输 | ruleset、supply_dumps、supply_transport |
| §12.2a | 接力运输。同一个 | ruleset、supply_dumps、supply_transport |
| §12.2b | 在地图上移动 | ruleset、supply_dumps、supply_transport |
| §12.3 | 图上补给 | ruleset、supply_network、trace_targets |
| §12.3a | 直接拖取补给。要拖取补给时，单位必须在一个 | ruleset、supply_network、trace_targets |
| §12.3b | 指挥部投递补给。能够从补给站拖取 | ruleset、supply_network |
| §12.3c | 相邻即可。补给路径的”相邻即可”规则非常重要 | ruleset、supply_network |
| §12.3d | ) | ruleset、supply_network |
| §12.3e | 存储区域和补给。在代表特定格的储存区域中的 | ruleset、supply_network |
| §12.4 | 战斗补给 | combat_supply、constants |
| §12.5 | 燃料补给 | constants、fuel、overrun、pool_draw |
| §12.5a | 使用轮式 | fuel、overrun |
| §12.5b | 需要消耗燃料补给才能移动的战斗单位，在攻击 | fuel、overrun |
| §12.5c | 根据以下的方法，在发生燃料消耗的 | constants、fuel、overrun、pool_draw |
| §12.5d | 当前阶段玩家必须在自己的清理阶段移除他指挥 | fuel、overrun |
| §12.5e | 一个指挥部在支付 | fuel、overrun |
| §12.5f | 增援单位的部署不需要燃料补给，但是移动离开 | fuel、overrun |
| §12.5g | 部队储备不能消耗用于燃料补给 | fuel、overrun |
| §12.6 | 追溯补给 | ruleset、supply_network、trace_path、trace_targets |
| §12.6a | 补给源分为三种 | ruleset、supply_network、trace_targets |
| §12.6b | 在上述类型的补给源格内如果有一个敌军 | ruleset、supply_network |
| §12.6c | 吃图上补给。无法向补给源”追溯补给线”的战斗单 | ruleset、supply_network、trace_path |
| §12.6d | 战斗单位如果不能”追溯补给线”，也不能”吃图上 | ruleset、supply_network |
| §12.6e | 战略模式的单位不允许”吃图上补给”，且必须在此 | ruleset、supply_network |
| §12.6f | 多单位编队中的所有战斗单位需要”追溯补给线” | ruleset、supply_network |
| §12.6g | 登陆艇上的地面单位始终被拥有追溯补给 | ruleset、supply_network |
| §12.6h | 进行计划中的空投(14.10b)的单位，在被空投那个 | ruleset、supply_network |
| §12.7 | 延补队 | supply_network |
| §12.7a | 延补队的唯一作用是创造一个新的位置，以便从 | supply_network |
| §12.7b | 延补队都拥有一个距离(以 | supply_network |
| §12.7c | 一个延补队可以与其他延补队连接成一条”锁链” | supply_network |
| §12.7d | 生成延补队。从运输点数切换到延补队，需要消 | supply_network |
| §12.7e | 生成延补队的运输点数可以来自不同的格，只要 | supply_network |
| §12.7f | 在一个延补队切换回运输点数后，这些运输点数 | supply_network |
| §12.7g | 与所有其他与补给有关的功能相同，延补队可使 | supply_network |
| §12.7h | 在敌方战斗单位进入延补队所在格时，延补队会” | supply_network |
| §12.8 | 损耗和断补 | attrition、breakout、ruleset、step_loss |
| §12.8a | 在补给阶段中，无法”获得追溯补给”或”吃图上补 | attrition |
| §12.8b | 通过检索损耗表来检查堆叠是否发生损耗。掷两 | attrition、ruleset、step_loss |
| §12.8c | 在检查损耗时，不要因单位处于 | attrition、ruleset |
| §12.8d | 断补效果。标为断补的单位没有 | attrition |
| §12.8e | 突围。任何当前没有追溯补给的(在此环节中检查 | breakout、ruleset |
| §12.9 | 特殊的补给 | ruleset、supply_requirements |
| §12.9a | 非战斗单位(3.3)从不需要追溯补给或燃料补给 | ruleset、supply_requirements |
| §12.9b | 指挥部与其他战斗单位一样，需要补给 | ruleset、supply_requirements |
| §12.9c | 空军基地整备飞机需要图上补给(可通过直接拖取 | ruleset、supply_requirements |
| §12.9d | 舰船不需要补给 | supply_requirements |
| §12.10 | 部队储备 | combat_supply、internal_stocks |
| §12.10a | 只有在单位无法从图上补给获得所需 | internal_stocks |
| §12.10b | 当一个单位从其部队储备中获得战斗补给时，将 | internal_stocks |
| §12.10c | 被标记为低下或耗尽的单位，仍可使用正常的战 | internal_stocks |
| §12.10d | 任何单位都不能使用其他单位的部队储备，即使 | internal_stocks |
| §12.10e | 恢复。在拥有部队储备低下或耗尽单位的玩家的 | internal_stocks |
| §12.10f | 断补状态不影响单位的部队储备(反之亦然) | internal_stocks |
| §12.10g | 部队储备和 | internal_stocks |
| §12.10h | 如果一个多军力单位因为没有足够的图上补给 | combat_supply、internal_stocks |
| §12.11 | 销毁与夺取 | capture、ruleset |
| §12.11a | 销毁补给站。如果玩家担心补给站被敌方夺取 | capture、ruleset |
| §12.11b | 夺取补给站。当一个可攻击单位进入包含敌方 | capture、ruleset |
| §13.0 | 特殊单位 | — |
| §13.1 | 指挥部单位 | hq、ruleset |
| §13.1a | 指挥部和模式。指挥部战斗模式的一面有更远的 | hq、ruleset |
| §13.1b | 指挥部的特殊功能 | hq、ruleset |
| §13.1c | 指挥部和战斗。指挥部有一些数值没有印在算子 | hq、ruleset |
| §13.1d | 特殊指挥部。游戏中可能有多种不同国籍和/或指 | hq、ruleset |
| §13.2 | 运输点数 | ground_logistics、ruleset、transport_points |
| §13.2a | 补给和运输流程。运输点数可以移动 | ruleset、transport_points |
| §13.2b | 运输点数和补给。运输点数永远不需要燃料补给 | ruleset、transport_points |
| §13.2c | 操作机制。运输点数的运载能力不超过其规模 | ruleset、transport_points |
| §13.2d | 模式限制。运输点数在任何时候都处于移动模式 | ruleset、transport_points |
| §13.2e | 运输点数可以被海运或铁路运输，但不能被空运 | ruleset、transport_points |
| §13.2f | 装载和卸载。将装载的 | ground_logistics、ruleset、transport_points |
| §13.2g | 编内卡车。多单位编队有时拥有特殊 | ruleset、transport_points |
| §13.2h | 满载符号。有些游戏的运输点数会有一面标有带 | ruleset、transport_points |
| §13.2i | 在移动阶段内被夺取(见 | ruleset、transport_points |
| §13.3 | 铁路 | rail_conversion、rail_transport、reinforcement |
| §13.3a | 战斗单位、运输点数和 | rail_transport |
| §13.3b | 剧本规则会规定铁路运量的多少，每回合都可使 | — |
| §13.3c | 火车卸货格。符合以下所有要求的铁路格，为铁 | — |
| §13.3d | 铁路端头。有些游戏将双方可使用的 | — |
| §13.3e | 铁路移动包括三个步骤：登车、移动、卸货。这三 | rail_transport、reinforcement |
| §13.3f | 轨距转换。在有多种轨距的游戏中，一方只能沿特 | rail_conversion、rail_transport |
| §13.3g | 铁路修理单位。铁路修理单位是用于转换铁路格 | — |
| §13.4 | 火炮单位 | artillery、ruleset |
| §13.4a | 处于预备或战略模式的火炮不能进行轰炸。其他 | artillery、ruleset |
| §13.4b | 火炮与战斗。在战斗或移动模式下，所有火炮单 | artillery、ruleset |
| §13.5 | 补员单位 | replacement、ruleset |
| §13.5a | 补充损失。用于补充损失的补员必须处于移动模 | replacement、ruleset |
| §13.5b | 被损失军力或被摧毁的多军力单位，在一回合内 | replacement、ruleset |
| §13.5c | 不可重建单位。AR | replacement、ruleset |
| §13.5d | 两个单位使用一个补员。某些非常小的单位(会在 | replacement |
| §13.5e | 卡车的重建。卡车(编内卡车或普通卡车)可以被重 | replacement |
| §13.5f | 空军的补员。一些游戏中的表格可以直接提供飞 | replacement |
| §13.6 | 增援 | reinforcement、ruleset |
| §13.6a | 在港口放置增援单位时(不可在敌方 | reinforcement、ruleset |
| §13.6b | 增援可以以任何主动模式进入游戏。增援单位可 | reinforcement、ruleset |
| §13.6c | 编内卡车抵达时是装载 | reinforcement、ruleset |
| §13.7 | 编队标记 | formation、ruleset |
| §13.7a | 补给考量。多单位编队中的战斗单位必须从同一 | formation、ruleset |
| §13.7b | 战雾可选规则。如果双方玩家同意，编队标记可 | — |
| §13.8 | 工程能力 | airfield_work、compiled_ruleset、engineering、ruleset |
| §13.8a | 工程能力。指挥部或工程兵必须处于战斗模式 | — |
| §13.8b | 架桥。当与一个大河相邻时，具有工程能力的单 | engineering、ruleset |
| §13.8c | 创建火车卸货格。这是仅限于指挥部单位的特殊 | — |
| §13.8d | 建造。在移动阶段中(仅限移动阶段)，具有工程能 | airfield_work、compiled_ruleset、ruleset |
| §13.9 | 单位的合并 | consolidation、ruleset |
| §14.0 | 空军 | — |
| §14.1 | 飞机与基本操作 | consolidation |
| §14.1a | 激活和非激活飞机。飞机有两种模式：激活或非 | — |
| §14.1b | 飞机的军力损失。每个飞机算子都有两点军力 | consolidation |
| §14.1c | 返航和返回基地。执行任务(见 | — |
| §14.1d | 整备。飞机需要整备(15.0)来维持飞机的正常运行 | — |
| §14.1e | 战略轰炸机。由于战略轰炸机在高空作战，包含 | — |
| §14.1f | 天气。天气可抑制空军行动，将任务限制在某些阶 | — |
| §14.1g | 阶段。激活的飞机可在友方移动阶段、进击阶段 | — |
| §14.2 | 飞机的移动 | air_mission、airbase、hex_grid、reinforcement、ruleset |
| §14.2a | 和 | air_mission、airbase、reinforcement、ruleset |
| §14.2b | 玩家可以在空战开始前，主动让某一格的飞机返 | air_mission、ruleset |
| §14.2c | 飞机移动。一个激活的空军单位只有在执行任务 | air_mission、ruleset |
| §14.2d | 飞机的距离，是指它飞往任务格或者从任务格返 | air_mission、hex_grid、ruleset |
| §14.2e | 空军任务。激活的飞机可以执行以下任务。同一 | air_mission、ruleset |
| §14.2f | 空军任务流程。执行任务时应遵循此完整流程。来 | air_mission、ruleset |
| §14.3 | 空战 | air |
| §14.3a | 带括号的数值。带括号空战值的飞机不能发起空 | air |
| §14.3b | 空战修正。除使用远距离可选规则(21.4)外，没有 | air |
| §14.3c | 确定攻击方。在空战中，”攻击方”通常是发起战斗 | air |
| §14.3d | 主动返航。从一次空战中主动返航(从而变为非激 | — |
| §14.3e | 空战流程 | air |
| §14.4 | 防空 | air、air_mission、air_transport、ruleset |
| §14.4a | 受防空影响的任务 | air_mission、ruleset |
| §14.4b | 补给从不影响防空，防空掷骰也不会产生任何 | air_mission、ruleset |
| §14.4c | 巡逻区。巡逻区(PZ)是由任何拥有一个或多个激活 | air_mission、ruleset |
| §14.4d | 非任务飞机。额外的空军单位有时会与执行任务 | air_mission、ruleset |
| §14.4e | 防空结算。掷两枚骰子。如果修正后结果为 | air_mission、ruleset |
| §14.4f | 防空损失。如果防空造成损失，则其中一个执行任 | air、air_mission、ruleset |
| §14.4g | 货物损失。如果运输任务的货物容量因防空而发 | air_mission、air_transport、ruleset |
| §14.5 | 拦截 | — |
| §14.6 | 战机扫荡 | — |
| §14.7 | 轰炸与低空扫射 | — |
| §14.7a | 在一次轰炸中，飞机永远不能与火炮或舰船结合 | — |
| §14.7b | 空军轰炸及阶段。在一个轰炸环节中，空军单位 | — |
| §14.7c | 短距离轰炸修正。当所有飞机都在其起飞基地的 | — |
| §14.7d | 低空扫射。低空扫射在移动环节中进行。结算方 | — |
| §14.8 | 运输破坏 | airbase、trainbusting |
| §14.8a | 执行。将执行任务的堆叠移动至目标格。结算防 | airbase |
| §14.8b | 运输破坏区。运输破坏区(TZ)是指带有 | airbase、trainbusting |
| §14.8c | 运输破坏效果。运输破坏区会影响敌方地面单位 | airbase、trainbusting |
| §14.8d | 阶段。在任何允许玩家的飞机执行任务的阶段中 | airbase |
| §14.9 | 空运 | air_transport、ruleset |
| §14.9a | 运输机算子印有运输容量。它们可以装载该容量 | air_transport、ruleset |
| §14.9b | 有些运输机的运输容量为 | air_transport、ruleset |
| §14.9c | 货物类型。补给点数可以被空运，处于移动模式 | air_transport、ruleset |
| §14.9d | ，此阶段地面单位可使用空运)该阶段由移动环节 | air_transport、ruleset |
| §14.9e | 空运任务可飞往任何友方空军基地。将每个飞机 | air_transport、ruleset |
| §14.9f | 同一个空军基地在每个移动环节中，只能使用空 | air_transport、ruleset |
| §14.10 | 空投 | glider、ruleset |
| §14.10a | 单位的适用性。只有 | ruleset |
| §14.10b | 预先计划。空投战斗单位有特殊的限制。这种空 | ruleset |
| §14.10c | 取消和延迟。可以取消或延迟全部或部分空投计 | ruleset |
| §14.10d | 空投流程。结算防空，然后使用空运成功表检查 | ruleset |
| §14.10e | 滑翔机。滑翔机可增加运输机的容量 | glider、ruleset |
| §14.10f | 整合滑翔机。与上述单独的滑翔机算子不同，有 | glider、ruleset |
| §14.11 | 基地转移 | — |
| §15.0 | 空军基地 | — |
| §15.0a | 在一个格内的空军基地不能超过一个 | — |
| §15.0b | 空军基地级效果 | — |
| §15.0c | 在空军基地被对设施轰炸表攻击时，空军基地可 | — |
| §15.0d | 空军基地从不需要追溯补给，也不会承受损耗 | — |
| §15.1 | 飞机的整备 | — |
| §15.2 | 简易机场 | airfield_work、constants、ruleset |
| §15.3 | 修建空军基地 | airfield_work、constants、ruleset |
| §15.4 | 空军基地的缩减 | airfield_work、constants、ruleset |
| §16.0 | 环形工事 | combat_outcome、modes、special_combat |
| §16.0a | 环形工事有四个等级，工事质量依次递增。环形 | special_combat |
| §16.0b | 建造。环形工事只能在移动阶段中修建或改进 | — |
| §16.0c | 缩减。环形工事只能在移动阶段内降低等级。需 | — |
| §16.0d | 战斗效果。环形工事对战斗中防御的掷骰修正等 | combat_outcome |
| §16.0e | 反坦克效果。环形工事可为所在格内的战斗单位 | — |
| §16.0f | 在一个阶段结束时，预备模式的单位不可在环形 | modes |
| §16.0g | 同一格中的环形工事不能超过一个 | — |
| §16.0h | 战斗和轰炸的结果不会缩减环形工事，也无法摧 | special_combat |
| §17.0 | 天气 | ruleset、weather |
| §17.0a | 天气对游戏的影响取决于游戏专属的天气表中的 | ruleset、weather |
| §17.0b | 天气一般会对每个玩家造成相同的影响(在某些 | ruleset、weather |
| §17.0c | 在判断追溯补给的路径时，无视增加正常移动消 | ruleset、weather |
| §17.0d | 针对一些旧版游戏规则，天气永远不能禁止飞机 | ruleset、weather |
| §18.0 | 海军 | naval_verdict |
| §18.1 | 通用海军规则 | constants、ruleset、ships |
| §18.1a | 补给。舰船从不需要补给 | ruleset、ships |
| §18.1b | 堆叠。一个格内可堆叠的舰船数量不受限制。舰 | ruleset、ships |
| §18.1d | 海军 | ruleset、ships |
| §18.1e | 阶段。舰船可在友方移动阶段、进击阶段和反应 | constants、ruleset、ships |
| §18.1f | 速度。大多数舰船每个阶段可移动 | constants、ruleset、ships |
| §18.2 | 航母 | carriers、constants、reinforcement、ruleset |
| §18.2a | ) | carriers、reinforcement、ruleset |
| §18.2b | 整备。航母可在飞机整备阶段，对它的所有飞机 | carriers、constants、ruleset |
| §18.2c | 航母飞机。航母上的空军单位从航母所在格开始 | carriers、ruleset |
| §18.2d | 如果射程内有任何非航母的水面舰船，则水面舰 | carriers、ruleset |
| §18.3 | 海军战斗 | combat、ruleset |
| §18.3a | 舰船轰炸。舰船可在每个友方轰炸环 | combat、ruleset |
| §18.3b | 地面目标。海军对地面单位的轰炸效果会降低 | combat、ruleset |
| §18.3c | 海军目标。只有海军单位、飞机和岸防火炮能轰 | combat、ruleset |
| §18.3d | 海军的受损。舰船会承受轰炸表产生的命中结果 | combat、ruleset |
| §18.3e | 鱼雷轰炸机。轰炸值带有括号的空军 | combat、ruleset |
| §18.3f | 舰船的防空。舰船的防空值(如有)会在算子上显示 | combat、ruleset |
| §18.3g | 岸防火炮。岸防火炮可作为”陆基舰船” | combat、ruleset |
| §18.4 | 登陆艇 | constants、landing_craft、ports、ruleset |
| §18.4a | 容量。登陆艇的算子上有一个容量值，其功能与 | landing_craft、ruleset |
| §18.4b | 移动。登陆艇是慢速舰船(18.1f)。例外：DUKW | constants、landing_craft、ruleset |
| §18.4c | 装载。登陆艇可装载战斗单位、SP | landing_craft、ruleset |
| §18.4d | 处理。处理登陆艇就像处理 | landing_craft、ruleset |
| §18.4e | DUKW。除了作为登陆艇外，DUKW | constants、landing_craft、ruleset |
| §18.4f | LST。除了作为登陆艇的一种类型外 | constants、landing_craft、ports、ruleset |
| §18.5 | 两栖登陆 | amphibious、compiled_ruleset、constants、pool_draw、ruleset |
| §18.5a | 卸载不需要移动费用；只需在登陆艇进入沿海格 | amphibious、ruleset |
| §18.5b | 在一个阶段内，任何数量的登陆艇点数均可在同 | amphibious、ruleset |
| §18.5c | 战斗单位卸载后必须处于战斗模式或移动模式 | amphibious、ruleset |
| §18.5d | 需要 | amphibious、ruleset |
| §18.5e | 运输点数和 | amphibious、ruleset |
| §18.5f | ALT | amphibious、compiled_ruleset、pool_draw、ruleset |
| §18.5g | )。装载在登陆艇上的 | amphibious、ruleset |
| §18.6 | 滩头突击 | beach_assault、constants、ruleset |
| §18.6a | 在友方战斗阶段中结算滩头突击。适用若干特殊 | beach_assault、constants、ruleset |
| §18.6b | 在执行滩头突击前，防御方玩家可以选择以 | beach_assault、ruleset |
| §19.0 | 港口及运输 | compiled_ruleset、constants、pool_draw、ports、ruleset、sealift |
| §19.0a | 容量。港口的容量是指单个阶段中，允许在港口 | ports、ruleset |
| §19.0b | 伤害。港口在受到设施轰炸表的攻击时，会累积” | compiled_ruleset、constants、pool_draw、ports、ruleset |
| §19.0c | 主动缩减。在移动阶段(仅限移动阶段)中，至少 | ports、ruleset |
| §19.0e | 港口和追溯补给。游戏专属规则会规定哪些港口 | constants、ports、ruleset |
| §19.0f | 海运。游戏专属规则规定了双方的海运上限(如有) | ruleset、sealift |
| §20.0 | 拆分单位 | breakdown |
| §20.0a | 多军力单位在开始移动、战后推进或战后撤退时 | breakdown |
| §20.0b | 多军力单位只能创建 | breakdown |
| §20.0c | 创建或吸收时，多军力单位的”标记和模式”(如部 | breakdown |
| §20.0d | 减损的多军力单位在任何阶段结束时，都必须吸 | breakdown |
| §20.0e | 创建或吸收拆分单位不需要消耗 | breakdown |
| §20.0f | 拆分单位规模为 | breakdown |
| §20.0g | 一般来说，同一国籍的所有多军力单位都使用相 | breakdown |

## 未引用的条款

- §1.0 比例
- §2.0 游戏流程
- §2.1 游戏回合
- §3.0 单位和标记
- §3.1 地面单位
- §3.1a 移动类型。颜色表示地面单位的移动类型：步行
- §3.1b 单位类型符号下，一个”轮子”表示半摩托化；两个”
- §3.1c 多单位编队(13.7)是指具有相同上级番号(如”第
- §3.1d 一些地面单位的行动值下方有一个黄点。这些单位
- §3.2a 战斗类别。单位类型符号的颜色代表地面单位的战
- §3.2b 战斗值在括号内的单位没有可攻击能力(见
- §3.2c 行动值(AR)是对单位的领导力、训练、装备和凝聚
- §3.2e 系列规则所涵盖的特殊单位如下(具体游戏可能会
- §3.2f 独立单位。任何既不属于多单位编队(3.1c)也不属于
- §3.4 舰船
- §3.6a 补给标记。这些标记表示补给状态，如断补、部队
- §3.6c 天气标记。这些标记用于显示当前的天气条件、飞
- §3.6d 回合和阶段标记。这些标记用来显示游戏当前的回
- §3.6f 编队标记。可使用这些标记来代替放置于地图外的
- §4.0 通用概念
- §6.0 地面移动
- §9.0 地面战斗
- §9.14g 海军单位。当一个可攻击单位进入有敌方舰船的
- §9.14h 港口。当一个可攻击单位进入有敌方港口的格时
- §10.1a 火炮轰炸的射程以格为单位计算。射
- §10.2 空军轰炸
- §10.2a 空军轰炸及阶段。在不同的轰炸环节
- §10.2b 短程效果。如果执行轰炸的所有飞机都在它们基
- §10.2c 空军轰炸没有补给消耗
- §10.3 海军轰炸
- §12.0 补给
- §13.0 特殊单位
- §13.3b 剧本规则会规定铁路运量的多少，每回合都可使
- §13.3c 火车卸货格。符合以下所有要求的铁路格，为铁
- §13.3d 铁路端头。有些游戏将双方可使用的
- §13.3g 铁路修理单位。铁路修理单位是用于转换铁路格
- §13.7b 战雾可选规则。如果双方玩家同意，编队标记可
- §13.8a 工程能力。指挥部或工程兵必须处于战斗模式
- §13.8c 创建火车卸货格。这是仅限于指挥部单位的特殊
- §14.0 空军
- §14.1a 激活和非激活飞机。飞机有两种模式：激活或非
- §14.1c 返航和返回基地。执行任务(见
- §14.1d 整备。飞机需要整备(15.0)来维持飞机的正常运行
- §14.1e 战略轰炸机。由于战略轰炸机在高空作战，包含
- §14.1f 天气。天气可抑制空军行动，将任务限制在某些阶
- §14.1g 阶段。激活的飞机可在友方移动阶段、进击阶段
- §14.3d 主动返航。从一次空战中主动返航(从而变为非激
- §14.5 拦截
- §14.6 战机扫荡
- §14.7 轰炸与低空扫射
- §14.7a 在一次轰炸中，飞机永远不能与火炮或舰船结合
- §14.7b 空军轰炸及阶段。在一个轰炸环节中，空军单位
- §14.7c 短距离轰炸修正。当所有飞机都在其起飞基地的
- §14.7d 低空扫射。低空扫射在移动环节中进行。结算方
- §14.11 基地转移
- §15.0 空军基地
- §15.0a 在一个格内的空军基地不能超过一个
- §15.0b 空军基地级效果
- §15.0c 在空军基地被对设施轰炸表攻击时，空军基地可
- §15.0d 空军基地从不需要追溯补给，也不会承受损耗
- §15.1 飞机的整备
- §16.0b 建造。环形工事只能在移动阶段中修建或改进
- §16.0c 缩减。环形工事只能在移动阶段内降低等级。需
- §16.0e 反坦克效果。环形工事可为所在格内的战斗单位
- §16.0g 同一格中的环形工事不能超过一个
