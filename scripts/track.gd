extends Node3D

const ROAD_W := 12.0
const GRAVEL_W := 6.0
const LAPS := 3
# "p" = pasangan x,z. "h" = tinggi tiap titik (opsional, untuk elevasi).
# Koordinat pendekatan, bukan denah resmi sirkuit.
const TRACKS := {
	"valencia": {"p": [0,0, 420,0, 520,-70, 560,-190, 470,-300, 300,-300, 220,-240, 130,-300, -60,-290, -150,-190, -110,-80, -190,10, -110,110, 10,140, 70,60, 190,110, 230,30, 120,-30]},
	"mandalika": {"p": [0,0, 1100,0, 1180,-90, 1140,-200, 1000,-230, 920,-150, 830,-250, 650,-270, 560,-170, 420,-190, 330,-110, 180,-100, 60,-160, -40,-90, 10,20]},
	"portimao": {
		"p": [0,0, 300,-40, 520,-160, 600,-300, 480,-400, 360,-320, 220,-380, 60,-300, -40,-150, -120,-60, -60,80, 120,110, 260,40, 340,140, 200,220, 20,180],
		"h": [0,2,6,10,16,20,24,22,18,12,8,4,0,3,6,2],
	},
}

@export var track_id := "valencia"

var pts := PackedVector3Array()
var n := 0
var bike
var ghost: Node3D
var cam: Camera3D
var cockpit := false
var ghost_on := true
var rec_path: Array = []
var best_path: Array = []
var ghost_i := 0

var lap := 0
var lap_start := 0
var run_start := 0
var sector_hit := [false, false]
var sector_t := [0, 0]
var best_splits: Array = []
var best_ms := -1
var last_ms := -1
var last_idx := 0
var lap_invalid := false
var run_invalid := false
var off_track := false
var finished := false
var nearest_d := 0.0
var nearest_t := 0.0

var speed_l: Label
var gear_l: Label
var lap_l: Label
var time_l: Label
var sector_l: Label
var delta_l: Label
var best_l: Label
var last_l: Label
var status_l: Label
var cam_b: Button
var res_panel: PanelContainer
var res_l: Label

func _ready() -> void:
	ghost_on = Global.ghost_on
	var a: Array = TRACKS[track_id]["p"]
	var hs: Array = TRACKS[track_id].get("h", [])
	var raw := PackedVector3Array()
	for i in range(0, a.size(), 2):
		var k := i / 2
		var hgt := 0.0
		if k < hs.size():
			hgt = float(hs[k])
		raw.append(Vector3(a[i], hgt, a[i + 1]))
	pts = _chaikin(raw, 3)
	n = pts.size()
	_env()
	_build_track()
	_build_markers()
	_spawn()
	_build_hud()
	run_start = Time.get_ticks_msec()
	_update_camera(1.0)

func _chaikin(p: PackedVector3Array, iters: int) -> PackedVector3Array:
	var out := p
	for _i in iters:
		var nxt := PackedVector3Array()
		for j in out.size():
			var a := out[j]
			var b := out[(j + 1) % out.size()]
			nxt.append(a.lerp(b, 0.25))
			nxt.append(a.lerp(b, 0.75))
		out = nxt
	return out

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m

func _env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.75, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.7)
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	add_child(sun)

	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	g.mesh = pm
	g.material_override = _mat(Color(0.25, 0.55, 0.25))
	g.position = Vector3(0, -0.3, 0)
	add_child(g)

	cam = Camera3D.new()
	cam.fov = 70
	add_child(cam)
	cam.current = true

func _side(k: int) -> Vector3:
	var t := pts[(k + 1) % n] - pts[(k - 1 + n) % n]
	t.y = 0.0
	t = t.normalized()
	return Vector3(-t.z, 0.0, t.x)

func _yaw(i: int) -> float:
	var t := pts[(i + 1) % n] - pts[i]
	return atan2(-t.x, -t.z)

func _quad(st: SurfaceTool, i: int, j: int, d0: float, d1: float, y: float, col: Color) -> void:
	var ii := i % n
	var jj := j % n
	var sa := _side(ii)
	var sb := _side(jj)
	var up := Vector3(0, y, 0)
	var a0 := pts[ii] + sa * d0 + up
	var a1 := pts[ii] + sa * d1 + up
	var b0 := pts[jj] + sb * d0 + up
	var b1 := pts[jj] + sb * d1 + up
	for v in [a0, b0, a1, a1, b0, b1]:
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.add_vertex(v)

func _wall(st: SurfaceTool, i: int, j: int, d: float) -> void:
	var ii := i % n
	var jj := j % n
	var pa := pts[ii] + _side(ii) * d
	var pb := pts[jj] + _side(jj) * d
	var h := Vector3(0, 1.2, 0)
	for v in [pa, pb, pa + h, pa + h, pb, pb + h]:
		st.set_color(Color(0.6, 0.6, 0.65))
		st.set_normal(Vector3.UP)
		st.add_vertex(v)

func _build_track() -> void:
	var hw := ROAD_W * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		_quad(st, i, i + 1, -(hw + GRAVEL_W), hw + GRAVEL_W, 0.0, Color(0.78, 0.7, 0.52))
		_quad(st, i, i + 1, -hw, hw, 0.04, Color(0.2, 0.2, 0.22))
	for i in range(0, n, 2):
		var col := Color.RED if (i / 2) % 2 == 0 else Color.WHITE
		_quad(st, i, i + 2, hw, hw + 1.5, 0.06, col)
		_quad(st, i, i + 2, -hw - 1.5, -hw, 0.06, col)
	var road := StandardMaterial3D.new()
	road.vertex_color_use_as_albedo = true
	road.cull_mode = BaseMaterial3D.CULL_DISABLED
	road.roughness = 0.9
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = road
	add_child(mi)

	var ws := SurfaceTool.new()
	ws.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		_wall(ws, i, i + 1, hw + GRAVEL_W + 0.5)
		_wall(ws, i, i + 1, -(hw + GRAVEL_W + 0.5))
	var wmat := StandardMaterial3D.new()
	wmat.vertex_color_use_as_albedo = true
	wmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wm := MeshInstance3D.new()
	wm.mesh = ws.commit()
	wm.material_override = wmat
	add_child(wm)

func _build_markers() -> void:
	_marker(0, Color.WHITE)
	_marker(int(n * 0.33), Color.YELLOW)
	_marker(int(n * 0.66), Color.YELLOW)

func _marker(i: int, col: Color) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(ROAD_W, 0.1, 1.2)
	m.mesh = bm
	m.material_override = _mat(col)
	m.position = pts[i] + Vector3(0, 0.08, 0)
	m.rotation.y = _yaw(i)
	add_child(m)

func _spawn() -> void:
	var t := pts[1] - pts[0]
	t.y = 0.0
	bike = Node3D.new()
	bike.set_script(load("res://scripts/bike.gd"))
	bike.position = pts[0] + t.normalized() * 5.0
	bike.rotation.y = _yaw(0)
	add_child(bike)

	ghost = Node3D.new()
	var gm := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, 0.45, 1.6)
	gm.mesh = bm
	gm.position = Vector3(0, 0.55, 0)
	var gmat := _mat(Color(1, 1, 1, 0.35))
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.material_override = gmat
	ghost.add_child(gm)
	ghost.visible = false
	add_child(ghost)

func _nearest(p: Vector3) -> int:
	var best := 0
	var bd := INF
	var bt := 0.0
	var p2 := Vector2(p.x, p.z)
	for i in n:
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[(i + 1) % n].x, pts[(i + 1) % n].z)
		var ab := b - a
		var t := clampf((p2 - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := (a + ab * t).distance_squared_to(p2)
		if d < bd:
			bd = d
			best = i
			bt = t
	nearest_d = sqrt(bd)
	nearest_t = bt
	return best

func _ground_y(idx: int) -> float:
	return lerpf(pts[idx].y, pts[(idx + 1) % n].y, nearest_t)

func _update_camera(delta: float) -> void:
	var fwd: Vector3 = -bike.global_transform.basis.z
	if cockpit:
		var eye: Vector3 = bike.global_position + Vector3(0, 1.1, 0) + fwd * 0.2
		cam.global_position = eye
		cam.look_at(eye + fwd * 20.0, Vector3.UP)
	else:
		var want: Vector3 = bike.global_position - fwd * 7.0 + Vector3(0, 3.0, 0)
		cam.global_position = cam.global_position.lerp(want, minf(1.0, 6.0 * delta))
		cam.look_at(bike.global_position + Vector3(0, 0.8, 0) + fwd * 4.0, Vector3.UP)

func _physics_process(delta: float) -> void:
	if finished:
		return
	var elapsed := Time.get_ticks_msec() - run_start
	var idx := _nearest(bike.position)
	bike.step(delta, _ground_y(idx))
	_update_camera(delta)

	off_track = nearest_d > ROAD_W * 0.5 + 0.5
	if off_track:
		bike.speed *= 0.985
		lap_invalid = true
		run_invalid = true

	if last_idx > n * 0.8 and idx < n * 0.2:
		_finish_lap(elapsed)
		if finished:
			return
	elif absi(idx - last_idx) > n * 0.2:
		lap_invalid = true
		run_invalid = true

	var cur := elapsed - lap_start
	var frac := float(idx) / n
	if not sector_hit[0] and frac >= 0.33:
		sector_hit[0] = true
		sector_t[0] = cur
	if not sector_hit[1] and frac >= 0.66:
		sector_hit[1] = true
		sector_t[1] = cur
	last_idx = idx

	rec_path.append([cur, bike.position, bike.rotation.y])

	if ghost_on and best_path.size() > 0 and cur <= best_path[-1][0]:
		while ghost_i < best_path.size() - 1 and best_path[ghost_i][0] < cur:
			ghost_i += 1
		ghost.visible = true
		ghost.position = best_path[ghost_i][1]
		ghost.rotation.y = best_path[ghost_i][2]
	else:
		ghost.visible = false

	_update_hud(cur)

func _finish_lap(elapsed: int) -> void:
	var lap_ms := elapsed - lap_start
	var splits := [sector_t[0], sector_t[1], lap_ms]
	last_ms = lap_ms
	if not lap_invalid and (best_ms < 0 or lap_ms < best_ms):
		best_ms = lap_ms
		best_splits = splits
		best_path = rec_path.duplicate()
	lap += 1
	if lap >= LAPS:
		finished = true
		bike.speed = 0.0
		var verdict := "Lap tidak valid, tidak masuk leaderboard" if run_invalid else "Masuk leaderboard!"
		if not run_invalid:
			Global.save_time(track_id, elapsed / 1000.0)
		var best_txt := _fmt(best_ms) if best_ms >= 0 else "--"
		res_l.text = "FINISH\nTotal %s\nBest %s\n%s" % [_fmt(elapsed), best_txt, verdict]
		res_panel.visible = true
		return
	lap_start = elapsed
	sector_hit = [false, false]
	lap_invalid = false
	rec_path = []
	ghost_i = 0

func _update_hud(cur: int) -> void:
	speed_l.text = "%d km/h" % int(bike.speed * 3.6)
	gear_l.text = "Gear %d" % clampi(int(bike.speed / (bike.max_speed / 6.0)) + 1, 1, 6)
	lap_l.text = "Lap %d/%d" % [mini(lap + 1, LAPS), LAPS]
	time_l.text = _fmt(cur)
	sector_l.text = "S1 %s   S2 %s" % [_sec(0), _sec(1)]
	var d := 0.0
	var has := false
	if best_splits.size() > 0:
		if sector_hit[1]:
			d = float(sector_t[1] - best_splits[1])
			has = true
		elif sector_hit[0]:
			d = float(sector_t[0] - best_splits[0])
			has = true
	delta_l.text = ("Delta %+.3f s" % (d / 1000.0)) if has else "Delta -"
	best_l.text = "Best " + (_fmt(best_ms) if best_ms >= 0 else "--:--")
	last_l.text = "Last " + (_fmt(last_ms) if last_ms >= 0 else "--:--")
	if bike.crash_t > 0.0:
		status_l.text = "CRASH!"
	elif off_track:
		status_l.text = "OFF TRACK - LAP INVALID"
	else:
		status_l.text = ""

func _sec(i: int) -> String:
	return _fmt(sector_t[i]) if sector_hit[i] else "--"

func _fmt(ms: int) -> String:
	var s := ms / 1000.0
	return "%d:%06.3f" % [int(s) / 60, fmod(s, 60.0)]

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var box := VBoxContainer.new()
	box.position = Vector2(16, 16)
	hud.add_child(box)
	speed_l = _lbl(box, "0 km/h")
	gear_l = _lbl(box, "Gear 1")
	lap_l = _lbl(box, "Lap 1/3")
	time_l = _lbl(box, "0:00.000")
	sector_l = _lbl(box, "S1 --   S2 --")
	delta_l = _lbl(box, "Delta -")
	best_l = _lbl(box, "Best --:--")
	last_l = _lbl(box, "Last --:--")
	status_l = _lbl(box, "")
	var menu_b := Button.new()
	menu_b.text = "MENU"
	box.add_child(menu_b)
	menu_b.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/menu.tscn"))

	var gas_b := _corner_btn(hud, "GAS", 20, 20, 160, 110)
	var brake_b := _corner_btn(hud, "BRAKE", 200, 20, 160, 110)
	cam_b = _corner_btn(hud, "CAM", 380, 20, 140, 110)
	gas_b.button_down.connect(func(): bike.touch_gas = true)
	gas_b.button_up.connect(func(): bike.touch_gas = false)
	brake_b.button_down.connect(func(): bike.touch_brake = true)
	brake_b.button_up.connect(func(): bike.touch_brake = false)
	cam_b.pressed.connect(func(): cockpit = not cockpit)

	res_panel = PanelContainer.new()
	res_panel.visible = false
	res_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	res_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	res_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	hud.add_child(res_panel)
	var rv := VBoxContainer.new()
	res_panel.add_child(rv)
	res_l = Label.new()
	rv.add_child(res_l)
	var retry := Button.new()
	retry.text = "RETRY"
	retry.pressed.connect(func(): get_tree().reload_current_scene())
	rv.add_child(retry)
	var back := Button.new()
	back.text = "MENU"
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/menu.tscn"))
	rv.add_child(back)

func _lbl(parent: Node, t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 26)
	parent.add_child(l)
	return l

func _corner_btn(hud: Node, t: String, right_m: float, bottom_m: float, w: float, h: float) -> Button:
	var b := Button.new()
	b.text = t
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.offset_right = -right_m
	b.offset_left = -right_m - w
	b.offset_bottom = -bottom_m
	b.offset_top = -bottom_m - h
	hud.add_child(b)
	return b
