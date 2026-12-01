# 通规台账（自动生成）

来源：`scripts/rules/series/ruleset.gd` 的 `RULES` / `CLAUSES`，加上各 `.gd` 头部注释里的 `§x.y` 引用推定。
推定只作基线：注释没写条款号的文件不会被算进任何条款。重新生成用 `.\build-series-ledger.ps1`。

规则点 RULES：54 条；条款登记 CLAUSES：30 条。

| 状态 | 条数 |
| --- | --- |
| 两层共用 | 51 |
| 通规层已覆盖 | 33 |

| 条款 | 类别 | 出处 | 状态 | 通规层实现 | 作品层实现 |
| --- | --- | --- | --- | --- | --- |
| `air.glider` | CLAUSES | OCS v4.3 §14.10 | 两层共用 | scripts/rules/series/glider.gd | works/third-winter/rules/airdrop.gd<br>works/third-winter/rules/drop_plan.gd |
| `airbase.work` | CLAUSES | OCS v4.3 §15.2–§15.4、§13.8d | 两层共用 | scripts/rules/series/airbase.gd<br>scripts/rules/series/airfield_work.gd<br>scripts/rules/series/engineering.gd<br>scripts/rules/series/contracts/unit_model.gd | works/third-winter/rules/airfield_work.gd<br>works/third-winter/rules/hedgehogs.gd |
| `airdrop` | CLAUSES | OCS v4.3 §14.10b–d | 两层共用 | scripts/rules/series/glider.gd | works/third-winter/rules/airdrop.gd<br>works/third-winter/rules/drop_plan.gd |
| `artillery` | CLAUSES | OCS v4.3 §13.4a–b | 通规层已覆盖 | scripts/rules/series/artillery.gd<br>scripts/rules/series/contracts/unit_model.gd | — |
| `barrage.limits` | CLAUSES | OCS v4.3 §10.0e | 两层共用 | scripts/rules/series/barrage.gd<br>scripts/rules/series/fire_timing.gd<br>scripts/rules/series/naval/combat.gd<br>scripts/rules/series/barrage_resolution.gd<br>scripts/rules/series/table_loader.gd | works/third-winter/rules/barrage.gd |
| `barrage.observation` | CLAUSES | OCS v4.3 §10.0b | 两层共用 | scripts/rules/series/barrage_resolution.gd<br>scripts/rules/series/barrage.gd<br>scripts/rules/series/fire_timing.gd<br>scripts/rules/series/table_loader.gd<br>scripts/rules/series/naval/combat.gd | works/third-winter/rules/barrage.gd |
| `barrage.supply` | CLAUSES | OCS v4.3 §10.1b | 通规层已覆盖 | scripts/rules/series/artillery.gd | — |
| `breakdown` | CLAUSES | OCS 20.0a–f | 通规层已覆盖 | scripts/rules/series/breakdown.gd<br>scripts/rules/series/contracts/unit_model.gd | — |
| `breakout` | CLAUSES | OCS v4.3 §12.8e | 两层共用 | scripts/rules/series/breakout.gd<br>scripts/rules/series/attrition.gd<br>scripts/rules/series/step_loss.gd | works/third-winter/rules/campaign_supply_stage.gd |
| `combat` | CLAUSES | OCS v4.3 §9.5–§9.13 | 两层共用 | scripts/rules/series/combat_steps.gd<br>scripts/rules/series/combat_supply.gd<br>scripts/rules/series/combat_outcome.gd | works/third-winter/rules/combat_terrain.gd<br>works/third-winter/rules/combat.gd<br>works/third-winter/rules/combat_result.gd |
| `combat.special` | CLAUSES | OCS v4.3 §9.14b–f | 两层共用 | scripts/rules/series/special_combat.gd | works/third-winter/rules/capture.gd |
| `combat.terrain` | CLAUSES | OCS v4.3 §9.3–§9.4 | 两层共用 | scripts/rules/series/combat_terrain.gd | works/third-winter/rules/combat_terrain.gd |
| `engineering` | CLAUSES | OCS v4.3 §13.8b | 两层共用 | scripts/rules/series/engineering.gd<br>scripts/rules/series/airfield_work.gd<br>scripts/rules/series/contracts/unit_model.gd | works/third-winter/rules/airfield_work.gd<br>works/third-winter/rules/hedgehogs.gd |
| `formation.splitSources` | CLAUSES | OCS v4.3 §13.7a | 通规层已覆盖 | scripts/rules/series/formation.gd | — |
| `ground.consolidation` | CLAUSES | OCS v4.3 §13.9 | 两层共用 | scripts/rules/series/consolidation.gd | works/third-winter/rules/campaign_rebuild.gd |
| `ground.zoc` | CLAUSES | OCS v4.3 §4.5a | 两层共用 | scripts/rules/series/rail_transport.gd<br>scripts/rules/series/zoc.gd | works/third-winter/rules/campaign_supply.gd<br>works/third-winter/rules/supply_position.gd |
| `hq` | CLAUSES | OCS v4.3 §13.1a–d | 通规层已覆盖 | scripts/rules/series/hq.gd<br>scripts/rules/series/contracts/unit_model.gd | — |
| `modes.dg` | CLAUSES | OCS v4.3 §5.10e | 两层共用 | scripts/rules/series/modes.gd<br>scripts/rules/series/rail_conversion.gd<br>scripts/rules/series/ground_activity.gd | works/third-winter/rules/campaign_rail_conversion.gd |
| `modes.reserve` | CLAUSES | OCS v4.3 §5.4a、§5.7 | 两层共用 | scripts/rules/series/reserve_markers.gd<br>scripts/rules/series/ground_activity.gd<br>scripts/rules/series/modes.gd | works/third-winter/rules/campaign_reserve.gd<br>works/third-winter/rules/ground_mode_actions.gd<br>works/third-winter/rules/campaign_reaction.gd<br>works/third-winter/rules/campaign_setup.gd |
| `naval.carrier` | CLAUSES | OCS v4.3 §18.2c | 通规层已覆盖 | scripts/rules/series/reinforcement.gd<br>scripts/rules/series/naval/carriers.gd | — |
| `naval.landing` | CLAUSES | OCS v4.3 §18.4d | 通规层已覆盖 | scripts/rules/series/naval/landing_craft.gd<br>scripts/rules/series/naval/ports.gd | — |
| `overrun` | CLAUSES | OCS v4.3 §8.0–§8.1 | 两层共用 | scripts/rules/series/overrun.gd | works/third-winter/rules/campaign_overrun.gd<br>works/third-winter/rules/overrun.gd |
| `phase.exploitation` | CLAUSES | OCS v4.3 §11.0 | 通规层已覆盖 | scripts/rules/series/exploitation_phase.gd | — |
| `phase.reaction` | CLAUSES | OCS v4.3 §7.0 | 通规层已覆盖 | scripts/rules/series/phase_names.gd<br>scripts/rules/series/phase_order.gd<br>scripts/rules/series/reaction_phase.gd | — |
| `sequence.simulcast` | CLAUSES | OCS v4.3 §2.4 | 两层共用 | scripts/rules/series/simulcast.gd<br>scripts/rules/series/step_loss.gd | works/third-winter/rules/combat_losses.gd<br>works/third-winter/rules/campaign_fortress.gd<br>works/third-winter/rules/campaign_kampfgruppe.gd<br>works/third-winter/rules/reinforcement_board.gd<br>works/third-winter/rules/reinforcement.gd<br>works/third-winter/rules/remnants.gd |
| `supply.capture` | CLAUSES | OCS v4.3 §12.11 | 通规层已覆盖 | scripts/rules/series/capture.gd | — |
| `supply.special` | CLAUSES | OCS v4.3 §12.9a–c | 通规层已覆盖 | scripts/rules/series/supply_requirements.gd | — |
| `supply.transport` | CLAUSES | OCS v4.3 §12.2 | 两层共用 | scripts/rules/series/supply_dumps.gd<br>scripts/rules/series/supply_transport.gd<br>scripts/rules/series/contracts/board.gd | works/third-winter/rules/sp_payment.gd<br>works/third-winter/rules/transport_load.gd |
| `visibility.fog` | CLAUSES | OCS v4.3 §4.9a–e、§4.8b | 两层共用 | scripts/rules/series/fog_of_war.gd<br>scripts/rules/series/reinforcement.gd<br>scripts/rules/series/stacking.gd<br>scripts/rules/series/naval/ships.gd | works/third-winter/rules/campaign_reserve.gd<br>works/third-winter/rules/stacking.gd |
| `weather` | CLAUSES | OCS v4.3 §17.0a–d | 通规层已覆盖 | scripts/rules/series/weather.gd | — |
| `air.aircraft` | RULES | OCS v4.3 §14.1a–§14.1d、§14.1f–§14.1g、§14.11 | 两层共用 | scripts/rules/series/aircraft.gd<br>scripts/rules/series/air_mission.gd | works/third-winter/rules/air_bases.gd |
| `air.glider` | RULES | OCS v4.3 §14.10 | 两层共用 | scripts/rules/series/glider.gd | works/third-winter/rules/airdrop.gd<br>works/third-winter/rules/drop_plan.gd |
| `air.interception` | RULES | OCS v4.3 §14.2b、§14.3d、§14.5、§14.6 | 两层共用 | scripts/rules/series/air_interception.gd<br>scripts/rules/series/air_mission.gd<br>scripts/rules/series/airbase.gd<br>scripts/rules/series/hex_grid.gd<br>scripts/rules/series/reinforcement.gd<br>scripts/rules/series/contracts/board.gd<br>scripts/rules/series/air.gd | works/third-winter/rules/air_operations.gd<br>works/third-winter/rules/air_refit.gd<br>works/third-winter/rules/air_bases.gd |
| `air.mission` | RULES | OCS v4.3 §14.2a–f、§14.4a–g | 两层共用 | scripts/rules/series/air_mission.gd<br>scripts/rules/series/airbase.gd<br>scripts/rules/series/reinforcement.gd<br>scripts/rules/series/air_interception.gd<br>scripts/rules/series/hex_grid.gd<br>scripts/rules/series/contracts/board.gd<br>scripts/rules/series/air.gd | works/third-winter/rules/air_operations.gd<br>works/third-winter/rules/air_refit.gd |
| `air.transport` | RULES | OCS v4.3 §14.9a–f | 两层共用 | scripts/rules/series/air_transport.gd | works/third-winter/rules/air_transport.gd |
| `airbase.base` | RULES | OCS v4.3 §15.0a–d、§15.1、§15.2 | 两层共用 | scripts/rules/series/airbase.gd<br>scripts/rules/series/contracts/board.gd<br>scripts/rules/series/airfield_work.gd | works/third-winter/rules/airfield_work.gd |
| `airbase.work` | RULES | OCS v4.3 §15.2–§15.4、§13.8d | 两层共用 | scripts/rules/series/airbase.gd<br>scripts/rules/series/airfield_work.gd<br>scripts/rules/series/engineering.gd<br>scripts/rules/series/contracts/unit_model.gd | works/third-winter/rules/airfield_work.gd<br>works/third-winter/rules/hedgehogs.gd |
| `artillery` | RULES | OCS v4.3 §13.4a–b | 通规层已覆盖 | scripts/rules/series/artillery.gd<br>scripts/rules/series/contracts/unit_model.gd | — |
| `barrage.limits` | RULES | OCS v4.3 §10.0e | 两层共用 | scripts/rules/series/barrage.gd<br>scripts/rules/series/fire_timing.gd<br>scripts/rules/series/naval/combat.gd<br>scripts/rules/series/barrage_resolution.gd<br>scripts/rules/series/table_loader.gd | works/third-winter/rules/barrage.gd |
| `barrage.observation` | RULES | OCS v4.3 §10.0b | 两层共用 | scripts/rules/series/barrage_resolution.gd<br>scripts/rules/series/barrage.gd<br>scripts/rules/series/fire_timing.gd<br>scripts/rules/series/table_loader.gd<br>scripts/rules/series/naval/combat.gd | works/third-winter/rules/barrage.gd |
| `barrage.supply` | RULES | OCS v4.3 §10.1b | 通规层已覆盖 | scripts/rules/series/artillery.gd | — |
| `breakdown` | RULES | OCS 20.0a–f | 通规层已覆盖 | scripts/rules/series/breakdown.gd<br>scripts/rules/series/contracts/unit_model.gd | — |
| `breakout` | RULES | OCS v4.3 §12.8e | 两层共用 | scripts/rules/series/breakout.gd<br>scripts/rules/series/attrition.gd<br>scripts/rules/series/step_loss.gd | works/third-winter/rules/campaign_supply_stage.gd |
| `combat.outcome` | RULES | OCS v4.3 §9.10–§9.13b | 两层共用 | scripts/rules/series/combat_outcome.gd<br>scripts/rules/series/derivation.gd<br>scripts/rules/series/combat_steps.gd | works/third-winter/rules/combat_result.gd<br>works/third-winter/rules/combat.gd |
| `combat.special` | RULES | OCS v4.3 §9.14b–f | 两层共用 | scripts/rules/series/special_combat.gd | works/third-winter/rules/capture.gd |
| `combat.terrain` | RULES | OCS v4.3 §9.3–§9.4 | 两层共用 | scripts/rules/series/combat_terrain.gd | works/third-winter/rules/combat_terrain.gd |
| `engineering` | RULES | OCS v4.3 §13.8b | 两层共用 | scripts/rules/series/engineering.gd<br>scripts/rules/series/airfield_work.gd<br>scripts/rules/series/contracts/unit_model.gd | works/third-winter/rules/airfield_work.gd<br>works/third-winter/rules/hedgehogs.gd |
| `formation.splitSources` | RULES | OCS v4.3 §13.7a | 通规层已覆盖 | scripts/rules/series/formation.gd | — |
| `fortification` | RULES | OCS v4.3 §16.0a–§16.0h | 两层共用 | scripts/rules/series/fortification.gd<br>scripts/rules/series/special_combat.gd<br>scripts/rules/series/combat_outcome.gd<br>scripts/rules/series/derivation.gd<br>scripts/rules/series/modes.gd | works/third-winter/rules/hedgehogs.gd |
| `ground.consolidation` | RULES | OCS v4.3 §13.9 | 两层共用 | scripts/rules/series/consolidation.gd | works/third-winter/rules/campaign_rebuild.gd |
| `ground.modes` | RULES | OCS v4.3 §5.4–§5.10、§9.6 | 两层共用 | scripts/rules/series/reserve_markers.gd<br>scripts/rules/series/ground_activity.gd<br>scripts/rules/series/modes.gd<br>scripts/rules/series/rail_conversion.gd<br>scripts/rules/series/derivation.gd | works/third-winter/rules/campaign_reserve.gd<br>works/third-winter/rules/ground_mode_actions.gd<br>works/third-winter/rules/campaign_rail_conversion.gd |
| `ground.stacking` | RULES | OCS v4.3 §4.8a | 两层共用 | scripts/rules/series/reinforcement.gd<br>scripts/rules/series/stacking.gd<br>scripts/rules/series/fog_of_war.gd<br>scripts/rules/series/naval/ships.gd | works/third-winter/rules/stacking.gd<br>works/third-winter/rules/campaign_reserve.gd |
| `ground.terrain-cost` | RULES | OCS v4.3 §6.1d、§6.2 | 两层共用 | scripts/rules/series/terrain_cost.gd<br>scripts/rules/series/trace_path.gd<br>scripts/rules/series/ground_activity.gd<br>scripts/rules/series/ground_terrain.gd | works/third-winter/rules/terrain_cost.gd<br>works/third-winter/rules/campaign_fuel.gd<br>works/third-winter/rules/campaign_movement.gd<br>works/third-winter/rules/ground_move.gd<br>works/third-winter/rules/transport_points.gd |
| `ground.zoc` | RULES | OCS v4.3 §4.5a | 两层共用 | scripts/rules/series/rail_transport.gd<br>scripts/rules/series/zoc.gd | works/third-winter/rules/campaign_supply.gd<br>works/third-winter/rules/supply_position.gd |
| `hq` | RULES | OCS v4.3 §13.1a–d | 通规层已覆盖 | scripts/rules/series/hq.gd<br>scripts/rules/series/contracts/unit_model.gd | — |
| `modes.dg` | RULES | OCS v4.3 §5.10e | 两层共用 | scripts/rules/series/modes.gd<br>scripts/rules/series/rail_conversion.gd<br>scripts/rules/series/ground_activity.gd | works/third-winter/rules/campaign_rail_conversion.gd |
| `modes.reserve` | RULES | OCS v4.3 §5.4a、§5.7 | 两层共用 | scripts/rules/series/reserve_markers.gd<br>scripts/rules/series/ground_activity.gd<br>scripts/rules/series/modes.gd | works/third-winter/rules/campaign_reserve.gd<br>works/third-winter/rules/ground_mode_actions.gd<br>works/third-winter/rules/campaign_reaction.gd<br>works/third-winter/rules/campaign_setup.gd |
| `naval.amphibious` | RULES | OCS v4.3 §18.5 | 通规层已覆盖 | scripts/rules/series/pool_draw.gd<br>scripts/rules/series/naval/amphibious.gd | — |
| `naval.beach-assault` | RULES | OCS v4.3 §18.6 | 通规层已覆盖 | scripts/rules/series/naval/amphibious.gd<br>scripts/rules/series/naval/beach_assault.gd | — |
| `naval.carrier` | RULES | OCS v4.3 §18.2c | 通规层已覆盖 | scripts/rules/series/reinforcement.gd<br>scripts/rules/series/naval/carriers.gd | — |
| `naval.carriers` | RULES | OCS v4.3 §18.2 | 通规层已覆盖 | scripts/rules/series/reinforcement.gd<br>scripts/rules/series/naval/carriers.gd | — |
| `naval.combat` | RULES | OCS v4.3 §18.3 | 通规层已覆盖 | scripts/rules/series/naval/combat.gd | — |
| `naval.landing` | RULES | OCS v4.3 §18.4d | 通规层已覆盖 | scripts/rules/series/naval/landing_craft.gd<br>scripts/rules/series/naval/ports.gd | — |
| `naval.landing-craft` | RULES | OCS v4.3 §18.4 | 通规层已覆盖 | scripts/rules/series/naval/landing_craft.gd<br>scripts/rules/series/naval/ports.gd | — |
| `naval.ports` | RULES | OCS v4.3 §19.0a–e | 通规层已覆盖 | scripts/rules/series/naval/ports.gd<br>scripts/rules/series/naval_verdict.gd<br>scripts/rules/series/pool_draw.gd<br>scripts/rules/series/naval/sealift.gd | — |
| `naval.sealift` | RULES | OCS v4.3 §19.0f | 通规层已覆盖 | scripts/rules/series/naval/sealift.gd<br>scripts/rules/series/naval_verdict.gd<br>scripts/rules/series/pool_draw.gd<br>scripts/rules/series/naval/ports.gd | — |
| `naval.ships` | RULES | OCS v4.3 §18.1 | 通规层已覆盖 | scripts/rules/series/naval/landing_craft.gd<br>scripts/rules/series/naval/ships.gd | — |
| `numbers.rounding` | RULES | OCS v4.3 §4.1–§4.3 | 两层共用 | scripts/rules/series/rounding.gd | works/third-winter/rules/campaign_combat_losses.gd |
| `overrun` | RULES | OCS v4.3 §8.0–§8.1 | 两层共用 | scripts/rules/series/overrun.gd | works/third-winter/rules/campaign_overrun.gd<br>works/third-winter/rules/overrun.gd |
| `phase.exploitation` | RULES | OCS v4.3 §11.0 | 通规层已覆盖 | scripts/rules/series/exploitation_phase.gd | — |
| `phase.reaction` | RULES | OCS v4.3 §7.0 | 通规层已覆盖 | scripts/rules/series/phase_names.gd<br>scripts/rules/series/phase_order.gd<br>scripts/rules/series/reaction_phase.gd | — |
| `reinforcement` | RULES | OCS v4.3 §13.6a–§13.6c | 两层共用 | scripts/rules/series/reinforcement.gd | works/third-winter/rules/reinforcement_board.gd<br>works/third-winter/rules/reinforcement.gd |
| `replacement` | RULES | OCS v4.3 §13.5a–§13.5c | 通规层已覆盖 | scripts/rules/series/replacement.gd<br>scripts/rules/series/contracts/unit_model.gd | — |
| `retreat` | RULES | OCS v4.3 §9.12–§9.12g | 两层共用 | scripts/rules/series/retreat.gd | works/third-winter/rules/retreat.gd |
| `sequence.simulcast` | RULES | OCS v4.3 §2.4 | 两层共用 | scripts/rules/series/simulcast.gd<br>scripts/rules/series/step_loss.gd | works/third-winter/rules/combat_losses.gd<br>works/third-winter/rules/campaign_fortress.gd<br>works/third-winter/rules/campaign_kampfgruppe.gd<br>works/third-winter/rules/reinforcement_board.gd<br>works/third-winter/rules/reinforcement.gd<br>works/third-winter/rules/remnants.gd |
| `supply.attrition` | RULES | OCS v4.3 §12.8b–c、Charts p.2 | 两层共用 | scripts/rules/series/step_loss.gd<br>scripts/rules/series/attrition.gd<br>scripts/rules/series/breakout.gd | works/third-winter/rules/campaign_supply_stage.gd |
| `supply.board` | RULES | OCS v4.3 §12.3 | 两层共用 | scripts/rules/series/hq.gd<br>scripts/rules/series/supply_network.gd<br>scripts/rules/series/supply_requirements.gd<br>scripts/rules/series/trace_targets.gd | works/third-winter/rules/campaign_fuel.gd |
| `supply.capture` | RULES | OCS v4.3 §12.11 | 通规层已覆盖 | scripts/rules/series/capture.gd | — |
| `supply.special` | RULES | OCS v4.3 §12.9a–c | 通规层已覆盖 | scripts/rules/series/supply_requirements.gd | — |
| `supply.trace` | RULES | OCS v4.3 §12.3、§12.6 | 两层共用 | scripts/rules/series/hq.gd<br>scripts/rules/series/supply_network.gd<br>scripts/rules/series/supply_requirements.gd<br>scripts/rules/series/trace_targets.gd<br>scripts/rules/series/trace_path.gd | works/third-winter/rules/campaign_fuel.gd<br>works/third-winter/rules/campaign_supply_stage.gd |
| `supply.transport` | RULES | OCS v4.3 §12.2 | 两层共用 | scripts/rules/series/supply_dumps.gd<br>scripts/rules/series/supply_transport.gd<br>scripts/rules/series/contracts/board.gd | works/third-winter/rules/sp_payment.gd<br>works/third-winter/rules/transport_load.gd |
| `transport.points` | RULES | OCS v4.3 §13.2a–§13.2i | 两层共用 | scripts/rules/series/transport_points.gd<br>scripts/rules/series/ground_logistics.gd<br>scripts/rules/series/contracts/board.gd | works/third-winter/rules/transport_load.gd<br>works/third-winter/rules/retreat.gd<br>works/third-winter/rules/transport_points.gd |
| `visibility.fog` | RULES | OCS v4.3 §4.9a–e、§4.8b | 两层共用 | scripts/rules/series/fog_of_war.gd<br>scripts/rules/series/reinforcement.gd<br>scripts/rules/series/stacking.gd<br>scripts/rules/series/naval/ships.gd | works/third-winter/rules/campaign_reserve.gd<br>works/third-winter/rules/stacking.gd |
| `weather` | RULES | OCS v4.3 §17.0a–d | 通规层已覆盖 | scripts/rules/series/weather.gd | — |
