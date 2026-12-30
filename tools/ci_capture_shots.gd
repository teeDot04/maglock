extends SceneTree

const OUT_DIR := "res://build/shots"
const SHOT_SIZE := Vector2i(960, 540)

func _initialize() -> void:
    call_deferred("_run")

func _wait_frames(count: int) -> void:
    for _i in range(count):
        await process_frame

func _mean_luma(img: Image) -> float:
    var w: int = img.get_width()
    var h: int = img.get_height()
    if w <= 0 or h <= 0:
        return 0.0
    var total: float = 0.0
    var samples: int = 0
    for gy in range(1, 16):
        for gx in range(1, 16):
            var c: Color = img.get_pixel((w * gx) / 16, (h * gy) / 16)
            total += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
            samples += 1
    return total / float(max(1, samples))

func _save_shot(shot_name: String, abs_dir: String) -> void:
    await _wait_frames(3)
    await RenderingServer.frame_post_draw
    var img: Image = root.get_texture().get_image()
    if img == null or img.is_empty():
        push_error("Shot '%s' returned empty image." % shot_name)
        return
    var luma: float = _mean_luma(img)
    var out_path: String = abs_dir.path_join(shot_name + ".png")
    var err: Error = img.save_png(out_path)
    if err != OK:
        push_error("Failed saving '%s' (err=%d)." % [out_path, err])
        return
    print("SHOT SAVED: %s (%dx%d, mean_luma=%.3f)" % [shot_name + ".png", img.get_width(), img.get_height(), luma])
    if luma < 0.015:
        print("::warning::Shot %s.png looks nearly black (mean_luma=%.3f)" % [shot_name, luma])

func _run() -> void:
    var main_path: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
    if main_path.is_empty():
        push_error("No application/run/main_scene configured in project.godot.")
        quit(1)
        return

    var packed: PackedScene = ResourceLoader.load(main_path) as PackedScene
    if packed == null:
        push_error("Failed loading main scene: %s" % main_path)
        quit(1)
        return

    var abs_dir: String = ProjectSettings.globalize_path(OUT_DIR)
    DirAccess.make_dir_recursive_absolute(abs_dir)

    root.size = SHOT_SIZE
    var scene_inst: Node = packed.instantiate()
    root.add_child(scene_inst)

    await _wait_frames(10)

    var orig_cam: Camera3D = root.get_camera_3d()
    var layers: Array[Node] = root.find_children("*", "CanvasLayer", true, false)
    var layer_vis: Array[bool] = []
    for l in layers:
        var cl := l as CanvasLayer
        layer_vis.append(cl.visible if cl != null else false)
        if cl != null:
            cl.visible = false

    var cam := Camera3D.new()
    cam.near = 0.2
    cam.far = 450.0
    cam.fov = 60.0
    root.add_child(cam)

    var views: Array[Dictionary] = [
        {"name": "01_overview_birdseye", "pos": Vector3(-42.0, 34.0, 46.0), "look": Vector3(2.0, 1.0, -12.0)},
        {"name": "02_camp_zone_a", "pos": Vector3(-4.0, 4.5, 19.0), "look": Vector3(-22.0, 2.0, -6.0)},
        {"name": "03_canopy_downrange", "pos": Vector3(12.0, 1.7, 15.0), "look": Vector3(12.0, 1.4, -40.0)},
        {"name": "04_range_side_berms", "pos": Vector3(-8.0, 14.0, -4.0), "look": Vector3(12.0, 1.5, -75.0)},
        {"name": "05_backstop_looking_south", "pos": Vector3(12.0, 6.0, -175.0), "look": Vector3(12.0, 1.5, 10.0)},
    ]

    for v in views:
        cam.global_position = v["pos"]
        cam.look_at(v["look"], Vector3.UP)
        cam.make_current()
        await _save_shot(str(v["name"]), abs_dir)

    cam.queue_free()
    for i in range(layers.size()):
        var cl := layers[i] as CanvasLayer
        if cl != null:
            cl.visible = layer_vis[i]
    if orig_cam != null and is_instance_valid(orig_cam):
        orig_cam.make_current()
    await _save_shot("06_spawn_hud", abs_dir)

    quit(0)
