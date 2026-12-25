class_name ElementEntity
extends Node2D

signal expired(entity: ElementEntity)

const WALL_LAYER: int = 8   # 元素實體牆（冰、土）
const ENEMY_MASK: int = 4   # 只偵測敵人層，避免誤傷玩家

var data: ElementData
var points: PackedVector2Array = PackedVector2Array()
var _center: Vector2 = Vector2.ZERO
var _midpoint: Vector2 = Vector2.ZERO
var _age: float = 0.0
var _tick_timer: float = 0.0
var _triggered_keys: Dictionary = {}
var _endpoint_hit_keys: Dictionary = {}

var _area: Area2D = null
var _static_body: StaticBody2D = null
var _dark_field: Area2D = null
var _earth_end_areas: Array[Area2D] = []
var _visual_root: Node2D = null
var _line: Line2D = null
var _glow_line: Line2D = null
var _core_line: Line2D = null


func setup(p_data: ElementData, p_points: PackedVector2Array, p_duration_override: float = -1.0) -> void:
	if p_data == null or p_points.size() < 2:
		queue_free()
		return

	data = p_data.duplicate() as ElementData
	if p_duration_override > 0.0:
		data.duration = p_duration_override

	# 光元素：強制僅保留筆直光束（起點 -> 終點）
	if data.type == ElementData.ElementType.LIGHT:
		points = PackedVector2Array([p_points[0], p_points[p_points.size() - 1]])
	else:
		points = p_points.duplicate()

	if points.size() < 2 or points[0].distance_to(points[points.size() - 1]) < 2.0 and points.size() == 2:
		queue_free()
		return

	# 計算幾何中心與線條中點
	var sum: Vector2 = Vector2.ZERO
	for pt: Vector2 in points:
		sum += pt
	_center = sum / float(points.size())
	_midpoint = _compute_path_midpoint()

	_build_visuals()
	_build_area_and_collisions()
	_build_special_colliders()
	_bind_enter_and_scan()


func _compute_path_midpoint() -> Vector2:
	var total_len: float = 0.0
	for i: int in range(points.size() - 1):
		total_len += points[i].distance_to(points[i + 1])
	var half: float = total_len * 0.5
	var acc: float = 0.0
	for i: int in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var seg_len: float = a.distance_to(b)
		if acc + seg_len >= half and seg_len > 0.001:
			var t: float = (half - acc) / seg_len
			return a.lerp(b, t)
		acc += seg_len
	return points[points.size() / 2]


func _build_visuals() -> void:
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()

	_visual_root = Node2D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var base_color: Color = data.glow_color
	var width: float = maxf(data.line_width, 8.0)

	# 外層柔和光暈
	_glow_line = Line2D.new()
	_glow_line.points = points
	_glow_line.width = width * 2.4
	_glow_line.default_color = Color(base_color.r, base_color.g, base_color.b, 0.30)
	_glow_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_glow_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_glow_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_visual_root.add_child(_glow_line)

	# 中層主筆跡
	_line = Line2D.new()
	_line.points = points
	_line.width = width
	_line.default_color = base_color
	_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_visual_root.add_child(_line)

	# 內層高亮筆芯（提升暗黑洞穴上的對比度）
	_core_line = Line2D.new()
	_core_line.points = points
	_core_line.width = maxf(width * 0.28, 2.5)
	_core_line.default_color = Color(
		minf(base_color.r + 0.65, 2.8),
		minf(base_color.g + 0.65, 2.8),
		minf(base_color.b + 0.65, 2.8),
		0.92
	)
	_core_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_core_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_core_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_visual_root.add_child(_core_line)

	# 特殊視覺標記
	match data.type:
		ElementData.ElementType.EARTH:
			var r: float = maxf(data.radius_or_range, 64.0)
			_add_ring(_visual_root, points[0], r * 0.55, Color(base_color.r, base_color.g, base_color.b, 0.7), 4.0)
			_add_ring(_visual_root, points[points.size() - 1], r * 0.55, Color(base_color.r, base_color.g, base_color.b, 0.7), 4.0)
		ElementData.ElementType.DARK:
			var vr: float = maxf(data.radius_or_range, 240.0)
			_add_ring(_visual_root, _center, vr, Color(base_color.r, base_color.g, base_color.b, 0.35), 3.0)
			_add_ring(_visual_root, _center, vr * 0.45, Color(base_color.r, base_color.g, base_color.b, 0.55), 5.0)
			_add_ring(_visual_root, _center, 18.0, Color(0.06, 0.02, 0.1, 0.95), 14.0)
		ElementData.ElementType.POISON:
			var pr: float = maxf(data.radius_or_range, 160.0)
			_spawn_expanding_ring(_midpoint, pr, Color(base_color.r, base_color.g, base_color.b, 0.85), 0.42)

	_build_element_particles(base_color)


func _build_element_particles(base_color: Color) -> void:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.position = _midpoint if data.type == ElementData.ElementType.POISON else _center
	p.amount = 14
	p.lifetime = 0.55
	p.spread = 180.0
	p.scale_amount_min = 2.5
	p.scale_amount_max = 5.5
	p.color = Color(minf(base_color.r + 0.2, 2.6), minf(base_color.g + 0.2, 2.6), minf(base_color.b + 0.2, 2.6), 0.85)
	p.emitting = true

	match data.type:
		ElementData.ElementType.FIRE:
			p.direction = Vector2.UP
			p.spread = 45.0
			p.gravity = Vector2(0.0, -140.0)
			p.initial_velocity_min = 35.0
			p.initial_velocity_max = 95.0
			p.amount = 20
		ElementData.ElementType.ICE:
			p.direction = Vector2.DOWN
			p.spread = 90.0
			p.gravity = Vector2(0.0, 45.0)
			p.initial_velocity_min = 12.0
			p.initial_velocity_max = 38.0
		ElementData.ElementType.WIND:
			p.direction = _nearest_tangent(_center)
			p.spread = 18.0
			p.gravity = Vector2.ZERO
			p.initial_velocity_min = 160.0
			p.initial_velocity_max = 280.0
			p.lifetime = 0.38
		ElementData.ElementType.DARK:
			p.gravity = Vector2.ZERO
			p.radial_accel_min = -180.0
			p.radial_accel_max = -90.0
			p.initial_velocity_min = 30.0
			p.initial_velocity_max = 80.0
			p.amount = 22
		ElementData.ElementType.THUNDER:
			p.gravity = Vector2.ZERO
			p.initial_velocity_min = 110.0
			p.initial_velocity_max = 240.0
			p.lifetime = 0.28
			p.amount = 18
		ElementData.ElementType.LIGHT:
			p.one_shot = true
			p.explosiveness = 0.9
			p.gravity = Vector2.ZERO
			p.initial_velocity_min = 80.0
			p.initial_velocity_max = 210.0
			p.amount = 24
		ElementData.ElementType.POISON:
			p.gravity = Vector2(0.0, -35.0)
			p.initial_velocity_min = 25.0
			p.initial_velocity_max = 75.0
			p.amount = 18
		_:
			p.gravity = Vector2(0.0, 60.0)
			p.initial_velocity_min = 20.0
			p.initial_velocity_max = 65.0

	_visual_root.add_child(p)


func _add_ring(parent: Node2D, center: Vector2, radius: float, color: Color, line_w: float) -> Line2D:
	var ring: Line2D = Line2D.new()
	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 28
	for i: int in range(segs + 1):
		var angle: float = TAU * float(i) / float(segs)
		pts.append(center + Vector2(cos(angle), sin(angle)) * radius)
	ring.points = pts
	ring.width = line_w
	ring.default_color = color
	parent.add_child(ring)
	return ring


func _spawn_expanding_ring(center: Vector2, target_radius: float, color: Color, dur: float) -> void:
	var ring: Line2D = _add_ring(self, center, target_radius, color, 6.0)
	ring.scale = Vector2.ONE * 0.15
	ring.position = center * (1.0 - 0.15)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector2.ONE, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "position", Vector2.ZERO, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "modulate:a", 0.0, dur)
	tw.chain().tween_callback(ring.queue_free)


func _build_area_and_collisions() -> void:
	if _area != null and is_instance_valid(_area):
		_area.queue_free()

	_area = Area2D.new()
	_area.name = "HitArea"
	_area.collision_layer = 0
	_area.collision_mask = ENEMY_MASK
	add_child(_area)

	var is_solid: bool = (data.type == ElementData.ElementType.ICE or data.type == ElementData.ElementType.EARTH)
	if is_solid:
		_static_body = StaticBody2D.new()
		_static_body.name = "SolidWall"
		_static_body.collision_layer = WALL_LAYER
		_static_body.collision_mask = 0
		add_child(_static_body)

	var half_thick: float = maxf(data.line_width * 0.72, 12.0)

	for i: int in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var diff: Vector2 = b - a
		var seg_len: float = diff.length()
		if seg_len <= 0.5:
			continue

		var mid: Vector2 = (a + b) * 0.5
		var angle: float = diff.angle()

		# 偵測區域使用矩形膠囊厚度，確保敵人不會穿過細線漏判
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = Vector2(seg_len + half_thick * 0.5, half_thick * 2.0)
		var shape_node: CollisionShape2D = CollisionShape2D.new()
		shape_node.position = mid
		shape_node.rotation = angle
		shape_node.shape = rect
		_area.add_child(shape_node)

		# 冰與土：同步建立真正的實體碰撞牆
		if is_solid and _static_body != null:
			var wall_rect: RectangleShape2D = RectangleShape2D.new()
			wall_rect.size = Vector2(seg_len + 4.0, maxf(data.line_width, 14.0))
			var wall_shape: CollisionShape2D = CollisionShape2D.new()
			wall_shape.position = mid
			wall_shape.rotation = angle
			wall_shape.shape = wall_rect
			_static_body.add_child(wall_shape)


func _build_special_colliders() -> void:
	match data.type:
		ElementData.ElementType.EARTH:
			# 土元素：起點與終點端點額外重擊判定圈
			var end_r: float = maxf(data.radius_or_range, 64.0)
			for idx: int in [0, points.size() - 1]:
				var ep_area: Area2D = Area2D.new()
				ep_area.collision_layer = 0
				ep_area.collision_mask = ENEMY_MASK
				ep_area.position = points[idx]
				var cs: CollisionShape2D = CollisionShape2D.new()
				var circle: CircleShape2D = CircleShape2D.new()
				circle.radius = end_r
				cs.shape = circle
				ep_area.add_child(cs)
				add_child(ep_area)
				ep_area.body_entered.connect(_on_earth_endpoint_hit.bind(idx))
				_earth_end_areas.append(ep_area)
		ElementData.ElementType.DARK:
			# 暗元素：大範圍黑洞引力場
			_dark_field = Area2D.new()
			_dark_field.name = "DarkVortex"
			_dark_field.collision_layer = 0
			_dark_field.collision_mask = ENEMY_MASK
			_dark_field.position = _center
			var cs: CollisionShape2D = CollisionShape2D.new()
			var circle: CircleShape2D = CircleShape2D.new()
			circle.radius = maxf(data.radius_or_range, 240.0)
			cs.shape = circle
			_dark_field.add_child(cs)
			add_child(_dark_field)


func _bind_enter_and_scan() -> void:
	if _area == null:
		return
	if not _area.body_entered.is_connected(_on_body_entered):
		_area.body_entered.connect(_on_body_entered)

	await get_tree().physics_frame
	if not is_inside_tree() or data == null or _area == null or not is_instance_valid(_area):
		return

	for body: Node2D in _area.get_overlapping_bodies():
		_on_body_entered(body)

	# 毒元素：放開筆跡時立即於中點引爆範圍毒傷
	if data.type == ElementData.ElementType.POISON:
		_trigger_poison_midpoint_blast()

	# 土元素：掃描剛生成時已位於起/終點的敵人
	if data.type == ElementData.ElementType.EARTH:
		for i: int in range(_earth_end_areas.size()):
			var ea: Area2D = _earth_end_areas[i]
			if is_instance_valid(ea):
				for b: Node2D in ea.get_overlapping_bodies():
					_on_earth_endpoint_hit(b, 0 if i == 0 else points.size() - 1)


func _on_earth_endpoint_hit(body: Node2D, point_idx: int) -> void:
	if not _is_enemy(body):
		return
	var key: String = "earth_ep_" + str(point_idx) + "_" + str(body.get_instance_id())
	if _endpoint_hit_keys.has(key):
		return
	_endpoint_hit_keys[key] = true
	var ep_pos: Vector2 = points[clampi(point_idx, 0, points.size() - 1)]
	var dir: Vector2 = (body.global_position - ep_pos).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.UP
	var heavy_push: Vector2 = dir * maxf(data.force_magnitude, 420.0) + Vector2(0.0, -240.0)
	_damage(body, data.base_damage * 1.65, heavy_push, Color(2.5, 1.75, 0.45))


func _trigger_poison_midpoint_blast() -> void:
	var blast_r: float = maxf(data.radius_or_range, 160.0)
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemy")
	for node: Node in enemies:
		if not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if not is_instance_valid(enemy):
			continue
		if enemy.global_position.distance_to(_midpoint) <= blast_r:
			_damage(enemy, data.base_damage * 1.15, Vector2.ZERO, data.glow_color)
			if enemy.has_method("apply_poison"):
				enemy.apply_poison(4.0, data.base_damage * 0.42)


func _on_body_entered(body: Node2D) -> void:
	if data == null or not _is_enemy(body):
		return

	match data.type:
		ElementData.ElementType.ICE:
			_on_enter_ice(body)
		ElementData.ElementType.WATER:
			_on_enter_water(body)
		ElementData.ElementType.EARTH:
			_on_enter_earth(body)
		ElementData.ElementType.FIRE:
			_on_enter_fire(body)
		ElementData.ElementType.THUNDER:
			_on_enter_thunder(body)
		ElementData.ElementType.WIND:
			_on_enter_wind(body)
		ElementData.ElementType.POISON:
			_on_enter_poison(body)
		ElementData.ElementType.DARK:
			_on_enter_dark(body)
		ElementData.ElementType.LIGHT:
			_on_enter_light(body)


func _on_enter_ice(body: Node2D) -> void:
	if _mark_once("ice_" + str(body.get_instance_id())):
		_damage(body, data.base_damage * 0.85, Vector2.ZERO, data.glow_color)
		if body.has_method("apply_slow"):
			body.apply_slow(1.6, 0.42)


func _on_enter_water(body: Node2D) -> void:
	if _mark_once("water_" + str(body.get_instance_id())):
		var t: Vector2 = _nearest_tangent(body.global_position)
		var impulse: Vector2 = t * maxf(data.force_magnitude * 0.55, 220.0)
		_damage(body, data.base_damage * 0.65, impulse, data.glow_color)


func _on_enter_earth(body: Node2D) -> void:
	if _mark_once("earth_" + str(body.get_instance_id())):
		var d: Vector2 = (body.global_position - _center).normalized()
		var push: Vector2 = (Vector2.UP if d == Vector2.ZERO else d) * data.force_magnitude * 0.65
		_damage(body, data.base_damage * 0.8, push, data.glow_color)


func _on_enter_fire(body: Node2D) -> void:
	if _mark_once("fire_" + str(body.get_instance_id())):
		_damage(body, data.base_damage, Vector2.ZERO, data.glow_color)


func _on_enter_thunder(body: Node2D) -> void:
	if _mark_once("thunder_" + str(body.get_instance_id())):
		_damage(body, data.base_damage * 1.1, Vector2.ZERO, data.glow_color)
		if body.has_method("apply_paralysis"):
			body.apply_paralysis(0.95)
		_trigger_chain_lightning(body, 3, maxf(data.radius_or_range, 240.0))


func _trigger_chain_lightning(origin_enemy: Node2D, max_jumps: int, chain_range: float) -> void:
	var visited: Dictionary = { origin_enemy.get_instance_id(): true }
	var current_pos: Vector2 = origin_enemy.global_position
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemy")

	for _jump: int in range(max_jumps):
		var best: Node2D = null
		var best_dist: float = chain_range
		for node: Node in enemies:
			if not (node is Node2D):
				continue
			var cand: Node2D = node as Node2D
			if not _is_enemy(cand):
				continue
			if visited.has(cand.get_instance_id()):
				continue
			var d: float = current_pos.distance_to(cand.global_position)
			if d < best_dist:
				best_dist = d
				best = cand
		if best == null:
			break
		visited[best.get_instance_id()] = true
		_draw_chain_arc(current_pos, best.global_position)
		_damage(best, data.base_damage * 0.78, Vector2.ZERO, Color(1.6, 2.3, 3.0))
		if best.has_method("apply_paralysis"):
			best.apply_paralysis(0.65)
		current_pos = best.global_position


func _draw_chain_arc(from_pos: Vector2, to_pos: Vector2) -> void:
	var arc: Line2D = Line2D.new()
	arc.width = 5.0
	arc.default_color = Color(1.8, 2.3, 3.0, 1.0)
	arc.begin_cap_mode = Line2D.LINE_CAP_ROUND
	arc.end_cap_mode = Line2D.LINE_CAP_ROUND
	var pts: PackedVector2Array = PackedVector2Array([from_pos])
	var segs: int = 5
	var dir: Vector2 = (to_pos - from_pos).normalized()
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	for i: int in range(1, segs):
		var t: float = float(i) / float(segs)
		var jitter: float = randf_range(-24.0, 24.0)
		pts.append(from_pos.lerp(to_pos, t) + perp * jitter)
	pts.append(to_pos)
	arc.points = pts
	add_child(arc)
	var tw: Tween = create_tween()
	tw.tween_property(arc, "modulate:a", 0.0, 0.24)
	tw.tween_callback(arc.queue_free)


func _on_enter_wind(body: Node2D) -> void:
	if _mark_once("wind_" + str(body.get_instance_id())):
		var t: Vector2 = _nearest_tangent(body.global_position)
		var impulse: Vector2 = t * maxf(data.force_magnitude, 1200.0) * 0.65 + Vector2(0.0, -180.0)
		_damage(body, data.base_damage * 0.75, impulse, data.glow_color)


func _on_enter_poison(body: Node2D) -> void:
	if _mark_once("poison_" + str(body.get_instance_id())):
		_damage(body, data.base_damage * 0.5, Vector2.ZERO, data.glow_color)
		if body.has_method("apply_poison"):
			body.apply_poison(3.5, data.base_damage * 0.35)


func _on_enter_dark(body: Node2D) -> void:
	if _mark_once("dark_" + str(body.get_instance_id())):
		var to_c: Vector2 = _center - body.global_position
		var pull_impulse: Vector2 = to_c.normalized() * minf(maxf(data.force_magnitude * 0.22, 180.0), 380.0)
		_damage(body, data.base_damage * 0.55, pull_impulse, data.glow_color)


func _on_enter_light(body: Node2D) -> void:
	if _mark_once("light_" + str(body.get_instance_id())):
		var d: Vector2 = (points[points.size() - 1] - points[0]).normalized()
		if d == Vector2.ZERO:
			d = Vector2.RIGHT
		_damage(body, data.base_damage * 1.25, d * maxf(data.force_magnitude, 340.0), data.glow_color)


func _physics_process(delta: float) -> void:
	if data == null or _area == null or not is_instance_valid(_area):
		return

	_age += delta
	_tick_timer += delta

	var duration: float = maxf(data.duration, 0.05)
	var ratio: float = clampf(1.0 - (_age / duration), 0.0, 1.0)
	if _visual_root != null and is_instance_valid(_visual_root):
		var pulse: float = 1.0
		if data.type == ElementData.ElementType.FIRE:
			pulse = 0.86 + 0.14 * sin(_age * 24.0)
		_visual_root.modulate.a = clampf(ratio * 1.25 * pulse, 0.0, 1.0)

	if _age >= duration:
		expired.emit(self)
		queue_free()
		return

	var bodies: Array[Node2D] = _area.get_overlapping_bodies()
	match data.type:
		ElementData.ElementType.ICE:
			_process_ice(bodies, delta)
		ElementData.ElementType.WATER:
			_process_water(bodies, delta)
		ElementData.ElementType.FIRE:
			_process_fire(bodies)
		ElementData.ElementType.WIND:
			_process_wind(bodies, delta)
		ElementData.ElementType.DARK:
			_process_dark(delta)
		ElementData.ElementType.POISON:
			_process_poison(bodies)


func _process_ice(bodies: Array[Node2D], delta: float) -> void:
	var hit: bool = _consume_tick(0.6)
	for b: Node2D in bodies:
		if _is_enemy(b):
			if b.has_method("apply_slow"):
				b.apply_slow(0.6, 0.42)
			if b is CharacterBody2D:
				var cb: CharacterBody2D = b as CharacterBody2D
				cb.velocity.x = lerpf(cb.velocity.x, 0.0, clampf(12.0 * delta, 0.0, 1.0))
			if hit:
				_damage(b, data.base_damage * 0.45, Vector2.ZERO, data.glow_color)


func _process_water(bodies: Array[Node2D], delta: float) -> void:
	var hit: bool = _consume_tick(0.42)
	var spd: float = clampf(data.force_magnitude * 0.72, 280.0, 520.0)
	for b: Node2D in bodies:
		if _is_enemy(b):
			var t: Vector2 = _nearest_tangent(b.global_position)
			if b.has_method("set_external_drag_velocity"):
				var target_vy: float = t.y * spd * 0.5 if absf(t.y) > 0.25 else NAN
				b.set_external_drag_velocity(t.x * spd, 18.0 * delta, target_vy, 10.0 * delta)
			elif b is CharacterBody2D:
				var cb: CharacterBody2D = b as CharacterBody2D
				cb.velocity.x = lerpf(cb.velocity.x, t.x * spd, clampf(18.0 * delta, 0.0, 1.0))
			if hit:
				_damage(b, data.base_damage * 0.7, Vector2.ZERO, data.glow_color)


func _process_fire(bodies: Array[Node2D]) -> void:
	var hit: bool = _consume_tick(0.25)
	if not hit:
		return
	for b: Node2D in bodies:
		if _is_enemy(b):
			_damage(b, data.base_damage * 0.72, Vector2.ZERO, data.glow_color)


func _process_wind(bodies: Array[Node2D], delta: float) -> void:
	var hit: bool = _consume_tick(0.42)
	var f: float = maxf(data.force_magnitude, 1350.0)
	for b: Node2D in bodies:
		if _is_enemy(b):
			var t: Vector2 = _nearest_tangent(b.global_position)
			if b.has_method("apply_continuous_force"):
				b.apply_continuous_force(t * f * 2.6 * delta)
			elif b is CharacterBody2D:
				var cb: CharacterBody2D = b as CharacterBody2D
				cb.velocity += t * f * 2.6 * delta
				cb.velocity.x = clampf(cb.velocity.x, -950.0, 950.0)
				cb.velocity.y = clampf(cb.velocity.y, -700.0, 700.0)
			if hit:
				_damage(b, data.base_damage * 0.5, Vector2.ZERO, data.glow_color)


func _process_dark(delta: float) -> void:
	var target_area: Area2D = _dark_field if is_instance_valid(_dark_field) else _area
	var bodies: Array[Node2D] = target_area.get_overlapping_bodies()
	var hit: bool = _consume_tick(0.38)
	var pull_strength: float = maxf(data.force_magnitude, 1200.0)
	for b: Node2D in bodies:
		if _is_enemy(b):
			var to_c: Vector2 = _center - b.global_position
			var dist: float = to_c.length()
			if dist > 20.0:
				var dir: Vector2 = to_c / dist
				var desired_vx: float = clampf(dir.x * pull_strength * 0.5, -560.0, 560.0)
				var desired_vy: float = clampf(dir.y * pull_strength * 0.38, -460.0, 460.0) if dir.y < -0.15 else NAN
				if b.has_method("set_external_drag_velocity"):
					b.set_external_drag_velocity(desired_vx, 14.0 * delta, desired_vy, 11.0 * delta)
				elif b is CharacterBody2D:
					var cb: CharacterBody2D = b as CharacterBody2D
					cb.velocity.x = lerpf(cb.velocity.x, desired_vx, clampf(14.0 * delta, 0.0, 1.0))
					if not is_nan(desired_vy):
						cb.velocity.y = lerpf(cb.velocity.y, desired_vy, clampf(11.0 * delta, 0.0, 1.0))
			else:
				if b.has_method("set_external_drag_velocity"):
					b.set_external_drag_velocity(0.0, 20.0 * delta)
				elif b is CharacterBody2D:
					var cb: CharacterBody2D = b as CharacterBody2D
					cb.velocity.x = lerpf(cb.velocity.x, 0.0, clampf(20.0 * delta, 0.0, 1.0))
			if hit:
				_damage(b, data.base_damage * 0.8, Vector2.ZERO, data.glow_color)


func _process_poison(bodies: Array[Node2D]) -> void:
	var hit: bool = _consume_tick(0.5)
	if not hit:
		return
	for b: Node2D in bodies:
		if _is_enemy(b):
			_damage(b, data.base_damage * 0.4, Vector2.ZERO, data.glow_color)
			if b.has_method("apply_poison"):
				b.apply_poison(2.5, data.base_damage * 0.35)


func _consume_tick(interval: float) -> bool:
	if _tick_timer >= interval:
		_tick_timer = fmod(_tick_timer, interval)
		return true
	return false


func _mark_once(key: String) -> bool:
	if _triggered_keys.has(key):
		return false
	_triggered_keys[key] = true
	return true


func _is_enemy(body: Node2D) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	if body.has_method("is_enemy"):
		return body.is_enemy()
	if body.is_in_group("enemy") or body.is_in_group("enemies"):
		return true
	return false


func _damage(body: Node2D, amount: float, knockback: Vector2, popup_color: Color = Color(2.5, 0.5, 0.5)) -> void:
	if body == null or not is_instance_valid(body):
		return
	if body.has_method("take_damage"):
		body.take_damage(amount, knockback, popup_color)
	elif body is CharacterBody2D and knockback != Vector2.ZERO:
		(body as CharacterBody2D).velocity += knockback


func _nearest_tangent(world_pos: Vector2) -> Vector2:
	var best_tangent: Vector2 = Vector2.RIGHT
	var best_dist_sq: float = INF
	for i: int in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var ab: Vector2 = b - a
		var len_sq: float = ab.length_squared()
		if len_sq <= 0.0001:
			continue
		var t: float = clampf((world_pos - a).dot(ab) / len_sq, 0.0, 1.0)
		var closest: Vector2 = a + ab * t
		var d_sq: float = world_pos.distance_squared_to(closest)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_tangent = ab.normalized()
	return best_tangent
