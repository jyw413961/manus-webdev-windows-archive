extends SceneTree

func _init() -> void:
    call_deferred("_run")

func _run() -> void:
    var main_path := String(ProjectSettings.get_setting("application/run/main_scene", ""))
    if main_path != "res://scenes/title_screen.tscn":
        push_error("[PCK_BOOT_FAIL] unexpected main scene: " + main_path)
        quit(1)
        return
    var i18n := root.get_node_or_null("I18n")
    if i18n == null or not FileAccess.file_exists("res://localization/en.json") or not FileAccess.file_exists("res://localization/zh-CN.json"):
        push_error("[PCK_BOOT_FAIL] localization service or catalogs missing")
        quit(1)
        return
    i18n.set_locale("zh-CN", false)
    if i18n.t("help.title") != "怎么玩" or i18n.t("skin.current", {"skin": "青柠"}) != "当前：青柠":
        push_error("[PCK_BOOT_FAIL] packed Chinese copy or placeholders missing")
        quit(1)
        return
    i18n.set_locale("en", false)
    if i18n.t("help.title") != "How to play":
        push_error("[PCK_BOOT_FAIL] packed English copy missing")
        quit(1)
        return
    var scene: PackedScene = load(main_path)
    if scene == null:
        push_error("[PCK_BOOT_FAIL] main scene missing")
        quit(1)
        return
    var node := scene.instantiate()
    root.add_child(node)
    await process_frame
    print("[PCK_BOOT_PASS] configured main scene loaded from exported resources")
    quit(0)
