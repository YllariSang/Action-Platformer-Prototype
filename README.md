# Action-Platformer-Prototype
---
Made in the Godot Engine 4.7 - Stable. 2D Action Platformer Prototype. A school project for the subject Game Development in the course of BSIT 3rd Year 2nd Semester. This is a 2D game and will stay 2D.

> **Development notes:** see [AGENTS.md](AGENTS.md) for the project conventions that agents and contributors are expected to follow.

---

## GAME PROTOTYPE CONTENT:

### Controls:
| Action | Key |
| --- | --- |
| Move | `A` / `D` |
| Jump (double jump, wall jump) | `Space` |
| Dash (i-frames) | `Left Shift` |
| Parry | `Right Mouse` |
| Shoot / charge Railgun | `Left Mouse` (hold) |
| Heal (2 Sparks) | `Q` (hold) |
| Restart | `R` |

### Mechanics:
- PARRYING!??!11!1!!
- Dash with I-Frames
- Wall dash, slide, and jump
- Shooting Kirklets
- Bullet jumping
- 5 HP, no passive regeneration
- Healing costs 2 Sparks, so parrying is your only recovery

### Template areas
Three test areas, all runnable on their own (**Run Current Scene**, F6, from the editor):

- **`Scenes/test_lab.tscn` — enemy lab.** Start at the left and work right. Zone 1 is the dummy for learning the parry window, zone 2 is the melee enemy's telegraphed dash (stand on the step and bait it from above — it should now miss), zone 3 is a wall-jump / slide / dash shaft, zone 4 is the flier, with its 800px leash marked on the floor.
- **`Scenes/boss_arena.tscn` — a full boss fight.** 1400×700, deliberately larger than the 1152×648 viewport so positioning matters. Walk right into the trigger to start. This is also the reusable arena: drop `boss.tscn` and an `Arena` node into any level and the fight works.
- **`Scenes/ricochet_arena.tscn` — Ricochet, a close-range charge boss.** Walk right to start in the Rebound Pit. Direct charges and bank shots run at 1050 / 1000px/s; a cyan pursuit charge steers toward airborne players and re-aims its rebounds. Parry these to interrupt the sequence, deal 30 damage (45 at full Sparks), earn Sparks and open a 1.35s blue punish window after landing. A red double-chevron rush runs at 1800px/s, ignores parries and their grace window, and ends at the first wall; dash i-frames still protect you. The boss can also rise to the ceiling, hang above the player, and plunge down. That body cannot be parried, but its two outward floor shockwaves can: they grant Sparks and reflect for 15 boss damage at full Sparks. Ordinary charges that hit the ceiling above the player can become plunges too. Interrupted aerial attacks make a quick harmless recovery plunge before the punish timer starts. At half health charges gain speed and a bounce. At 35% HP they gain another 1.6× speed, faster wind-ups and rebounds, and an extra bounce. Cues are visual; no attack labels or background instructions are shown.

`Scenes/main.tscn` includes Ricochet's room: from spawn, follow the floor to the right past the dummy and along the orange bridge. Walking inside the Rebound Pit closes its entrance and starts the fight. The original platforming route and bullet boss remain in place. Both Ricochet entry points instance `Scenes/ricochet_room.tscn` and share the same encounter.

Both bosses pan and zoom out to fit their fight space for the whole encounter, including window resizing and heal focus. The bullet boss in `main.tscn` uses `BulletCameraBounds` to include the entry route and lower platform; its original attack bounds remain separate. The camera returns to player follow when the fight ends.

### Bosses
A boss is **a list of attack patterns**, not a hardcoded state machine. Each attack is its own small scene in `Scripts/patterns/` — a duration, a weight, a phase, a boss tint, and a `tick()`. The boss instantiates one per use and drives it, so **a new attack is a new file** rather than a new branch in the boss script.

The bullet boss has seven patterns: **Spiral**, **Spread**, **Volley**, **Sweep**, **Shotgun**, **Horizontal Laser** and **Vertical Laser**. Horizontal rows stay on for 0.5s: jump over the low row, since a 0.2s dash does not last through it. Vertical columns leave safe gaps to hold or dash between, and stay active for 1s. In phase two the horizontal grid pulses twice, while the vertical grid shifts its columns between two pulses. Both use visual wind-ups and ignore parries. The grid measures the real floor and ceiling; main supplies a separate `FloorAttackBounds` for this new attack, so neither the old bullet arena nor camera padding defines its floor.

The bullet boss enrages at 30% HP. While enraged, it also fires aimed, parryable single bullets every 0.6 game seconds while a laser pulse is active. Each pulse starts with a shot; wind-ups and punish windows do not fire support shots. Tune `phase_two_bullet_interval` on either laser pattern. These bullets use the boss's normal muzzle clearance and phase-two speed multiplier.

The boss picks from them by **weight and useful range, and never repeats one twice running** — a coin flip has no rhythm, and a fight is memorable because of the order its attacks arrive in. Arena-shaped attacks are skipped when the player is outside that arena, and the shotgun becomes much more likely up close. Phase two doesn't swap the set: it adds `phase = 2` patterns, speeds up the ones already there, and repositions the boss.

The beat is **attack → punish window → reposition → attack**, and that punish window is the main thing to tune if the fight feels unfair. The death cinematic is skippable with any combat input.

### MAIN GAMEPLAY LOOOOOOOOOOOOOOOOPPPPP:
- Game will revolve around using parry to accumulate ammo called "Spark", said ammo has a maximum capacity of 6/6 and can be utilized in different ways. Normal shots costs 1/6, railgun costs 3/6, healing costs 2/6, reflecting enemy projectiles can be done while performing a parry in 6/6.

The game is hard, very much like a metroidvania if I make more levels but I want to focus on boss battles only, we will see the direction.

### Health &amp; Sparks:
You have 5 HP and nothing regenerates on its own. An open parry blocks ordinary attacks; Ricochet's red rush and attacking plunge explicitly bypass it and grant no Sparks. A hit taken during parry recovery costs double, and a dash i-frame cancels any hit outright, including those body attacks. The plunge's shockwaves remain parryable. Spending 2 Sparks restores 1 HP, which means every parry is either offence or survival — you cannot do both from the same Spark.

A successful parry also grants 0.15s of damage immunity after the guard closes, so neighboring pellets in a spray cannot immediately graze you. This window follows game time through hit-stop and grants no additional Sparks; a missed parry still leaves you vulnerable during recovery. Tune `parry_success_invuln_time` on the player in the inspector.

Healing is a **hold**, not a tap. `Q` roots you in place for 0.6s, and you cannot parry, dash, or shoot through it. That is deliberate: a tap would be an instant 1 HP for the same 2 Sparks a parry pays, with no timing to get right, which quietly made the parry pointless. Sparks are charged on *completion*, so letting go costs only the time and the standing-still. You can press `Q` while already running and the channel starts anyway — the commitment is the hold, not standing still first. Letting go of `Q` cancels it, and so does pressing a direction *after* the channel is under way, or taking a hit. You have to find a gap, and you cannot heal into the i-frames a hit just granted you. If you press `Q` at full health, or short on Sparks, you are told once; hold it as long as you like and the message does not repeat until you let go.

The camera closes in slowly while the channel runs, and lets go with a brief white flash on the screen whenever it ends — finished, steered away, or interrupted. It is punctuation, not a spotlight: the zoom is a walk you watch happen, and the flash is short enough to read without looking through.

### HUD:
Health and Sparks are shown on a fixed screen-space HUD in the top-left, not above the player. Red pips are HP, amber pips are Sparks, and the `[Q] HEAL 2` hint in the top-right lights up green whenever a heal is actually affordable.

### Weapons:
A normal shot costs 1 Spark for 15 damage. The railgun is a 1.0s hold costing 3 Sparks for 60 damage and punching through up to 3 targets, so it is 20 damage per Spark against the normal shot's 15. It used to be 45, which was exactly 15 per Spark too, so three normal shots matched it for the same cost and there was never a reason to charge. A wall still stops it.

### Enemy aggro:
Regular enemies are leashed. Past `aggro_range` they give up: no chase, no telegraphed dash, no live hitbox, and a flier stops shooting mid-burst. They drain out to a grey tint, trudge back to the spawn point, and re-engage the moment you come back into range. Backing off after a dash windup cancels the attack, but a dash that is already in flight still lands — the leash is not a free escape button. The boss is not leashed; it is a set piece.

### Art pipeline:
The player uses the owner-supplied one-frame Aseprite placeholder poses in `Assets/`; the `.ase` files are the editable sources and matching 64×64 PNGs are the Godot runtime textures. Their black source strokes are exported as white alpha masks so charge, recovery, dash, heal, and damage feedback can tint them without clipping or disappearing against the dark levels. Other entities still use `icon.svg` as their placeholder.

The player keeps locomotion readable while using weapons: the full-body `shoot` and `Railgun` poses appear only when firing or charging from a grounded standstill. Running, jumping, and falling retain their movement pose while the existing glow, projectile, recoil, flash, and camera kick carry the weapon feedback. Hit flashes still run through `Shaders/feedback_flash.gdshader` via `SpriteFeedback`, independently of the underlying state tint.
