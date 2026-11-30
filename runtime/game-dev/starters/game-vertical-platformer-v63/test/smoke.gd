extends SceneTree

func _init() -> void:
    call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
    if not condition:
        push_error("[SMOKE_FAIL] " + message)
        quit(1)

func _run() -> void:
    var save_store: Node = root.get_node("SaveStore")
    var old_best_score := int(save_store.get("best_score"))
    var old_best_height := int(save_store.get("best_height"))
    var old_balance := int(save_store.get("star_balance"))
    var old_total := int(save_store.get("total_stars_earned"))
    var old_unlocked: Array = save_store.get("unlocked_skins").duplicate()
    var old_selected := String(save_store.get("selected_skin"))
    var old_token := String(save_store.get("last_settlement_token"))
    var title_scene: PackedScene = load("res://scenes/title_screen.tscn")
    _expect(title_scene != null, "title scene loads")
    var title: Node = title_scene.instantiate()
    root.add_child(title)
    await process_frame
    title.queue_redraw()
    await process_frame
    _expect((title.get("skin_rects") as Array).size() == 4, "skin shop lays out four cards")
    _expect(title._skin_name("lime") == root.get_node("I18n").t("skin.lime.name"), "default skin display name resolves through localization")
    title.queue_free()
    await process_frame

    var game_scene: PackedScene = load("res://scenes/game.tscn")
    var game: Node = game_scene.instantiate()
    root.add_child(game)
    await process_frame
    _expect((game.get("selected_frames") as Array).size() == 12, "selected skin keeps twelve animation frames")
    _expect((game.get("platforms") as Array).size() >= 34, "four-stage course contains enough platforms")
    _expect((game.get("monsters") as Array).size() >= 5, "course contains monster obstacles")
    _expect((game.get("pickups") as Array).size() >= 4, "course contains shields and jetpacks")
    _expect(game._stage_for_height(0) == 0 and game._stage_for_height(1300) == 1 and game._stage_for_height(2600) == 2 and game._stage_for_height(3900) == 3, "height maps to all four stages")
    _expect(float(game.STAGES[0].wmin) > float(game.STAGES[3].wmin), "platforms become narrower")
    _expect(float(game.STAGES[0].enemy) < float(game.STAGES[3].enemy), "monster density increases")
    _expect(float(game.STAGES[0].step) < float(game.STAGES[3].step), "horizontal spread increases")

    game.set("stars_collected", 2)
    game.set("shield_charges", 1)
    var balance_before_milestone := int(save_store.get("star_balance"))
    game._finish(true)
    _expect(int(game.get("level_number")) == 2 and int(game.get("state")) == game.RunState.PLAYING, "milestone continues directly into the next endless region")
    _expect(int(game.get("stars_collected")) == 2 and int(game.get("shield_charges")) == 1, "milestone preserves run rewards and active protection")
    _expect(int(save_store.get("star_balance")) == balance_before_milestone and not bool(game.get("settled")), "milestone does not settle or interrupt the run")
    _expect(float(game._level_gap_bonus()) > 0.0 and float(game._level_width_penalty()) > 0.0, "next level increases gaps and narrows platforms")
    _expect(float(game._level_step_bonus()) > 0.0 and float(game._level_enemy_bonus()) > 0.0, "next level increases spread and monster pressure")
    _expect(float(game._level_move_bonus()) > 0.0 and float(game._level_crumble_bonus()) > 0.0, "next level increases moving and crumble platform pressure")
    var previous_difficulty := [game._level_gap_bonus(), game._level_width_penalty(), game._level_step_bonus(), game._level_move_bonus(), game._level_crumble_bonus(), game._level_enemy_bonus()]
    for test_level in range(3, 7):
        game.set("level_number", test_level)
        var current_difficulty := [game._level_gap_bonus(), game._level_width_penalty(), game._level_step_bonus(), game._level_move_bonus(), game._level_crumble_bonus(), game._level_enemy_bonus()]
        for metric in range(current_difficulty.size()):
            _expect(float(current_difficulty[metric]) >= float(previous_difficulty[metric]), "difficulty metrics never decrease across levels")
        previous_difficulty = current_difficulty
    game.set("level_number", 2)

    game.set("bounce_timer", 0.01)
    game._physics_process(0.02)
    _expect(float((game.get("player_velocity") as Vector2).y) < 0.0, "automatic bounce launches the hero")

    var monsters: Array = game.get("monsters")
    var shield_monster: Dictionary = monsters[0]
    game.set("shield_charges", 1)
    game.set("player_pos", game._monster_pos(shield_monster))
    game.set("player_velocity", Vector2.ZERO)
    game._check_monsters(float((game.get("player_pos") as Vector2).y + game.PLAYER_BOTTOM))
    _expect(int(game.get("shield_charges")) == 0 and int(game.get("state")) == game.RunState.PLAYING, "shield absorbs one monster collision")
    _expect(not bool(shield_monster.alive), "shield collision clears the monster")

    var danger_monster: Dictionary = monsters[1]
    game.set("player_pos", game._monster_pos(danger_monster))
    game.set("player_velocity", Vector2.ZERO)
    game._check_monsters(float((game.get("player_pos") as Vector2).y + game.PLAYER_BOTTOM))
    _expect(int(game.get("state")) == game.RunState.GAME_OVER, "unshielded monster collision ends the run")
    _expect(bool(game.get("settled")) and int(save_store.get("star_balance")) == balance_before_milestone + 2, "failure settles the complete endless run once")
    game.set("state", game.RunState.PLAYING)
    game.set("player_pos", Vector2(220.0, 420.0))
    game.pickups.append(game._pickup(game.player_pos.x, game.player_pos.y, game.PickupType.JETPACK))
    game._collect_pickups()
    var jet_start_y: float = (game.get("player_pos") as Vector2).y
    for step in range(12):
        game._physics_process(0.1)
    var jet_climb := jet_start_y - float((game.get("player_pos") as Vector2).y)
    _expect(float(game.get("jetpack_time")) <= 0.0 and jet_climb > 300.0, "short jetpack provides a meaningful upward burst")
    _expect(jet_climb < 900.0, "one jetpack only crosses a short cluster of platforms")

    var token := "smoke-%d" % Time.get_ticks_usec()
    save_store.set("star_balance", 20)
    save_store.set("total_stars_earned", maxi(20, old_total))
    save_store.set("unlocked_skins", ["lime"])
    save_store.set("selected_skin", "lime")
    var before_settle := int(save_store.get("star_balance"))
    save_store.call("settle_run", 0, 0, 3, token)
    save_store.call("settle_run", 0, 0, 3, token)
    _expect(int(save_store.get("star_balance")) == before_settle + 3, "run stars settle once per token")
    _expect(bool(save_store.call("unlock_skin", "sea")) and String(save_store.get("selected_skin")) == "sea", "stars unlock and equip a skin")
    _expect(bool(save_store.call("select_skin", "lime")), "unlocked skin can be selected")
    save_store.set("best_score", old_best_score)
    save_store.set("best_height", old_best_height)
    save_store.set("star_balance", old_balance)
    save_store.set("total_stars_earned", old_total)
    save_store.set("unlocked_skins", old_unlocked)
    save_store.set("selected_skin", old_selected)
    save_store.set("last_settlement_token", old_token)
    save_store.call("_save")

    game.queue_free()
    await process_frame
    root.get_node("AudioDirector").queue_free()
    await process_frame
    await create_timer(0.15).timeout
    print("[SMOKE_PASS] endless milestones, one-run settlement, short jetpack climb=%dm, increasing difficulty, 青柠, economy and replay verified" % int(jet_climb))
    quit(0)
