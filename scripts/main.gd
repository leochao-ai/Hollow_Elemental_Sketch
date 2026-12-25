extends Node2D

@export var all_elements_pool: Array[ElementData] = []
@export var max_magic_ink: float = 100.0
@export var magic_ink_regen: float = 5.5       # 自然被動回復極慢，鼓勵擊殺補充
@export var ink_per_kill: float = 32.0         # 擊殺敵人補充攻擊墨水
@export var move_ink_per_kill: float = 20.0    # 擊殺敵人補充移動墨水
@export var ink_max_bonus_per_stage: float = 15.0 # 每過一關提升墨水總額上限
@export var max_move_ink: float = 100.0
@export var move_ink_regen: float = 22.0
@export var move_ink_cost_per_pixel: float = 0.045
@export var current_stage: int = 1
@export var max_stages_for_scaling: int = 15

var current_magic_ink: float = 100.0
var current_move_ink: float = 100.0
var equipped_elements: Array[ElementData] = []
var element_mastery_levels: Array[int] = [1, 1]
var active_slot_idx: int = 0
var is_dual_slot_unlocked: bool = false

var max_bullet_time: float = 5.0
var current_bullet_time: float = 5.0
var is_draft_open: bool = false
var is_game_over: bool = false
var is_move_mode_active: bool = false
var _is_move_btn_held: bool = false
var _drawing_touch_idx: int = -1
var _is_drawing: bool = false
var _is_advancing_stage: bool = false

var _raw_stroke_points: PackedVector2Array = PackedVector2Array()
var _move_drag_origin: Vector2 = Vector2.ZERO
const MIN_POINT_DIST: float = 14.0

var player: Player = null
var preview_line: Line2D = null
var entities_container: Node2D = null
var move_button: Node = null
var switch_element_btn: TouchScreenButton = null
var magic_ink_bar: Range = null
var move_ink_bar: Range = null
var bullet_time_bar: Range = null
var element_label: Label = null
var stage_label: Label = null
var _draft_ui: ElementDraftUI = null
var _wave_mgr: StageWaveManager = null
var _atmosphere: VisualAtmosphere = null
var _audio: AudioManager = null
var _menus: GameMenus = null

func _ready() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	_bind_nodes()

	_audio = AudioManager.new()
	_audio.name = "AudioManager"
	add_child(_audio)

	_atmosphere = VisualAtmosphere.new()
	_atmosphere.name = "VisualAtmosphere"
	add_child(_atmosphere)

	var safe_area: IOSSafeArea = IOSSafeArea.new()
	safe_area.name = "IOSSafeArea"
	add_child(safe_area)

	_wave_mgr = StageWaveManager.new()
	add_child(_wave_mgr)
	_wave_mgr.enemy_spawned.connect(_connect_enemy_signals)
	_wave_mgr.init_from_scene(self)
	for existing_enemy: DummyEnemy in _wave_mgr.get_alive_enemies(self):
		_connect_enemy_signals(existing_enemy)
	all_elements_pool = _wave_mgr.build_full_element_pool(all_elements_pool)

	if is_instance_valid(player) and player.has_signal("player_died"):
		if not player.player_died.is_connected(_on_player_died):
			player.player_died.connect(_on_player_died)

	current_magic_ink = max_magic_ink
	current_move_ink = max_move_ink
	_setup_bar(magic_ink_bar, max_magic_ink, current_magic_ink)
	_setup_bar(move_ink_bar, max_move_ink, current_move_ink)

	_draft_ui = ElementDraftUI.new()
	add_child(_draft_ui)
	_draft_ui.element_picked.connect(_on_element_picked)
	_draft_ui.mastery_kept.connect(_on_mastery_kept)
	_draft_ui.slot_selected.connect(_on_slot_selected)

	_recalculate_bullet_time()
	_update_ui()

	_menus = GameMenus.new()
	_menus.name = "GameMenus"
	add_child(_menus)
	_menus.start_game_requested.connect(_on_title_start_requested)
	_menus.restart_requested.connect(_on_menu_restart_requested)
	_menus.mute_toggled.connect(_on_mute_toggled)
	_menus.show_title()

func _on_title_start_requested() -> void:
	_trigger_draft(false, false)

func _on_menu_restart_requested() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().reload_current_scene()

func _on_mute_toggled() -> void:
	if is_instance_valid(_audio) and is_instance_valid(_menus):
		var muted: bool = _audio.toggle_mute()
		_menus.update_mute_label(muted)

func _setup_bar(bar: Range, max_val: float, cur_val: float) -> void:
	if is_instance_valid(bar):
		bar.min_value = 0.0
		bar.max_value = max_val
		bar.step = 0.05
		bar.value = cur_val

func _cancel_stroke() -> void:
	_is_drawing = false
	_drawing_touch_idx = -1
	_raw_stroke_points.clear()
	if is_instance_valid(preview_line):
		preview_line.clear_points()

func _update_ui() -> void:
	if is_instance_valid(magic_ink_bar):
		magic_ink_bar.value = current_magic_ink
	if is_instance_valid(move_ink_bar):
		move_ink_bar.value = current_move_ink
	if is_instance_valid(bullet_time_bar):
		bullet_time_bar.value = current_bullet_time
	if is_instance_valid(switch_element_btn):
		switch_element_btn.visible = is_dual_slot_unlocked
	if is_instance_valid(stage_label) and is_instance_valid(_wave_mgr):
		stage_label.text = _wave_mgr.get_current_map_name() + "｜關卡：" + str(current_stage) + "｜剩餘：" + str(_wave_mgr.get_alive_enemies(self).size())
	var elem: ElementData = _get_active_element()
	if is_instance_valid(element_label):
		var safe_idx: int = clampi(active_slot_idx, 0, maxi(element_mastery_levels.size() - 1, 0))
		var lv: int = element_mastery_levels[safe_idx] if not element_mastery_levels.is_empty() else 1
		element_label.text = ("當前元素：" + elem.element_name + "（Lv." + str(lv) + "）") if elem != null else "當前元素：尚未選擇"
	if is_instance_valid(_draft_ui):
		_draft_ui.refresh_slots(equipped_elements, element_mastery_levels, active_slot_idx, is_dual_slot_unlocked)

func _bind_nodes() -> void:
	player = find_child("Player", true, false) as Player
	entities_container = find_child("ElementEntities", true, false) as Node2D
	if entities_container == null:
		entities_container = Node2D.new()
		entities_container.name = "ElementEntities"
		add_child(entities_container)

	preview_line = find_child("PreviewLine", true, false) as Line2D
	if preview_line == null:
		preview_line = Line2D.new()
		preview_line.name = "PreviewLine"
		preview_line.z_index = 5
		preview_line.joint_mode = Line2D.LINE_JOINT_ROUND
		preview_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		preview_line.end_cap_mode = Line2D.LINE_CAP_ROUND
		add_child(preview_line)

	element_label = get_node_or_null("HUD/TopLeft/ElemLabel") as Label
	if element_label == null:
		element_label = find_child("ElemLabel", true, false) as Label

	stage_label = get_node_or_null("HUD/StageLabel") as Label
	if stage_label == null:
		var hud_node: Node = get_node_or_null("HUD")
		var hud_layer: CanvasLayer = hud_node as CanvasLayer if hud_node is CanvasLayer else CanvasLayer.new()
		if hud_layer != hud_node:
			hud_layer.layer = 10
			add_child(hud_layer)
		stage_label = Label.new()
		stage_label.name = "StageLabel"
		stage_label.position = Vector2(1310.0, 36.0)
		stage_label.add_theme_font_size_override("font_size", 28)
		hud_layer.add_child(stage_label)

	move_button = get_node_or_null("HUD/MoveButton")
	if move_button == null:
		move_button = find_child("MoveButton", true, false)
	_setup_switch_element_button()

	magic_ink_bar = get_node_or_null("HUD/TopLeft/MagicInkBar") as Range
	move_ink_bar = get_node_or_null("HUD/TopLeft/FlightInkBar") as Range
	bullet_time_bar = get_node_or_null("HUD/BulletTimeBar") as Range

	if is_instance_valid(move_button):
		if move_button.has_signal("pressed") and not move_button.is_connected("pressed", _on_move_btn_pressed):
			move_button.connect("pressed", _on_move_btn_pressed)
		if move_button.has_signal("released") and not move_button.is_connected("released", _on_move_btn_released):
			move_button.connect("released", _on_move_btn_released)
		elif move_button.has_signal("button_up") and not move_button.is_connected("button_up", _on_move_btn_released):
			move_button.connect("button_up", _on_move_btn_released)

func _setup_switch_element_button() -> void:
	switch_element_btn = get_node_or_null("HUD/BtnCycleElem") as TouchScreenButton
	if is_instance_valid(switch_element_btn):
		switch_element_btn.visible = false
		if not switch_element_btn.pressed.is_connected(_on_switch_element_pressed):
			switch_element_btn.pressed.connect(_on_switch_element_pressed)

func _connect_enemy_signals(enemy: DummyEnemy) -> void:
	if is_instance_valid(enemy) and not enemy.enemy_died.is_connected(_on_enemy_died):
		enemy.enemy_died.connect(_on_enemy_died)

func _on_enemy_died(enemy: DummyEnemy, world_pos: Vector2) -> void:
	current_magic_ink = minf(current_magic_ink + ink_per_kill, max_magic_ink)
	current_move_ink = minf(current_move_ink + move_ink_per_kill, max_move_ink)
	if is_instance_valid(_audio):
		_audio.play_sfx("kill", -7.0)
	if is_instance_valid(_atmosphere):
		_atmosphere.add_screen_shake(12.0 if enemy.is_boss else 7.5, 0.28 if enemy.is_boss else 0.2)
	_spawn_ink_popup(world_pos, "+%d 墨" % int(ink_per_kill))
	_update_ui()

func _spawn_ink_popup(world_pos: Vector2, text_val: String) -> void:
	var lbl: Label = Label.new()
	lbl.text = text_val
	lbl.modulate = Color(0.55, 2.2, 2.6, 1.0)
	lbl.position = world_pos + Vector2(-28.0, -56.0)
	lbl.z_index = 12
	add_child(lbl)
	var tw: Tween = create_tween()
	tw.tween_property(lbl, "position:y", lbl.position.y - 52.0, 0.7)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.7)
	tw.tween_callback(lbl.queue_free)

func _on_switch_element_pressed() -> void:
	if is_dual_slot_unlocked:
		_on_slot_selected(1 if active_slot_idx == 0 else 0)

func _collect_all_bars(node: Node, out: Array[Range]) -> void:
	for child: Node in node.get_children():
		if child is Range:
			out.append(child as Range)
		_collect_all_bars(child, out)

func _on_player_died() -> void:
	if is_game_over:
		return
	is_game_over = true
	_is_move_btn_held = false
	_cancel_stroke()
	_exit_move_mode(false)
	Engine.time_scale = 1.0
	get_tree().paused = true
	if is_instance_valid(_wave_mgr):
		_wave_mgr.show_game_over(current_stage)

func _trigger_draft(is_reroll: bool, unlock_slot2: bool) -> void:
	if all_elements_pool.is_empty():
		return
	_is_move_btn_held = false
	_cancel_stroke()
	_exit_move_mode(false)
	is_draft_open = true
	get_tree().paused = true
	var pool: Array[ElementData] = []
	var used: Dictionary = {}
	for eq: ElementData in equipped_elements:
		if eq != null:
			used[eq.type] = true
	for item: ElementData in all_elements_pool:
		if item != null and not used.has(item.type):
			used[item.type] = true
			pool.append(item)
	pool.shuffle()
	var candidates: Array[ElementData] = []
	for i: int in range(mini(3, pool.size())):
		candidates.append(pool[i])
	if is_instance_valid(_draft_ui):
		_draft_ui.open_draft(candidates, current_stage - 1, is_reroll, unlock_slot2, is_dual_slot_unlocked)

func _ensure_mastery_size() -> void:
	while element_mastery_levels.size() < 2:
		element_mastery_levels.append(1)

func _on_element_picked(elem: ElementData, slot_idx: int) -> void:
	if elem == null:
		_close_draft()
		return
	_ensure_mastery_size()
	var cloned: ElementData = elem.duplicate() as ElementData
	if slot_idx == 0:
		if equipped_elements.is_empty():
			equipped_elements.append(cloned)
		else:
			equipped_elements[0] = cloned
		element_mastery_levels[0] = 1
		active_slot_idx = 0
	elif slot_idx == 1:
		is_dual_slot_unlocked = true
		if equipped_elements.size() < 2:
			equipped_elements.append(cloned)
		else:
			equipped_elements[1] = cloned
		element_mastery_levels[1] = 1
		active_slot_idx = 1
	_close_draft()

func _on_mastery_kept() -> void:
	_ensure_mastery_size()
	for i: int in range(equipped_elements.size()):
		if equipped_elements[i] != null:
			element_mastery_levels[i] += 1
			equipped_elements[i].base_damage *= 1.20
			equipped_elements[i].duration *= 1.15
	_close_draft()

func _close_draft() -> void:
	is_draft_open = false
	get_tree().paused = false
	if is_instance_valid(_wave_mgr):
		_wave_mgr.ensure_wave_spawned(self, current_stage)
	_update_ui()

func _on_slot_selected(slot_idx: int) -> void:
	if not is_draft_open and not is_game_over and not (slot_idx == 1 and not is_dual_slot_unlocked):
		if slot_idx < equipped_elements.size():
			active_slot_idx = slot_idx
			_update_ui()

func _get_active_element() -> ElementData:
	if equipped_elements.is_empty():
		return null
	return equipped_elements[clampi(active_slot_idx, 0, equipped_elements.size() - 1)]

func advance_to_next_stage() -> void:
	var cleared: int = current_stage
	current_stage += 1
	max_magic_ink += ink_max_bonus_per_stage
	current_magic_ink = minf(current_magic_ink + ink_max_bonus_per_stage * 1.5, max_magic_ink)
	_setup_bar(magic_ink_bar, max_magic_ink, current_magic_ink)
	_recalculate_bullet_time()
	if is_instance_valid(player) and player.has_method("heal"):
		player.heal(20.0)
	if is_instance_valid(_wave_mgr):
		var map_changed: bool = _wave_mgr.apply_map_for_stage(self, current_stage, true)
		if map_changed:
			_spawn_map_banner(_wave_mgr.get_current_map_name())
	_update_ui()
	if cleared == 15 and not is_dual_slot_unlocked:
		_trigger_draft(false, true)
	elif cleared % 5 == 0:
		_trigger_draft(true, false)
	elif is_instance_valid(_wave_mgr):
		_wave_mgr.ensure_wave_spawned(self, current_stage)

func _spawn_map_banner(map_name: String) -> void:
	var hud_node: Node = get_node_or_null("HUD")
	if hud_node == null:
		return
	var lbl: Label = Label.new()
	lbl.text = "進入新區域：【" + map_name + "】"
	lbl.add_theme_font_size_override("font_size", 42)
	lbl.modulate = Color(0.65, 2.0, 2.6, 1.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.position = Vector2(560.0, 210.0)
	lbl.custom_minimum_size = Vector2(800.0, 64.0)
	hud_node.add_child(lbl)
	var tw: Tween = create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.8)
	tw.tween_callback(lbl.queue_free)

func _recalculate_bullet_time() -> void:
	var denom: float = maxf(float(max_stages_for_scaling - 1), 1.0)
	var t: float = clampf(float(current_stage - 1) / denom, 0.0, 1.0)
	max_bullet_time = lerpf(5.0, 2.0, t)
	current_bullet_time = max_bullet_time
	_setup_bar(bullet_time_bar, max_bullet_time, current_bullet_time)

func _is_move_hold_active() -> bool:
	if _is_move_btn_held:
		return true
	if InputMap.has_action("move_mode_hold") and Input.is_action_pressed("move_mode_hold"):
		return true
	return Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)

func _process(delta: float) -> void:
	if is_draft_open or is_game_over:
		return
	if is_instance_valid(_wave_mgr) and not _is_advancing_stage and _wave_mgr.get_alive_enemies(self).is_empty():
		_start_stage_clear_transition()
	var unscaled_delta: float = delta / Engine.time_scale if Engine.time_scale > 0.0 else 0.016
	var hold_active: bool = _is_move_hold_active()
	if hold_active and not is_move_mode_active:
		_enter_move_mode()
	elif not hold_active and is_move_mode_active:
		_exit_move_mode(true)
	if is_move_mode_active:
		current_bullet_time -= unscaled_delta
		if current_bullet_time <= 0.0:
			current_bullet_time = 0.0
			_is_move_btn_held = false
			_exit_move_mode(true)
	else:
		current_bullet_time = minf(current_bullet_time + unscaled_delta * 1.5, max_bullet_time)
		if not (is_instance_valid(player) and player.is_flying):
			current_move_ink = minf(current_move_ink + move_ink_regen * unscaled_delta, max_move_ink)
	if not is_move_mode_active and not _is_drawing:
		current_magic_ink = minf(current_magic_ink + magic_ink_regen * unscaled_delta, max_magic_ink)
	_update_ui()

func _start_stage_clear_transition() -> void:
	_is_advancing_stage = true
	await get_tree().create_timer(0.6).timeout
	if is_instance_valid(self) and not is_game_over:
		_is_advancing_stage = false
		advance_to_next_stage()

func _on_move_btn_pressed() -> void:
	_is_move_btn_held = true
	_enter_move_mode()

func _on_move_btn_released() -> void:
	_is_move_btn_held = false
	_exit_move_mode(true)

func _enter_move_mode() -> void:
	if is_move_mode_active or is_draft_open or is_game_over or (is_instance_valid(player) and player.is_flying) or current_move_ink <= 4.0:
		return
	if _is_drawing:
		_cancel_stroke()
	is_move_mode_active = true
	Engine.time_scale = 0.2
	if is_instance_valid(_audio):
		_audio.play_sfx("bt_enter", -10.0)
	if is_instance_valid(_atmosphere):
		_atmosphere.set_bullet_time_active(true)
	if is_instance_valid(bullet_time_bar):
		bullet_time_bar.visible = true

func _exit_move_mode(trigger_flight: bool) -> void:
	if not is_move_mode_active:
		return
	is_move_mode_active = false
	Engine.time_scale = 1.0
	if is_instance_valid(_audio):
		_audio.play_sfx("bt_exit", -10.0)
	if is_instance_valid(_atmosphere):
		_atmosphere.set_bullet_time_active(false)
	if is_instance_valid(bullet_time_bar):
		bullet_time_bar.visible = false
	if _is_drawing:
		if trigger_flight and _raw_stroke_points.size() >= 2:
			_is_drawing = false
			if is_instance_valid(preview_line):
				preview_line.clear_points()
			var pts: PackedVector2Array = _raw_stroke_points.duplicate()
			_raw_stroke_points.clear()
			if is_instance_valid(player) and player.has_method("start_flight"):
				player.start_flight(pts)
		else:
			_cancel_stroke()

func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos

func _unhandled_input(event: InputEvent) -> void:
	if is_draft_open or is_game_over:
		return
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo:
			if k.keycode == KEY_1:
				_on_slot_selected(0)
			elif k.keycode == KEY_2:
				_on_slot_selected(1)
			elif k.keycode == KEY_Q and is_dual_slot_unlocked:
				_on_slot_selected(1 if active_slot_idx == 0 else 0)
			elif k.keycode == KEY_EQUAL or k.keycode == KEY_KP_ADD:
				advance_to_next_stage()
	elif event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event as InputEventScreenTouch
		var world_pos: Vector2 = _screen_to_world(t.position)
		if t.pressed and not _is_drawing:
			_drawing_touch_idx = t.index
			_begin_stroke(world_pos)
		elif not t.pressed and t.index == _drawing_touch_idx:
			_drawing_touch_idx = -1
			_end_stroke()
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event as InputEventScreenDrag
		if d.index == _drawing_touch_idx and _is_drawing:
			_update_stroke(_screen_to_world(d.position))
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not _is_drawing:
				_drawing_touch_idx = -99
				_begin_stroke(_screen_to_world(mb.position))
			elif not mb.pressed and _drawing_touch_idx == -99 and _is_drawing:
				_drawing_touch_idx = -1
				_end_stroke()
	elif event is InputEventMouseMotion and _drawing_touch_idx == -99 and _is_drawing:
		_update_stroke(_screen_to_world((event as InputEventMouseMotion).position))

func _begin_stroke(pos: Vector2) -> void:
	if is_instance_valid(player) and player.is_flying:
		return
	_raw_stroke_points.clear()
	if is_instance_valid(preview_line):
		preview_line.clear_points()
	_is_drawing = true
	if is_move_mode_active:
		if not is_instance_valid(player) or current_move_ink <= 4.0:
			_is_drawing = false
			return
		_move_drag_origin = pos
		_raw_stroke_points.append(player.global_position)
		if is_instance_valid(preview_line):
			preview_line.default_color = Color(0.2, 2.2, 3.0, 1.0)
			preview_line.width = 10.0
			preview_line.add_point(player.global_position)
	else:
		var elem: ElementData = _get_active_element()
		if elem == null or current_magic_ink <= 1.0:
			_is_drawing = false
			return
		_raw_stroke_points.append(pos)
		if is_instance_valid(preview_line):
			preview_line.default_color = elem.glow_color
			preview_line.width = elem.line_width
			preview_line.add_point(pos)

func _update_stroke(pos: Vector2) -> void:
	if not _is_drawing or _raw_stroke_points.is_empty():
		return
	var target: Vector2 = (_raw_stroke_points[0] + (pos - _move_drag_origin)) if is_move_mode_active else pos
	var last_pt: Vector2 = _raw_stroke_points[_raw_stroke_points.size() - 1]
	var dist: float = last_pt.distance_to(target)
	if dist < MIN_POINT_DIST:
		return
	if is_move_mode_active:
		var cost: float = dist * move_ink_cost_per_pixel
		if current_move_ink - cost <= 0.0:
			var ratio: float = clampf(current_move_ink / maxf(cost, 0.0001), 0.0, 1.0)
			var final_pt: Vector2 = last_pt.lerp(target, ratio)
			_raw_stroke_points.append(final_pt)
			if is_instance_valid(preview_line):
				preview_line.add_point(final_pt)
			current_move_ink = 0.0
			_is_move_btn_held = false
			_update_ui()
			_exit_move_mode(true)
			return
		current_move_ink -= cost
		_raw_stroke_points.append(target)
		if is_instance_valid(preview_line):
			preview_line.add_point(target)
		_update_ui()
	else:
		var elem: ElementData = _get_active_element()
		if elem == null:
			_cancel_stroke()
			return
		# 光元素：強制僅保留筆直光束（起點 -> 終點），耗墨依直線距離計算
		if elem.type == ElementData.ElementType.LIGHT:
			var origin: Vector2 = _raw_stroke_points[0]
			var beam_vec: Vector2 = pos - origin
			var beam_len: float = beam_vec.length()
			if beam_len < MIN_POINT_DIST:
				return
			var max_len: float = current_magic_ink / maxf(elem.ink_cost_per_pixel, 0.001)
			var end_pt: Vector2 = pos
			if beam_len > max_len:
				end_pt = origin + beam_vec.normalized() * max_len
			_raw_stroke_points = PackedVector2Array([origin, end_pt])
			if is_instance_valid(preview_line):
				preview_line.clear_points()
				preview_line.add_point(origin)
				preview_line.add_point(end_pt)
			return
		var cost: float = dist * elem.ink_cost_per_pixel
		if current_magic_ink - cost <= 0.0:
			var ratio: float = clampf(current_magic_ink / maxf(cost, 0.0001), 0.0, 1.0)
			_raw_stroke_points.append(last_pt.lerp(target, ratio))
			current_magic_ink = 0.0
			_update_ui()
			_end_stroke()
			return
		current_magic_ink -= cost
		_raw_stroke_points.append(target)
		if is_instance_valid(preview_line):
			preview_line.add_point(target)
		_update_ui()

func _end_stroke() -> void:
	if not _is_drawing:
		return
	if is_move_mode_active:
		_is_move_btn_held = false
		_exit_move_mode(true)
	else:
		_is_drawing = false
		if is_instance_valid(preview_line):
			preview_line.clear_points()
		var elem: ElementData = _get_active_element()
		if _raw_stroke_points.size() >= 2 and elem != null and is_instance_valid(entities_container):
			# 光元素在放開時一次依直線距離扣除墨水
			if elem.type == ElementData.ElementType.LIGHT:
				var beam_len: float = _raw_stroke_points[0].distance_to(_raw_stroke_points[_raw_stroke_points.size() - 1])
				var beam_cost: float = beam_len * elem.ink_cost_per_pixel
				current_magic_ink = maxf(current_magic_ink - beam_cost, 0.0)
				_update_ui()
			var entity: ElementEntity = ElementEntity.new()
			entities_container.add_child(entity)
			entity.setup(elem, _raw_stroke_points.duplicate())
			if is_instance_valid(_audio):
				_audio.play_element_cast(elem.type)
			if is_instance_valid(_atmosphere):
				match elem.type:
					ElementData.ElementType.LIGHT:
						_atmosphere.add_screen_shake(9.0, 0.22)
					ElementData.ElementType.POISON, ElementData.ElementType.THUNDER, ElementData.ElementType.EARTH:
						_atmosphere.add_screen_shake(5.5, 0.16)
		_raw_stroke_points.clear()
