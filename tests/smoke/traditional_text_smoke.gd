extends SceneTree
## Opens the main screens in Traditional Chinese and looks for labels that skipped the conversion.
## Windowed runs also save screenshots. Add -- --touch-controls for the phone layout and
## -- --pixel-font for the pixel font instead of the default serif font.

const OUTPUT := "user://traditional-text/"
var app: GameApplication
var failures := 0
var screens := 0
var allowed := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, note: String) -> void:
	if not ok:
		failures += 1
		push_error(note)


func _inspect(tag: String, expected: Array = []) -> void:
	app.render_frame()
	# Panels fade in on the real clock.
	var ready := Time.get_ticks_msec() + ceili(UiScene.WINDOW_ENTRANCE * 1000) + 60
	while Time.get_ticks_msec() < ready:
		await process_frame
		app.render_frame()
	await _examine(tag, expected)


func _examine(tag: String, expected: Array) -> void:
	await process_frame
	var shown := ""
	for node in root.find_children("*", "Label", true, false):
		if node.is_visible_in_tree():
			shown += node.text + "\n"
	for word in expected:
		_check(shown.contains(word), "%s: missing %s" % [tag, word])
	var left := {}
	for i in shown.length():
		var code := shown.unicode_at(i)
		if ChineseScript._characters.has(code) and not allowed.has(code):
			left[shown[i]] = true
	_check(left.is_empty(), "%s: still Simplified: %s" % [tag, "".join(left.keys())])
	_check(not shown.strip_edges().is_empty(), tag + ": no text on screen")
	screens += 1
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var prefix := "touch-" if GameDisplay.touch_enabled else "pc-"
		root.get_texture().get_image().save_png(OUTPUT + prefix + tag + ".png")


func _settings(row: int) -> void:
	FieldSettings.show(app)
	app.menu.selection = row
	app.menu.entries[row].selected.call()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	GameplaySettings.settings_path = OUTPUT + "settings.json"
	GameplaySettings.settings = GameplaySettings.SettingsData.new()
	GameplaySettings.settings.pixel_font = "--pixel-font" in OS.get_cmdline_user_args()
	ChineseScript.to_traditional("")
	# Some characters are correct in both scripts, such as the last one in 皇后.
	for code in ChineseScript._characters.values():
		allowed[code] = true
	for group in ChineseScript._phrases.values():
		for phrase in group:
			for code in phrase[1]:
				allowed[code] = true
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1560, 720) if GameDisplay.touch_enabled else Vector2i(1280, 720)
	app = load("res://game/main/main.tscn").instantiate()
	root.add_child(app)
	# Panels start fading in again whenever the window size changes.
	for i in 8:
		await process_frame
	app.set_process(false)
	app.show_records()
	await _inspect("records", ["新的遊戲"])
	await _story()
	await _menus()
	await _battle()
	await _title()
	print("Traditional text touch=", GameDisplay.touch_enabled, " screens=", screens, " failures=", failures)
	quit(1 if failures else 0)


func _story() -> void:
	app.begin_new_game()
	app.start_village_preview()
	app.set_process(false)
	app.return_to_world()
	app.say("黄巾贼正攻打青州，请尽快赶去救援！\n那卷书就藏在密道里，你们干得好。", 166, Callable())
	app.dialogue.complete_typing_for_validation()
	await _inspect("dialogue", ["黃巾賊正攻打青州，請儘快趕去救援！", "那卷書就藏在密道裡，你們幹得好。"])
	app.dialogue = null
	app.return_to_world()


func _menus() -> void:
	app.state.level = 50
	for id in [213, 176]:
		app.state.recruit(id, app.database)
	app.state.strategist_id = 213
	app.state.maximum_sp = 208
	NostalgicOfficer.restore_party_caps(app.state, app.database)
	app.state.heal_party()
	app.recalculate_strategy_capacity()
	GameMenus.show_field_command_menu(app, GameMenus.FieldCommand.SETTINGS)
	await _inspect("commands", ["隊列", "裝備", "儲存", "讀取", "設定"])
	FieldSettings.show(app)
	await _inspect("settings", ["常用設定", "畫面設定", "按鍵設定", "返回標題介面"])
	_settings(0)
	app.menu.selection = 4
	await _inspect("settings-common", ["語言", "繁體中文"])
	_settings(1)
	await _inspect("settings-display", ["像素字型", "預設", "CRT濾鏡"])
	_settings(2)
	await _inspect("settings-assists", ["戰鬥經驗"])
	_settings(3)
	await _inspect("settings-mapping", ["恢復預設", "空白鍵", "手把"])
	GameMenus.show_equipment_menu(app)
	await _inspect("equipment")
	GameMenus.show_inventory(app)
	await _inspect("inventory")
	GameOfficerSheet.show_officer_sheet(app, 213, false, app.return_to_world)
	await _inspect("officer", ["諸葛亮", "歷練"])
	GameFieldTactics.show_field_tactic_list(app)
	await _inspect("tactics")
	GameFormation.show_field_formations(app)
	await _inspect("formations", ["鶴翼陣"])
	GameMenus.show_field_save(app)
	await _inspect("save", ["存檔 1"])
	app.return_to_world()


func _battle() -> void:
	var enemies := []
	for id in [0x88, 0x71, 0x0D, 0x65, 0xCB]:
		enemies.append(BattleLoadout.from_character(app.database, id, 1, true, 50))
	GameBattle.initialize_battle(app, enemies, -1)
	var control: BattleController = app.battle_controller
	control.instant_text = true
	control.begin_commands()
	await _inspect("battle", ["劉備", "關羽"])
	control.open_tactics()
	await _inspect("battle-tactics")
	control.begin_commands()
	var turn := BattleEngine.Turn.new()
	turn.index = app.battle.allies.find_custom(func(unit): return unit.id == app.state.strategist_id)
	turn.command = BattleTypes.BattleCommand.tactic(SanguowaiTactics.DISPEL, 0)
	var result := BattleTypes.BattleRoundResult.new()
	app.battle.use_tactic(result, turn)
	control.begin_result(result)
	await _inspect("battle-result", ["解策計"])


func _title() -> void:
	app.battle_controller = null
	GameOpening.enter_original_title(app, true)
	for group in [0, 2, 4, 5]:
		var data = app.title_view.data
		app.title_clock.frame = (data.groups[group + 1].start_frame if group < 5 else data.last_frame) - 90
		await _inspect("title-%d" % (group + 1))
	app.title_scene.hide()
	var captions := ["遊戲設計", "角色設計", "場景美術", "動畫製作", "音效製作", "程式開發", "版本製作", "製作人", "感謝你一路相伴，"]
	_check(app.ending_scene.get_child_count() == captions.size(), "every ending card is listed")
	for card in captions.size():
		app.ending_scene.show_card(card, 1.0)
		await _examine("ending-%d" % card, [captions[card]])
