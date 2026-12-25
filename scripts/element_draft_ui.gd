class_name ElementDraftUI
extends CanvasLayer

signal element_picked(elem: ElementData, slot_idx: int)
signal mastery_kept
signal slot_selected(slot_idx: int)

var _slot_buttons: Array[Button] = []
var _overlay: ColorRect = null
var _title_lbl: Label = null
var _cards_box: HBoxContainer = null
var _keep_btn: Button = null

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_slot_bar()
	_build_overlay()

func _build_slot_bar() -> void:
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.position = Vector2(520.0, 36.0)
	hbox.add_theme_constant_override("separation", 20)
	add_child(hbox)
	
	for i: int in range(2):
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(260.0, 74.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_slot_btn_pressed.bind(i))
		hbox.add_child(btn)
		_slot_buttons.append(btn)

func _build_overlay() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(0.03, 0.04, 0.06, 0.88)
	_overlay.size = Vector2(1920.0, 1080.0)
	_overlay.visible = false
	add_child(_overlay)
	
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.position = Vector2(360.0, 220.0)
	vbox.custom_minimum_size = Vector2(1200.0, 620.0)
	vbox.add_theme_constant_override("separation", 36)
	_overlay.add_child(vbox)
	
	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 36)
	vbox.add_child(_title_lbl)
	
	_cards_box = HBoxContainer.new()
	_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_box.add_theme_constant_override("separation", 32)
	vbox.add_child(_cards_box)
	
	_keep_btn = Button.new()
	_keep_btn.custom_minimum_size = Vector2(540.0, 68.0)
	_keep_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_keep_btn.focus_mode = Control.FOCUS_NONE
	_keep_btn.pressed.connect(_on_keep_btn_pressed)
	vbox.add_child(_keep_btn)

func open_draft(candidates: Array[ElementData], cleared_stage: int, is_reroll: bool, unlock_slot2: bool, dual_unlocked: bool) -> void:
	_overlay.visible = true
	if unlock_slot2:
		_title_lbl.text = "【通關第 15 關】解鎖第二元素欄位！請從下列 3 種元素選擇 1 種裝備："
	elif is_reroll:
		_title_lbl.text = "【第 %d 關重抽抉擇】選擇新元素替換，或保留現有元素獲得專精強化" % cleared_stage
	else:
		_title_lbl.text = "【開局元素抉擇】請從隨機抽出的 3 種元素中挑選 1 種上場："
		
	_keep_btn.visible = is_reroll and not unlock_slot2
	if _keep_btn.visible:
		_keep_btn.text = "不更換元素（所有持有元素專精 Lv+1：傷害 +20%、持續 +15%）"
		
	for child: Node in _cards_box.get_children():
		child.queue_free()
		
	for elem: ElementData in candidates:
		_add_card(elem, is_reroll, unlock_slot2, dual_unlocked)

func _add_card(elem: ElementData, is_reroll: bool, unlock_slot2: bool, dual_unlocked: bool) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(340.0, 340.0)
	_cards_box.add_child(panel)
	
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)
	
	var title: Label = Label.new()
	title.text = "【%s】元素" % elem.element_name
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = elem.glow_color
	vbox.add_child(title)
	
	var desc: Label = Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.text = "基礎傷害：%d\n存在時間：%.1f 秒\n墨水消耗：%.2f / px\n特性：%s" % [
		int(elem.base_damage),
		elem.duration,
		elem.ink_cost_per_pixel,
		_get_desc(elem.type)
	]
	vbox.add_child(desc)
	
	if unlock_slot2:
		var b2: Button = Button.new()
		b2.custom_minimum_size = Vector2(0.0, 54.0)
		b2.text = "裝備至【欄位 2】"
		b2.pressed.connect(_on_pick_pressed.bind(elem, 1))
		vbox.add_child(b2)
	elif not is_reroll or not dual_unlocked:
		var b1: Button = Button.new()
		b1.custom_minimum_size = Vector2(0.0, 54.0)
		b1.text = "選擇此元素" if not is_reroll else "替換【欄位 1】"
		b1.pressed.connect(_on_pick_pressed.bind(elem, 0))
		vbox.add_child(b1)
	else:
		var br1: Button = Button.new()
		br1.custom_minimum_size = Vector2(0.0, 46.0)
		br1.text = "替換【欄位 1】"
		br1.pressed.connect(_on_pick_pressed.bind(elem, 0))
		vbox.add_child(br1)
		
		var br2: Button = Button.new()
		br2.custom_minimum_size = Vector2(0.0, 46.0)
		br2.text = "替換【欄位 2】"
		br2.pressed.connect(_on_pick_pressed.bind(elem, 1))
		vbox.add_child(br2)

func _get_desc(t: ElementData.ElementType) -> String:
	match t:
		ElementData.ElementType.ICE: return "生成可站立低摩擦冰橋，並對敵人施加寒氣減速與冰傷。"
		ElementData.ElementType.WATER: return "展開流動水幕，減緩敵人移動並順流持續沖刷傷害。"
		ElementData.ElementType.EARTH: return "生成可站立實體岩牆，線條起點與終點附帶高傷重擊圈。"
		ElementData.ElementType.FIRE: return "燃起高溫火牆，對觸碰敵人造成高頻持續灼燒傷害。"
		ElementData.ElementType.THUNDER: return "瞬發麻痺落雷定身敵人，並向周圍鄰近目標彈射連鎖電弧。"
		ElementData.ElementType.WIND: return "沿畫線切線方向產生強勁氣流，將路徑上的敵人大幅吹飛。"
		ElementData.ElementType.POISON: return "釋放長效低耗腐蝕毒霧，持續消耗範圍內敵人生命。"
		ElementData.ElementType.DARK: return "以畫線幾何中心為奇點生成黑洞，持續牽引周圍敵人並傷害。"
		ElementData.ElementType.LIGHT: return "強制拉直為筆直光束，墨水消耗減半並造成高倍率貫穿。"
	return ""

func _on_pick_pressed(elem: ElementData, slot_idx: int) -> void:
	_overlay.visible = false
	element_picked.emit(elem, slot_idx)

func _on_keep_btn_pressed() -> void:
	_overlay.visible = false
	mastery_kept.emit()

func _on_slot_btn_pressed(slot_idx: int) -> void:
	slot_selected.emit(slot_idx)

func refresh_slots(equipped: Array[ElementData], levels: Array[int], active_idx: int, dual_unlocked: bool) -> void:
	if _slot_buttons.size() < 2:
		return
	if equipped.size() >= 1 and equipped[0] != null:
		var p1: String = "▶ " if active_idx == 0 else ""
		_slot_buttons[0].text = "%s[欄位 1] %s (Lv.%d)" % [p1, equipped[0].element_name, levels[0]]
		_slot_buttons[0].modulate = Color(1.2, 1.2, 1.2) if active_idx == 0 else Color(0.75, 0.75, 0.75)
	else:
		_slot_buttons[0].text = "[欄位 1] 待抽取"
		
	if not dual_unlocked:
		_slot_buttons[1].text = "[欄位 2] 第 15 關通關解鎖"
		_slot_buttons[1].disabled = true
		_slot_buttons[1].modulate = Color(0.55, 0.55, 0.55)
	elif equipped.size() >= 2 and equipped[1] != null:
		_slot_buttons[1].disabled = false
		var p2: String = "▶ " if active_idx == 1 else ""
		_slot_buttons[1].text = "%s[欄位 2] %s (Lv.%d)" % [p2, equipped[1].element_name, levels[1]]
		_slot_buttons[1].modulate = Color(1.2, 1.2, 1.2) if active_idx == 1 else Color(0.75, 0.75, 0.75)
