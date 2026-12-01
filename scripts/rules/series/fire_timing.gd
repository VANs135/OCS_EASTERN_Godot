extends RefCounted

## OCS v4.3 §10.0e-C/E、§2.2–2.3 — 阶段到轰炸来源的通规表。
## 海军轰炸只出现在移动／反应／进击的轰炸环节，战斗阶段只有地面火炮。
## TypeScript 镜像：packages/series/src/fire-timing.ts（同键、同值、同来源）。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const BARRAGE_SOURCES := {
	PhaseNames.MOVEMENT: ["air", "naval"],
	PhaseNames.REACTION: ["artillery", "air", "naval"],
	PhaseNames.COMBAT: ["artillery"],
	PhaseNames.EXPLOITATION: ["artillery", "air", "naval"],
}


## 该阶段允许的轰炸来源；未知阶段为空。
static func sources_for(phase: String) -> Array:
	return BARRAGE_SOURCES.get(phase, [])


static func allows_barrage_source(phase: String, source: String) -> bool:
	return sources_for(phase).has(source)
