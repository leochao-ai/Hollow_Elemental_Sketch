class_name GameMenus
extends CanvasLayer

## 主選單（Title Screen）、暫停按鈕與暫停選單

signal start_game_requested
signal restart_requested
signal mute_toggled

var _title_overlay: ColorRect = null
var _pause_overlay: ColorRect = null
var _pause_btn: Button = null
var _sound_btn_title: Button = null
var _sound_btn_pause: Button = null


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_pause_button()
	_build_title_overlay()
	_build_pause_overlay()


func _build_pause_button() -> void:
	_pause_btn = Button.new()
	_pause_btn.text = "暫停"
	_pause_btn.position = Vector2(1740.0, 32.0)
	_pause_btn.custom_minimum_size = Vector2(120.0, 52.0)
	_pause_btn.add_theme_font_size_override("font_size", 22)
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.visible = false
	_pause_btn.pressed.connect(_on_pause_pressed)
	add_child(_pause_btn)


func _build_title_overlay() -> void:
	_title_overlay = ColorRect.new()
	_title_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_overlay.color = Color(0.02, 0.03, 0.05, 0.88)
	add_child(_title_overlay)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_overlay.add_child(center)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	center.add_child(vbox)

	var title: Label = Label.new()
	title.text = "暗 影 繪 法"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 76)
	title.modulate = Color(0.65, 1.95, 2.5, 1.0)
	vbox.add_child(title)

	var subtitle: Label = Label.new()
	subtitle.text = "HOLLOW ELEMENTAL SKETCH"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 24)
	subtitle.modulate = Color(0.65, 0.78, 0.92, 0.8)
	vbox.add_child(subtitle)

	var start_btn: Button = Button.new()
	start_btn.text = "開始遊戲"
	start_btn.custom_minimum_size = Vector2(280.0, 68.0)
	start_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start_btn.add_theme_font_size_override("font_size", 28)
	start_btn.focus_mode = Control.FOCUS_NONE
	start_btn.pressed.connect(_on_start_pressed)
	vbox.add_child(start_btn)

	_sound_btn_title = Button.new()
	_sound_btn_title.text = "音效：開"
	_sound_btn_title.custom_minimum_size = Vector2(220.0, 52.0)
	_sound_btn_title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_sound_btn_title.add_theme_font_size_override("font_size", 22)
	_sound_btn_title.focus_mode = Control.FOCUS_NONE
	_sound_btn_title.pressed.connect(_on_mute_pressed)
	vbox.add_child(_sound_btn_title)


func _build_pause_overlay() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(0.02, 0.03, 0.05, 0.80)
	_pause_overlay.visible = false
	add_child(_pause_overlay)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	center.add_child(vbox)

	var heading: Label = Label.new()
	heading.text = "遊戲暫停"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 46)
	vbox.add_child(heading)

	var resume_btn: Button = Button.new()
	resume_btn.text = "繼續遊戲"
	resume_btn.custom_minimum_size = Vector2(260.0, 60.0)
	resume_btn.add_theme_font_size_override("font_size", 24)
	resume_btn.focus_mode = Control.FOCUS_NONE
	resume_btn.pressed.connect(_on_resume_pressed)
	vbox.add_child(resume_btn)

	_sound_btn_pause = Button.new()
	_sound_btn_pause.text = "音效：開"
	_sound_btn_pause.custom_minimum_size = Vector2(260.0, 56.0)
	_sound_btn_pause.add_theme_font_size_override("font_size", 22)
	_sound_btn_pause.focus_mode = Control.FOCUS_NONE
	_sound_btn_pause.pressed.connect(_on_mute_pressed)
	vbox.add_child(_sound_btn_pause)

	var restart_btn: Button = Button.new()
	restart_btn.text = "重新開始"
	restart_btn.custom_minimum_size = Vector2(260.0, 56.0)
	restart_btn.add_theme_font_size_override("font_size", 22)
	restart_btn.focus_mode = Control.FOCUS_NONE
	restart_btn.pressed.connect(_on_restart_pressed)
	vbox.add_child(restart_btn)


func show_title() -> void:
	_title_overlay.visible = true
	_pause_overlay.visible = false
	_pause_btn.visible = false
	get_tree().paused = true


func set_gameplay_active(active: bool) -> void:
	_pause_btn.visible = active


func update_mute_label(is_muted: bool) -> void:
	var txt: String = "音效：關" if is_muted else "音效：開"
	if is_instance_valid(_sound_btn_title):
		_sound_btn_title.text = txt
	if is_instance_valid(_sound_btn_pause):
		_sound_btn_pause.text = txt


func _on_start_pressed() -> void:
	_title_overlay.visible = false
	_pause_btn.visible = true
	get_tree().paused = false
	start_game_requested.emit()


func _on_pause_pressed() -> void:
	_pause_overlay.visible = true
	get_tree().paused = true


func _on_resume_pressed() -> void:
	_pause_overlay.visible = false
	get_tree().paused = false


func _on_mute_pressed() -> void:
	mute_toggled.emit()


func _on_restart_pressed() -> void:
	_pause_overlay.visible = false
	get_tree().paused = false
	restart_requested.emit()
