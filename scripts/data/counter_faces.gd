extends RefCounted

## L3（三作共用）：算子印面贴图索引，键 `<source_db>|<印面名>`，值 `{combat, move}` 面文件名。
## TFB/克里米亚单作盘面与东线联动盘面都查这一份。索引由 `tools/build-counter-faces.py` 从三作仓库内数据
## （第三冬 packs 的 `catalog.definitions/markers`、TFB `counters.json`、CRM `data/source/units.json`）生成；
## 贴图本体不入库，放在 `local_assets/<work>/images`（见 `tools/sync-counter-art.ps1`）。
## 本层只做「名字 → 文件名」查表，不加载纹理、不判规则。

const JsonFile := preload("res://scripts/data/json_file.gd")

const PATH := "res://data/counter-faces.json"
## 作品 id → 数据里的来源库代号（合并快照的 `source_db`）。
const DB_OF_WORK := {"third-winter": "ttw", "tfb": "tfb", "crimea": "crimea"}

static var _faces: Dictionary = {}
static var _loaded := false


## 取某件的面文件名：`move_face` 为真取移动面，缺移动面时回落战斗面；查不到返回空串（调用方占位）。
static func face(db: String, name: String, move_face: bool = false) -> String:
	if db.is_empty() or name.is_empty():
		return ""
	var row: Variant = _index().get(db + "|" + name, null)
	if not row is Dictionary:
		return ""
	var entry: Dictionary = row
	var picked := str(entry.get("move" if move_face else "combat", ""))
	if picked.is_empty():
		picked = str(entry.get("combat", ""))
	return picked


static func db_of(work: String) -> String:
	return str(DB_OF_WORK.get(work, work))


static func count() -> int:
	return _index().size()


static func has(db: String, name: String) -> bool:
	return _index().has(db + "|" + name)


static func _index() -> Dictionary:
	if _loaded:
		return _faces
	_loaded = true
	var file := JsonFile.read(PATH)
	if not file.ok:
		return _faces
	var document: Variant = file.value.document
	if not document is Dictionary:
		return _faces
	var table: Variant = (document as Dictionary).get("faces", {})
	if table is Dictionary:
		_faces = table
	return _faces
