class_name DummyEnemy
extends CharacterBody2D

signal enemy_died(enemy: DummyEnemy, world_pos: Vector2)

enum State { CHASE, WINDUP, ATTACK, COOLDOWN }
enum EnemyArchetype { STALKER, CHARGER, FLYER, RANGER, AMBUSHER }

@export var archetype: EnemyArchetype = EnemyArchetype.STALKER
@export var max_hp: float = 300.0
@export var move_speed: float = 210.0
@export var jump_velocity: float = -680.0
@export var attack_range: float = 110.0
@export var attack_damage: float = 20.0
@export var is_training_dummy: bool = false

var is_boss: bool = false
var boss_name: String = ""
var hp: float = 300.0
var gravity: float = 2100.0
var _is_dead: bool = false
var _state: State = State.CHASE
var _state_timer: float = 0.0
var _force_lock_timer: float = 0.0
var _stun_timer: float = 0.0
var _slow_timer: float = 0.0
var _slow_factor: float = 1.0
var _poison_timer: float = 0.0
var _poison_tick_timer: float = 0.0
var _poison_dps_damage: float = 0.0
var _facing_dir: float = -1.0
var _target_player: Node2D = null
var _visual_node: Node2D = null
var _eye_nodes: Array[Polygon2D] = []
var _hover_phase: float = 0.0
var _charge_dir: float = -1.0
var _charge_hit_done: bool = false
var _force_receive_scale: float = 1.0  # 受推力／吸力／擊退倍率（重裝甲蟲較低）
var _is_hidden: bool = false
var _hide_spot: Node2D = null
var _rehide_cooldown: float = 0.0
var _ambush_rustle_timer: float = 0.0

@onready var hp_label: Label = $HpLabel


func _ready() -> void:
	add_to_group("enemy")
	collision_layer = 4
	collision_mask = 9 # 地形(1) + 冰/土實體元素牆(8)
	_hover_phase = randf_range(0.0, TAU)
	hp = max_hp
	_is_dead = false
	_build_archetype_visual()
	_update_label()
	_find_player()


func configure_archetype(p_type: EnemyArchetype, hp_scale: float, dmg_scale: float, stage: int) -> void:
	archetype = p_type
	match archetype:
		EnemyArchetype.STALKER:
			max_hp = roundf(280.0 * hp_scale)
			move_speed = minf(210.0 + float(stage - 1) * 5.0, 340.0)
			attack_range = 110.0
			attack_damage = roundf(18.0 * dmg_scale)
			gravity = 2100.0
			_force_receive_scale = 1.0
		EnemyArchetype.CHARGER:
			max_hp = roundf(430.0 * hp_scale)
			move_speed = minf(165.0 + float(stage - 1) * 4.0, 270.0)
			attack_range = 420.0
			attack_damage = roundf(28.0 * dmg_scale)
			gravity = 2200.0
			_force_receive_scale = 0.55  # 體型較重，受推力與吸力減弱
		EnemyArchetype.FLYER:
			max_hp = roundf(190.0 * hp_scale)
			move_speed = minf(185.0 + float(stage - 1) * 5.0, 310.0)
			attack_range = 92.0
			attack_damage = roundf(15.0 * dmg_scale)
			gravity = 0.0
			_force_receive_scale = 1.15
		EnemyArchetype.RANGER:
			max_hp = roundf(220.0 * hp_scale)
			move_speed = minf(155.0 + float(stage - 1) * 4.0, 250.0)
			attack_range = 620.0
			attack_damage = roundf(16.0 * dmg_scale)
			gravity = 2100.0
			_force_receive_scale = 1.0
		EnemyArchetype.AMBUSHER:
			max_hp = roundf(240.0 * hp_scale)
			move_speed = minf(245.0 + float(stage - 1) * 5.0, 360.0)
			attack_range = 290.0
			attack_damage = roundf(24.0 * dmg_scale)
			gravity = 2100.0
			_force_receive_scale = 1.05
			_is_hidden = false
			_rehide_cooldown = 0.0
	hp = max_hp
	if is_inside_tree():
		_build_archetype_visual()
		_update_label()


func configure_boss(p_type: EnemyArchetype, p_name: String, hp_scale: float, dmg_scale: float, stage: int) -> void:
	configure_archetype(p_type, hp_scale, dmg_scale, stage)
	is_boss = true
	boss_name = p_name
	max_hp = roundf(max_hp * 2.65)
	hp = max_hp
	attack_damage = roundf(attack_damage * 1.25)
	_force_receive_scale = 0.35
	scale = Vector2(1.48, 1.48)
	if is_instance_valid(hp_label):
		hp_label.visible = false
	if is_inside_tree():
		_update_label()


func is_enemy() -> bool:
	return not _is_dead and hp > 0.0


func _build_archetype_visual() -> void:
	var old_rect: Node = get_node_or_null("ColorRect")
	if old_rect != null:
		old_rect.visible = false

	if _visual_node != null and is_instance_valid(_visual_node):
		_visual_node.queue_free()

	_visual_node = Node2D.new()
	_visual_node.name = "ArchetypeVisual"
	add_child(_visual_node)
	_eye_nodes.clear()

	match archetype:
		EnemyArchetype.STALKER:
			_build_stalker_visual()
		EnemyArchetype.CHARGER:
			_build_charger_visual()
		EnemyArchetype.FLYER:
			_build_flyer_visual()
		EnemyArchetype.RANGER:
			_build_ranger_visual()
		EnemyArchetype.AMBUSHER:
			_build_ambusher_visual()


func _build_stalker_visual() -> void:
	var shell: Polygon2D = Polygon2D.new()
	shell.polygon = PackedVector2Array([
		Vector2(-22, -8), Vector2(-18, -32), Vector2(0, -40),
		Vector2(18, -32), Vector2(22, -8),
		Vector2(20, 32), Vector2(12, 39), Vector2(-12, 39), Vector2(-20, 32)
	])
	shell.color = Color(0.14, 0.08, 0.12, 1.0)
	_visual_node.add_child(shell)

	var outline: Line2D = Line2D.new()
	outline.width = 2.5
	outline.default_color = Color(0.88, 0.36, 0.22, 0.72)
	outline.points = PackedVector2Array([
		Vector2(-20, 32), Vector2(-22, -8), Vector2(-18, -32), Vector2(0, -40),
		Vector2(18, -32), Vector2(22, -8), Vector2(20, 32)
	])
	_visual_node.add_child(outline)

	for side: float in [-1.0, 1.0]:
		var horn: Polygon2D = Polygon2D.new()
		horn.polygon = PackedVector2Array([
			Vector2(side * 10, -34), Vector2(side * 22, -52), Vector2(side * 18, -30)
		])
		horn.color = Color(0.24, 0.12, 0.16, 1.0)
		_visual_node.add_child(horn)

	_add_eyes(Color(2.2, 0.65, 0.2, 1.0), -14.0, 8.0)


func _build_charger_visual() -> void:
	var shell: Polygon2D = Polygon2D.new()
	shell.polygon = PackedVector2Array([
		Vector2(-30, 38), Vector2(-34, -10), Vector2(-24, -40),
		Vector2(0, -48), Vector2(24, -40), Vector2(34, -10), Vector2(30, 38)
	])
	shell.color = Color(0.20, 0.07, 0.09, 1.0)
	_visual_node.add_child(shell)

	var outline: Line2D = Line2D.new()
	outline.width = 3.5
	outline.default_color = Color(1.6, 0.35, 0.25, 0.85)
	outline.points = PackedVector2Array([
		Vector2(-30, 38), Vector2(-34, -10), Vector2(-24, -40),
		Vector2(0, -48), Vector2(24, -40), Vector2(34, -10), Vector2(30, 38)
	])
	_visual_node.add_child(outline)

	# 巨型衝撞雙角
	for side: float in [-1.0, 1.0]:
		var horn: Polygon2D = Polygon2D.new()
		horn.polygon = PackedVector2Array([
			Vector2(side * 14, -36), Vector2(side * 38, -56), Vector2(side * 24, -22)
		])
		horn.color = Color(0.42, 0.18, 0.18, 1.0)
		_visual_node.add_child(horn)

	_add_eyes(Color(2.6, 0.35, 0.22, 1.0), -16.0, 11.0)


func _build_flyer_visual() -> void:
	# 深淵飛蛾雙翼
	for side: float in [-1.0, 1.0]:
		var wing: Polygon2D = Polygon2D.new()
		wing.polygon = PackedVector2Array([
			Vector2(side * 4, -8), Vector2(side * 44, -30),
			Vector2(side * 52, 2), Vector2(side * 22, 18), Vector2(side * 4, 10)
		])
		wing.color = Color(0.11, 0.14, 0.24, 0.92)
		_visual_node.add_child(wing)

		var wing_edge: Line2D = Line2D.new()
		wing_edge.width = 2.0
		wing_edge.default_color = Color(0.45, 1.45, 2.2, 0.78)
		wing_edge.points = PackedVector2Array([
			Vector2(side * 4, -8), Vector2(side * 44, -30), Vector2(side * 52, 2)
		])
		_visual_node.add_child(wing_edge)

	var body: Polygon2D = Polygon2D.new()
	body.polygon = PackedVector2Array([
		Vector2(0, -24), Vector2(12, 0), Vector2(0, 26), Vector2(-12, 0)
	])
	body.color = Color(0.18, 0.22, 0.34, 1.0)
	_visual_node.add_child(body)

	_add_eyes(Color(0.55, 2.1, 2.6, 1.0), -4.0, 5.5)


func _build_ranger_visual() -> void:
	# 晶刺長袍剪影
	var cloak: Polygon2D = Polygon2D.new()
	cloak.polygon = PackedVector2Array([
		Vector2(-14, -30), Vector2(0, -44), Vector2(14, -30),
		Vector2(22, 34), Vector2(8, 28), Vector2(0, 38), Vector2(-8, 28), Vector2(-22, 34)
	])
	cloak.color = Color(0.14, 0.08, 0.22, 1.0)
	_visual_node.add_child(cloak)

	var outline: Line2D = Line2D.new()
	outline.width = 2.5
	outline.default_color = Color(1.65, 0.55, 2.4, 0.8)
	outline.points = PackedVector2Array([
		Vector2(-22, 34), Vector2(-14, -30), Vector2(0, -44), Vector2(14, -30), Vector2(22, 34)
	])
	_visual_node.add_child(outline)

	# 懸浮水晶核心
	var crystal: Polygon2D = Polygon2D.new()
	crystal.polygon = PackedVector2Array([
		Vector2(0, -64), Vector2(8, -52), Vector2(0, -40), Vector2(-8, -52)
	])
	crystal.color = Color(2.4, 0.7, 2.2, 0.95)
	_visual_node.add_child(crystal)

	_add_eyes(Color(2.4, 0.7, 2.4, 1.0), -18.0, 6.5)


func _build_ambusher_visual() -> void:
	# 潛伏影螳剪影（細長暗綠甲殼＋雙鐮＋青綠幽眼）
	var body: Polygon2D = Polygon2D.new()
	body.polygon = PackedVector2Array([
		Vector2(-12, 34), Vector2(-18, 0), Vector2(-10, -28),
		Vector2(0, -40), Vector2(10, -28), Vector2(18, 0), Vector2(12, 34)
	])
	body.color = Color(0.05, 0.16, 0.14, 1.0)
	_visual_node.add_child(body)

	var outline: Line2D = Line2D.new()
	outline.width = 2.5
	outline.default_color = Color(0.35, 1.85, 1.35, 0.85)
	outline.points = PackedVector2Array([
		Vector2(-12, 34), Vector2(-18, 0), Vector2(-10, -28),
		Vector2(0, -40), Vector2(10, -28), Vector2(18, 0), Vector2(12, 34)
	])
	_visual_node.add_child(outline)

	# 雙鐮刃前肢
	for side: float in [-1.0, 1.0]:
		var scythe: Polygon2D = Polygon2D.new()
		scythe.polygon = PackedVector2Array([
			Vector2(side * 12, -8), Vector2(side * 34, -24),
			Vector2(side * 38, -2), Vector2(side * 18, 4)
		])
		scythe.color = Color(0.18, 0.55, 0.45, 0.95)
		_visual_node.add_child(scythe)

	_add_eyes(Color(0.55, 2.6, 1.85, 1.0), -18.0, 6.0)


func _add_eyes(eye_color: Color, y_pos: float, x_offset: float) -> void:
	for ex: float in [-x_offset, x_offset]:
		var eye: Polygon2D = Polygon2D.new()
		eye.polygon = PackedVector2Array([
			Vector2(ex - 4, y_pos), Vector2(ex, y_pos - 5),
			Vector2(ex + 4, y_pos), Vector2(ex, y_pos + 4)
		])
		eye.color = eye_color
		_visual_node.add_child(eye)
		_eye_nodes.append(eye)


func _find_player() -> void:
	var root: Node = get_parent()
	if root != null:
		_target_player = root.find_child("Player", true, false) as Node2D


func _physics_process(delta: float) -> void:
	if archetype != EnemyArchetype.FLYER and not is_on_floor():
		velocity.y += gravity * delta

	_update_poison(delta)
	_update_slow(delta)
	if _is_dead or hp <= 0.0:
		return

	if _stun_timer > 0.0:
		_stun_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, 1600.0 * delta)
		if archetype == EnemyArchetype.FLYER:
			velocity.y = move_toward(velocity.y, 0.0, 1200.0 * delta)
		_move_and_clamp()
		modulate = Color(1.4, 2.2, 3.0) if sin(_stun_timer * 42.0) > 0.0 else Color(2.6, 2.3, 0.5)
		if _stun_timer <= 0.0:
			_stun_timer = 0.0
			modulate = _get_base_tint()
		return

	if _force_lock_timer > 0.0:
		_force_lock_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, 260.0 * delta)
		if archetype == EnemyArchetype.FLYER:
			velocity.y = move_toward(velocity.y, 0.0, 260.0 * delta)
		_move_and_clamp()
		return

	if not is_instance_valid(_target_player):
		_find_player()
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		_move_and_clamp()
		return

	match archetype:
		EnemyArchetype.FLYER:
			_update_flyer_ai(delta)
		EnemyArchetype.CHARGER:
			_update_charger_ai(delta)
		EnemyArchetype.RANGER:
			_update_ranger_ai(delta)
		EnemyArchetype.AMBUSHER:
			_update_ambusher_ai(delta)
		_:
			_update_stalker_ai(delta)
	_move_and_clamp()


func _move_and_clamp() -> void:
	move_and_slide()
	var rect: Rect2 = get_viewport_rect()
	var margin_x: float = 36.0
	var margin_top: float = 48.0
	var min_x: float = rect.position.x + margin_x
	var max_x: float = rect.end.x - margin_x
	var min_y: float = rect.position.y + margin_top

	if global_position.x < min_x:
		global_position.x = min_x
		if velocity.x < 0.0:
			velocity.x = 0.0
	elif global_position.x > max_x:
		global_position.x = max_x
		if velocity.x > 0.0:
			velocity.x = 0.0

	if global_position.y < min_y:
		global_position.y = min_y
		if velocity.y < 0.0:
			velocity.y = 0.0
	elif global_position.y > rect.end.y + 180.0:
		global_position = Vector2(rect.get_center().x, min_y + 120.0)
		velocity = Vector2.ZERO


func _update_stalker_ai(delta: float) -> void:
	var to_player: Vector2 = _target_player.global_position - global_position
	var dist_x: float = absf(to_player.x)
	var dist_total: float = to_player.length()

	match _state:
		State.CHASE:
			modulate = _get_base_tint()
			if dist_x > 12.0:
				_facing_dir = signf(to_player.x)
			velocity.x = _facing_dir * move_speed * _slow_factor
			if is_on_wall() and is_on_floor():
				velocity.y = jump_velocity
			elif to_player.y < -140.0 and dist_x < 220.0 and is_on_floor():
				velocity.y = jump_velocity
			if dist_total <= attack_range and is_on_floor():
				_state = State.WINDUP
				_state_timer = 0.55
				velocity.x = 0.0
		State.WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
			modulate = Color(2.2, 1.8, 0.4)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.ATTACK
				_state_timer = 0.22
				velocity.x = _facing_dir * (move_speed * 2.4)
				velocity.y = -180.0
				_perform_melee_hit()
		State.ATTACK:
			modulate = Color(2.5, 0.6, 0.3)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.COOLDOWN
				_state_timer = 0.85
		State.COOLDOWN:
			modulate = _get_base_tint()
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.CHASE


func _update_charger_ai(delta: float) -> void:
	var to_player: Vector2 = _target_player.global_position - global_position
	var dist_x: float = absf(to_player.x)
	var dist_y: float = absf(to_player.y)

	match _state:
		State.CHASE:
			modulate = _get_base_tint()
			if dist_x > 16.0:
				_facing_dir = signf(to_player.x)
			velocity.x = _facing_dir * move_speed * _slow_factor
			if is_on_wall() and is_on_floor():
				velocity.y = jump_velocity * 0.92
			if dist_x <= attack_range and dist_y < 140.0 and is_on_floor():
				_state = State.WINDUP
				_state_timer = 0.85
				_charge_dir = _facing_dir
				_charge_hit_done = false
				velocity.x = 0.0
		State.WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 1400.0 * delta)
			modulate = Color(2.6, 0.55, 0.35) if sin(_state_timer * 28.0) > 0.0 else Color(1.8, 1.2, 0.4)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.ATTACK
				_state_timer = 0.65
		State.ATTACK:
			modulate = Color(2.6, 0.4, 0.25)
			velocity.x = _charge_dir * 720.0 * _slow_factor
			_state_timer -= delta
			if not _charge_hit_done and global_position.distance_to(_target_player.global_position) <= 82.0:
				_charge_hit_done = true
				if _target_player.has_method("take_damage"):
					_target_player.take_damage(attack_damage, Vector2(_charge_dir * 520.0, -280.0))
			if is_on_wall() or _state_timer <= 0.0:
				_state = State.COOLDOWN
				_state_timer = 1.15
				velocity.x = -_charge_dir * 120.0
		State.COOLDOWN:
			modulate = _get_base_tint()
			velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.CHASE


func _update_flyer_ai(delta: float) -> void:
	_hover_phase += delta * 3.8
	var to_player: Vector2 = _target_player.global_position - global_position
	var dist: float = to_player.length()
	var dir: Vector2 = to_player.normalized() if dist > 1.0 else Vector2.ZERO

	match _state:
		State.CHASE:
			modulate = _get_base_tint()
			var bob: Vector2 = Vector2(0.0, sin(_hover_phase) * 70.0)
			var target_vel: Vector2 = dir * move_speed * _slow_factor + bob
			velocity = velocity.lerp(target_vel, clampf(delta * 4.5, 0.0, 1.0))
			if dist <= attack_range:
				_state = State.WINDUP
				_state_timer = 0.45
		State.WINDUP:
			modulate = Color(1.0, 2.2, 2.6)
			velocity = velocity.lerp(Vector2.ZERO, clampf(delta * 6.0, 0.0, 1.0))
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.ATTACK
				_state_timer = 0.25
				velocity = dir * 520.0 * _slow_factor
				_perform_melee_hit()
		State.ATTACK:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.COOLDOWN
				_state_timer = 0.8
		State.COOLDOWN:
			modulate = _get_base_tint()
			velocity = velocity.lerp(Vector2(0.0, sin(_hover_phase) * 45.0), clampf(delta * 4.0, 0.0, 1.0))
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.CHASE


func _update_ranger_ai(delta: float) -> void:
	if _rehide_cooldown > 0.0:
		_rehide_cooldown -= delta
	var to_player: Vector2 = _target_player.global_position - global_position
	var dist_x: float = absf(to_player.x)
	var dist: float = to_player.length()

	match _state:
		State.CHASE:
			modulate = _get_base_tint()
			if dist_x > 12.0:
				_facing_dir = signf(to_player.x)
			if dist < 240.0:
				# 太近時後退拉開距離
				velocity.x = -_facing_dir * move_speed * 0.85 * _slow_factor
			elif dist > attack_range * 0.88:
				velocity.x = _facing_dir * move_speed * _slow_factor
			else:
				velocity.x = move_toward(velocity.x, 0.0, 1000.0 * delta)
				_state = State.WINDUP
				_state_timer = 0.72
			if is_on_wall() and is_on_floor():
				velocity.y = jump_velocity
		State.WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
			modulate = Color(2.4, 0.85, 2.6)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_fire_projectile(to_player.normalized())
				_state = State.COOLDOWN
				_state_timer = 1.65
		State.ATTACK:
			_state = State.COOLDOWN
			_state_timer = 1.4
		State.COOLDOWN:
			modulate = _get_base_tint()
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.CHASE


func _pick_random_hide_spot() -> Node2D:
	var spots: Array[Node] = get_tree().get_nodes_in_group("hide_spot")
	var valid: Array[Node2D] = []
	for s: Node in spots:
		if s is Node2D and is_instance_valid(s):
			valid.append(s as Node2D)
	if valid.is_empty():
		return null
	return valid[randi() % valid.size()]


func enter_hide_spot(spot: Node2D = null) -> void:
	var target: Node2D = spot if is_instance_valid(spot) else _pick_random_hide_spot()
	if target == null:
		_is_hidden = false
		return
	_hide_spot = target
	_is_hidden = true
	global_position = target.global_position + Vector2(0.0, -38.0)
	velocity = Vector2.ZERO
	_state = State.CHASE
	_ambush_rustle_timer = 0.4
	if is_instance_valid(hp_label):
		hp_label.visible = false
	if target.has_method("rustle"):
		target.rustle()


func _reveal_from_hide(lunge_to_player: bool) -> void:
	if not _is_hidden:
		return
	_is_hidden = false
	_rehide_cooldown = 4.2
	modulate = _get_base_tint()
	if is_instance_valid(hp_label):
		hp_label.visible = true
	if is_instance_valid(_hide_spot) and _hide_spot.has_method("rustle"):
		_hide_spot.rustle()
	_hide_spot = null
	if lunge_to_player and is_instance_valid(_target_player):
		var dir: Vector2 = (_target_player.global_position - global_position).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2(_facing_dir, -0.3).normalized()
		velocity = Vector2(dir.x * 540.0, minf(dir.y * 280.0 - 280.0, -200.0))
		_state = State.ATTACK
		_state_timer = 0.36
		_spawn_status_popup("突襲!", Color(0.55, 2.6, 1.85), -88.0)
		_perform_melee_hit()


func _update_ambusher_ai(delta: float) -> void:
	if _rehide_cooldown > 0.0:
		_rehide_cooldown -= delta

	var to_player: Vector2 = _target_player.global_position - global_position
	var dist_x: float = absf(to_player.x)
	var dist: float = to_player.length()
	if dist_x > 12.0:
		_facing_dir = signf(to_player.x)

	if _is_hidden:
		# 潛伏在草叢／陷阱中：維持半透明並定期晃動草叢提醒玩家
		if is_instance_valid(_hide_spot):
			global_position = _hide_spot.global_position + Vector2(0.0, -38.0)
		velocity = Vector2.ZERO
		modulate = Color(0.5, 1.6, 1.25, 0.22 if dist > attack_range * 1.25 else 0.55)
		_ambush_rustle_timer -= delta
		if _ambush_rustle_timer <= 0.0:
			_ambush_rustle_timer = 0.85 if dist <= attack_range * 1.5 else 1.8
			if is_instance_valid(_hide_spot) and _hide_spot.has_method("rustle"):
				_hide_spot.rustle()
		if dist <= attack_range:
			_reveal_from_hide(true)
		return

	match _state:
		State.CHASE:
			modulate = _get_base_tint()
			# 冷卻結束後若離玩家夠遠，就主動重新躲回隨機草叢／陷阱
			if _rehide_cooldown <= 0.0 and dist > 260.0:
				var spot: Node2D = _pick_random_hide_spot()
				if spot != null:
					enter_hide_spot(spot)
					return
			velocity.x = _facing_dir * move_speed * _slow_factor
			if is_on_wall() and is_on_floor():
				velocity.y = jump_velocity
			if dist <= 115.0 and is_on_floor():
				_state = State.WINDUP
				_state_timer = 0.42
				velocity.x = 0.0
		State.WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
			modulate = Color(0.8, 2.5, 1.8)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.ATTACK
				_state_timer = 0.25
				velocity.x = _facing_dir * (move_speed * 2.2)
				velocity.y = -200.0
				_perform_melee_hit()
		State.ATTACK:
			modulate = Color(0.6, 2.6, 1.6)
			_state_timer -= delta
			if dist <= 96.0 and _state_timer > 0.12:
				_perform_melee_hit()
			if _state_timer <= 0.0:
				_state = State.COOLDOWN
				_state_timer = 0.72
		State.COOLDOWN:
			modulate = _get_base_tint()
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.CHASE


func _fire_projectile(dir: Vector2) -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var proj: EnemyProjectile = EnemyProjectile.new()
	proj.add_to_group("enemy_projectile")
	proj.global_position = global_position + Vector2(0.0, -34.0)
	proj.setup(dir, 470.0, attack_damage)
	parent.add_child(proj)


func _perform_melee_hit() -> void:
	if not is_instance_valid(_target_player):
		return
	if global_position.distance_to(_target_player.global_position) <= attack_range * 1.25:
		if _target_player.has_method("take_damage"):
			var kb_x: float = signf(_target_player.global_position.x - global_position.x) * 380.0
			_target_player.take_damage(attack_damage, Vector2(kb_x, -220.0))


func _update_poison(delta: float) -> void:
	if _poison_timer <= 0.0:
		return
	_poison_timer -= delta
	_poison_tick_timer += delta
	if _poison_tick_timer >= 0.5:
		_poison_tick_timer = 0.0
		take_damage(_poison_dps_damage, Vector2.ZERO, Color(0.75, 2.6, 0.35))
	if _poison_timer <= 0.0:
		_poison_timer = 0.0
		_poison_tick_timer = 0.0
		if _stun_timer <= 0.0 and (_state == State.CHASE or _state == State.COOLDOWN):
			modulate = _get_base_tint()


func _update_slow(delta: float) -> void:
	if _slow_timer <= 0.0:
		return
	_slow_timer -= delta
	if _slow_timer <= 0.0:
		_slow_timer = 0.0
		_slow_factor = 1.0
		if _stun_timer <= 0.0 and (_state == State.CHASE or _state == State.COOLDOWN):
			modulate = _get_base_tint()


func _get_base_tint() -> Color:
	if _poison_timer > 0.0:
		return Color(0.65, 2.1, 0.35) if sin(_poison_timer * 10.0) > 0.0 else Color(1.3, 0.45, 1.8)
	if _slow_timer > 0.0:
		return Color(0.55, 1.25, 1.9)
	return Color.WHITE


func apply_continuous_force(force_vec: Vector2) -> void:
	if _is_dead:
		return
	velocity += force_vec * _force_receive_scale
	velocity.x = clampf(velocity.x, -1100.0, 1100.0)
	velocity.y = clampf(velocity.y, -950.0, 950.0)
	_force_lock_timer = 0.22
	if _state == State.WINDUP:
		_state = State.CHASE
		modulate = _get_base_tint()


func set_external_drag_velocity(target_vx: float, blend: float, target_vy: float = NAN, vy_blend: float = 0.0) -> void:
	if _is_dead:
		return
	var scaled_vx: float = target_vx * _force_receive_scale
	velocity.x = lerpf(velocity.x, scaled_vx, clampf(blend * _force_receive_scale, 0.0, 1.0))
	if not is_nan(target_vy):
		var scaled_vy: float = target_vy * _force_receive_scale
		velocity.y = lerpf(velocity.y, scaled_vy, clampf(vy_blend * _force_receive_scale, 0.0, 1.0))
	velocity.x = clampf(velocity.x, -1100.0, 1100.0)
	velocity.y = clampf(velocity.y, -950.0, 950.0)
	_force_lock_timer = 0.22
	if _state == State.WINDUP:
		_state = State.CHASE
		modulate = _get_base_tint()


func apply_slow(duration: float, factor: float = 0.45) -> void:
	if _is_dead or hp <= 0.0:
		return
	_slow_timer = maxf(_slow_timer, duration)
	_slow_factor = minf(_slow_factor, clampf(factor, 0.2, 1.0))


func apply_paralysis(duration: float) -> void:
	if _is_dead or hp <= 0.0:
		return
	_stun_timer = maxf(_stun_timer, duration)
	_state = State.CHASE
	_state_timer = 0.0
	velocity.x = 0.0
	_spawn_status_popup("麻痺!", Color(1.4, 2.2, 3.0), -88.0)


func apply_poison(duration: float, tick_damage: float) -> void:
	if _is_dead or hp <= 0.0:
		return
	var is_new_poison: bool = _poison_timer <= 0.0
	_poison_timer = maxf(_poison_timer, duration)
	_poison_dps_damage = maxf(_poison_dps_damage, tick_damage)
	if is_new_poison:
		_poison_tick_timer = 0.0
		_spawn_status_popup("中毒!", Color(0.7, 2.7, 0.25), -88.0)


func take_damage(amount: float, knockback: Vector2, popup_color: Color = Color(2.5, 0.5, 0.5)) -> void:
	if _is_dead:
		return
	if _is_hidden:
		_reveal_from_hide(false)
	if amount > 0.0:
		hp -= amount
		_spawn_status_popup("-" + str(int(amount)), popup_color, -68.0)
		_punch_scale()

	if knockback.length_squared() > 1.0:
		velocity += knockback * _force_receive_scale
		velocity.x = clampf(velocity.x, -1100.0, 1100.0)
		velocity.y = clampf(velocity.y, -950.0, 950.0)
		_force_lock_timer = 0.28
		if _state == State.WINDUP:
			_state = State.CHASE
			modulate = _get_base_tint()

	if hp <= 0.0:
		if is_training_dummy:
			hp = max_hp
		else:
			_is_dead = true
			_spawn_death_burst()
			enemy_died.emit(self, global_position)
			queue_free()
			return
	_update_label()


func _punch_scale() -> void:
	if not is_instance_valid(_visual_node):
		return
	_visual_node.scale = Vector2(1.18, 0.86)
	var tw: Tween = create_tween()
	tw.tween_property(_visual_node, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _spawn_death_burst() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var p: CPUParticles2D = CPUParticles2D.new()
	p.global_position = global_position
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = 18
	p.lifetime = 0.45
	p.spread = 180.0
	p.initial_velocity_min = 90.0
	p.initial_velocity_max = 260.0
	p.scale_amount_min = 4.0
	p.scale_amount_max = 8.0
	p.color = Color(0.95, 0.45, 0.25, 0.95)
	p.emitting = true
	parent.add_child(p)
	var tw: Tween = p.create_tween()
	tw.tween_interval(0.55)
	tw.tween_callback(p.queue_free)


func _update_label() -> void:
	if is_instance_valid(hp_label):
		hp_label.text = "HP: " + str(int(hp)) + " / " + str(int(max_hp))


func _spawn_status_popup(text_val: String, color_val: Color, start_y: float = -96.0) -> void:
	var lbl: Label = Label.new()
	lbl.text = text_val
	lbl.modulate = color_val
	lbl.position = Vector2(randf_range(-28.0, 28.0) - 18.0, start_y)
	lbl.z_index = 15
	add_child(lbl)

	var tween: Tween = create_tween()
	tween.tween_property(lbl, "position:y", start_y - 54.0, 0.62)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, 0.62)
	tween.tween_callback(lbl.queue_free)
