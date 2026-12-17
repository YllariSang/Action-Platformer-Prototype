extends BossPattern

## Telegraph -> charge -> wall impact / short tell -> reflected charge.
## Parrying the boss ends the sequence via RicochetBoss.get_parried().
## A bank shot launches away first, then returns off the wall behind the boss.

enum Beat { WIND_UP, CHARGE, REBOUND }

@export var wind_up: float = 0.65
## Stop tracking shortly before launch so the arrow is a promise, not homing.
@export var aim_lock_time: float = 0.18
@export var charge_speed: float = 760.0
@export var wall_bounces: int = 2
@export var rebound_pause: float = 0.18
@export var bank_first: bool = false
@export var parryable: bool = true
## Only the pursuit attack steers after launch. Other charges keep their tells.
@export var tracking_turn_speed: float = 0.0
@export var retarget_on_rebound: bool = false
@export var allow_extra_bounces: bool = true
@export var phase_two_speed_mult: float = 1.12
@export var phase_two_extra_bounces: int = 1
## Safety for reuse in an open room: a charge cannot run forever without a wall.
@export var max_leg_time: float = 2.2

var _charger: RicochetBoss
var _beat: Beat = Beat.WIND_UP
var _direction := Vector2.LEFT
var _speed: float = 0.0
var _bounces_left: int = 0
var _next_beat: float = 0.0
var _wind_up: float = 0.0
var _rebound_pause: float = 0.0
var _turn_speed: float = 0.0
var _rebound_normal := Vector2.ZERO
var _ceiling_plunge: bool = false


func begin(owning_boss: Boss) -> void:
	super.begin(owning_boss)
	_charger = boss as RicochetBoss
	if _charger == null:
		finish()
		return
	_speed = charge_speed
	_bounces_left = wall_bounces
	_wind_up = wind_up
	_rebound_pause = rebound_pause
	_turn_speed = tracking_turn_speed
	if boss.is_phase_two:
		_speed *= phase_two_speed_mult
		if allow_extra_bounces:
			_bounces_left += phase_two_extra_bounces
	if _charger.is_ballistic:
		_speed *= _charger.ballistic_speed_mult
		_wind_up = maxf(0.4, wind_up * _charger.ballistic_wind_up_mult)
		_rebound_pause *= _charger.ballistic_rebound_mult
		_turn_speed *= 1.3
		if allow_extra_bounces:
			_bounces_left += _charger.ballistic_extra_bounces
	_next_beat = _wind_up
	_direction = _aim_direction()
	_charger.set_charge_active(false)
	_charger.prepare_charge(parryable, tracking_turn_speed > 0.0)
	_charger.show_charge_direction(_direction)


func tick(delta: float) -> void:
	super.tick(delta)
	if finished or _charger == null:
		return
	match _beat:
		Beat.WIND_UP:
			if elapsed < maxf(0.0, _wind_up - aim_lock_time):
				_direction = _aim_direction()
			_charger.show_charge_direction(_direction)
			if elapsed >= _next_beat:
				_launch()
		Beat.REBOUND:
			if retarget_on_rebound and not _ceiling_plunge and elapsed < _next_beat - minf(aim_lock_time, _rebound_pause * 0.5):
				_direction = _aim_direction(false)
				# A wall return must launch into the room, even when the player is
				# nearly tangent to the impact point above or below the boss.
				if _direction.dot(_rebound_normal) < 0.15:
					_direction = (_direction + _rebound_normal * 0.3).normalized()
				_charger.show_charge_direction(_direction)
			if elapsed >= _next_beat:
				_launch()
		Beat.CHARGE:
			if _turn_speed > 0.0 and not _ceiling_plunge:
				var desired := _aim_direction(false)
				_direction = Vector2.RIGHT.rotated(rotate_toward(_direction.angle(), desired.angle(), _turn_speed * delta))
				_charger.velocity = _direction * _speed
			if elapsed >= _next_beat:
				finish()


func _aim_direction(use_bank: bool = true) -> Vector2:
	var target := boss.player_position()
	var bounds := boss.arena()
	if bounds != null:
		# Aim at a reachable body centre. A grounded player is lower than this
		# boss can travel; aiming at their feet causes an immediate floor bounce.
		var footprint := boss.body_footprint() + Vector2(4, 4)
		var room := bounds.rect()
		target.x = clampf(target.x, room.position.x + footprint.x, room.end.x - footprint.x)
		target.y = clampf(target.y, room.position.y + footprint.y, room.end.y - footprint.y)
	var direction := (target - boss.global_position).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.LEFT
	if bank_first and use_bank:
		direction.x = -direction.x
	return direction


func _launch() -> void:
	_beat = Beat.CHARGE
	_next_beat = elapsed + max_leg_time
	_charger.aim_line.visible = false
	_charger.set_charge_active(true)
	_charger.velocity = _direction * _speed
	_charger.apply_charge_tint()
	_attack_pulse(0.45)


func wall_bounced(normal: Vector2) -> void:
	if finished or _beat != Beat.CHARGE:
		return
	_charger.set_charge_active(false)
	if _ceiling_plunge and normal.y < -0.5:
		_charger.land_plunge(true)
		finish()
		return
	if parryable and normal.y > 0.5 and boss.player_position().y > boss.global_position.y + 96.0:
		# A ceiling return becomes a vertical ambush, rather than ricocheting
		# harmlessly above a player who is waiting underneath it.
		_ceiling_plunge = true
		_bounces_left = 0
		_direction = Vector2.DOWN
		_speed = _charger.plunge_speed * (phase_two_speed_mult if boss.is_phase_two else 1.0)
		if _charger.is_ballistic:
			_speed *= _charger.ballistic_speed_mult
		_beat = Beat.REBOUND
		_next_beat = elapsed + (0.25 if _charger.is_ballistic else 0.35)
		_charger.prepare_charge(false, false)
		_charger.show_charge_direction(_direction)
		return
	if _bounces_left <= 0:
		finish()
		return
	_bounces_left -= 1
	_rebound_normal = normal
	_direction = _direction.bounce(normal).normalized()
	_beat = Beat.REBOUND
	_next_beat = elapsed + _rebound_pause
	_charger.show_charge_direction(_direction)


func end() -> void:
	if is_instance_valid(_charger):
		_charger.set_charge_active(false)
		_charger.aim_line.visible = false
		_charger.sprite.rotation = 0.0
	super.end()
