extends Area2D

@export var speed: float = 520.0
@export var lifetime: float = 2.5
@export var damage: int = 1
@export var reflect_damage: int = 15

const NORMAL_TINT := Color(1.0, 0.6, 0.2)
const REFLECTED_TINT := Color(0.2, 1.0, 1.0)

var direction := Vector2.RIGHT
var is_reflected: bool = false
var _spent: bool = false

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	SpriteFeedback.attach(sprite)
	SpriteFeedback.set_tint(sprite, NORMAL_TINT)
	sprite.flip_h = direction.x < 0.0
	await get_tree().create_timer(lifetime).timeout
	queue_free()


func _physics_process(delta: float) -> void:
	position += direction * speed * delta


func can_be_parried() -> bool:
	return not _spent and not is_reflected


func get_parried(should_reflect: bool = false) -> void:
	if not can_be_parried():
		return
	if should_reflect:
		is_reflected = true
		direction = -direction
		speed *= 1.5
		# Keep its footprint above the floor after reflecting. Scaling the area
		# would embed a reflected wave in the floor and destroy it immediately.
		sprite.flip_h = direction.x < 0.0
		SpriteFeedback.set_tint(sprite, REFLECTED_TINT)
	else:
		_spent = true
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if _spent:
		return
	if body.is_in_group("player"):
		if is_reflected or body.is_parrying():
			return
		body.take_damage(damage)
		_spent = true
		queue_free()
	elif is_reflected and body.is_in_group("enemy") and body.has_method("take_damage"):
		_spent = true
		body.take_damage(reflect_damage)
		queue_free()
	elif body is StaticBody2D or body is TileMapLayer:
		_spent = true
		queue_free()
