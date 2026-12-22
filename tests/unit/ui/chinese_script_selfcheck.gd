extends "res://tests/unit/self_check.gd"
## Checks the table, the saved option and the drawing helpers without opening the main scene.

const FONTS: Array[FontFile] = [PixelUiFont.SMALL, PixelUiFont.MEDIUM, PixelUiFont.LARGE, UiSkin.FONT]
const SAMPLES := {
	"简体中文": "簡體中文",
	# One Simplified character with several Traditional forms.
	"尽快耗尽，黄须戟必须": "儘快耗盡，黃鬚戟必須",
	"皇天后土，从今往后": "皇天后土，從今往後",
	"日行千里，密道里有光": "日行千里，密道裡有光",
	"水干了，干得好，干将剑": "水乾了，幹得好，干將劍",
	"他着急了": "他著急了",
	# Names.
	"文丑、于禁、凌统、蒋干、张郃": "文丑、于禁、凌統、蔣幹、張郃",
	# Story text that the general dictionary gets wrong.
	"请将军准我入伍！": "請將軍准我入伍！",
	"那卷书就藏在东墙": "那卷書就藏在東牆",
	# Taiwan wording is limited to system screens.
	"岂非默认曹丕": "豈非默認曹丕",
	"默认": "預設",
	"恢复默认": "恢復預設",
	"设置": "設定",
	"切换到全屏": "切換到全螢幕",
	"像素字体": "像素字型",
	"存档 3": "存檔 3",
	"": "",
}


## Records what reaches the screen, in the order it is drawn.
class Recorder:
	extends RefCounted
	var canvas_width := 256
	var center_offset_x := 0
	var drawn: Array[String] = []

	func draw_text(text: String, _x, _y, _w, _h, _points, _ink, _right := false) -> void:
		drawn.append(text)

	func draw_text_aligned(text: String, _x, _y, _w, _h, _points, _ink, _font, _horizontal, _vertical := 0) -> void:
		drawn.append(text)

	func blit_ui_sprite(_texture, _border, _bounds, _tint, _window := false, _flip_x := false) -> void:
		pass


func _initialize() -> void:
	GameplaySettings.settings_path = "user://chinese_script_selfcheck.json"
	_check_option()
	_check_samples()
	var db := RomDatabase.load_game()
	_check_game_text(db)
	_check_drawing(db)
	print("ChineseScript FAILS=", _fails)
	quit(0 if _fails == 0 else 1)


func _check_option() -> void:
	_ok(ChineseScript.display("设置") == "设置", "Simplified is the default")
	GameplaySettings.set_text_script(GameplaySettings.TextScript.TRADITIONAL)
	GameplaySettings.settings = null
	_ok(ChineseScript.display("设置") == "設定", "the choice is read back from disk")
	GameplaySettings.set_text_script(GameplaySettings.TextScript.SIMPLIFIED)
	_ok(ChineseScript.display("设置") == "设置", "switching back applies at once")
	var data := GameplaySettings.SettingsData.new()
	for value in [7, -1, "1", null]:
		data.overwrite({"textScript": value})
		_ok(data.text_script == GameplaySettings.TextScript.SIMPLIFIED, "ignore an invalid value: %s" % [value])


func _check_samples() -> void:
	for source: String in SAMPLES:
		var shown := ChineseScript.to_traditional(source)
		_ok(shown == SAMPLES[source], "%s -> %s" % [source, shown])
	_ok(ChineseScript.to_traditional("提高防\n御能力\n") == "提高防\n禦能力\n", "a phrase split by a line break")
	_ok(ChineseScript.to_traditional("切换到全屏\n取消") == "切換到全螢幕\n取消", "a longer word keeps the line break")


func _check_game_text(db: RomDatabase) -> void:
	var lines: Array[String] = []
	for dialogue in db.data.dialogues:
		if dialogue.text != null:
			lines.append(dialogue.text)
	for group in [db.data.characters, db.data.items, db.data.tactics]:
		for record in group:
			lines.append(str(record.name))
	var resized := 0
	var missing := {}
	for line in lines:
		var shown := ChineseScript.to_traditional(line)
		# Typing and line wrapping count characters in the source text.
		resized += int(shown.length() != line.length())
		for i in shown.length():
			var code := shown.unicode_at(i)
			if code > 0x2000 and FONTS.any(func(font): return not font.has_char(code)):
				missing[shown[i]] = true
	_ok(lines.size() > 1000 and resized == 0, "%d game texts keep their length" % lines.size())
	_ok(missing.is_empty(), "glyphs missing from the fonts: " + "".join(missing.keys()))
	missing.clear()
	for code: int in ChineseScript._characters.values():
		if FONTS.any(func(font): return not font.has_char(code)):
			missing[String.chr(code)] = true
	_ok(ChineseScript._characters.size() > 2000 and missing.is_empty(), "all fonts cover the character table")


func _check_drawing(db: RomDatabase) -> void:
	GameplaySettings.set_text_script(GameplaySettings.TextScript.TRADITIONAL)
	var art := RomArt.new(db)
	var screen := Recorder.new()
	art.text(screen, "千里 防御", 0, 0)
	_ok("".join(screen.drawn) == "千里防禦", "phrases survive drawing one character at a time")
	screen.drawn.clear()
	UiSkin.text(screen, "关闭后双指轻点屏幕即可恢复", 0, 0, 200, 16, 10)
	_ok(screen.drawn == ["關閉後雙指輕點螢幕即可恢復"], "menu text")

	var panel := DialoguePanel.new("请尽快回来，那只好直接复活。", 0, Callable(), RomTextFormatter.new(db), false, Callable())
	var source := panel.current
	var page := ChineseScript.to_traditional(source)
	var steady := true
	for count in range(1, source.length() + 1):
		panel.revealed = count
		screen.drawn.clear()
		panel.draw(screen, art, 0.0)
		steady = steady and "\n".join(screen.drawn) == page.left(count)
	_ok(steady and panel.current == source, "typed characters never change and the source text is kept")

	for i in ChineseScript.CACHE_LIMIT + 10:
		ChineseScript.display("损失 %d 兵" % i)
	_ok(ChineseScript._cache.size() <= ChineseScript.CACHE_LIMIT, "changing numbers cannot grow the cache forever")
	GameplaySettings.set_text_script(GameplaySettings.TextScript.SIMPLIFIED)
