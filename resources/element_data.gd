class_name ElementData
extends Resource

enum ElementType {
	ICE,    # 冰
	WATER,  # 水
	EARTH,  # 土
	FIRE,   # 火
	THUNDER,# 雷
	WIND,   # 風
	POISON, # 毒
	DARK,   # 暗
	LIGHT   # 光
}

@export var element_name: String = "元素"
@export var type: ElementType = ElementType.EARTH
@export_color_no_alpha var glow_color: Color = Color(1.5, 1.5, 1.5)
@export var line_width: float = 10.0
@export var ink_cost_per_pixel: float = 0.08
@export var duration: float = 3.0
@export var base_damage: float = 20.0
@export var force_magnitude: float = 800.0
@export var radius_or_range: float = 60.0
