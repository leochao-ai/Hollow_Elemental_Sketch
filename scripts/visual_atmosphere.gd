class_name VisualAtmosphere
extends Node2D

## 暗黑手繪奇幻洞穴氛圍管理器（參考《空洞騎士》高對比剪影與微光層次）

var _spores: Array[Dictionary] = []
var _bullet_overlay: ColorRect = null
var _bullet_border: ReferenceRect = null
var _shake_amount: float = 0.0
var _shake_timer: float = 0.0
var _camera: Camera2D = null
var _player: Node2D = null
var _time: float = 0.0
var _move_btn_ring: Line2D = null
var _is_bullet_time: bool = false


func _ready() -> void:
	z_index = -10
	_ensure_camera()
	_build_cavern_backdrop()
	_build_spores()
	_build_platform_rims()
	_build_bullet_time_overlay()


func _ensure_camera() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	_player = parent.find_child("Player", true, false) as Node2D
	_camera = parent.find_child("MainCamera", true, false) as Camera2D
	if _camera == null:
		_camera = Camera2D.new()
		_camera.name = "MainCamera"
		_camera.position = _player.global_position if is_instance_valid(_player) else Vector2(960.0, 540.0)
		_camera.enabled = true
		_camera.position_smoothing_enabled = true
		_camera.position_smoothing_speed = 7.5
		_camera.limit_left = -280
		_camera.limit_right = 2200
		_camera.limit_top = -180
		_camera.limit_bottom = 1160
		parent.add_child.call_deferred(_camera)


func _build_cavern_backdrop() -> void:
	# 深邃洞穴垂直漸層背景（取代原本純色方塊）
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(0.025, 0.032, 0.055, 1.0))
	grad.add_point(0.55, Color(0.045, 0.062, 0.095, 1.0))
	grad.set_color(grad.get_point_count() - 1, Color(0.028, 0.042, 0.072, 1.0))
	var grad_tex: GradientTexture2D = GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.fill_from = Vector2(0.5, 0.0)
	grad_tex.fill_to = Vector2(0.5, 1.0)
	grad_tex.width = 64
	grad_tex.height = 512

	var sky: TextureRect = TextureRect.new()
	sky.texture = grad_tex
	sky.position = Vector2(-420.0, -260.0)
	sky.size = Vector2(2760.0, 1600.0)
	sky.z_index = -20
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky)

	# 遠景巨型洞窟石柱與拱頂剪影
	_add_silhouette_polygon(PackedVector2Array([
		Vector2(-20, 0), Vector2(210, 0), Vector2(170, 260), Vector2(130, 620),
		Vector2(180, 1080), Vector2(-20, 1080)
	]), Color(0.018, 0.024, 0.042, 0.92), -15)

	_add_silhouette_polygon(PackedVector2Array([
		Vector2(1940, 0), Vector2(1710, 0), Vector2(1755, 290), Vector2(1785, 650),
		Vector2(1720, 1080), Vector2(1940, 1080)
	]), Color(0.018, 0.024, 0.042, 0.92), -15)

	# 中景垂掛鐘乳石群與洞穴拱頂（拉低高度，讓鏡頭跟隨主角時上方依然有豐富層次）
	var stalactites: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(180, -80), Vector2(310, -80), Vector2(265, 360), Vector2(225, 290)]),
		PackedVector2Array([Vector2(430, -80), Vector2(560, -80), Vector2(515, 420), Vector2(470, 310)]),
		PackedVector2Array([Vector2(790, -80), Vector2(980, -80), Vector2(930, 460), Vector2(880, 340), Vector2(835, 390)]),
		PackedVector2Array([Vector2(1180, -80), Vector2(1330, -80), Vector2(1285, 380), Vector2(1235, 300)]),
		PackedVector2Array([Vector2(1490, -80), Vector2(1680, -80), Vector2(1620, 440), Vector2(1545, 330)]),
	]
	for st: PackedVector2Array in stalactites:
		_add_silhouette_polygon(st, Color(0.022, 0.032, 0.056, 0.88), -14)

	# 遠景遺跡拱橋剪影
	_add_silhouette_polygon(PackedVector2Array([
		Vector2(300, 1000), Vector2(340, 520), Vector2(440, 440),
		Vector2(780, 440), Vector2(880, 520), Vector2(920, 1000),
		Vector2(830, 1000), Vector2(800, 560), Vector2(740, 515),
		Vector2(480, 515), Vector2(420, 560), Vector2(390, 1000)
	]), Color(0.026, 0.036, 0.062, 0.72), -15)

	# 洞穴微光吊燈（增加縱深與視角參考點）
	for lx: float in [490.0, 960.0, 1460.0]:
		var cord: Line2D = Line2D.new()
		cord.width = 2.0
		cord.default_color = Color(0.25, 0.35, 0.48, 0.55)
		cord.points = PackedVector2Array([Vector2(lx, -60), Vector2(lx, 510)])
		cord.z_index = -12
		add_child(cord)
		var lamp: Polygon2D = Polygon2D.new()
		lamp.polygon = PackedVector2Array([
			Vector2(lx, 496), Vector2(lx + 10, 512), Vector2(lx, 528), Vector2(lx - 10, 512)
		])
		lamp.color = Color(0.65, 1.55, 2.0, 0.65)
		lamp.z_index = -11
		add_child(lamp)

	# 遠景微弱月光/結晶光柱
	_add_silhouette_polygon(PackedVector2Array([
		Vector2(760, 0), Vector2(1140, 0), Vector2(1290, 1080), Vector2(610, 1080)
	]), Color(0.28, 0.48, 0.72, 0.045), -16)

	# 地面後方手繪山岩剪影層
	_add_silhouette_polygon(PackedVector2Array([
		Vector2(-20, 1000), Vector2(120, 910), Vector2(310, 945), Vector2(520, 865),
		Vector2(740, 930), Vector2(960, 880), Vector2(1180, 925), Vector2(1420, 860),
		Vector2(1650, 915), Vector2(1940, 885), Vector2(1940, 1080), Vector2(-20, 1080)
	]), Color(0.032, 0.042, 0.068, 0.90), -12)

	# 遠處微光符文點綴
	var crystal_positions: Array[Vector2] = [
		Vector2(290, 940), Vector2(680, 925), Vector2(1120, 920), Vector2(1580, 915)
	]
	for cp: Vector2 in crystal_positions:
		var glow: Polygon2D = Polygon2D.new()
		glow.polygon = PackedVector2Array([
			cp + Vector2(0, -18), cp + Vector2(7, 0), cp + Vector2(0, 10), cp + Vector2(-7, 0)
		])
		glow.color = Color(0.35, 1.05, 1.45, 0.55)
		glow.z_index = -11
		add_child(glow)


func _add_silhouette_polygon(pts: PackedVector2Array, color: Color, z_idx: int) -> void:
	var poly: Polygon2D = Polygon2D.new()
	poly.polygon = pts
	poly.color = color
	poly.z_index = z_idx
	add_child(poly)


func _build_spores() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261220
	for _i: int in range(34):
		var node: Polygon2D = Polygon2D.new()
		var r: float = rng.randf_range(2.0, 4.5)
		node.polygon = PackedVector2Array([
			Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)
		])
		var tint: float = rng.randf_range(0.7, 1.3)
		node.color = Color(0.45 * tint, 1.05 * tint, 1.35 * tint, rng.randf_range(0.22, 0.62))
		node.position = Vector2(rng.randf_range(40.0, 1880.0), rng.randf_range(40.0, 980.0))
		node.z_index = -8
		add_child(node)
		_spores.append({
			"node": node,
			"base_x": node.position.x,
			"speed_y": rng.randf_range(8.0, 22.0),
			"phase": rng.randf_range(0.0, TAU),
			"drift": rng.randf_range(12.0, 32.0)
		})


func _build_platform_rims() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var level_geo: Node = parent.get_node_or_null("LevelGeometry")
	if level_geo == null:
		return

	# 幫地板與平台加上暗石質感邊緣與高光輪廓
	for child: Node in level_geo.get_children():
		var vis: ColorRect = child.get_node_or_null("Visual") as ColorRect
		if vis == null:
			continue
		vis.color = Color(0.085, 0.10, 0.14, 1.0)
		var rim: Line2D = Line2D.new()
		rim.width = 4.0
		rim.default_color = Color(0.42, 0.56, 0.72, 0.85)
		rim.points = PackedVector2Array([
			Vector2(vis.offset_left, vis.offset_top + 2.0),
			Vector2(vis.offset_right, vis.offset_top + 2.0)
		])
		child.add_child(rim)

		# 底部陰影線
		var under: Line2D = Line2D.new()
		under.width = 3.0
		under.default_color = Color(0.02, 0.025, 0.04, 0.9)
		under.points = PackedVector2Array([
			Vector2(vis.offset_left, vis.offset_bottom - 1.5),
			Vector2(vis.offset_right, vis.offset_bottom - 1.5)
		])
		child.add_child(under)


func _build_bullet_time_overlay() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "AtmosphereOverlay"
	layer.layer = 8
	add_child(layer)

	_bullet_overlay = ColorRect.new()
	_bullet_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bullet_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bullet_overlay.color = Color(0.04, 0.16, 0.28, 0.0)
	layer.add_child(_bullet_overlay)

	_bullet_border = ReferenceRect.new()
	_bullet_border.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bullet_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bullet_border.border_color = Color(0.35, 1.65, 2.4, 0.0)
	_bullet_border.border_width = 10.0
	_bullet_border.editor_only = false
	layer.add_child(_bullet_border)


func _style_move_button() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var move_btn: Node = parent.get_node_or_null("HUD/MoveButton")
	if move_btn == null:
		return
	var old_bg: Node = move_btn.get_node_or_null("CircleBg")
	if old_bg != null:
		old_bg.visible = false

	# 真正的圓形半透明發光底盤
	var disc: Polygon2D = Polygon2D.new()
	var disc_pts: PackedVector2Array = PackedVector2Array()
	var ring_pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 40
	var r: float = 102.0
	for i: int in range(segs):
		var a: float = TAU * float(i) / float(segs)
		disc_pts.append(Vector2(cos(a), sin(a)) * r)
		ring_pts.append(Vector2(cos(a), sin(a)) * r)
	ring_pts.append(ring_pts[0])
	disc.polygon = disc_pts
	disc.color = Color(0.06, 0.16, 0.26, 0.58)
	move_btn.add_child(disc)
	move_btn.move_child(disc, 0)

	_move_btn_ring = Line2D.new()
	_move_btn_ring.points = ring_pts
	_move_btn_ring.width = 4.5
	_move_btn_ring.default_color = Color(0.35, 1.35, 2.0, 0.85)
	move_btn.add_child(_move_btn_ring)
	move_btn.move_child(_move_btn_ring, 1)


func set_bullet_time_active(active: bool) -> void:
	_is_bullet_time = active


func add_screen_shake(amount: float = 6.0, duration: float = 0.18) -> void:
	_shake_amount = maxf(_shake_amount, amount)
	_shake_timer = maxf(_shake_timer, duration)


func _process(delta: float) -> void:
	var unscaled: float = delta / Engine.time_scale if Engine.time_scale > 0.0 else 0.016
	_time += unscaled

	# 孢子微光漂浮
	for s: Dictionary in _spores:
		var n: Polygon2D = s["node"] as Polygon2D
		if not is_instance_valid(n):
			continue
		n.position.y -= (s["speed_y"] as float) * delta
		n.position.x = (s["base_x"] as float) + sin(_time * 0.9 + (s["phase"] as float)) * (s["drift"] as float)
		if n.position.y < -16.0:
			n.position.y = 1096.0

	# 子彈時間冷色濾鏡與邊框脈動
	if is_instance_valid(_bullet_overlay):
		var target_a: float = 0.28 if _is_bullet_time else 0.0
		_bullet_overlay.color.a = lerpf(_bullet_overlay.color.a, target_a, clampf(unscaled * 10.0, 0.0, 1.0))
	if is_instance_valid(_bullet_border):
		var pulse: float = 0.72 + 0.28 * sin(_time * 8.0)
		var border_a: float = (0.75 * pulse) if _is_bullet_time else 0.0
		_bullet_border.border_color.a = lerpf(_bullet_border.border_color.a, border_a, clampf(unscaled * 12.0, 0.0, 1.0))

	if is_instance_valid(_move_btn_ring):
		var glow_a: float = 1.0 if _is_bullet_time else 0.72
		_move_btn_ring.default_color = Color(0.55, 1.9, 2.6, glow_a) if _is_bullet_time else Color(0.32, 1.25, 1.85, glow_a)

	# 鏡頭平滑鎖定主角位置（不受子彈時間影響，追蹤滑順）
	if is_instance_valid(_camera):
		if not is_instance_valid(_player) and get_parent() != null:
			_player = get_parent().find_child("Player", true, false) as Node2D
		if is_instance_valid(_player):
			_camera.global_position = _camera.global_position.lerp(_player.global_position, clampf(unscaled * 9.0, 0.0, 1.0))

		if _shake_timer > 0.0:
			_shake_timer -= unscaled
			var strength: float = _shake_amount * clampf(_shake_timer / 0.18, 0.0, 1.0)
			_camera.offset = Vector2(randf_range(-strength, strength), randf_range(-strength, strength))
			if _shake_timer <= 0.0:
				_shake_timer = 0.0
				_shake_amount = 0.0
				_camera.offset = Vector2.ZERO
