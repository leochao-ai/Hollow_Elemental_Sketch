class_name EnemyProjectile
extends Area2D

## 敵方晶刺射手發射的發光投射物：可被洞穴地形(layer 1)與冰／土實體牆(layer 8)阻擋

var direction: Vector2 = Vector2.LEFT
var speed: float = 460.0
var damage: float = 16.0
var lifetime: float = 4.0
var _age: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2 | 8  # 地形(1) + 玩家(2) + 元素實體牆(8)
	body_entered.connect(_on_body_entered)

	var col: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 12.0
	col.shape = circle
	add_child(col)

	# 外暈
	var glow: Polygon2D = Polygon2D.new()
	glow.polygon = PackedVector2Array([
		Vector2(18, 0), Vector2(0, -11), Vector2(-16, 0), Vector2(0, 11)
	])
	glow.color = Color(2.4, 0.45, 1.5, 0.42)
	add_child(glow)

	# 核心結晶
	var core: Polygon2D = Polygon2D.new()
	core.polygon = PackedVector2Array([
		Vector2(14, 0), Vector2(0, -6), Vector2(-10, 0), Vector2(0, 6)
	])
	core.color = Color(2.8, 1.2, 2.2, 1.0)
	add_child(core)

	rotation = direction.angle()


func setup(p_dir: Vector2, p_speed: float, p_damage: float) -> void:
	direction = p_dir.normalized() if p_dir.length_squared() > 0.001 else Vector2.LEFT
	speed = p_speed
	damage = p_damage
	rotation = direction.angle()


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	global_position += direction * speed * delta

	var rect: Rect2 = get_viewport_rect()
	if not rect.grow(160.0).has_point(global_position):
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if body.is_in_group("enemy"):
		return
	if body.has_method("take_damage") and body.collision_layer & 2 != 0:
		body.take_damage(damage, direction * 260.0 + Vector2(0.0, -140.0))
	_spawn_hit_spark()
	queue_free()


func _spawn_hit_spark() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var p: CPUParticles2D = CPUParticles2D.new()
	p.global_position = global_position
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 10
	p.lifetime = 0.25
	p.spread = 180.0
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 170.0
	p.scale_amount_min = 2.5
	p.scale_amount_max = 5.0
	p.color = Color(2.6, 0.9, 2.0, 0.95)
	p.emitting = true
	parent.add_child(p)
	var tw: Tween = p.create_tween()
	tw.tween_interval(0.32)
	tw.tween_callback(p.queue_free)
