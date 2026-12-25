class_name StageWaveManager
extends Node

signal enemy_spawned(enemy: DummyEnemy)

@export var fallback_enemy_scene: PackedScene = null

var _templates: Array[PackedScene] = []
var _spawn_points: Array[Vector2] = []
var _spawned_stage: int = -1
var _current_map_idx: int = -1
var _current_map_name: String = "遺跡斷層"
var _game_over_layer: CanvasLayer = null
var _game_over_label: Label = null
var _boss_bar_layer: CanvasLayer = null
var _boss_bar: ProgressBar = null
var _boss_label: Label = null
var _active_boss: DummyEnemy = null

# 三張特色洞穴地圖（每 3 關自動輪換）
const MAP_LAYOUTS: Array[Dictionary] = [
	{
		"name": "遺跡斷層",
		"player_spawn": Vector2(360.0, 860.0),
		"platforms": [
			{ "pos": Vector2(960.0, 1040.0), "size": Vector2(1920.0, 80.0) },
			{ "pos": Vector2(1250.0, 740.0), "size": Vector2(420.0, 36.0) },
		],
		"props": [
			{ "type": "bush", "pos": Vector2(760.0, 1000.0) },
			{ "type": "trap", "pos": Vector2(1020.0, 1000.0) },
			{ "type": "bush", "pos": Vector2(1480.0, 1000.0) },
			{ "type": "bush", "pos": Vector2(1310.0, 722.0) },
		],
		"spawns": [
			Vector2(1150.0, 900.0),
			Vector2(1320.0, 620.0),
			Vector2(1580.0, 900.0),
			Vector2(1420.0, 420.0),
		]
	},
	{
		"name": "雙塔深井",
		"player_spawn": Vector2(960.0, 860.0),
		"platforms": [
			{ "pos": Vector2(960.0, 1040.0), "size": Vector2(1920.0, 80.0) },
			{ "pos": Vector2(330.0, 700.0), "size": Vector2(380.0, 36.0) },
			{ "pos": Vector2(1590.0, 700.0), "size": Vector2(380.0, 36.0) },
			{ "pos": Vector2(960.0, 520.0), "size": Vector2(340.0, 32.0) },
		],
		"props": [
			{ "type": "bush", "pos": Vector2(300.0, 682.0) },
			{ "type": "bush", "pos": Vector2(1620.0, 682.0) },
			{ "type": "trap", "pos": Vector2(640.0, 1000.0) },
			{ "type": "trap", "pos": Vector2(1280.0, 1000.0) },
			{ "type": "bush", "pos": Vector2(960.0, 504.0) },
		],
		"spawns": [
			Vector2(330.0, 580.0),
			Vector2(1590.0, 580.0),
			Vector2(960.0, 390.0),
			Vector2(1460.0, 900.0),
		]
	},
	{
		"name": "浮石迴廊",
		"player_spawn": Vector2(260.0, 860.0),
		"platforms": [
			{ "pos": Vector2(960.0, 1040.0), "size": Vector2(1920.0, 80.0) },
			{ "pos": Vector2(540.0, 780.0), "size": Vector2(320.0, 34.0) },
			{ "pos": Vector2(1020.0, 580.0), "size": Vector2(340.0, 34.0) },
			{ "pos": Vector2(1520.0, 430.0), "size": Vector2(340.0, 34.0) },
		],
		"props": [
			{ "type": "bush", "pos": Vector2(540.0, 763.0) },
			{ "type": "trap", "pos": Vector2(880.0, 1000.0) },
			{ "type": "bush", "pos": Vector2(1060.0, 563.0) },
			{ "type": "trap", "pos": Vector2(1380.0, 1000.0) },
			{ "type": "bush", "pos": Vector2(1560.0, 413.0) },
		],
		"spawns": [
			Vector2(1020.0, 460.0),
			Vector2(1520.0, 310.0),
			Vector2(1500.0, 900.0),
			Vector2(620.0, 640.0),
		]
	}
]


func init_from_scene(parent_node: Node) -> void:
	_templates.clear()
	_spawn_points.clear()
	for enemy: DummyEnemy in get_alive_enemies(parent_node):
		_spawn_points.append(enemy.global_position)
		enemy.is_training_dummy = false
		_set_children_owner(enemy, enemy)
		var packed: PackedScene = PackedScene.new()
		if packed.pack(enemy) == OK:
			_templates.append(packed)

	if _templates.is_empty() and fallback_enemy_scene != null:
		_templates.append(fallback_enemy_scene)

	if _spawn_points.is_empty():
		_spawn_points = [Vector2(1150.0, 900.0), Vector2(1320.0, 620.0)]

	_current_map_idx = 0
	_current_map_name = MAP_LAYOUTS[0]["name"] as String
	_spawn_props_for_layout(parent_node, MAP_LAYOUTS[0])
	_build_boss_bar_ui(parent_node)
	_build_game_over_ui(parent_node)


func _build_boss_bar_ui(parent_node: Node) -> void:
	_boss_bar_layer = CanvasLayer.new()
	_boss_bar_layer.layer = 12
	_boss_bar_layer.visible = false
	parent_node.add_child(_boss_bar_layer)

	_boss_label = Label.new()
	_boss_label.position = Vector2(560.0, 962.0)
	_boss_label.custom_minimum_size = Vector2(800.0, 32.0)
	_boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_label.add_theme_font_size_override("font_size", 24)
	_boss_label.modulate = Color(2.4, 0.85, 0.65, 1.0)
	_boss_bar_layer.add_child(_boss_label)

	_boss_bar = ProgressBar.new()
	_boss_bar.position = Vector2(560.0, 1000.0)
	_boss_bar.custom_minimum_size = Vector2(800.0, 26.0)
	_boss_bar.show_percentage = false
	_boss_bar.modulate = Color(1.9, 0.45, 0.45, 1.0)
	_boss_bar_layer.add_child(_boss_bar)


func _process(_delta: float) -> void:
	if is_instance_valid(_active_boss) and _active_boss.hp > 0.0 and not _active_boss.is_queued_for_deletion():
		if is_instance_valid(_boss_bar_layer):
			_boss_bar_layer.visible = true
		if is_instance_valid(_boss_bar):
			_boss_bar.max_value = _active_boss.max_hp
			_boss_bar.value = _active_boss.hp
	else:
		_active_boss = null
		if is_instance_valid(_boss_bar_layer):
			_boss_bar_layer.visible = false


func _spawn_props_for_layout(parent_node: Node, layout: Dictionary) -> void:
	var props_root: Node = parent_node.get_node_or_null("StageProps")
	if is_instance_valid(props_root):
		for c: Node in props_root.get_children():
			c.queue_free()
	else:
		var container: Node2D = Node2D.new()
		container.name = "StageProps"
		parent_node.add_child(container)
		props_root = container

	if not layout.has("props"):
		return
	var raw_props: Array = layout["props"] as Array
	for item: Variant in raw_props:
		var d: Dictionary = item as Dictionary
		var prop: StageProp = StageProp.new()
		prop.position = d["pos"] as Vector2
		props_root.add_child(prop)
		var ptype: StageProp.PropType = StageProp.PropType.BUSH if (d["type"] as String) == "bush" else StageProp.PropType.TRAP
		prop.setup(ptype)


func get_current_map_name() -> String:
	return _current_map_name


func apply_map_for_stage(parent_node: Node, stage: int, reposition_player: bool = false) -> bool:
	var target_idx: int = int(float(stage - 1) / 3.0) % MAP_LAYOUTS.size()
	var changed: bool = (target_idx != _current_map_idx)
	if not changed and _current_map_idx >= 0:
		return false

	_current_map_idx = target_idx
	var layout: Dictionary = MAP_LAYOUTS[target_idx]
	_current_map_name = layout["name"] as String

	# 更新生成點
	_spawn_points.clear()
	var raw_spawns: Array = layout["spawns"] as Array
	for sp: Variant in raw_spawns:
		_spawn_points.append(sp as Vector2)

	# 清除場上殘留的敵方投射物與舊元素牆，避免切換地形時卡怪
	for proj: Node in get_tree().get_nodes_in_group("enemy_projectile"):
		if is_instance_valid(proj):
			proj.queue_free()
	var ent_container: Node = parent_node.find_child("ElementEntities", true, false)
	if is_instance_valid(ent_container):
		for child: Node in ent_container.get_children():
			child.queue_free()

	# 重建 LevelGeometry 地形
	var level_geo: Node = parent_node.get_node_or_null("LevelGeometry")
	if is_instance_valid(level_geo):
		for old_child: Node in level_geo.get_children():
			old_child.queue_free()
		var plats: Array = layout["platforms"] as Array
		for i: int in range(plats.size()):
			var p: Dictionary = plats[i] as Dictionary
			_create_platform(level_geo, "Plat_%d" % i, p["pos"] as Vector2, p["size"] as Vector2)

	if reposition_player:
		var player: Node2D = parent_node.find_child("Player", true, false) as Node2D
		if is_instance_valid(player):
			player.global_position = layout["player_spawn"] as Vector2
			if player is CharacterBody2D:
				(player as CharacterBody2D).velocity = Vector2.ZERO
	_spawn_props_for_layout(parent_node, layout)
	return true


func _create_platform(parent_node: Node, node_name: String, pos: Vector2, sz: Vector2) -> void:
	var body: StaticBody2D = StaticBody2D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0

	var cs: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = sz
	cs.shape = rect
	body.add_child(cs)

	var vis: ColorRect = ColorRect.new()
	vis.name = "Visual"
	vis.offset_left = -sz.x * 0.5
	vis.offset_top = -sz.y * 0.5
	vis.offset_right = sz.x * 0.5
	vis.offset_bottom = sz.y * 0.5
	vis.color = Color(0.085, 0.10, 0.14, 1.0)
	body.add_child(vis)

	# 高對比冷色岩層邊緣高光
	var rim: Line2D = Line2D.new()
	rim.width = 4.0
	rim.default_color = Color(0.42, 0.56, 0.72, 0.85)
	rim.points = PackedVector2Array([
		Vector2(-sz.x * 0.5, -sz.y * 0.5 + 2.0),
		Vector2(sz.x * 0.5, -sz.y * 0.5 + 2.0)
	])
	body.add_child(rim)

	var under: Line2D = Line2D.new()
	under.width = 3.0
	under.default_color = Color(0.02, 0.025, 0.04, 0.9)
	under.points = PackedVector2Array([
		Vector2(-sz.x * 0.5, sz.y * 0.5 - 1.5),
		Vector2(sz.x * 0.5, sz.y * 0.5 - 1.5)
	])
	body.add_child(under)

	parent_node.add_child(body)


func _set_children_owner(node: Node, target_owner: Node) -> void:
	for child: Node in node.get_children():
		child.owner = target_owner
		_set_children_owner(child, target_owner)


func get_alive_enemies(parent_node: Node) -> Array[DummyEnemy]:
	var list: Array[DummyEnemy] = []
	if not is_instance_valid(parent_node):
		return list
	for child: Node in parent_node.get_children():
		if child is DummyEnemy:
			var e: DummyEnemy = child as DummyEnemy
			if not e.is_queued_for_deletion() and e.hp > 0.0:
				list.append(e)
	return list


func _build_wave_composition(stage: int) -> Array[DummyEnemy.EnemyArchetype]:
	var out: Array[DummyEnemy.EnemyArchetype] = []
	match stage:
		1:
			out = [DummyEnemy.EnemyArchetype.STALKER, DummyEnemy.EnemyArchetype.STALKER]
		2:
			out = [DummyEnemy.EnemyArchetype.STALKER, DummyEnemy.EnemyArchetype.FLYER, DummyEnemy.EnemyArchetype.AMBUSHER]
		3:
			out = [DummyEnemy.EnemyArchetype.CHARGER, DummyEnemy.EnemyArchetype.RANGER, DummyEnemy.EnemyArchetype.AMBUSHER]
		_:
			var total: int = clampi(2 + int(float(stage) / 2.5), 3, 6)
			var pool: Array[DummyEnemy.EnemyArchetype] = [
				DummyEnemy.EnemyArchetype.STALKER,
				DummyEnemy.EnemyArchetype.CHARGER,
				DummyEnemy.EnemyArchetype.FLYER,
				DummyEnemy.EnemyArchetype.RANGER,
				DummyEnemy.EnemyArchetype.AMBUSHER
			]
			for i: int in range(total):
				out.append(pool[(stage + i) % pool.size()])
	return out


func ensure_wave_spawned(parent_node: Node, stage: int) -> void:
	if _spawned_stage == stage:
		return
	_spawned_stage = stage

	var existing: Array[DummyEnemy] = get_alive_enemies(parent_node)
	if stage == 1 and not existing.is_empty():
		for e: DummyEnemy in existing:
			e.is_training_dummy = false
		return

	var tpl_count: int = _templates.size()
	if tpl_count == 0:
		return

	var comp: Array[DummyEnemy.EnemyArchetype] = _build_wave_composition(stage)
	var hp_scale: float = 1.0 + float(stage - 1) * 0.16
	var dmg_scale: float = 1.0 + float(stage - 1) * 0.10

	for i: int in range(comp.size()):
		var tpl: PackedScene = _templates[i % tpl_count]
		if tpl == null:
			continue
		var inst: Node = tpl.instantiate()
		if inst is DummyEnemy:
			var enemy: DummyEnemy = inst as DummyEnemy
			var base_pos: Vector2 = _spawn_points[i % _spawn_points.size()]
			var offset_x: float = (float(i) - float(comp.size()) * 0.5) * 65.0
			var spawn_pos: Vector2 = base_pos + Vector2(offset_x, 0.0)
			spawn_pos.x = clampf(spawn_pos.x, 120.0, 1800.0)
			if comp[i] == DummyEnemy.EnemyArchetype.FLYER:
				spawn_pos.y = clampf(spawn_pos.y - 220.0, 160.0, 620.0)
			enemy.global_position = spawn_pos
			enemy.is_training_dummy = false
			enemy.configure_archetype(comp[i], hp_scale, dmg_scale, stage)
			parent_node.add_child(enemy)
			if comp[i] == DummyEnemy.EnemyArchetype.AMBUSHER:
				enemy.enter_hide_spot()
			enemy_spawned.emit(enemy)

	# 每 5 關額外生成一隻 Boss（深淵巨甲／蝕月巨蛾）
	if stage % 5 == 0 and tpl_count > 0:
		var boss_inst: Node = _templates[0].instantiate()
		if boss_inst is DummyEnemy:
			var boss: DummyEnemy = boss_inst as DummyEnemy
			var is_moth: bool = (stage % 10 == 0)
			var b_type: DummyEnemy.EnemyArchetype = DummyEnemy.EnemyArchetype.FLYER if is_moth else DummyEnemy.EnemyArchetype.CHARGER
			var b_name: String = "蝕月巨蛾" if is_moth else "深淵巨甲"
			boss.global_position = Vector2(1280.0, 420.0 if is_moth else 860.0)
			boss.is_training_dummy = false
			boss.configure_boss(b_type, b_name, hp_scale, dmg_scale, stage)
			parent_node.add_child(boss)
			_active_boss = boss
			if is_instance_valid(_boss_label):
				_boss_label.text = "【BOSS】" + b_name + "（Lv." + str(stage) + "）"
			enemy_spawned.emit(boss)


func build_full_element_pool(existing_pool: Array[ElementData]) -> Array[ElementData]:
	var unique_map: Dictionary = {}
	for item: ElementData in existing_pool:
		if item != null and not unique_map.has(item.type):
			unique_map[item.type] = item
	for folder: String in ["res://resources", "res://"]:
		var dir: DirAccess = DirAccess.open(folder)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.ends_with(".tres"):
				var res: Resource = load(folder.path_join(fname))
				if res is ElementData and not unique_map.has((res as ElementData).type):
					unique_map[(res as ElementData).type] = res
			fname = dir.get_next()
		dir.list_dir_end()

	var configs: Array[Array] = [
		["冰", ElementData.ElementType.ICE, Color(0.55, 2.0, 2.5), 16.0, 0.08, 4.5, 24.0, 120.0, 36.0],
		["水", ElementData.ElementType.WATER, Color(0.2, 1.35, 2.5), 15.0, 0.06, 3.5, 18.0, 520.0, 46.0],
		["土", ElementData.ElementType.EARTH, Color(2.1, 1.35, 0.45), 20.0, 0.09, 5.0, 45.0, 420.0, 76.0],
		["火", ElementData.ElementType.FIRE, Color(2.5, 0.72, 0.18), 16.0, 0.07, 3.2, 85.0, 200.0, 42.0],
		["雷", ElementData.ElementType.THUNDER, Color(1.5, 2.1, 2.8), 12.0, 0.08, 1.2, 42.0, 0.0, 240.0],
		["風", ElementData.ElementType.WIND, Color(0.42, 2.2, 1.35), 14.0, 0.06, 2.6, 16.0, 1350.0, 64.0],
		["毒", ElementData.ElementType.POISON, Color(1.15, 2.45, 0.35), 16.0, 0.05, 5.0, 28.0, 0.0, 175.0],
		["暗", ElementData.ElementType.DARK, Color(1.75, 0.45, 2.55), 14.0, 0.08, 3.6, 22.0, 1150.0, 280.0],
		["光", ElementData.ElementType.LIGHT, Color(2.6, 2.45, 1.35), 18.0, 0.035, 0.55, 95.0, 360.0, 40.0]
	]
	for cfg: Array in configs:
		var t: ElementData.ElementType = cfg[1]
		if not unique_map.has(t):
			var ed: ElementData = ElementData.new()
			ed.element_name = cfg[0]
			ed.type = t
			ed.glow_color = cfg[2]
			ed.line_width = cfg[3]
			ed.ink_cost_per_pixel = cfg[4]
			ed.duration = cfg[5]
			ed.base_damage = cfg[6]
			ed.force_magnitude = cfg[7]
			ed.radius_or_range = cfg[8]
			unique_map[t] = ed

	var out: Array[ElementData] = []
	for k: Variant in unique_map.keys():
		out.append(unique_map[k] as ElementData)
	return out


func _build_game_over_ui(parent_node: Node) -> void:
	_game_over_layer = CanvasLayer.new()
	_game_over_layer.layer = 30
	_game_over_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_game_over_layer.visible = false
	parent_node.add_child(_game_over_layer)

	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.03, 0.05, 0.84)
	_game_over_layer.add_child(bg)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	center.add_child(vbox)

	_game_over_label = Label.new()
	_game_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_label.add_theme_font_size_override("font_size", 36)
	_game_over_label.modulate = Color(2.4, 0.55, 0.55)
	vbox.add_child(_game_over_label)

	var retry_btn: Button = Button.new()
	retry_btn.text = "重新挑戰"
	retry_btn.custom_minimum_size = Vector2(240.0, 64.0)
	retry_btn.add_theme_font_size_override("font_size", 24)
	retry_btn.pressed.connect(_on_retry_pressed)
	vbox.add_child(retry_btn)


func show_game_over(stage: int) -> void:
	if is_instance_valid(_game_over_label):
		_game_over_label.text = "【挑戰失敗】已抵達第 " + str(stage) + " 關（" + _current_map_name + "）"
	if is_instance_valid(_game_over_layer):
		_game_over_layer.visible = true


func _on_retry_pressed() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().reload_current_scene()
