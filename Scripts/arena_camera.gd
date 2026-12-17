extends "res://Scripts/camera.gd"

## Arena framing for the standalone ricochet room, including window resizing.
## Keep authored zoom, room framing and heal focus as independent multipliers.
@export var frame_padding: Vector2 = Vector2(60, 90)

var _frame_zoom: float = 1.0
var _heal_zoom: float = 1.0
var _frame: Rect2
var _has_frame: bool = false


func _ready() -> void:
	super._ready()
	get_viewport().size_changed.connect(_fit_frame)


func frame_rect(rect: Rect2) -> void:
	_frame = rect
	_has_frame = true
	_fit_frame()


func clear_frame() -> void:
	_has_frame = false
	_frame_zoom = 1.0
	_refresh_zoom_target()


func set_heal_focus(active: bool) -> void:
	_heal_zoom = heal_zoom_mult if active else 1.0
	_refresh_zoom_target()


func _fit_frame() -> void:
	if not _has_frame:
		return
	var visible_size := get_viewport_rect().size
	var room_size := _frame.size + frame_padding * 2.0
	if visible_size.x <= 0.0 or visible_size.y <= 0.0:
		return
	_frame_zoom = minf(1.0, minf(
		visible_size.x / (room_size.x * _rest_zoom.x),
		visible_size.y / (room_size.y * _rest_zoom.y)))
	_refresh_zoom_target()


func _refresh_zoom_target() -> void:
	_zoom_target = _rest_zoom * _frame_zoom * _heal_zoom
