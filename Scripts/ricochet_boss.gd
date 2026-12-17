class_name RicochetBoss
extends Boss

## A body-charge boss using Boss's pattern pool, camera, HP bar and results.
## ChargePattern owns wind-up / launch / rebound timing; this body owns swept
## wall collisions and the parryable contact area. No attacks self-process.
##
## Boss (CharacterBody2D)
##   ChargeHitbox (Area2D) -> body_entered -> contact damage
##   AimLine (Line2D)     <- pattern direction preview
## ChargeHitbox.parent_node -> get_parried -> stop pattern / punish window.

@export_category("Contact Combat")
@export var contact_damage: int = 1
@export var parry_damage: int = 30
@export var full_spark_parry_damage: int = 45

@export_category("Recovery")
@export var plunge_speed: float = 1450.0
@export var recovery_plunge_delay: float = 0.1
@export var shockwave_scene: PackedScene = preload("res://Scenes/ricochet_shockwave.tscn")
@export var shockwave_speed: float = 520.0

@export_category("Ballistic")
@export_range(0.0, 1.0, 0.01) var ballistic_at: float = 0.35
@export var ballistic_speed_mult: float = 1.6
@export var ballistic_wind_up_mult: float = 0.7
@export var ballistic_rebound_mult: float = 0.55
@export var ballistic_extra_bounces: int = 1

const NORMAL_TINT := Color(0.95, 0.32, 0.16)
const WARNING_TINT := Color(1.0, 0.8, 0.2)
const PARRIED_TINT := Color(0.25, 0.8, 1.0)
const TRACKING_TINT := Color(0.3, 0.8, 1.0)
const RUSH_TINT := Color(1.0, 0.15, 0.25)
const BALLISTIC_TINT := Color(0.85, 0.3, 1.0)

var charge_active: bool = false
var charge_parryable: bool = true
var charge_tracks: bool = false
var is_ballistic: bool = false
var _recovery_plunge: bool = false
var _plunge_wait_left: float = 0.0

@onready var charge_hitbox: Area2D = $ChargeHitbox
@onready var aim_line: Line2D = $AimLine


func _ready() -> void:
	super._ready()
	charge_hitbox.set_meta("parent_node", self)
	set_charge_active(false)
	aim_line.visible = false
	# The solid body bounces against the room, while the Area handles the player.
	# A solid collision with the player would stop the charge before its parry
	# contact resolves, and could pin the player between the boss and a wall.
	if is_instance_valid(_player):
		add_collision_exception_with(_player)
		_player.add_collision_exception_with(self)


func _physics_process(delta: float) -> void:
	if current_state != State.INACTIVE and current_state != State.DYING \
			and not is_instance_valid_player():
		_stop_pattern()
		set_charge_active(false)
		return
	# A cancelled aerial attack commits to a quick landing. The punish clock
	# starts on the floor, keeping a successful parry's opening reachable.
	if current_state != State.PATTERN:
		var grounded := _plunge_to_floor(delta)
		if current_state == State.TIRED and not grounded:
			return
	super._physics_process(delta)


func _plunge_to_floor(delta: float) -> bool:
	var support := move_and_collide(Vector2.DOWN, true)
	if support != null and support.get_normal().y < -0.5:
		_recovery_plunge = false
		velocity = Vector2.ZERO
		return true
	if not _recovery_plunge:
		_recovery_plunge = true
		_plunge_wait_left = recovery_plunge_delay
	if _plunge_wait_left > 0.0:
		_plunge_wait_left = maxf(0.0, _plunge_wait_left - delta)
		return false
	velocity = Vector2.DOWN * plunge_speed
	var collision := move_and_collide(velocity * delta)
	if collision != null and collision.get_normal().y < -0.5:
		_recovery_plunge = false
		velocity = Vector2.ZERO
		if current_state != State.INACTIVE:
			land_plunge(false)
		return true
	return false


func set_charge_active(active: bool) -> void:
	charge_active = active
	# A parry resolves inside an Area signal, so physics changes must be deferred.
	charge_hitbox.set_deferred("monitoring", active)
	charge_hitbox.set_deferred("monitorable", active)
	if not active:
		velocity = Vector2.ZERO
	else:
		_recovery_plunge = false


func prepare_charge(parryable: bool, tracks: bool) -> void:
	charge_parryable = parryable
	charge_tracks = tracks


func can_be_parried() -> bool:
	return charge_active and charge_parryable


func show_charge_direction(direction: Vector2) -> void:
	aim_line.rotation = direction.angle()
	aim_line.visible = true
	var warning := WARNING_TINT
	if not charge_parryable:
		warning = RUSH_TINT
		# Two sharp chevrons distinguish the rush even without reading colour.
		aim_line.points = PackedVector2Array([
			Vector2(60, 0), Vector2(190, 0), Vector2(168, -16),
			Vector2(190, 0), Vector2(168, 16), Vector2(190, 0),
			Vector2(145, 0), Vector2(123, -16), Vector2(145, 0), Vector2(123, 16)])
		aim_line.width = 6.0
	else:
		if charge_tracks:
			warning = TRACKING_TINT
		aim_line.points = PackedVector2Array([
			Vector2(60, 0), Vector2(175, 0), Vector2(153, -14),
			Vector2(175, 0), Vector2(153, 14)])
		aim_line.width = 4.0
	aim_line.default_color = warning
	_apply_tint(warning)


func apply_charge_tint() -> void:
	if not charge_parryable:
		_apply_tint(RUSH_TINT)
	elif is_ballistic:
		_apply_tint(BALLISTIC_TINT)
	else:
		_apply_tint(TRACKING_TINT if charge_tracks else NORMAL_TINT)


func _apply_motion(delta: float) -> void:
	if _pattern == null or _pattern.finished or velocity == Vector2.ZERO:
		return
	# A sweep against actual room geometry prevents tunneling through a wall.
	# Reflection timing belongs to the pattern; it pauses briefly at each impact.
	var collision := move_and_collide(velocity * delta)
	sprite.rotation += velocity.length() * delta * 0.006
	if collision != null:
		_pattern.call("wall_bounced", collision.get_normal())
		SpriteFeedback.flash(sprite, Color.WHITE, 0.8, 0.08)
		get_tree().call_group("camera", "add_shake", 0.12)
	if charge_active and charge_hitbox.monitoring:
		# Also cover a player already overlapping when a charge activates. An
		# entry-only hitbox would never report a new entry for that case.
		for body in charge_hitbox.get_overlapping_bodies():
			_on_charge_hitbox_body_entered(body)


func land_plunge(make_shockwaves: bool) -> void:
	SpriteFeedback.flash(sprite, Color.WHITE, 1.0, 0.12)
	get_tree().call_group("camera", "add_shake", 0.3 if make_shockwaves else 0.12)
	if not make_shockwaves or shockwave_scene == null:
		return
	var footprint := body_footprint()
	for side in [-1.0, 1.0]:
		var wave := shockwave_scene.instantiate() as Area2D
		# Configure before add_child: the wave starts its lifetime in _ready().
		wave.direction = Vector2(side, 0)
		wave.speed = shockwave_speed * (1.25 if is_ballistic else 1.0)
		var at := global_position + Vector2(side * (footprint.x + 28.0), footprint.y - 24.0)
		wave.position = get_parent().to_local(at)
		get_parent().add_child(wave)


func _on_charge_hitbox_body_entered(body: Node2D) -> void:
	if not charge_active or not body.is_in_group("player"):
		return
	if charge_parryable and body.has_method("is_parrying") and body.is_parrying():
		return
	if body.has_method("take_damage"):
		body.take_damage(contact_damage, not charge_parryable)


func get_parried(is_full_spark: bool = false) -> void:
	if not can_be_parried() or current_state != State.PATTERN:
		return
	# Stop both motion and contact immediately, before the deferred Area toggle.
	# Every parry cuts the entire ricochet sequence short and buys a real opening.
	set_charge_active(false)
	_set_state(State.TIRED)
	_apply_tint(PARRIED_TINT)
	SpriteFeedback.flash(sprite, Color.WHITE, 1.0, 0.12)
	take_damage(full_spark_parry_damage if is_full_spark else parry_damage)


func take_damage(amount: int) -> void:
	super.take_damage(amount)
	if hp > 0 and not is_ballistic and float(hp) / maxf(float(max_hp), 1.0) <= ballistic_at:
		is_ballistic = true
		_set_state(State.TIRED)
		_state_time = tired_time
		_apply_tint(BALLISTIC_TINT)
		SpriteFeedback.flash(sprite, BALLISTIC_TINT, 1.0, 0.25)
		get_tree().call_group("camera", "add_shake", 0.25)


func _start_phase_two() -> void:
	# This boss re-stages by moving. A threshold interrupt still gives a clean
	# opening and a new telegraph, without inheriting the bullet boss's teleport.
	is_phase_two = true
	_phase = 2
	_set_state(State.TIRED)
	_state_time = tired_time
	SpriteFeedback.flash(sprite, Color.WHITE, 1.0, 0.15)
