extends Node3D

var max_speed := 80.0
var accel := 35.0
var brake_force := 60.0
var speed := 0.0
var steer := 0.0
var lean := 0.0
# GP-Bikes-like slide model
var slip := 0.0          # sudut slide (rad): arah jalan tertinggal dari arah hidung
var slide := 0.0         # keparahan slide 0..1 (>= SLIDE_CRASH = low-side / crash)
var touch_gas := false
var touch_brake := false
var crash_t := 0.0
var color := Color.RED
var model: Node3D
var front_steer: Node3D
var spinners: Array = []

const SLIDE_CRASH := 0.85
const MAX_SLIP := 0.5

func _ready() -> void:
	color = Global.bike_color
	model = Node3D.new()
	add_child(model)
	_build_model()

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.5
	return m

func _part(mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	model.add_child(mi)

func _mat2(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _add(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	var par: Node3D = parent if parent != null else model
	par.add_child(mi)
	return mi

func _boxp(size: Vector3, mat: Material, pos: Vector3, rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _add(bm, mat, pos, rot, Vector3.ONE, parent)

func _ball(r: float, mat: Material, pos: Vector3, scl := Vector3.ONE, parent: Node3D = null) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	return _add(sm, mat, pos, Vector3.ZERO, scl, parent)

func _tube(a: Vector3, b: Vector3, r: float, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	var y_axis := (b - a).normalized()
	var helper := Vector3.UP if absf(y_axis.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var x_axis := helper.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	x_axis = y_axis.cross(z_axis).normalized()
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	mi.basis = Basis(x_axis, y_axis, z_axis)
	var par: Node3D = parent if parent != null else model
	par.add_child(mi)
	return mi

func _wheel_at(pos: Vector3, rim_mat: Material, parent: Node3D = null) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	var par: Node3D = parent if parent != null else model
	par.add_child(holder)
	spinners.append(holder)
	var tire_m := _mat2(Color(0.05, 0.05, 0.06), 0.95, 0.0)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.26
	tm.outer_radius = 0.43
	tm.rings = 28
	tm.ring_segments = 14
	var tire := MeshInstance3D.new()
	tire.mesh = tm
	tire.material_override = tire_m
	tire.rotation.z = PI / 2.0
	holder.add_child(tire)
	var rim_m := CylinderMesh.new()
	rim_m.top_radius = 0.27
	rim_m.bottom_radius = 0.27
	rim_m.height = 0.09
	var rim := MeshInstance3D.new()
	rim.mesh = rim_m
	rim.material_override = rim_mat
	rim.rotation.z = PI / 2.0
	holder.add_child(rim)
	var spoke_m := _mat2(Color(0.72, 0.74, 0.8), 0.35, 0.9)
	for k in 3:
		var sb := BoxMesh.new()
		sb.size = Vector3(0.05, 0.5, 0.07)
		var sp := MeshInstance3D.new()
		sp.mesh = sb
		sp.material_override = spoke_m
		sp.rotation.x = float(k) * PI / 3.0
		holder.add_child(sp)
	var hub_m := CylinderMesh.new()
	hub_m.top_radius = 0.09
	hub_m.bottom_radius = 0.09
	hub_m.height = 0.17
	var hub := MeshInstance3D.new()
	hub.mesh = hub_m
	hub.material_override = spoke_m
	hub.rotation.z = PI / 2.0
	holder.add_child(hub)
	var disc_m := CylinderMesh.new()
	disc_m.top_radius = 0.17
	disc_m.bottom_radius = 0.17
	disc_m.height = 0.03
	var disc := MeshInstance3D.new()
	disc.mesh = disc_m
	disc.material_override = spoke_m
	disc.position = Vector3(0.1, 0, 0)
	disc.rotation.z = PI / 2.0
	holder.add_child(disc)
	return holder

func _build_model() -> void:
	var paint := _mat2(color, 0.25, 0.55)
	var carbon := _mat2(Color(0.08, 0.08, 0.1), 0.55, 0.25)
	var chrome := _mat2(Color(0.8, 0.82, 0.86), 0.18, 1.0)
	var rubber := _mat2(Color(0.05, 0.05, 0.06), 0.95, 0.0)
	var suit := _mat2(Color(0.1, 0.1, 0.13), 0.65, 0.0)
	var white := _mat2(Color(0.95, 0.95, 0.95), 0.35, 0.1)
	var glass := _mat2(Color(0.55, 0.8, 1.0, 0.35), 0.08, 0.0)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var head_m := _mat2(Color(0.95, 0.97, 1.0), 0.3, 0.0)
	head_m.emission_enabled = true
	head_m.emission = Color(0.9, 0.95, 1.0)
	var tail_m := _mat2(Color(0.7, 0.05, 0.05), 0.4, 0.0)
	tail_m.emission_enabled = true
	tail_m.emission = Color(1.0, 0.1, 0.1)
	# Roda belakang + rangkaian depan yang ikut belok (visual)
	_wheel_at(Vector3(0, 0.44, 0.88), paint)
	front_steer = Node3D.new()
	front_steer.position = Vector3(0, 1.05, -0.42)
	model.add_child(front_steer)
	_wheel_at(Vector3(0, -0.61, -0.50), paint, front_steer)
	for sx in [-0.10, 0.10]:
		_tube(Vector3(sx, 0.04, 0.02), Vector3(sx, -0.60, -0.50), 0.035, chrome, front_steer)
	_tube(Vector3(-0.32, 0.10, 0.04), Vector3(0.32, 0.10, 0.04), 0.028, chrome, front_steer)
	for sx2 in [-0.30, 0.30]:
		_tube(Vector3(sx2, 0.10, 0.04), Vector3(sx2 * 1.18, 0.10, 0.04), 0.036, rubber, front_steer)
		_tube(Vector3(sx2, 0.11, 0.03), Vector3(sx2 * 1.27, 0.33, -0.03), 0.014, carbon, front_steer)
		_boxp(Vector3(0.17, 0.10, 0.03), carbon, Vector3(sx2 * 1.3, 0.35, -0.03), Vector3(0, -signf(sx2) * 0.3, 0), front_steer)
	_boxp(Vector3(0.3, 0.08, 0.14), carbon, Vector3(0, 0.02, 0.02), Vector3.ZERO, front_steer)
	_boxp(Vector3(0.26, 0.05, 0.62), paint, Vector3(0, -0.14, -0.52), Vector3(0.3, 0, 0), front_steer)
	# Sasis & mesin
	_boxp(Vector3(0.42, 0.4, 0.62), carbon, Vector3(0, 0.5, 0.05))
	_boxp(Vector3(0.46, 0.22, 0.9), paint, Vector3(0, 0.33, -0.02), Vector3(0.05, 0, 0))
	for fx in [-0.13, 0.13]:
		_tube(Vector3(fx, 0.98, -0.32), Vector3(fx * 1.1, 0.62, 0.38), 0.045, chrome)
		_boxp(Vector3(0.07, 0.13, 0.78), carbon, Vector3(fx * 1.35, 0.46, 0.58), Vector3(-0.06, 0, 0))
	# Tangki, jok, buntut naik
	_ball(0.30, paint, Vector3(0, 1.0, -0.1), Vector3(0.95, 0.72, 1.9))
	_boxp(Vector3(0.34, 0.09, 0.55), carbon, Vector3(0, 1.04, 0.45), Vector3(0.12, 0, 0))
	_boxp(Vector3(0.3, 0.16, 0.62), paint, Vector3(0, 1.14, 0.74), Vector3(-0.28, 0, 0))
	_boxp(Vector3(0.2, 0.07, 0.04), tail_m, Vector3(0, 1.26, 1.03), Vector3(-0.28, 0, 0))
	_boxp(Vector3(0.36, 0.03, 0.2), carbon, Vector3(0, 1.32, 0.98), Vector3(-0.28, 0, 0))
	# Fairing depan, hidung lancip, windscreen
	_boxp(Vector3(0.52, 0.42, 0.78), paint, Vector3(0, 1.0, -0.58), Vector3(-0.38, 0, 0))
	var nose_m := CylinderMesh.new()
	nose_m.top_radius = 0.03
	nose_m.bottom_radius = 0.17
	nose_m.height = 0.55
	_add(nose_m, paint, Vector3(0, 0.92, -0.95), Vector3(-1.87, 0, 0))
	for px in [-0.28, 0.28]:
		_boxp(Vector3(0.06, 0.4, 0.82), paint, Vector3(px, 0.74, -0.38), Vector3(-0.15, 0, -signf(px) * 0.15))
		_boxp(Vector3(0.13, 0.08, 0.04), head_m, Vector3(px * 0.5, 1.0, -1.0), Vector3(-0.3, 0, 0))
	_boxp(Vector3(0.4, 0.36, 0.08), carbon, Vector3(0, 0.74, -0.66), Vector3(-0.3, 0, 0))
	_boxp(Vector3(0.46, 0.55, 0.03), glass, Vector3(0, 1.34, -0.58), Vector3(-0.55, 0, 0))
	# Knalpot kanan sampai muffler belakang
	_tube(Vector3(0.2, 0.45, -0.12), Vector3(0.3, 0.62, 0.52), 0.055, chrome)
	_tube(Vector3(0.3, 0.62, 0.5), Vector3(0.32, 0.79, 1.04), 0.095, chrome)
	_tube(Vector3(0.32, 0.79, 1.04), Vector3(0.325, 0.83, 1.14), 0.06, carbon)
	_boxp(Vector3(0.26, 0.05, 0.5), carbon, Vector3(0, 0.8, 0.98), Vector3(0.5, 0, 0))
	# Rider: badan membungkuk, lengan ke stang, kaki tertekuk, helm + visor
	_ball(0.19, suit, Vector3(0, 1.1, 0.4), Vector3(1.15, 0.8, 1.1))
	var torso_m := CapsuleMesh.new()
	torso_m.radius = 0.2
	torso_m.height = 0.78
	_add(torso_m, suit, Vector3(0, 1.34, -0.02), Vector3(-0.95, 0, 0))
	_ball(0.13, paint, Vector3(0, 1.52, 0.14), Vector3(0.8, 0.7, 1.3))
	for ax in [-0.2, 0.2]:
		_tube(Vector3(ax, 1.44, -0.28), Vector3(ax * 1.45, 1.17, -0.39), 0.065, suit)
		_ball(0.07, carbon, Vector3(ax * 1.5, 1.15, -0.4))
		_tube(Vector3(ax * 0.85, 1.06, 0.36), Vector3(ax * 1.7, 0.93, -0.08), 0.085, suit)
		_tube(Vector3(ax * 1.7, 0.93, -0.08), Vector3(ax * 1.35, 0.67, 0.22), 0.062, suit)
		_ball(0.06, white, Vector3(ax * 1.8, 0.91, -0.08))
		_boxp(Vector3(0.09, 0.09, 0.26), carbon, Vector3(ax * 1.35, 0.62, 0.3), Vector3(0.1, 0, 0))
	_ball(0.205, white, Vector3(0, 1.68, -0.34), Vector3(0.95, 1.05, 1.12))
	_boxp(Vector3(0.3, 0.11, 0.04), _mat2(Color(0.08, 0.1, 0.16), 0.08, 0.4), Vector3(0, 1.7, -0.54), Vector3(-0.25, 0, 0))
	_boxp(Vector3(0.09, 0.03, 0.3), paint, Vector3(0, 1.87, -0.34), Vector3(-0.2, 0, 0))

func step(delta: float, ground_y: float) -> void:
	if crash_t > 0.0:
		crash_t -= delta
		speed = 0.0
		slide = 0.0
		slip = lerpf(slip, 0.0, minf(1.0, 6.0 * delta))
		position.y = ground_y
		model.rotation.z = -1.0
		return

	# --- Input -----------------------------------------------------------
	# Actions dari Input Map (project.godot), plus fallback physical keys
	# supaya keyboard tetap jalan walau input map berubah.
	var s := 0.0
	if Input.is_action_pressed("steer_left") or Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		s -= 1.0
	if Input.is_action_pressed("steer_right") or Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		s += 1.0
	if OS.has_feature("mobile"):
		s += clampf(-Input.get_gravity().x / 4.0 * Global.tilt_sens, -1.0, 1.0)
	steer = clampf(s, -1.0, 1.0)

	var gas := touch_gas or Input.is_action_pressed("gas") or Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var brk := touch_brake or Input.is_action_pressed("brake") or Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	if gas:
		speed += accel * delta
	if brk:
		speed -= brake_force * delta
	speed = clampf(speed - speed * 0.1 * delta, 0.0, max_speed)

	# --- Model cengkraman ban ala GP Bikes -------------------------------
	# Ban punya batas gaya lateral. Kalau permintaan belok/rem melebihi grip,
	# motor mulai slide (pantat keluar). Slide ringan bisa diselamatkan
	# pembalap; slide ekstrem = low-side (crash).
	var speed_ratio := speed / max_speed
	var grip_max := 0.95
	var brake_demand := 0.0
	if brk:
		# Rem keras di kecepatan tinggi menghabiskan grip ban belakang:
		# demand rem (0.95 * ratio) melebihi grip yang tersisa, jadi motor
		# masuk brake-slide yang bisa diselamatkan dengan melepas rem /
		# counter-steer. Di kecepatan sedang rem tetap aman (demand < grip).
		grip_max *= 0.45 + 0.15 * speed_ratio
		brake_demand = 0.95 * speed_ratio
	if speed < 6.0:
		# Di kecepatan sangat rendah gyroskopik hilang -> grip turun.
		grip_max *= clampf(speed / 6.0, 0.15, 1.0)

	var demand := maxf(absf(steer) * speed_ratio, brake_demand)
	if demand > grip_max:
		slide = minf(1.0, slide + ((demand - grip_max) * 3.0 + 0.4) * delta)
	else:
		slide = maxf(0.0, slide - 1.8 * delta)

	# Slide parah = low-side.
	if slide >= SLIDE_CRASH:
		crash_t = 1.3
		return

	# Sudut slide: arah jalan tertinggal dari arah hidung (oversteer).
	var target_slip := slide * signf(steer) * MAX_SLIP
	slip = lerpf(slip, target_slip, minf(1.0, 9.0 * delta))
	# Slide mengikis kecepatan (ban scrub).
	speed = maxf(0.0, speed - slide * 10.0 * delta)

	# Steering: otoritas menurun saat slide (kayak kehilangan grip).
	var steer_eff := steer * (1.0 - 0.55 * slide)
	rotation.y -= steer_eff * 1.7 * (0.35 + 0.65 * speed_ratio) * delta

	# Gerak mengikuti arah jalan (hidung + slip), bukan sekadar hidung.
	var travel_yaw := rotation.y + slip
	var fwd := Vector3(-sin(travel_yaw), 0.0, -cos(travel_yaw))
	position += fwd * speed * delta
	position.y = ground_y

	lean = lerpf(lean, steer, minf(1.0, 8.0 * delta))
	for w in spinners:
		(w as Node3D).rotation.x -= speed * delta / 0.42
	if front_steer != null:
		front_steer.rotation.y = -steer * 0.22
	# Lean visual makin ekstrem saat slide.
	model.rotation.z = -lean * 0.45 - slip * 0.6
