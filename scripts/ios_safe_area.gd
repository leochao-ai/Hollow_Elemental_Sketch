class_name IOSSafeArea
extends Node

## iOS 安全區域（Safe Area）自動適配：避開 iPhone 瀏海／動態島與底部 Home 指示條

const MIN_MARGIN_X: float = 28.0
const MIN_MARGIN_TOP: float = 16.0
const MIN_MARGIN_BOTTOM: float = 16.0

var _applied: bool = false


func _ready() -> void:
	call_deferred("_apply_safe_area")
	get_viewport().size_changed.connect(_apply_safe_area)


func _apply_safe_area() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return

	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if win_size.x <= 0 or win_size.y <= 0:
		return

	# 將螢幕像素安全邊距換算成邏輯座標 (1920x1080)
	var scale_x: float = 1920.0 / float(win_size.x)
	var scale_y: float = 1080.0 / float(win_size.y)

	var left_inset: float = maxf(float(safe.position.x) * scale_x, MIN_MARGIN_X)
	var right_inset: float = maxf(float(win_size.x - safe.end.x) * scale_x, MIN_MARGIN_X)
	var top_inset: float = maxf(float(safe.position.y) * scale_y, MIN_MARGIN_TOP)
	var bottom_inset: float = maxf(float(win_size.y - safe.end.y) * scale_y, MIN_MARGIN_BOTTOM)

	var hud: Node = parent.get_node_or_null("HUD")
	if hud == null:
		return

	var top_left: Control = hud.get_node_or_null("TopLeft") as Control
	if is_instance_valid(top_left):
		top_left.position = Vector2(40.0 + left_inset - MIN_MARGIN_X, 36.0 + top_inset - MIN_MARGIN_TOP)

	var move_btn: Node2D = hud.get_node_or_null("MoveButton") as Node2D
	if is_instance_valid(move_btn):
		move_btn.position = Vector2(60.0 + left_inset - MIN_MARGIN_X, 780.0 - (bottom_inset - MIN_MARGIN_BOTTOM))

	var cycle_btn: Node2D = hud.get_node_or_null("BtnCycleElem") as Node2D
	if is_instance_valid(cycle_btn):
		cycle_btn.position = Vector2(1780.0 - (right_inset - MIN_MARGIN_X), 920.0 - (bottom_inset - MIN_MARGIN_BOTTOM))

	var stage_lbl: Control = hud.get_node_or_null("StageLabel") as Control
	if is_instance_valid(stage_lbl):
		stage_lbl.position = Vector2(1310.0 - (right_inset - MIN_MARGIN_X), 36.0 + top_inset - MIN_MARGIN_TOP)

	var menus: Node = parent.get_node_or_null("GameMenus")
	if is_instance_valid(menus):
		for child: Node in menus.get_children():
			if child is Button and (child as Button).text == "暫停":
				(child as Button).position = Vector2(1740.0 - (right_inset - MIN_MARGIN_X), 32.0 + top_inset - MIN_MARGIN_TOP)

	_applied = true
