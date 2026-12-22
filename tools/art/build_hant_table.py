"""Build the Simplified to Traditional table used by game/ui/chinese_script.gd (Python 3 only).

Pass a directory containing these files from data/dictionary of the OpenCC 1.4.2 release:
STCharacters.txt, STPhrases.txt, TWVariants.txt and TWVariantsPhrases.txt
https://github.com/BYVoid/OpenCC/tree/ver.1.4.2/data/dictionary
Run from the Godot project with: python3 tools/art/build_hant_table.py <directory>

The result follows the OpenCC s2tw profile: Taiwan character forms, no vocabulary changes.
Only phrases that occur in the game are kept. Run this again after adding text, then rebuild the fonts.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path

from build_pixel_font import ROOT, gb2312_hanzi

OUT = ROOT / "assets/resources/Localization/zh_hant.json"
DIGEST = {
    "STCharacters.txt": "a0ca1601c70648cf48b33c3c6210ccbecc5c7eead4b4c3daf76587ba2c03582b",
    "STPhrases.txt": "f6eab5e5c6dd7640597878d3dfc6599ee1279d2bc91561eadd8e114194e2925a",
    "TWVariants.txt": "e187278e119c427ca561180ac5da5b20e9f8681190458f35c327ce499e95a6a5",
    "TWVariantsPhrases.txt": "36df033675a2e9152927fa8419f0732a061cb4909c5060f25a5cfc9b08ffff06",
}
HANZI = re.compile(r"[\u3400-\u9fff]+")

# Names and period wording that the general dictionary cannot tell apart.
CORRECTIONS = {
    "不能象": "不能像",
    "不负所托": "不負所託",
    "占城": "佔城",
    "元叹": "元歎",
    "元后": "元後",
    "准我": "准我",
    "冲成": "沖成",
    "凌统": "凌統",
    "右杆": "右桿",
    "回复": "回復",
    "回归": "回歸",
    "回心丹": "回心丹",
    "国历史": "國歷史",
    "对冲方阵": "對衝方陣",
    "左杆": "左桿",
    "已布成": "已佈成",
    "干的": "幹的",
    "念出": "唸出",
    "念十遍": "唸十遍",
    "念咒": "唸咒",
    "念此咒": "唸此咒",
    "搜括": "搜括",
    "烧毁": "燒毀",
    "直就象": "直就像",
    "简直象": "簡直像",
    "道里": "道裡",
    "那卷": "那卷",
    "那只好": "那只好",
    "铲奸": "剷奸",
}

# Taiwan wording for system screens. These words never occur in the story.
UI_TERMS = {
    "常用设置": "常用設定",
    "画面设置": "畫面設定",
    "按键映射": "按鍵設定",
    "恢复默认": "恢復預設",
    "屏幕": "螢幕",
    "全屏": "全螢幕",
    "窗口": "視窗",
    "界面": "介面",
    "字体": "字型",
    "光标": "游標",
    "手柄": "手把",
    "触屏": "觸控",
    "触摸": "觸控",
    "菜单": "選單",
    "回车": "Enter",
    "空格": "空白鍵",
    "退格": "倒退鍵",
    "保存": "儲存",
    "原文件": "原檔案",
    "不是文件": "不是檔案",
    "原数据": "原資料",
}

# Words that also occur in the story are only replaced when they are the entire caption.
CAPTIONS = {
    "设置": "設定",
    "默认": "預設",
    "程序开发": "程式開發",
    "恢复所有按键的默认设置": "將所有按鍵恢復為預設值",
}


def load_dictionary(directory, name):
    data = (directory / name).read_bytes()
    if hashlib.sha256(data).hexdigest() != DIGEST[name]:
        raise ValueError(f"Unexpected OpenCC dictionary: {name}")
    rows = (line.split("\t") for line in data.decode("utf-8").splitlines() if line and line[0] != "#")
    return {key: values.split(" ")[0] for key, values in rows}


def segments(text, phrases, longest):
    """Yield maximum forward matches, or single characters where no phrase starts."""
    at = 0
    while at < len(text):
        size = next((n for n in range(min(longest, len(text) - at), 1, -1) if text[at:at + n] in phrases), 1)
        yield text[at:at + size]
        at += size


class OpenCC:
    """The s2tw pipeline: split once, then map each piece through two dictionary stages."""

    def __init__(self, directory):
        self.chars, self.phrases, self.variants, self.kept = (load_dictionary(directory, n) for n in DIGEST)
        self.longest = max(map(len, self.phrases))

    def piece(self, text):
        text = self.phrases.get(text) or "".join(self.chars.get(c, c) for c in text)
        longest = max(map(len, self.kept))
        return "".join(self.kept.get(p) or "".join(self.variants.get(c, c) for c in p)
                       for p in segments(text, self.kept, longest))

    def split(self, text):
        return list(segments(text, self.phrases, self.longest))

    def convert(self, text):
        return "".join(map(self.piece, self.split(text)))


def strings(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, (dict, list)):
        for item in value.values() if isinstance(value, dict) else value:
            yield from strings(item)


def game_text():
    """Every line of text shipped with the game, without markup, digits and punctuation."""
    found = []
    for path in sorted((ROOT / "assets").rglob("*.json")):
        if path != OUT:
            found.extend(strings(json.loads(path.read_text(encoding="utf-8-sig"))))
    for path in [*(ROOT / "assets/data").glob("*.tres"), *(ROOT / "game").rglob("*")]:
        if path.suffix in (".gd", ".tscn", ".tres"):
            lines = path.read_text(encoding="utf-8-sig").splitlines()
            code = "\n".join(line for line in lines if not line.lstrip().startswith("#"))
            found.extend(t.replace("\\n", "\n") for t in re.findall(r'"((?:[^"\\\n]|\\.)*)"', code))
    # ChineseScript joins the lines of a page, so check phrases across line breaks as well.
    joined = [text.replace("\n", "") for text in found]
    return sorted({run for text in found + joined for run in HANZI.findall(text)})


def replace(text, phrases, chars, longest):
    """The same rule as ChineseScript: longest phrase first, then single characters."""
    return "".join(phrases.get(p) or chars.get(p, p) for p in segments(text, phrases, longest))


def build(directory):
    opencc, runs = OpenCC(directory), game_text()
    hanzi = gb2312_hanzi().union(*runs)
    chars = {c: opencc.convert(c) for c in sorted(hanzi) if opencc.convert(c) != c}
    phrases = {}
    # Keep only what the character table gets wrong. A kept phrase can overlap text that OpenCC
    # splits differently, so keep adding the pieces on both sides until every line agrees.
    pending = runs
    while pending:
        added = {}
        for run in pending:
            if replace(run, phrases, chars, opencc.longest) == opencc.convert(run):
                continue
            pieces = [p for p in opencc.split(run) if len(p) > 1 and p not in phrases]
            wrong = [p for p in pieces if replace(p, phrases, chars, opencc.longest) != opencc.piece(p)]
            if not pieces:
                raise ValueError(f"Cannot reproduce OpenCC for {run}")
            added.update((p, opencc.piece(p)) for p in wrong or pieces)
        phrases.update(added)
        pending = [r for r in runs if replace(r, phrases, chars, opencc.longest) != opencc.convert(r)]
    for table in (CORRECTIONS, UI_TERMS):
        unused = [key for key in table if not any(key in run for run in runs)]
        if unused:
            raise ValueError(f"No longer used in the game: {unused}")
        phrases.update(table)
    return chars, phrases


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("directory", type=Path)
    characters, words = build(parser.parse_args().directory)
    table = {
        "source": "OpenCC 1.4.2 s2tw (Apache-2.0), built by tools/art/build_hant_table.py",
        "simplified": "".join(characters),
        "traditional": "".join(characters.values()),
        "phrases": dict(sorted(words.items())),
        "captions": CAPTIONS,
    }
    assert len(table["simplified"]) == len(table["traditional"])
    OUT.write_text(json.dumps(table, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    print(f"{len(characters)} characters, {len(words)} phrases, {OUT.stat().st_size} bytes")
