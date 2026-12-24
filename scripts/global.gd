extends Node

const MathUtils = preload("res://scripts/math_utils.gd")

var track_id := "valencia"
var bike_color := Color(0.85, 0.1, 0.1)
var bike_name := "MD-25"
var graphics := "medium"
var tilt_sens := 1.0
var ghost_on := true

func _board_path(t: String) -> String:
	return "user://lb2_%s.json" % t

func _best_path(t: String) -> String:
	return "user://best2_%s.json" % t

func load_board(t: String) -> Array:
	var p := _board_path(t)
	if not FileAccess.file_exists(p):
		return []
	var text := FileAccess.get_file_as_string(p)
	if text.is_empty():
		return []
	var data = JSON.parse_string(text)
	# Corrupt file: start clean rather than crash.
	return data if data is Array else []

func save_time(t: String, secs: float) -> void:
	if not is_finite(secs) or secs <= 0.0:
		return
	var b := load_board(t)
	b.append(snappedf(secs, 0.001))
	b = MathUtils.top_times(b, 10)
	var f := FileAccess.open(_board_path(t), FileAccess.WRITE)
	if f == null:
		push_error("Gagal menyimpan leaderboard %s: %s" % [t, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify(b))
	f.close()

# Returns a Dictionary: {"ms": int, "splits": Array, "path": Array}
# or {} when there is no saved best lap. The path is an array of
# [time_ms (int), Vector3, yaw (float)] recorded during the best lap,
# reused to drive the ghost rider across sessions.
func load_best(t: String) -> Dictionary:
	var p := _best_path(t)
	if not FileAccess.file_exists(p):
		return {}
	var text := FileAccess.get_file_as_string(p)
	if text.is_empty():
		return {}
	var data = JSON.parse_string(text)
	if not (data is Dictionary) or not data.has("path"):
		return {}
	var raw_path: Array = data["path"]
	var path := []
	for e in raw_path:
		if not (e is Array) or e.size() < 3:
			continue
		var v: Array = e[1]
		if v.size() < 3:
			continue
		path.append([int(e[0]), Vector3(float(v[0]), float(v[1]), float(v[2])), float(e[2])])
	return {"ms": int(data.get("ms", -1)), "splits": data.get("splits", []), "path": path}

func save_best(t: String, ms: int, splits: Array, path: Array) -> void:
	if ms < 0 or path.is_empty():
		return
	var serial := []
	for e in path:
		serial.append([int(e[0]), [e[1].x, e[1].y, e[1].z], float(e[2])])
	var payload := {"ms": ms, "splits": splits, "path": serial}
	var f := FileAccess.open(_best_path(t), FileAccess.WRITE)
	if f == null:
		push_error("Gagal menyimpan best lap %s: %s" % [t, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify(payload))
	f.close()

func _ready() -> void:
	_register_inputs()

func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)

func _register_inputs() -> void:
	_bind("steer_left", [KEY_A, KEY_LEFT])
	_bind("steer_right", [KEY_D, KEY_RIGHT])
	_bind("gas", [KEY_W, KEY_UP])
	_bind("brake", [KEY_S, KEY_DOWN])
