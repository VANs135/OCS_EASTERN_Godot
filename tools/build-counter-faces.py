# -*- coding: utf-8 -*-
"""构建联动盘面算子印面贴图索引。

来源（全部在仓库内，不读源库）：
- 第三冬：works/third-winter/data/packs/*-opening-data.json → view.catalog.definitions[*].faces
- TFB  ：works/tfb/data/counters.json → definitions[*].definition.front/back.file
- CRM  ：works/crimea/data/source/units.json → pieces[*].image / .back

键：`<source_db>|<印面名>`（编队/单位名在各自作品内唯一，merged_opening 已按组校验重名）。
输出：works/linked-campaigns/data/counter-faces.json

用法：python tools/build-counter-faces.py
"""
import json
import os
import glob
import collections

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, "works", "linked-campaigns", "data", "counter-faces.json")


def jload(path):
    with open(path, "r", encoding="utf-8") as handle:
        return json.load(handle)


def ttw_faces():
    out = {}
    files = sorted(glob.glob(os.path.join(REPO, "works", "third-winter", "data", "packs", "*-opening-data.json")))
    for path in files:
        doc = jload(path)
        catalog = doc.get("view", {}).get("catalog", {})
        defs = catalog.get("definitions", {})
        if isinstance(defs, dict):
            for _key, item in defs.items():
                if not isinstance(item, dict):
                    continue
                faces = item.get("faces")
                name = item.get("name")
                if not isinstance(faces, dict) or not name:
                    continue
                combat = faces.get("combat") or ""
                move = faces.get("move") or combat
                if not combat:
                    continue
                out["ttw|%s" % name] = {"combat": combat, "move": move}
        # 标记类（机场强度、盒标记等）另存 catalog.markers，键名即印面名
        markers = catalog.get("markers", {})
        if isinstance(markers, dict):
            for name, item in markers.items():
                if not isinstance(item, dict):
                    continue
                combat = item.get("combat") or ""
                move = item.get("move") or combat
                if not name or not combat:
                    continue
                out.setdefault("ttw|%s" % name, {"combat": combat, "move": move})
    return out


def tfb_faces():
    out = {}
    doc = jload(os.path.join(REPO, "works", "tfb", "data", "counters.json"))
    defs = doc.get("definitions", {})
    for _key, rec in defs.items():
        if not isinstance(rec, dict):
            continue
        definition = rec.get("definition", {})
        if not isinstance(definition, dict):
            continue
        name = definition.get("name") or rec.get("name") or ""
        front = definition.get("front") or {}
        back = definition.get("back") or {}
        combat = front.get("file") or ""
        move = back.get("file") or combat
        if not name or not combat:
            continue
        out["tfb|%s" % name] = {"combat": combat, "move": move}
    return out


def crm_faces():
    out = {}
    doc = jload(os.path.join(REPO, "works", "crimea", "data", "source", "units.json"))
    for piece in doc.get("pieces", []):
        if not isinstance(piece, dict):
            continue
        name = piece.get("name") or ""
        combat = piece.get("image") or ""
        move = piece.get("back") or combat
        if not name or not combat:
            continue
        out["crimea|%s" % name] = {"combat": combat, "move": move}
    return out


def main():
    faces = {}
    for part in (ttw_faces(), tfb_faces(), crm_faces()):
        for key, value in part.items():
            faces.setdefault(key, value)
    by_work = collections.Counter(key.split("|", 1)[0] for key in faces)
    doc = {
        "version": 1,
        "note": "联动盘面算子印面贴图索引：键 <source_db>|<印面名>，值 combat/move 面文件名；"
                "贴图本体放 local_assets/<work>/images（gitignore）。由 tools/build-counter-faces.py 生成。",
        "counts": dict(by_work),
        "faces": dict(sorted(faces.items())),
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as handle:
        json.dump(doc, handle, ensure_ascii=False, indent=1)
        handle.write("\n")
    print("faces:", len(faces), dict(by_work), "->", OUT)


if __name__ == "__main__":
    main()
