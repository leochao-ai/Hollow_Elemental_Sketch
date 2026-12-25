class_name StageProp
extends Area2D

## 地圖互動環境物件：暗夜草叢（可供伏擊怪躲藏並隨風搖曳）與荊棘陷阱（對玩家造成傷害與擊飛）

enum PropType { BUSH, TRAP }

@export var prop_type: PropType = PropType.BUSH
@export var trap_damage: float = 12.0

var _sway_phase: float = 0.0
var _sway_boost: float = 0.0
var _trap_cooldown: float = 0.0
var _visual_root: Node2D = null


func setup(p_type: PropType) -> void:
	prop_type = p_type
	_sway_phase = randf_range(0.0, TAU)
	add_to_group("hide_spot")
	if prop_type == PropType.BUSH:
		add_to_group("map_bush")
	else:
		add_to_group("map_trap")

	collision_layer = 0
	collision_mask = 2 | 4  # 玩家(2) + 敵人(4)
	body_entered.connect(_on_body_entered)

	var cs: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	if prop_type == PropType.BUSH:
		rect.size = Vector2(96.0, 68.0)
		cs.position = Vector2(0.0, -34.0)
	else:
		rect.size = Vector2(88.0, 32.0)
		cs.position = Vector2(0.0, -16.0)
	cs.shape = rect
	add_child(cs)

	_build_visual()


func _build_visual() -> void:
	_visual_root = Node2D.new()
	_visual_root.name = "PropVisual"
	add_child(_visual_root)

	if prop_type == PropType.BUSH:
		z_index = 2
		# 多層暗色蕨葉剪影（略帶青綠高光，融入《空洞騎士》暗黑洞穴風）
		var blades: Array[PackedVector2Array] = [
			PackedVector2Array([Vector2(-48, 0), Vector2(-38, -58), Vector2(-12, -16), Vector2(-4, 0)]),
			PackedVector2Array([Vector2(-30, 0), Vector2(-18, -76), Vector2(6, -18), Vector2(10, 0)]),
			PackedVector2Array([Vector2(-10, 0), Vector2(8, -82), Vector2(28, -22), Vector2(22, 0)]),
			PackedVector2Array([Vector2(10, 0), Vector2(34, -64), Vector2(50, -12), Vector2(46, 0)]),
		]
		var colors: Array[Color] = [
			Color(0.04, 0.14, 0.13, 0.94),
			Color(0.06, 0.22, 0.18, 0.96),
			Color(0.05, 0.18, 0.15, 0.95),
			Color(0.04, 0.13, 0.12, 0.94),
		]
		for i: int in range(blades.size()):
			var poly: Polygon2D = Polygon2D.new()
			poly.polygon = blades[i]
			poly.color = colors[i]
			_visual_root.add_child(poly)

			var rim: Line2D = Line2D.new()
			rim.width = 2.0
			rim.default_color = Color(0.28, 0.85, 0.68, 0.55)
			rim.points = PackedVector2Array([blades[i][0], blades[i][1], blades[i][2]])
			_visual_root.add_child(rim)
	else:
		z_index = 1
		# 荊棘骨刺陷阱（暗鐵底座＋微紅尖刺警示）
		var base: Polygon2D = Polygon2D.new()
		base.polygon = PackedVector2Array([
			Vector2(-46, 0), Vector2(-42, -10), Vector2(42, -10), Vector2(46, 0)
		])
		base.color = Color(0.14, 0.08, 0.10, 1.0)
		_visual_root.add_child(base)

		for sx: float in [-32.0, -11.0, 11.0, 32.0]:
			var spike: Polygon2D = Polygon2D.new()
			spike.polygon = PackedVector2Array([
				Vector2(sx - 9, -8), Vector2(sx, -38), Vector2(sx + 9, -8)
			])
			spike.color = Color(0.28, 0.09, 0.14, 1.0)
			_visual_root.add_child(spike)

			var glint: Line2D = Line2D.new()
			glint.width = 2.0
			glint.default_color = Color(1.8, 0.35, 0.45, 0.82)
			glint.points = PackedVector2Array([
				Vector2(sx - 4, -22), Vector2(sx, -38), Vector2(sx + 4, -22)
			])
			_visual_root.add_child(glint)


func rustle() -> void:
	_sway_boost = 1.0
	var p: CPUParticles2D = CPUParticles2D.new()
	p.position = Vector2(0.0, -28.0)
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 10
	p.lifetime = 0.38
	p.spread = 160.0
	p.direction = Vector2.UP
	p.initial_velocity_min = 45.0
	p.initial_velocity_max = 135.0
	p.scale_amount_min = 2.5
	p.scale_amount_max = 5.0
	p.color = Color(0.3, 1.2, 0.85, 0.85) if prop_type == PropType.BUSH else Color(1.9, 0.4, 0.45, 0.9)
	p.emitting = true
	add_child(p)
	var tw: Tween = p.create_tween()
	tw.tween_interval(0.45)
	tw.tween_callback(p.queue_free)


func _on_body_entered(body: Node2D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if prop_type == PropType.BUSH:
		_sway_boost = maxf(_sway_boost, 0.65)
	elif prop_type == PropType.TRAP and _trap_cooldown <= 0.0:
		# 只傷害玩家（layer 2），敵方伏擊怪可以躲在陷阱裡
		if body.collision_layer & 2 != 0 and body.has_method("take_damage"):
			_trap_cooldown = 1.15
			rustle()
			var push_dir: float = signf(body.global_position.x - global_position.x)
			if push_dir == 0.0:
				push_dir = 1.0
			body.take_damage(trap_damage, Vector2(push_dir * 260.0, -340.0))


func _process(delta: float) -> void:
	_sway_phase += delta * 2.2
	if _trap_cooldown > 0.0:
		_trap_cooldown -= delta
	if _sway_boost > 0.0:
		_sway_boost = maxf(_sway_boost - delta * 2.8, 0.0)
	if is_instance_valid(_visual_root) and prop_type == PropType.BUSH:
		var idle: float = sin(_sway_phase) * 0.035
		var burst: float = sin(_sway_phase * 9.0) * 0.14 * _sway_boost
		_visual_root.rotation = idle + burst
