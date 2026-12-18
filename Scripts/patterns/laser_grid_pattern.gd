extends BossPattern

## Rows test jump timing; columns test holding a gap or crossing with a dash.
## The boss drives every tick and cleanup, so a phase change disarms the grid
## immediately. Telegraph and damage use the same measured world rectangles.
enum Layout { ROWS, COLUMNS }

@export var orientation: Layout = Layout.ROWS
@export var wind_up: float = 1.0
@export var active_time: float = 0.5
@export_range(1, 4, 1) var pulses: int = 1
@export var repeat_wind_up: float = 0.6
@export var phase_two_wind_up: float = 0.85
@export var phase_two_active_time: float = 0.5
@export_range(1, 4, 1) var phase_two_pulses: int = 2
@export var damage: int = 1

@export_group("Rows")
@export var row_spacing: float = 280.0
@export var row_thickness: float = 48.0
@export var floor_inset: float = 32.0

@export_group("Columns")
@export var column_spacing: float = 220.0
@export var column_thickness: float = 56.0
@export var phase_two_column_spacing: float = 360.0
@export var shift_columns_between_pulses: bool = true

@export_group("Enraged bullets")
@export_range(0.1, 2.0, 0.05) var phase_two_bullet_interval: float = 0.6

const BEAM_TINT := Color(1.0, 0.15, 0.25, 1.0)
const CORE_TINT := Color(1.0, 0.9, 0.85, 1.0)

var _prepared: bool = false
var _firing: bool = false
var _pulse: int = 0
var _pulse_count: int = 1
var _activate_at: float = 0.0
var _stop_at: float = 0.0
var _active_time: float = 0.5
var _next_support_shot: float = 0.0
var _span: Rect2
var _floor_y: float = 0.0
var _ceiling_y: float = 0.0
var _areas: Array[Area2D] = []
var _beams: Array[Line2D] = []
var _cores: Array[Line2D] = []
var _glows: Array[Line2D] = []
var _containers: Array[Node2D] = []


func begin(owning_boss: Boss) -> void:
	super.begin(owning_boss)
	top_level = true
	global_position = Vector2.ZERO
	_pulse_count = phase_two_pulses if boss.is_phase_two else pulses
	_active_time = phase_two_active_time if boss.is_phase_two else active_time
	_activate_at = phase_two_wind_up if boss.is_phase_two else wind_up


func tick(delta: float) -> void:
	super.tick(delta)
	if finished or boss == null:
		return
	if not boss.is_instance_valid_player():
		finish()
		_disarm()
		return
	if not _prepared:
		# Space queries belong to the boss's physics tick, not scene construction.
		_prepare_grid()
		if finished:
			return
	if _firing:
		if elapsed >= _stop_at:
			_disarm()
			_pulse += 1
			if _pulse >= _pulse_count:
				visible = false
				finish()
				return
			_activate_at = elapsed + repeat_wind_up
			_build_grid()
		else:
			_tick_support_fire()
			for area in _areas:
				if area.monitoring:
					for body in area.get_overlapping_bodies():
						_on_body_entered(body)
			return
	if elapsed >= _activate_at:
		_firing = true
		_stop_at = elapsed + _active_time
		_next_support_shot = elapsed
		for i in _areas.size():
			_areas[i].set_deferred("monitoring", true)
			_beams[i].modulate.a = 1.0
			_cores[i].visible = true
			_glows[i].modulate.a = 0.25
		_attack_pulse(0.6)
		_tick_support_fire()
	else:
		var pulse := 0.08 + 0.07 * (0.5 + 0.5 * sin(elapsed * 18.0))
		for beam in _beams:
			beam.modulate.a = pulse


func _tick_support_fire() -> void:
	if not _firing or not boss.is_phase_two or elapsed < _next_support_shot:
		return
	# Re-aim each single shot through the ordinary, parryable bullet spawn path.
	# Use the same scaled clock as the grid; no timer can outlive its pattern.
	_fire(_dir(_angle_to_player()))
	_next_support_shot = elapsed + phase_two_bullet_interval


func _prepare_grid() -> void:
	_prepared = true
	# Main's old Arena misses the floor. A room may supply explicit floor-attack
	# bounds; keep these separate from camera padding and existing bullet bounds.
	var bounds := boss.get_parent().get_node_or_null("FloorAttackBounds") as ArenaBounds
	if bounds == null:
		bounds = boss.arena()
	if bounds == null or not bounds.rect().has_point(boss.player_position()):
		finish()
		return
	_span = bounds.rect()
	_measure_surfaces()
	_build_grid()


func _measure_surfaces() -> void:
	_floor_y = _span.end.y
	_ceiling_y = _span.position.y
	var excluded: Array[RID] = [boss.get_rid()]
	var player := boss.player_ref as CollisionObject2D
	if player != null:
		excluded.append(player.get_rid())
	var floor_found := false
	# Probe upward from below the room so ledges cannot become the "floor".
	# Walk through the first solid thickness to find its actual top surface.
	for fraction in [0.25, 0.5, 0.75]:
		var x: float = lerpf(_span.position.x, _span.end.x, fraction)
		var query := PhysicsRayQueryParameters2D.create(
			Vector2(x, _span.end.y + 96.0), Vector2(x, _span.position.y - 96.0), 1, excluded)
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		var floor_at := _solid_exit(hit.position, Vector2.UP, excluded)
		if not floor_found or floor_at > _floor_y:
			_floor_y = floor_at
			floor_found = true
	var ceiling_query := PhysicsRayQueryParameters2D.create(
		Vector2(_span.get_center().x, _span.position.y - 96.0),
		Vector2(_span.get_center().x, _floor_y), 1, excluded)
	var ceiling_hit := get_world_2d().direct_space_state.intersect_ray(ceiling_query)
	if not ceiling_hit.is_empty():
		var ceiling_at := _solid_exit(ceiling_hit.position, Vector2.DOWN, excluded)
		if ceiling_at < _floor_y - 128.0:
			_ceiling_y = ceiling_at


func _solid_exit(surface: Vector2, direction: Vector2, excluded: Array[RID]) -> float:
	var query := PhysicsPointQueryParameters2D.new()
	query.collision_mask = 1
	query.exclude = excluded
	query.collide_with_areas = false
	query.position = surface + direction * 0.5
	for step in 256:
		if get_world_2d().direct_space_state.intersect_point(query, 1).is_empty():
			return query.position.y - direction.y
		query.position += direction * 2.0
	return surface.y


func _build_grid() -> void:
	_clear_grid()
	if orientation == Layout.ROWS:
		var y := _floor_y - floor_inset
		while y - row_thickness * 0.5 > _ceiling_y:
			_add_beam(Rect2(_span.position.x, y - row_thickness * 0.5, _span.size.x, row_thickness))
			y -= maxf(row_spacing, row_thickness + 200.0)
	else:
		var target_spacing := phase_two_column_spacing if boss.is_phase_two else column_spacing
		var count := maxi(1, ceili(_span.size.x / maxf(target_spacing, column_thickness + 96.0)))
		var spacing := _span.size.x / float(count)
		var shift := 0.5 if shift_columns_between_pulses and _pulse % 2 == 1 else 0.0
		for i in count:
			var x := _span.position.x + (float(i) + 0.5 + shift) * spacing
			if x - column_thickness * 0.5 < _span.end.x:
				_add_beam(Rect2(x - column_thickness * 0.5, _ceiling_y, column_thickness, _floor_y - _ceiling_y))


func _add_beam(rect: Rect2) -> void:
	var container := Node2D.new()
	add_child(container)
	_containers.append(container)
	var horizontal := orientation == Layout.ROWS
	var thickness := rect.size.y if horizontal else rect.size.x
	var start := Vector2(rect.position.x, rect.get_center().y) if horizontal else Vector2(rect.get_center().x, rect.position.y)
	var end_at := Vector2(rect.end.x, rect.get_center().y) if horizontal else Vector2(rect.get_center().x, rect.end.y)
	var glow := _line(container, start, end_at, thickness + 18.0, BEAM_TINT)
	glow.modulate.a = 0.06
	_glows.append(glow)
	var beam := _line(container, start, end_at, thickness, BEAM_TINT)
	beam.modulate.a = 0.1
	_beams.append(beam)
	var core := _line(container, start, end_at, 8.0, CORE_TINT)
	core.visible = false
	_cores.append(core)
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = false
	area.monitorable = false
	area.position = rect.get_center()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	area.add_child(shape)
	area.body_entered.connect(_on_body_entered)
	container.add_child(area)
	_areas.append(area)


func _line(parent: Node2D, from: Vector2, to: Vector2, width: float, color: Color) -> Line2D:
	var line := Line2D.new()
	line.points = PackedVector2Array([from, to])
	line.width = width
	line.default_color = color
	parent.add_child(line)
	return line


func _on_body_entered(body: Node2D) -> void:
	if _firing and not finished and body.is_in_group("player"):
		# A continuous room laser is a positioning test, not a projectile parry.
		# Dash immunity still works while crossing a narrow vertical column.
		body.take_damage(damage, true)


func _disarm() -> void:
	_firing = false
	for area in _areas:
		area.set_deferred("monitoring", false)
	for core in _cores:
		core.visible = false
	for beam in _beams:
		beam.modulate.a = 0.1
	for glow in _glows:
		glow.modulate.a = 0.06


func _clear_grid() -> void:
	_disarm()
	for container in _containers:
		container.visible = false
		container.queue_free()
	_containers.clear()
	_areas.clear()
	_beams.clear()
	_cores.clear()
	_glows.clear()


func end() -> void:
	visible = false
	_clear_grid()
	super.end()
