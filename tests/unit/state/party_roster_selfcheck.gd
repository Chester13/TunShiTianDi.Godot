extends "res://tests/unit/self_check.gd"

## 不启动主场景，单独验证武将状态、队伍变化和两条存档读取路径。
func _initialize() -> void:
	var db: RomDatabase = RomDatabase.load_data()
	_check_profiles(db)
	_check_policy()
	_check_order()
	_check_recruitment(db)
	_check_reserve(db)
	_check_map_formation(db)
	_check_four_officer_battle(db)
	print("Roster FAILS=", _fails)
	quit(0 if _fails == 0 else 1)


func _check_profiles(reference: RomDatabase) -> void:
	var catalog := load("res://assets/data/officers.tres") as OfficerCatalog
	var profiles := catalog.instantiate_profiles(reference.data.characters)
	_ok(profiles.size() == 240, "人物表完整且编号唯一")
	var runtime := RomDatabase.load_game()
	var differences := []
	for original in reference.data.characters:
		var current = runtime.character(original.id)
		for field in original.get_property_list():
			if not (field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
				continue
			if original.get(field.name) != current.get(field.name):
				differences.append([original.id, field.name])
	_ok(differences.is_empty(), "人物属性与 1.0.7 参考值一致 %s" % [differences])
	var copy := catalog.duplicate(true) as OfficerCatalog
	copy.profiles.reverse()
	copy.profiles[0].strength += 1
	var edited := copy.instantiate_profiles(reference.data.characters)
	_ok(edited.size() == 240 and edited.back().strength == copy.profiles[0].strength
			and edited.back().strength != reference.data.characters.back().strength,
			"按编号读取编辑结果，不污染原表")
	copy.profiles[0] = copy.profiles[1]
	_ok(copy.instantiate_profiles(reference.data.characters).is_empty(), "拒绝重复身份")


func _check_policy() -> void:
	var policy := OfficerStatus.POLICY
	_ok(policy.xuzhou_recruits == [16, 186], "徐州解锁名单")
	_ok(policy.changsha_officers == [65, 66], "长沙驻守名单")
	_ok(policy.sima_recruits == [114, 115, 116, 117, 118, 119, 122, 123, 131, 132, 133, 134, 149, 150],
			"司马懿兵变名单")
	_ok(policy.protected_from_storage == [168, 169, 170, 188, 213], "寄存限制")
	_ok(policy.protected_from_dismissal == [212, 159, 215, 65, 176, 174, 175, 157, 66,
			177, 164, 160, 172, 173, 188, 213, 214], "遣散限制")


func _check_order() -> void:
	var state := GameState.new_game()
	var original: Array = state.formation.duplicate()
	for invalid in [[0, 0, 1], [0, 1], [0, 1, 6]]:
		_ok(not PartyRoster.reorder(state, invalid) and state.formation == original,
				"无效列队保持原顺序")
	_ok(PartyRoster.reorder(state, [1, 0, 2]) and state.formation == [170, 169, 168],
			"列队以物理位置选择武将")
	state.strategist_id = 170
	_ok(state.active_party().map(func(m): return m.id) == [169, 168, 170], "军师后补出战")
	_ok(state.map_party_ids() == [170, 169, 168], "地图仍按列队顺序")


func _check_recruitment(db: RomDatabase) -> void:
	var state := GameState.new_game()
	state.set_flag(0x631080, true)
	state.set_flag(0x63BA80, true)
	state.set_flag(CampaignContracts.CampaignFlags.TAO_QIAN_SUCCESSION, true)
	var restored := GameState.from_dict(state.to_dict())
	var loaded = SaveStore._deserialize(JSON.stringify(SaveStore._to_dict(state)))
	for team in [restored, loaded]:
		_ok(team.flag(0x631090) and team.flag(0x63BA90) and not team.flag(0x631080),
				"旧档两种入口的解锁结果一致")
		team.recruit(16, db)
		team.recruit(16, db)
		_ok(team.formation.count(16) == 1 and not OfficerStatus.can_defend(team, db, 5, 16),
				"重复招募不复制，加入后不再守城")
		team.store_member(16)
		team.set_flag(0x631090, true)
		_ok(OfficerStatus.encounter(team, 16, db) == 0 and not OfficerStatus.can_defend(team, db, 5, 16),
				"寄存优先于残留野战标记")
		team.dismiss_reserve(0)
		_ok(OfficerStatus.encounter(team, 16, db) == OfficerStatus.RECRUITABLE, "遣散后重回野外")


func _check_reserve(db: RomDatabase) -> void:
	var team := GameState.new_game()
	for id in [16, 17, 18, 19]:
		team.recruit(id, db)
	_ok(team.recruit(20, db) == [true, true] and team.reserve == [20], "满编后转入编成所")
	team.member(16).soldiers = 0
	team.store_member(19)
	team.store_member(16)
	var loaded := GameState.from_dict(team.to_dict())
	_ok(loaded.validate() and loaded.reserve == [20, 19, 16], "保留寄存顺序")
	_ok(loaded.withdraw_member(2, 100, db) and loaded.member(16).soldiers == 0
			and loaded.member(16).physical_slot == 3, "阵亡武将取回不复活，优先占用最小空槽")
	_ok(loaded.validate(), "取回后队伍、装备与空槽一致")


## Five officers in crane formation. The strategist 213 takes the last place.
func _formed_team(db: RomDatabase) -> GameState:
	var team := GameState.new_game()
	team.recruit(213, db)
	team.recruit(215, db)
	team.level = 45
	team.strategist_id = 213
	_ok(team.set_map_formation(FormationRules.FormationId.CRANE)
			and team.map_formation_slots == [168, 169, 170, 215, 213], "五人布阵")
	return team


func _check_map_formation(db: RomDatabase) -> void:
	const CRANE := FormationRules.FormationId.CRANE
	const SCATTER := FormationRules.FormationId.SCATTER
	var team := _formed_team(db)
	team.recruit(16, db)
	_ok(team.map_formation_id == CRANE and team.map_formation_slots == [168, 169, 170, 215, 16],
			"武将加入后保留阵型，阵位沿用出战规则")
	var order: Array = team.formation.map(func(id): return team.member(id).physical_slot)
	order.reverse()
	_ok(PartyRoster.reorder(team, order) and team.map_formation_id == CRANE
			and team.map_formation_slots == [16, 215, 170, 169, 168], "列队后保留阵型，阵位随队列更新")
	for loaded in [GameState.from_dict(team.to_dict()),
			SaveStore._deserialize(JSON.stringify(SaveStore._to_dict(team)))]:
		_ok(loaded.validate() and loaded.map_formation_id == CRANE
				and loaded.map_formation_slots == team.map_formation_slots, "读档保留阵型和阵位")

	# One casualty leaves a gap. The reserve steps in only when fewer than four remain.
	team.member(215).soldiers = 0
	team.normalize_map_formation()
	_ok(team.map_formation_slots == [16, 215, 170, 169, 168], "一人阵亡时其余武将不换位")
	team.member(16).soldiers = 0
	team.normalize_map_formation()
	_ok(team.map_formation_id == CRANE and team.map_formation_slots == [170, 169, 168, 213],
			"阵中不足四人时由后排补位")
	team.member(170).soldiers = 0
	team.normalize_map_formation()
	_ok(team.map_formation_id == SCATTER and team.map_formation == SCATTER, "全队不足四人时散阵")
	team.member(170).soldiers = 1
	_ok(team.map_formation_id == SCATTER, "散阵后补足人数不会自动恢复")

	team = _formed_team(db)
	team.store_member(215)
	_ok(team.map_formation_id == CRANE and team.map_formation_slots == [168, 169, 170, 213],
			"离队后剩四人仍保留阵型")
	team.withdraw_member(0, 100, db)
	_ok(team.map_formation_id == CRANE and team.map_formation_slots == [168, 169, 170, 215, 213],
			"归队后补回五个阵位")
	team.store_member(215)
	team.detach_story_member(170)
	_ok(team.map_formation == SCATTER, "离队后剩三人时散阵")

	team = _formed_team(db)
	team.recruit(16, db)
	team.detach_story_member(213)
	_ok(team.party.size() == 5 and team.map_formation == SCATTER, "军师离队时散阵")


func _check_four_officer_battle(db: RomDatabase) -> void:
	const CRANE := FormationRules.FormationId.CRANE
	var team := _formed_team(db)
	team.store_member(215)
	var allies := GameBattle._deployed_members(team).map(
			func(member): return BattleLoadout.from_party(db, team, member))
	var enemy = BattleLoadout.from_party(db, team, team.member(168))
	var battle := BattleEngine.new(allies, [enemy], 1)
	_ok(allies.size() == 4 and battle.set_initial_formation(0, team.map_formation_id)
			and battle.formation(0) == CRANE, "四人带阵开战")
	team.keep_battle_formation(battle.formation(0), battle.allies)
	_ok(team.map_formation_id == CRANE and team.map_formation_slots == [168, 169, 170, 213],
			"四人战后保留阵型")
	battle = BattleEngine.new(allies.slice(0, 3), [enemy], 1)
	_ok(not battle.set_initial_formation(0, CRANE), "三人不能带阵开战")
