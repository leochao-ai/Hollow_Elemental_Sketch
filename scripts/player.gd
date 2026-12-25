class_name Player
extends CharacterBody2D

signal flight_finished
signal health_changed(current_hp: float, max_hp: float)
signal player_died

@export var max_hp: float = 100.0
@export var invincibility_duration: float = 0.85
@export var gravity: float = 1800.0
@export var flight_speed: float = 2200.0
@export var flight_damage: float = 35.0

var hp: float = 100.0
var is_flying: bool = false
var is_dead: bool = false

var _invincibility_timer: float = 0.0
var _flight_path: PackedVector2Array = PackedVector2Array()
var _current_target_idx: int = 0
var _flight_hit_ids: Dictionary = {}
var _afterimage_timer: float = 0.0
var _visual_node: Node2D = null
var _hp_bar: ProgressBar = null

@onready var hitbox: Area2D = $FlightHitbox

func _ready() -> void:
	hp = max_hp
	hitbox.body_entered.connect(_on_flight_hit_body)
	hitbox.monitoring = false
	_build_knight_visual()
	_create_overhead_hp_bar()
	health_changed.emit(hp, max_hp)

func _build_knight_visual() -> void:
	# 隱藏原本的純色佔位方塊
	var old_rect: Node = get_node_or_null("ColorRect")
	if old_rect != null:
		old_rect.visible = false

	_visual_node = Node2D.new()
	_visual_node.name = "KnightVisual"
	add_child(_visual_node)

	# 暗色斗篷（下擺帶手繪鋸齒輪廓）
	var cloak: Polygon2D = Polygon2D.new()
	cloak.polygon = PackedVector2Array([
		Vector2(-11, -2), Vector2(11, -2),
		Vector2(18, 28), Vector2(9, 23), Vector2(3, 31),
		Vector2(-3, 24), Vector2(-10, 30), Vector2(-18, 26)
	])
	cloak.color = Color(0.08, 0.11, 0.17, 1.0)
	_visual_node.add_child(cloak)

	# 斗篷邊緣高光輪廓
	var cloak_outline: Line2D = Line2D.new()
	cloak_outline.width = 2.0
	cloak_outline.default_color = Color(0.45, 0.72, 0.92, 0.65)
	cloak_outline.points = PackedVector2Array([
		Vector2(-11, -2), Vector2(-18, 26), Vector2(-10, 30),
		Vector2(-3, 24), Vector2(3, 31), Vector2(9, 23), Vector2(18, 28), Vector2(11, -2)
	])
	_visual_node.add_child(cloak_outline)

	# 象牙白角面具（致敬暗黑手繪奇幻風格）
	var mask: Polygon2D = Polygon2D.new()
	mask.polygon = PackedVector2Array([
		Vector2(-13, -30), Vector2(-16, -42), Vector2(-9, -31),
		Vector2(0, -29),
		Vector2(9, -31), Vector2(16, -42), Vector2(13, -30),
		Vector2(15, -14), Vector2(11, -3), Vector2(-11, -3), Vector2(-15, -14)
	])
	mask.color = Color(0.92, 0.93, 0.96, 1.0)
	_visual_node.add_child(mask)

	# 發光青色雙眼
	for ex: float in [-5.5, 5.5]:
		var eye: Polygon2D = Polygon2D.new()
		eye.polygon = PackedVector2Array([
			Vector2(ex - 2.6, -18), Vector2(ex, -22), Vector2(ex + 2.6, -18),
			Vector2(ex, -13)
		])
		eye.color = Color(0.45, 2.0, 2.6, 1.0)
		_visual_node.add_child(eye)

func _create_overhead_hp_bar() -> void:
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(56.0, 6.0)
	_hp_bar.position = Vector2(-28.0, -44.0)
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	
	var bg_style: StyleBoxFlat = StyleBoxFlat.new()
	bg_style.bg_color = Color(0.15, 0.15, 0.15, 0.85)
	_hp_bar.add_theme_stylebox_override("background", bg_style)
	
	var fill_style: StyleBoxFlat = StyleBoxFlat.new()
	fill_style.bg_color = Color(0.25, 0.9, 0.45, 1.0)
	_hp_bar.add_theme_stylebox_override("fill", fill_style)
	
	add_child(_hp_bar)

func _physics_process(delta: float) -> void:
	_update_invincibility(delta)
	
	if is_dead:
		_process_normal_gravity(delta)
		return
		
	if is_flying:
		_process_flight(delta)
	else:
		_process_normal_gravity(delta)

func _update_invincibility(delta: float) -> void:
	if _invincibility_timer > 0.0:
		_invincibility_timer -= delta
		var blink: float = sin(_invincibility_timer * 45.0)
		modulate.a = 0.35 if blink > 0.0 else 1.0
		if _invincibility_timer <= 0.0:
			_invincibility_timer = 0.0
			modulate = Color.WHITE

func _process_normal_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	else:
		velocity.y = 0.0
		
	# 水平慣性自然衰減
	velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
	move_and_slide()

func start_flight(path: PackedVector2Array) -> void:
	if is_dead or path.size() < 2:
		return
	_flight_path = path
	_current_target_idx = 1
	_flight_hit_ids.clear()
	is_flying = true
	velocity = Vector2.ZERO
	# 飛行時穿透敵人與自身元素牆，只受洞穴地形(layer 1)阻擋
	collision_mask = 1
	hitbox.monitoring = true

func _process_flight(delta: float) -> void:
	# 飛行殘影生成
	_afterimage_timer += delta
	if _afterimage_timer >= 0.022:
		_afterimage_timer = 0.0
		_spawn_flight_afterimage()

	var remaining_step: float = flight_speed * delta
	
	while remaining_step > 0.0 and _current_target_idx < _flight_path.size():
		var target_pos: Vector2 = _flight_path[_current_target_idx]
		var to_target: Vector2 = target_pos - global_position
		var dist: float = to_target.length()
		
		if dist <= remaining_step:
			global_position = target_pos
			remaining_step -= dist
			_current_target_idx += 1
		else:
			var move_vec: Vector2 = to_target.normalized() * remaining_step
			var collision: KinematicCollision2D = move_and_collide(move_vec)
			if collision != null:
				_end_flight()
				return
			remaining_step = 0.0
			
	if _current_target_idx >= _flight_path.size():
		_end_flight()

func _end_flight() -> void:
	is_flying = false
	_afterimage_timer = 0.0
	_flight_path.clear()
	_flight_hit_ids.clear()
	velocity = Vector2.ZERO
	# 結束飛行後恢復地形(1)與元素實體牆(8)碰撞
	collision_mask = 9
	hitbox.monitoring = false
	flight_finished.emit()

func _spawn_flight_afterimage() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var ghost: Polygon2D = Polygon2D.new()
	ghost.polygon = PackedVector2Array([
		Vector2(-12, -30), Vector2(12, -30), Vector2(16, 26), Vector2(-16, 26)
	])
	ghost.color = Color(0.35, 1.75, 2.5, 0.45)
	ghost.global_position = global_position
	ghost.z_index = -1
	parent.add_child(ghost)
	var tw: Tween = ghost.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ghost, "modulate:a", 0.0, 0.24)
	tw.tween_property(ghost, "scale", Vector2(0.65, 0.85), 0.24)
	tw.chain().tween_callback(ghost.queue_free)

func _on_flight_hit_body(body: Node2D) -> void:
	if body != self and body.has_method("take_damage"):
		var id: int = body.get_instance_id()
		if _flight_hit_ids.has(id):
			return
		_flight_hit_ids[id] = true
		body.take_damage(flight_damage, Vector2(0.0, -300.0))

func take_damage(amount: float, knockback: Vector2) -> void:
	if is_dead or is_flying or _invincibility_timer > 0.0:
		return
		
	hp = maxf(hp - amount, 0.0)
	_invincibility_timer = invincibility_duration
	velocity = knockback
	
	if is_instance_valid(_hp_bar):
		_hp_bar.value = hp
		
	_spawn_damage_popup(amount)
	health_changed.emit(hp, max_hp)
	
	if hp <= 0.0:
		_die()

func heal(amount: float) -> void:
	if is_dead:
		return
	hp = minf(hp + amount, max_hp)
	if is_instance_valid(_hp_bar):
		_hp_bar.value = hp
	health_changed.emit(hp, max_hp)

func _die() -> void:
	is_dead = true
	if is_flying:
		_end_flight()
	modulate = Color(0.45, 0.45, 0.45, 0.85)
	player_died.emit()

func _spawn_damage_popup(amount: float) -> void:
	var lbl: Label = Label.new()
	lbl.text = "-%d" % int(amount)
	lbl.modulate = Color(2.8, 0.35, 0.35)
	lbl.position = Vector2(-18.0, -72.0)
	add_child(lbl)
	
	var tween: Tween = create_tween()
	tween.tween_property(lbl, "position:y", -118.0, 0.55)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, 0.55)
	tween.tween_callback(lbl.queue_free)
