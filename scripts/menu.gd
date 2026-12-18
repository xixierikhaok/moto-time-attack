extends Control

const TRACKS := {
	"valencia": "res://scenes/valencia.tscn",
	"mandalika": "res://scenes/mandalika.tscn",
	"portimao": "res://scenes/portimao.tscn",
}
const BIKES := {
	"MD-25": Color(0.85, 0.1, 0.1),
	"YM-25": Color(0.1, 0.3, 0.9),
	"KT-25": Color(1.0, 0.5, 0.0),
	"AP-25": Color(0.1, 0.1, 0.1),
}

var panel: VBoxContainer

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.08, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	panel = VBoxContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	show_main()

func _clear() -> void:
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()

func _title(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 40)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(l)

func _info(t: String) -> void:
	var l := Label.new()
	l.text = t
	panel.add_child(l)

func _btn(t: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(420, 56)
	b.pressed.connect(cb)
	panel.add_child(b)

func show_main() -> void:
	_clear()
	_title("MOTO TIME ATTACK GP")
	_btn("PLAY", start.bind(Global.track_id))
	_btn("TRACK SELECT", show_tracks)
	_btn("GARAGE", show_garage)
	_btn("LEADERBOARD", show_board)
	_btn("SETTINGS", show_settings)

func show_tracks() -> void:
	_clear()
	_title("TRACK SELECT")
	for id in TRACKS.keys():
		_btn(id.to_upper(), start.bind(id))
	_btn("BACK", show_main)

func start(id: String) -> void:
	Global.track_id = id
	get_tree().change_scene_to_file(TRACKS[id])

func show_garage() -> void:
	_clear()
	_title("GARAGE")
	_info("Dipilih: " + Global.bike_name)
	for bn in BIKES.keys():
		_btn(bn, pick_bike.bind(bn))
	_btn("BACK", show_main)

func pick_bike(bn: String) -> void:
	Global.bike_name = bn
	Global.bike_color = BIKES[bn]
	show_garage()

func show_board() -> void:
	_clear()
	_title("LEADERBOARD: " + Global.track_id.to_upper())
	var board := Global.load_board(Global.track_id)
	if board.is_empty():
		_info("Belum ada catatan.")
	for i in board.size():
		_info("%d. %.3f s" % [i + 1, board[i]])
	_btn("BACK", show_main)

func show_settings() -> void:
	_clear()
	_title("SETTINGS")
	_info("Grafik")
	var o := OptionButton.new()
	for g in ["Low", "Medium", "High"]:
		o.add_item(g)
	o.select(["low", "medium", "high"].find(Global.graphics))
	o.item_selected.connect(func(i): Global.graphics = ["low", "medium", "high"][i])
	panel.add_child(o)
	_info("Sensitivitas Tilt")
	var s := HSlider.new()
	s.min_value = 0.5
	s.max_value = 2.0
	s.step = 0.1
	s.value = Global.tilt_sens
	s.custom_minimum_size = Vector2(420, 30)
	s.value_changed.connect(func(v): Global.tilt_sens = v)
	panel.add_child(s)
	var cb := CheckBox.new()
	cb.text = "Ghost rider"
	cb.button_pressed = Global.ghost_on
	cb.toggled.connect(func(on): Global.ghost_on = on)
	panel.add_child(cb)
	_btn("BACK", show_main)
