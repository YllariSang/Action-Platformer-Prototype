extends Node2D

## The parent supplies the player, camera and result screen. The reusable room
## owns its entry trigger and closes the gate only once the player is inside.
@onready var boss: RicochetBoss = $Boss
@onready var entry_gate: StaticBody2D = $EntryGate


func _on_entry_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player") or boss.current_state != Boss.State.INACTIVE:
		return
	# The trigger sits beyond the player's full body width inside the room.
	# Defer the collision change because this signal is a physics callback.
	entry_gate.visible = true
	entry_gate.set_deferred("collision_layer", 1)
	boss.start_fight()
	$BossTrigger.queue_free()
