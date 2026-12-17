extends BossPattern

## Rise -> hang on the ceiling -> downward tell -> plunge -> floor waves.
## Ascent is harmless; the plunging body rejects parries, its waves do not.
enum Beat { RISE, HANG, WIND_UP, PLUNGE }

@export var rise_speed: float = 900.0
@export var hang_time: float = 0.4
@export var max_hang_time: float = 1.1
@export var wind_up: float = 0.3
@export var player_below_width: float = 150.0

var _charger: RicochetBoss
var _beat: Beat = Beat.RISE
var _next_beat: float = 0.0
var _hang_started: float = 0.0
var _speed: float = 0.0
var _timing_mult: float = 1.0


func begin(owning_boss: Boss) -> void:
	super.begin(owning_boss)
	_charger = boss as RicochetBoss
	if _charger == null or boss.arena() == null:
		finish()
		return
	_speed = _charger.plunge_speed * (1.12 if boss.is_phase_two else 1.0)
	if _charger.is_ballistic:
		_speed *= _charger.ballistic_speed_mult
		_timing_mult = _charger.ballistic_wind_up_mult
	_charger.prepare_charge(false, false)
	_charger.set_charge_active(false)
	_next_beat = 2.5


func tick(delta: float) -> void:
	super.tick(delta)
	if finished or _charger == null:
		return
	match _beat:
		Beat.RISE:
			var room := boss.arena().rect()
			var half := boss.body_footprint()
			var target_x := clampf(boss.player_position().x, room.position.x + half.x + 8.0, room.end.x - half.x - 8.0)
			var target := Vector2(target_x, room.position.y - 100.0)
			_charger.velocity = (target - boss.global_position).normalized() * rise_speed
			if elapsed >= _next_beat:
				finish()
		Beat.HANG:
			var below := boss.player_position() - boss.global_position
			var ready := elapsed >= _hang_started + hang_time * _timing_mult
			if ready and ((absf(below.x) <= player_below_width and below.y > 96.0) or elapsed >= _next_beat):
				_beat = Beat.WIND_UP
				_next_beat = elapsed + maxf(0.18, wind_up * _timing_mult)
				_charger.show_charge_direction(Vector2.DOWN)
		Beat.WIND_UP:
			if elapsed >= _next_beat:
				_beat = Beat.PLUNGE
				_next_beat = elapsed + 1.0
				_charger.aim_line.visible = false
				_charger.set_charge_active(true)
				_charger.velocity = Vector2.DOWN * _speed
				_charger.apply_charge_tint()
		Beat.PLUNGE:
			if elapsed >= _next_beat:
				finish()


func wall_bounced(normal: Vector2) -> void:
	if _beat == Beat.RISE and normal.y > 0.5:
		_charger.velocity = Vector2.ZERO
		_charger.sprite.rotation = 0.0
		_beat = Beat.HANG
		_hang_started = elapsed
		_next_beat = elapsed + max_hang_time * _timing_mult
		_charger._apply_tint(RicochetBoss.TRACKING_TINT)
	elif _beat == Beat.PLUNGE and normal.y < -0.5:
		_charger.set_charge_active(false)
		_charger.land_plunge(true)
		finish()
	else:
		finish()


func end() -> void:
	if is_instance_valid(_charger):
		_charger.set_charge_active(false)
		_charger.aim_line.visible = false
		_charger.sprite.rotation = 0.0
	super.end()
