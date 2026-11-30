extends SceneTree
## Side Scroller smoke test: boots title and game, drives real input actions
## (run, jump, shoot, grapple, grab/throw, items, pause) and checks core state.

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _press(action: StringName, down: bool) -> void:
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _tap(action: StringName, hold: int = 3) -> void:
	_press(action, true)
	await _frames(hold)
	_press(action, false)
	await _frames(2)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await _frames(2)
	var title_scene := load("res://scenes/title_screen.tscn") as PackedScene
	var game_scene := load("res://scenes/game.tscn") as PackedScene
	if title_scene == null or game_scene == null:
		return _fail("required scene failed to load")
	var title := title_scene.instantiate()
	root.add_child(title)
	await _frames(5)
	title.queue_free()
	await _frames(2)

	var game := game_scene.instantiate()
	root.add_child(game)
	await _frames(40)
	var player = get_first_node_in_group("player")
	if player == null:
		return _fail("player was not created")
	if not player.is_on_floor():
		await _frames(30)
	if not player.is_on_floor():
		return _fail("player did not land on the ground (y=%.1f)" % player.global_position.y)
	for a in ["move_left", "move_right", "jump", "shoot", "grapple", "grab", "use_item", "switch_item", "pause", "aim_up", "aim_down"]:
		if not InputMap.has_action(a):
			return _fail("missing input action " + a)
	if game.hud == null or game.fx == null or game.proj == null:
		return _fail("core systems missing")

	# run right
	var x0: float = player.global_position.x
	_press(&"move_right", true)
	await _frames(40)
	_press(&"move_right", false)
	if player.global_position.x < x0 + 80.0:
		return _fail("player did not run right (%.1f -> %.1f)" % [x0, player.global_position.x])
	# jump
	await _tap(&"jump", 4)
	await _frames(4)
	if player.is_on_floor():
		return _fail("jump did not leave the ground")
	await _frames(70)
	# shoot
	var shots0: int = game.proj.fired_total
	await _tap(&"shoot", 2)
	await _frames(2)
	if game.proj.fired_total <= shots0:
		return _fail("shooting produced no projectile")
	# grapple fires
	_press(&"grapple", true)
	var hooked := false
	for i in 4:
		await _frames(1)
		hooked = hooked or player.hook_state != "none"
	_press(&"grapple", false)
	if not hooked:
		return _fail("grapple did not fire")
	await _frames(50)

	# walk to the first crate and grab + throw it
	if player.carried != null:
		print("[smoke] grapple test reeled in: ", player.carried.name)
		player.drop_carried()
	player.hook_state = "none"
	var crate: Node = null
	for p in game.props_list:
		if p.kind == "crate" and p.carry_state == "" and not p.dead:
			crate = p
			break
	if crate == null:
		return _fail("no crate prop in level")
	player.global_position = crate.global_position + Vector2(-60, -4)
	game.cam_left = maxf(game.cam_left, crate.global_position.x - 600.0)
	player.velocity = Vector2.ZERO
	player.facing = 1.0
	await _frames(15)
	await _tap(&"grab", 2)
	await _frames(20)
	if player.carried != crate:
		return _fail("grab did not pick up the crate (carried=%s)" % str(player.carried))
	await _tap(&"grab", 2)
	await _frames(4)
	if player.carried != null or crate.carry_state != "thrown":
		return _fail("throw did not launch the crate (state=%s)" % crate.carry_state)
	await _frames(60)

	# items: give a grenade and use it
	player.grenades = maxi(player.grenades, 1)
	player.item_sel = 0
	var g0: int = player.grenades
	await _tap(&"use_item", 2)
	await _frames(4)
	if player.grenades != g0 - 1:
		return _fail("grenade use did not consume an item")
	await _tap(&"switch_item", 2)
	if player.item_sel != 1:
		return _fail("switch item did not change the selection")
	await _frames(80)

	# grapple an enemy: spawn a grunt in front and reel it in
	var e: Node = game.spawn_enemy("grunt", player.global_position + Vector2(230, 0), {})
	await _frames(12)
	player.facing = 1.0
	await _tap(&"grapple", 2)
	var grabbed := false
	for i in 90:
		await _frames(1)
		if player.carried == e:
			grabbed = true
			break
	if not grabbed:
		return _fail("grapple did not reel the enemy in (hook=%s)" % player.hook_state)
	await _tap(&"shoot", 2)
	await _frames(30)
	if player.carried != null:
		return _fail("could not throw the grappled enemy")

	# pause toggles the tree
	game.hud.toggle_pause()
	await process_frame
	if not paused:
		return _fail("pause did not pause the tree")
	game.hud.toggle_pause()
	await process_frame
	if paused:
		return _fail("resume did not unpause")

	if get_nodes_in_group("enemy").is_empty():
		return _fail("no enemies spawned")
	print("[SMOKE_PASS] Side Scroller: run, jump, shoot, grapple, grab/throw, items, enemy grapple+throw and pause verified")
	if root.has_node("GameAudio"):
		root.get_node("GameAudio").stop_game()
	# Release the test-owned scenes before engine shutdown, including the
	# PackedScenes held by this coroutine while the mixer finishes stopping.
	game.queue_free()
	game = null
	player = null
	crate = null
	e = null
	title = null
	title_scene = null
	game_scene = null
	await _frames(3)
	await create_timer(0.2).timeout
	quit(0)


func _fail(msg: String) -> void:
	if _failed:
		return
	_failed = true
	push_error("[SMOKE_FAIL] " + msg)
	print("[SMOKE_FAIL] " + msg)
	quit(1)
