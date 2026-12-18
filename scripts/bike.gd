extends Node3D

var max_speed := 80.0
var accel := 35.0
var brake_force := 60.0
var speed := 0.0
var steer := 0.0
var lean := 0.0
var touch_gas := false
var touch_brake := false
var crash_t := 0.0
var color := Color.RED
var model: Node3D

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

func _build_model() -> void:
	var body := BoxMesh.new()
	body.size = Vector3(0.6, 0.45, 1.6)
	_part(body, Vector3(0, 0.55, 0), _mat(color))
	var tank := BoxMesh.new()
	tank.size = Vector3(0.5, 0.3, 0.7)
	_part(tank, Vector3(0, 0.85, -0.1), _mat(Color(0.1, 0.1, 0.1)))
	for z in [-0.6, 0.6]:
		var wheel := CylinderMesh.new()
		wheel.top_radius = 0.35
		wheel.bottom_radius = 0.35
		wheel.height = 0.25
		_part(wheel, Vector3(0, 0.35, z), _mat(Color(0.05, 0.05, 0.05)), Vector3(0, 0, PI / 2.0))
	var rider := CapsuleMesh.new()
	rider.radius = 0.25
	rider.height = 0.9
	_part(rider, Vector3(0, 1.2, -0.2), _mat(Color(0.1, 0.1, 0.1)))
	var helmet := SphereMesh.new()
	helmet.radius = 0.22
	helmet.height = 0.44
	_part(helmet, Vector3(0, 1.75, -0.2), _mat(Color.WHITE))

func step(delta: float, ground_y: float) -> void:
	if crash_t > 0.0:
		crash_t -= delta
		speed = 0.0
		position.y = ground_y
		model.rotation.z = -1.0
		return

	var s := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		s -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		s += 1.0
	if OS.has_feature("mobile"):
		s += clampf(-Input.get_gravity().x / 4.0 * Global.tilt_sens, -1.0, 1.0)
	steer = clampf(s, -1.0, 1.0)

	var gas := touch_gas or Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var brk := touch_brake or Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	if gas:
		speed += accel * delta
	if brk:
		speed -= brake_force * delta
	speed = clampf(speed - speed * 0.1 * delta, 0.0, max_speed)

	# Terlalu agresif di kecepatan tinggi = jatuh
	if speed > 55.0 and absf(steer) >= 1.0:
		crash_t = 1.2
		return

	rotation.y -= steer * 1.7 * (0.35 + 0.65 * speed / max_speed) * delta
	var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	position += fwd * speed * delta
	position.y = ground_y

	lean = lerpf(lean, steer, minf(1.0, 8.0 * delta))
	model.rotation.z = -lean * 0.45
