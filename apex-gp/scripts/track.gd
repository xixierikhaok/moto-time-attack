extends Node3D

const MathUtils = preload("res://scripts/math_utils.gd")

const ROAD_W := 12.0
const GRAVEL_W := 6.0
const LAPS := 3
# "p" = pasangan x,z. "h" = tinggi tiap titik (opsional, untuk elevasi).
# Koordinat pendekatan, bukan denah resmi sirkuit.
const TRACKS := {
	"lemans": {"p": [0,520, 320,520, 500,460, 580,330, 540,180, 430,90, 470,-60, 380,-180, 240,-210, 140,-120, 60,-240, -60,-360, -200,-400, -330,-340, -380,-200, -330,-60, -380,120, -320,300, -180,420, -80,480], "h": [0,0,1,2,3,4,5,6,7,6,8,10,11,10,8,6,4,2,1,0], "s": 1.36},
	"mandalika": {"p": [0,0, 360,0, 600,-10, 760,-60, 860,-150, 830,-260, 740,-330, 780,-420, 670,-500, 520,-530, 380,-500, 300,-560, 180,-520, 110,-430, 70,-330, 95,-245, 55,-160, -5,-75, -75,-15, -155,35, -185,105, -125,160, -65,110, -30,45], "s": 1.52},
	"portimao": {"p": [0,10, 290,-260, 330,-520, 400,-760, 370,-980, 230,-1180, 70,-1260, -90,-1150, -60,-1020, 100,-960, 220,-1000, 300,-950, 290,-870, 160,-840, -80,-860, -320,-900, -540,-940, -630,-850, -600,-700, -650,-560, -580,-430, -610,-310, -540,-200, -480,-110, -320,-30, -140,25, 40,45, 180,60, 245,45, 275,15], "h": [0,4,9,14,18,21,20,17,12,8,10,12,10,9,12,17,13,9,11,8,10,6,3,4,2,1,1,2,1,0], "s": 0.95},
}
@export var track_id := "lemans"

var pts := PackedVector3Array()
var cum := PackedFloat32Array()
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
# Best VALID lap of the current run only (leaderboard source). A single
# off-track lap voids that lap, not the whole run.
var run_best_ms := -1
var off_track := false
var finished := false
var nearest_d := 0.0
var nearest_t := 0.0
var nearest_p := Vector2.ZERO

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
	var sc := float(TRACKS[track_id].get("s", 1.0))
	if sc != 1.0 and raw.size() > 0:
		var cen := Vector3.ZERO
		for v in raw:
			cen += v
		cen /= float(raw.size())
		for i in raw.size():
			raw[i] = cen + (raw[i] - cen) * sc
	pts = _chaikin(raw, 3)
	n = pts.size()
	cum.resize(n + 1)
	cum[0] = 0.0
	for i in n:
		cum[i + 1] = cum[i] + pts[(i + 1) % n].distance_to(pts[i])
	_env()
	_build_track()
	_build_markers()
	_build_props()
	_spawn()
	_load_best_lap()
	_build_hud()
	run_start = Time.get_ticks_msec()
	_update_camera(1.0)

func _chaikin(p: PackedVector3Array, iters: int) -> PackedVector3Array:
	return MathUtils.chaikin(p, iters)

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m

func _env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.47, 0.86)
	sm.sky_horizon_color = Color(0.62, 0.78, 0.95)
	sm.ground_bottom_color = Color(0.25, 0.32, 0.22)
	sm.ground_horizon_color = Color(0.62, 0.78, 0.95)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.7)
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.78, 0.95)
	env.fog_density = 0.0006
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)

	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6000, 6000)
	g.mesh = pm
	var grass_path := "res://textures/grass_mandalika.png"
	if track_id == "portimao":
		grass_path = "res://textures/grass_portimao.png"
	elif track_id == "lemans":
		grass_path = "res://textures/grass_lemans.png"
	var gm := _texmat(grass_path, Color(0.25, 0.55, 0.25), 1.0)
	gm.uv1_scale = Vector3(600, 600, 1)
	g.material_override = gm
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

func _quad(st: SurfaceTool, i: int, j: int, d0: float, d1: float, y: float, col: Color, tile: float = 8.0, u01: bool = false) -> void:
	var ii := i % n
	var jj := j % n
	var sa := _side(ii)
	var sb := _side(jj)
	var up := Vector3(0, y, 0)
	var a0 := pts[ii] + sa * d0 + up
	var a1 := pts[ii] + sa * d1 + up
	var b0 := pts[jj] + sb * d0 + up
	var b1 := pts[jj] + sb * d1 + up
	var ua := 0.0 if u01 else d0 / tile
	var ub := 1.0 if u01 else d1 / tile
	var va := cum[ii] / tile
	var vb := cum[jj] / tile
	if jj == 0:
		vb = cum[n] / tile
	st.set_color(col); st.set_uv(Vector2(ua, va)); st.set_normal(Vector3.UP); st.add_vertex(a0)
	st.set_color(col); st.set_uv(Vector2(ua, vb)); st.set_normal(Vector3.UP); st.add_vertex(b0)
	st.set_color(col); st.set_uv(Vector2(ub, va)); st.set_normal(Vector3.UP); st.add_vertex(a1)
	st.set_color(col); st.set_uv(Vector2(ub, va)); st.set_normal(Vector3.UP); st.add_vertex(a1)
	st.set_color(col); st.set_uv(Vector2(ua, vb)); st.set_normal(Vector3.UP); st.add_vertex(b0)
	st.set_color(col); st.set_uv(Vector2(ub, vb)); st.set_normal(Vector3.UP); st.add_vertex(b1)

func _wall(st: SurfaceTool, i: int, j: int, d: float) -> void:
	var ii := i % n
	var jj := j % n
	var pa := pts[ii] + _side(ii) * d
	var pb := pts[jj] + _side(jj) * d
	var h := Vector3(0, 1.2, 0)
	var ua := cum[ii] / 6.0
	var ub := cum[jj] / 6.0
	if jj == 0:
		ub = cum[n] / 6.0
	var nn := _side(ii) * (1.0 if d >= 0.0 else -1.0)
	var col := Color(0.6, 0.6, 0.65)
	var verts := [pa, pb, pa + h, pa + h, pb, pb + h]
	var uvs := [Vector2(ua, 0.0), Vector2(ub, 0.0), Vector2(ua, 0.2), Vector2(ua, 0.2), Vector2(ub, 0.0), Vector2(ub, 0.2)]
	for k in verts.size():
		st.set_color(col)
		st.set_uv(uvs[k])
		st.set_normal(nn)
		st.add_vertex(verts[k])

func _texmat(path: String, fallback: Color, rough: float = 0.9, normal_path: String = "", rough_path: String = "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_repeat = BaseMaterial3D.TEXTURE_REPEAT_ENABLED
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path)
		if normal_path != "" and ResourceLoader.exists(normal_path):
			m.normal_enabled = true
			m.normal_texture = load(normal_path)
		if rough_path != "" and ResourceLoader.exists(rough_path):
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			m.roughness_texture = load(rough_path)
	else:
		m.albedo_color = fallback
		m.vertex_color_use_as_albedo = true
	return m

func _build_track() -> void:
	var hw := ROAD_W * 0.5
	# Runoff: pasir untuk Mandalika, gravel untuk lainnya
	var runoff := "res://textures/gravel_albedo.png"
	var runoff_n := "res://textures/gravel_normal.png"
	if track_id == "mandalika":
		runoff = "res://textures/sand_albedo.png"
		runoff_n = "res://textures/sand_normal.png"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		_quad(st, i, i + 1, -(hw + GRAVEL_W), hw + GRAVEL_W, 0.0, Color(0.78, 0.7, 0.52), 12.0)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _texmat(runoff, Color(0.78, 0.7, 0.52), 1.0, runoff_n)
	add_child(mi)

	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		_quad(st2, i, i + 1, -hw, hw, 0.04, Color(0.2, 0.2, 0.22), 16.0)
	var mi2 := MeshInstance3D.new()
	mi2.mesh = st2.commit()
	mi2.material_override = _texmat("res://textures/asphalt_" + track_id + "_albedo.png", Color(0.2, 0.2, 0.22), 0.9, "res://textures/asphalt_" + track_id + "_normal.png", "res://textures/asphalt_" + track_id + "_rough.png")
	add_child(mi2)

	var stk := SurfaceTool.new()
	stk.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, n, 2):
		_quad(stk, i, i + 2, hw, hw + 1.5, 0.06, Color.WHITE, 3.0, true)
		_quad(stk, i, i + 2, -hw - 1.5, -hw, 0.06, Color.WHITE, 3.0, true)
	var mik := MeshInstance3D.new()
	mik.mesh = stk.commit()
	mik.material_override = _texmat("res://textures/kerb_albedo.png", Color(0.9, 0.9, 0.9), 0.7)
	add_child(mik)

	var ws := SurfaceTool.new()
	ws.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		_wall(ws, i, i + 1, hw + GRAVEL_W + 0.5)
		_wall(ws, i, i + 1, -(hw + GRAVEL_W + 0.5))
	var wm := MeshInstance3D.new()
	wm.mesh = ws.commit()
	wm.material_override = _texmat("res://textures/concrete_albedo.png", Color(0.6, 0.6, 0.65), 0.95, "res://textures/concrete_normal.png")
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
			nearest_p = a + ab * t
	nearest_d = sqrt(bd)
	nearest_t = bt
	return best

func _load_best_lap() -> void:
	var b := Global.load_best(track_id)
	if b.is_empty():
		return
	var p: Array = b.get("path", [])
	if p.is_empty():
		return
	best_ms = int(b.get("ms", -1))
	best_splits = b.get("splits", [])
	best_path = p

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

# Keep the bike inside the track boundary. Walls are visual only, so without
# this the bike can clip through them and drive off into empty space.
func _clamp_to_track() -> void:
	var lim := ROAD_W * 0.5 + GRAVEL_W + 0.5
	if nearest_d <= lim:
		return
	var diff := Vector2(bike.position.x, bike.position.z) - nearest_p
	var dist := diff.length()
	if dist < 0.0001:
		return
	var corr := nearest_p + diff / dist * lim
	bike.position.x = corr.x
	bike.position.z = corr.y

func _physics_process(delta: float) -> void:
	if finished:
		return
	var elapsed := Time.get_ticks_msec() - run_start
	var pre := _nearest(bike.position)
	bike.step(delta, _ground_y(pre))
	var idx := _nearest(bike.position)
	_clamp_to_track()
	_update_camera(delta)

	# Use the pre-clamp distance to flag off-track (penalty) before we snap back.
	off_track = nearest_d > ROAD_W * 0.5 + 0.5
	if off_track:
		bike.speed *= 0.985
		lap_invalid = true

	if last_idx > n * 0.8 and idx < n * 0.2:
		_finish_lap(elapsed)
		if finished:
			return
	elif absi(idx - last_idx) > n * 0.2:
		lap_invalid = true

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
	if not lap_invalid:
		if run_best_ms < 0 or lap_ms < run_best_ms:
			run_best_ms = lap_ms
		if best_ms < 0 or lap_ms < best_ms:
			best_ms = lap_ms
			best_splits = splits
			best_path = rec_path.duplicate()
			# Persist the best lap so the ghost rider works across sessions.
			Global.save_best(track_id, best_ms, best_splits, best_path)
	lap += 1
	if lap >= LAPS:
		finished = true
		bike.speed = 0.0
		# Leaderboard stores this run's best VALID lap, consistent with the
		# HUD "Best". A bad lap only voids itself, not the whole run.
		var entered := run_best_ms >= 0
		var verdict := "Masuk leaderboard!" if entered else "Tidak ada lap valid - tidak masuk leaderboard"
		if entered:
			Global.save_time(track_id, run_best_ms / 1000.0)
		var best_txt := _fmt(best_ms) if best_ms >= 0 else "--"
		res_l.text = "FINISH\nTotal %s\nBest %s\n%s" % [_fmt(elapsed), best_txt, verdict]
		res_panel.visible = true
		return
	lap_start = elapsed
	sector_hit = [false, false]
	sector_t = [0, 0]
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
	elif bike.slide > 0.45:
		status_l.text = "SLIDE!"
	elif off_track:
		status_l.text = "OFF TRACK - LAP INVALID"
	else:
		status_l.text = ""

func _sec(i: int) -> String:
	return _fmt(sector_t[i]) if sector_hit[i] else "--"

func _fmt(ms: int) -> String:
	return MathUtils.fmt(ms)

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

# --- Dressing sirkuit: gantry, tribun, lampu sorot, tumpukan ban, papan iklan, pohon ---

func _score_cmp(x: Array, y: Array) -> bool:
	return float(x[0]) > float(y[0])

func _mi(mesh: Mesh, mat: Material, pos: Vector3, rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	add_child(mi)
	return mi

func _box(size: Vector3, mat: Material, pos: Vector3, rot_y := 0.0) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mi(bm, mat, pos, rot_y)

func _cyl(r: float, h: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	return _mi(cm, mat, pos)

func _track_bbox() -> Rect2:
	var mn := Vector2(1e9, 1e9)
	var mx := Vector2(-1e9, -1e9)
	for p in pts:
		mn.x = minf(mn.x, p.x)
		mn.y = minf(mn.y, p.z)
		mx.x = maxf(mx.x, p.x)
		mx.y = maxf(mx.y, p.z)
	return Rect2(mn, mx - mn)

func _gantry() -> void:
	var s := _side(0)
	var y := _yaw(0)
	var dark := _mat(Color(0.16, 0.18, 0.24))
	for sg in [-1.0, 1.0]:
		var pp: Vector3 = pts[0] + s * sg * 9.0
		_box(Vector3(0.8, 6.5, 0.8), dark, Vector3(pp.x, pts[0].y + 3.25, pp.z), y)
	_box(Vector3(19.5, 1.5, 0.7), _mat(Color(0.08, 0.1, 0.22)), Vector3(pts[0].x, pts[0].y + 6.1, pts[0].z), y)
	_box(Vector3(19.5, 0.3, 0.75), _mat(Color(0.9, 0.9, 0.88)), Vector3(pts[0].x, pts[0].y + 5.25, pts[0].z), y)
	var tg := (pts[1] - pts[0])
	tg.y = 0.0
	tg = tg.normalized()
	var wm := _mat(Color(0.92, 0.92, 0.9))
	for g in 6:
		for sg2 in [-2.8, 2.8]:
			var c: Vector3 = pts[0] - tg * (9.0 + float(g) * 7.5) + s * sg2
			_box(Vector3(3.4, 0.07, 0.45), wm, Vector3(c.x, pts[0].y + 0.1, c.z), y)

func _grandstand(idx: int, side_sign: float) -> void:
	var holder := Node3D.new()
	var p: Vector3 = pts[idx] + _side(idx) * side_sign * 30.0
	holder.position = Vector3(p.x, pts[idx].y - 0.2, p.z)
	holder.rotation.y = _yaw(idx)
	add_child(holder)
	var concrete := _mat(Color(0.62, 0.63, 0.66))
	var base := MeshInstance3D.new()
	var bbm := BoxMesh.new()
	bbm.size = Vector3(16, 0.6, 38)
	base.mesh = bbm
	base.material_override = concrete
	base.position = Vector3(side_sign * 5.0, 0.3, 0)
	holder.add_child(base)
	var seat_cols := [Color(0.78, 0.16, 0.16), Color(0.16, 0.32, 0.85), Color(0.88, 0.82, 0.72), Color(0.95, 0.75, 0.15)]
	for r in 6:
		var row := MeshInstance3D.new()
		var rm2 := BoxMesh.new()
		rm2.size = Vector3(2.3, 1.35, 36)
		row.mesh = rm2
		row.material_override = _mat(seat_cols[r % seat_cols.size()])
		row.position = Vector3(side_sign * (2.1 * float(r) + 1.0), 0.9 + float(r) * 1.15, 0)
		holder.add_child(row)
	for pz in [-16.0, 16.0]:
		var pole := MeshInstance3D.new()
		var pm2 := CylinderMesh.new()
		pm2.top_radius = 0.25
		pm2.bottom_radius = 0.25
		pm2.height = 11.0
		pole.mesh = pm2
		pole.material_override = concrete
		pole.position = Vector3(side_sign * 11.0, 5.5, pz)
		holder.add_child(pole)
	var roof := MeshInstance3D.new()
	var rfm := BoxMesh.new()
	rfm.size = Vector3(14, 0.35, 39)
	roof.mesh = rfm
	roof.material_override = _mat(Color(0.3, 0.32, 0.38))
	roof.position = Vector3(side_sign * 6.0, 11.4, 0)
	roof.rotation.z = -side_sign * 0.1
	holder.add_child(roof)

func _floodlights() -> void:
	var pole_m := _mat(Color(0.35, 0.36, 0.4))
	var head_m := _mat(Color(0.9, 0.9, 0.85))
	head_m.emission_enabled = true
	head_m.emission = Color(1.0, 0.96, 0.82)
	for k in 8:
		var idx := int(float(n) * float(k) / 8.0) % n
		var sg := 1.0 if k % 2 == 0 else -1.0
		var pp: Vector3 = pts[idx] + _side(idx) * sg * 17.5
		_cyl(0.18, 13.0, pole_m, Vector3(pp.x, pts[idx].y + 6.5, pp.z))
		_box(Vector3(2.6, 0.85, 0.4), head_m, Vector3(pp.x, pts[idx].y + 13.2, pp.z), _yaw(idx))

func _tire_stacks() -> void:
	var black := _mat(Color(0.07, 0.07, 0.08))
	var red_m := _mat(Color(0.8, 0.12, 0.12))
	var white_m := _mat(Color(0.85, 0.85, 0.83))
	var scored: Array = []
	for i in n:
		var a := pts[(i - 1 + n) % n]
		var b := pts[i]
		var c := pts[(i + 1) % n]
		var disp := Vector2(c.x - 2.0 * b.x + a.x, c.z - 2.0 * b.z + a.z)
		scored.append([disp.length(), i])
	scored.sort_custom(_score_cmp)
	var placed: Array = []
	var count := 0
	for entry in scored:
		if count >= 14:
			break
		var i := int(entry[1])
		var ok := true
		for j in placed:
			var dj: int = absi(i - int(j))
			if dj < n / 18 or dj > n - n / 18:
				ok = false
		if not ok:
			continue
		placed.append(i)
		count += 1
		var a2 := pts[(i - 1 + n) % n]
		var b2 := pts[i]
		var c2 := pts[(i + 1) % n]
		var inside := Vector2(a2.x + c2.x - 2.0 * b2.x, a2.z + c2.z - 2.0 * b2.z)
		var s := _side(i)
		var out_sign := -signf(Vector2(s.x, s.z).dot(inside))
		if out_sign == 0.0:
			out_sign = 1.0
		var base: Vector3 = b2 + Vector3(s.x, 0.0, s.z) * out_sign * 15.5
		var top_m: Material = red_m if count % 2 == 0 else white_m
		for lvl in 3:
			var m: Material = top_m if lvl == 2 else black
			_cyl(1.15, 0.55, m, Vector3(base.x, b2.y + 0.3 + float(lvl) * 0.57, base.z))

func _ad_boards() -> void:
	var mats: Array = []
	for c in [Color(0.8, 0.1, 0.1), Color(0.1, 0.25, 0.85), Color(0.9, 0.85, 0.8), Color(0.1, 0.1, 0.12), Color(0.95, 0.75, 0.1)]:
		mats.append(_mat(c))
	var stepv := maxi(2, n / 34)
	var k := 0
	for i in range(4, n - 2, stepv):
		var sg := 1.0 if k % 2 == 0 else -1.0
		var pp: Vector3 = pts[i] + _side(i) * sg * 13.9
		_box(Vector3(0.25, 1.1, 9.0), mats[k % mats.size()], Vector3(pp.x, pts[i].y + 0.8, pp.z), _yaw(i))
		k += 1

func _trees() -> void:
	var bb := _track_bbox()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var trunk_m := _mat(Color(0.35, 0.22, 0.12))
	var leaf_a := _mat(Color(0.15, 0.4, 0.15))
	var leaf_b := _mat(Color(0.24, 0.52, 0.18))
	var placed := 0
	var tries := 0
	while placed < 70 and tries < 700:
		tries += 1
		var x := rng.randf_range(bb.position.x - 170.0, bb.position.x + bb.size.x + 170.0)
		var z := rng.randf_range(bb.position.y - 170.0, bb.position.y + bb.size.y + 170.0)
		if track_id == "mandalika" and z > bb.position.y + bb.size.y + 30.0:
			continue
		var ok := true
		for i in range(0, n, 2):
			if Vector2(pts[i].x - x, pts[i].z - z).length() < 34.0:
				ok = false
				break
		if not ok:
			continue
		placed += 1
		var th := rng.randf_range(2.4, 3.8)
		_cyl(0.22, th, trunk_m, Vector3(x, th * 0.5, z))
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(1.9, 3.1)
		sm.height = sm.radius * 2.0
		var fol := _mi(sm, leaf_a if placed % 2 == 0 else leaf_b, Vector3(x, th + sm.radius * 0.75, z))
		fol.scale = Vector3(1.0, rng.randf_range(0.85, 1.3), 1.0)

func _hills_and_sea() -> void:
	var bb := _track_bbox()
	var cx := bb.position.x + bb.size.x * 0.5
	var cz := bb.position.y + bb.size.y * 0.5
	var maxz := bb.position.y + bb.size.y
	if track_id == "mandalika":
		var sand := BoxMesh.new()
		sand.size = Vector3(3400, 0.2, 190)
		_mi(sand, _mat(Color(0.87, 0.76, 0.55)), Vector3(cx, -0.25, maxz + 100.0))
		var sea := BoxMesh.new()
		sea.size = Vector3(3400, 0.2, 1300)
		_mi(sea, _mat(Color(0.08, 0.42, 0.62)), Vector3(cx, -0.5, maxz + 845.0))
	var hill_m := _mat(Color(0.38, 0.46, 0.3))
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var hills := 9 if track_id == "portimao" else 6
	for k in hills:
		var ang := float(k) / float(hills) * TAU + rng.randf_range(-0.25, 0.25)
		var dist := rng.randf_range(1000.0, 1500.0)
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		var hill := _mi(sm, hill_m, Vector3(cx + cos(ang) * dist, -25.0, cz + sin(ang) * dist))
		hill.scale = Vector3(rng.randf_range(260.0, 430.0), rng.randf_range(80.0, 150.0), rng.randf_range(210.0, 330.0))

func _build_props() -> void:
	_gantry()
	_grandstand(maxi(1, n / 18), 1.0)
	_grandstand(int(float(n) * 0.52), -1.0)
	_floodlights()
	_tire_stacks()
	_ad_boards()
	_trees()
	_hills_and_sea()

