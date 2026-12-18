extends Node

var track_id := "valencia"
var bike_color := Color(0.85, 0.1, 0.1)
var bike_name := "MD-25"
var graphics := "medium"
var tilt_sens := 1.0
var ghost_on := true

func _board_path(t: String) -> String:
	return "user://lb_%s.json" % t

func load_board(t: String) -> Array:
	var p := _board_path(t)
	if not FileAccess.file_exists(p):
		return []
	var data = JSON.parse_string(FileAccess.get_file_as_string(p))
	return data if data is Array else []

func save_time(t: String, secs: float) -> void:
	var b := load_board(t)
	b.append(snappedf(secs, 0.001))
	b.sort()
	b = b.slice(0, 10)
	var f := FileAccess.open(_board_path(t), FileAccess.WRITE)
	f.store_string(JSON.stringify(b))
