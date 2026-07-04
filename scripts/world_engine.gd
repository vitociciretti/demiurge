extends Node
## The substrate. A deterministic, seeded, fixed-timestep world with its own
## calendar and a playback speed you control.
##
## Invariants, defended by every constant:
##   * REPRODUCIBLE — seeded RNG + fixed step. Same seed, same world. Enables rewind.
##   * RIGGABLE     — anomalies are injected on top of the physics ("seams").
##
## The inhabitants live a small social life: they roam, cluster, and stop to talk,
## and the whole thing runs on a clock that starts at 00.00.0000 and that you can
## fast-forward.

signal reset_done

const N_AGENTS := 90
const DT := 1.0 / 60.0
const CENTER := Vector2(640, 360)

# --- time ---
const TICKS_PER_DAY := 120           ## 2 real seconds per world-day at 1x
const SPEEDS := [0.5, 1, 2, 5, 10, 25, 50, 100]
const MOVE_ACCEL := 900.0            ## how hard you can push your body when incarnate

# --- motion (boids-ish social steering) ---
const NEIGHBOR_R := 64.0
const SEPARATION_R := 17.0
const COHESION := 0.8
const ALIGN := 1.4
const SEPARATION := 900.0
const WANDER := 26.0
const K_CENTER := 0.9                 ## the "law": a gentle pull toward the middle
const DAMPING := 0.90
const MAX_SPEED := 78.0
const NOISE := 2.5                    ## private jitter — MUST stay uncorrelated
const SURPRISE_SCALE := 3.0

# --- conversations ---
const TALK_R := 22.0
const TALK_PULL := 6.0                ## partners hold station near each other
const GOSSIP := 0.02                  ## how fast talkers converge on shared doubt
const GLYPHS := ["…", "!", "?", "~", "♪", "◦", "☼", "✦", "♥", "∴"]

# --- epistemics ---
const K_GAIN := 0.012
const K_CONTAGION := 0.05
const CONTAGION_R := 44.0
const SUSPICION_DECAY := 0.9985
const BASELINE_LERP := 0.02

# --- world state ---
var agents: Array[Agent] = []
var tick_count := 0
var paused := false
var speed_idx := 2                    ## default 2x
var _tick_accum := 0.0                ## fractional-speed carry
var seed_value := 1312
var world_radius := 320.0
var rng := RandomNumberGenerator.new()

# --- incarnation (Incarnate mode) ---
var incarnated: Agent = null          ## the body you're currently living inside
var move_input := Vector2.ZERO        ## your steering while incarnate

# --- live diagnostics ---
var pop_surprise := 0.0
var pop_baseline := 0.0
var avg_suspicion := 0.0
var awake_count := 0
var talking_count := 0

# --- transient seam effects ---
var _law_bend_ticks := 0
var _do_glitch := false
var _edge_revealed := false

# --- rewind history for the déjà-vu glitch ---
const HISTORY := 220
const GLITCH_REWIND := 150
var _snapshots: Array[PackedFloat32Array] = []


func _ready() -> void:
	reset(seed_value)


func reset(new_seed: int) -> void:
	seed_value = new_seed
	rng.seed = new_seed
	tick_count = 0
	paused = false
	world_radius = 320.0
	_edge_revealed = false
	_law_bend_ticks = 0
	_do_glitch = false
	_snapshots.clear()
	agents.clear()
	for i in N_AGENTS:
		var a := Agent.new()
		var ang := rng.randf() * TAU
		var r := sqrt(rng.randf()) * world_radius * 0.8
		a.pos = CENTER + Vector2.RIGHT.rotated(ang) * r
		a.vel = Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(10, 40)
		a.wander = rng.randf() * TAU
		a.talk_cd = rng.randf_range(0, TICKS_PER_DAY)
		agents.append(a)
	pop_baseline = 0.0
	reset_done.emit()


func _physics_process(_delta: float) -> void:
	if paused:
		return
	# accumulate fractional speed: 0.5x ticks every other frame, 100x runs 100/frame
	_tick_accum += SPEEDS[speed_idx]
	while _tick_accum >= 1.0:
		tick()
		_tick_accum -= 1.0


func tick() -> void:
	tick_count += 1

	for a in agents:
		a.predict(DT)

	if _do_glitch and _snapshots.size() > GLITCH_REWIND:
		_apply_glitch()
		_do_glitch = false
	else:
		_integrate()

	for a in agents:
		a.observe(SURPRISE_SCALE)

	_socialize()
	_update_minds()
	_push_snapshot()


func _integrate() -> void:
	var centering := K_CENTER
	if _law_bend_ticks > 0:
		centering = -K_CENTER * 3.0   # the law you trusted, briefly thrown into reverse
		_law_bend_ticks -= 1

	for i in agents.size():
		var a := agents[i]

		# the body you're living inside: you steer it directly
		if a == incarnated:
			a.vel = ((a.vel + move_input * MOVE_ACCEL * DT) * 0.9).limit_length(MAX_SPEED * 1.15)
			a.pos += a.vel * DT
			if _edge_revealed:
				var eo := a.pos - CENTER
				if eo.length() > world_radius:
					a.pos = CENTER + eo.normalized() * world_radius
					a.vel = a.vel.bounce(eo.normalized())
			continue

		# if mid-conversation, linger near your partner but still sway, not freeze
		if a.talking():
			a.wander += rng.randf_range(-0.5, 0.5)
			var pull := (a.partner.pos - a.pos) * TALK_PULL
			pull += Vector2.RIGHT.rotated(a.wander) * (WANDER * 0.4)
			a.vel = (a.vel + pull * DT) * 0.8
			a.pos += a.vel * DT
			continue

		# --- boids: cohesion + alignment + separation over local neighbours ---
		var com := Vector2.ZERO
		var avg_vel := Vector2.ZERO
		var sep := Vector2.ZERO
		var n := 0
		for j in agents.size():
			if i == j:
				continue
			var d: Vector2 = agents[j].pos - a.pos
			var dist2 := d.length_squared()
			if dist2 < NEIGHBOR_R * NEIGHBOR_R:
				com += agents[j].pos
				avg_vel += agents[j].vel
				n += 1
				if dist2 < SEPARATION_R * SEPARATION_R and dist2 > 0.01:
					sep -= d / dist2

		var force := Vector2.ZERO
		if n > 0:
			force += ((com / n) - a.pos) * COHESION
			force += ((avg_vel / n) - a.vel) * ALIGN
			force += sep * SEPARATION

		# wander: a slowly turning private impulse
		a.wander += rng.randf_range(-0.6, 0.6)
		force += Vector2.RIGHT.rotated(a.wander) * WANDER

		# the law: a gentle pull to the middle (inverted while a seam bends it)
		force += (CENTER - a.pos) * centering

		# private, uncorrelated jitter
		force += Vector2(rng.randf_range(-NOISE, NOISE), rng.randf_range(-NOISE, NOISE))

		a.vel = ((a.vel + force * DT) * DAMPING).limit_length(MAX_SPEED)
		a.pos += a.vel * DT

		# the edge of the world: a wall closer than the physics implies
		if _edge_revealed:
			var off := a.pos - CENTER
			if off.length() > world_radius:
				a.pos = CENTER + off.normalized() * world_radius
				a.vel = a.vel.bounce(off.normalized())


func _apply_glitch() -> void:
	var snap := _snapshots[_snapshots.size() - GLITCH_REWIND]
	for i in agents.size():
		agents[i].pos = Vector2(snap[i * 4], snap[i * 4 + 1])
		agents[i].vel = Vector2(snap[i * 4 + 2], snap[i * 4 + 3])
	Operator.log_edit("rewound reality %d ticks (déjà vu)" % GLITCH_REWIND)


## Life: strangers who drift close stop and talk; talkers gossip (converge on
## shared doubt) and eventually part ways with a cooldown before the next chat.
func _socialize() -> void:
	talking_count = 0
	# pair up free agents that are close enough
	for i in agents.size():
		var a := agents[i]
		if a.talking() or a == incarnated:
			continue
		if a.talk_cd > 0.0:
			a.talk_cd -= 1.0
			continue
		for j in range(i + 1, agents.size()):
			var b := agents[j]
			if b.talking() or b.talk_cd > 0.0 or b == incarnated:
				continue
			if a.pos.distance_squared_to(b.pos) < TALK_R * TALK_R:
				a.partner = b
				b.partner = a
				var dur := rng.randf_range(0.4, 1.6) * TICKS_PER_DAY
				a.talk_time = dur
				b.talk_time = dur
				var g: String = GLYPHS[rng.randi() % GLYPHS.size()]
				a.glyph = g
				b.glyph = GLYPHS[rng.randi() % GLYPHS.size()]
				break

	# progress ongoing conversations
	for a in agents:
		if not a.talking():
			continue
		talking_count += 1
		var mean := (a.suspicion + a.partner.suspicion) * 0.5
		a.suspicion = lerpf(a.suspicion, mean, GOSSIP)
		# occasionally change what you're "saying"
		if rng.randf() < 0.02:
			a.glyph = GLYPHS[rng.randi() % GLYPHS.size()]
		a.talk_time -= 1.0
		if a.talk_time <= 0.0:
			a.partner = null
			a.glyph = ""
			a.talk_cd = rng.randf_range(0.4, 2.0) * TICKS_PER_DAY


func _update_minds() -> void:
	var total := 0.0
	for a in agents:
		total += a.surprise
	pop_surprise = total / agents.size()
	pop_baseline += BASELINE_LERP * (pop_surprise - pop_baseline)
	var excess: float = maxf(0.0, pop_surprise - pop_baseline)

	var susp_total := 0.0
	awake_count = 0
	for a in agents:
		a.suspicion += K_GAIN * excess * a.surprise
		a.suspicion *= SUSPICION_DECAY
		if a.edited_flash > 0.0:
			a.edited_flash = maxf(0.0, a.edited_flash - DT)
		if a.suspicion >= Agent.WAKE:
			a.awake = true
		if a.awake:
			awake_count += 1
		susp_total += a.suspicion
	avg_suspicion = susp_total / agents.size()

	_spread_contagion()


func _spread_contagion() -> void:
	for i in agents.size():
		var a := agents[i]
		var strongest := 0.0
		for j in agents.size():
			if i == j:
				continue
			var b := agents[j]
			if b.suspicion > strongest and a.pos.distance_squared_to(b.pos) < CONTAGION_R * CONTAGION_R:
				strongest = b.suspicion
		if strongest > a.suspicion:
			a.suspicion += K_CONTAGION * (strongest - a.suspicion) * DT


func _push_snapshot() -> void:
	var snap := PackedFloat32Array()
	snap.resize(agents.size() * 4)
	for i in agents.size():
		snap[i * 4] = agents[i].pos.x
		snap[i * 4 + 1] = agents[i].pos.y
		snap[i * 4 + 2] = agents[i].vel.x
		snap[i * 4 + 3] = agents[i].vel.y
	_snapshots.append(snap)
	if _snapshots.size() > HISTORY:
		_snapshots.pop_front()


# ============================================================================
#  TIME
# ============================================================================

func speed_mult() -> int:
	return SPEEDS[speed_idx]

func cycle_speed(dir: int) -> void:
	speed_idx = clampi(speed_idx + dir, 0, SPEEDS.size() - 1)

func speed_label() -> String:
	if paused:
		return "paused"
	var s: float = SPEEDS[speed_idx]
	return ("%.1fx" % s) if s < 1.0 else ("%dx" % int(s))

func world_days() -> int:
	return tick_count / TICKS_PER_DAY

## The world's own calendar, counting up from creation at 00.00.0000.
func date_string() -> String:
	var total := world_days()
	var d := total % 30
	var m := (total / 30) % 12
	var y := total / 360
	return "%02d.%02d.%04d" % [d, m, y]

func clock_string() -> String:
	var mins := int(float(tick_count % TICKS_PER_DAY) / TICKS_PER_DAY * 1440.0)
	return "%02d:%02d" % [mins / 60, mins % 60]

## 0 at midnight, 1 at noon — drives the day/night wash.
func daylight() -> float:
	var frac := float(tick_count % TICKS_PER_DAY) / TICKS_PER_DAY
	return 0.5 - 0.5 * cos(frac * TAU)


# ============================================================================
#  INCARNATION — descend into a body; the machine takes the god-chair
# ============================================================================

func descend(a: Agent) -> void:
	incarnated = a
	a.partner = null          # a chat can't survive you moving in
	a.glyph = ""
	move_input = Vector2.ZERO
	Operator.holder = Operator.Holder.MACHINE

func ascend() -> void:
	incarnated = null
	move_input = Vector2.ZERO
	Operator.holder = Operator.Holder.PLAYER


# ============================================================================
#  SEAMS — the creator's levers
# ============================================================================

func glitch() -> void:
	_do_glitch = true

func bend_law(ticks: int = 45) -> void:
	_law_bend_ticks = ticks
	Operator.log_edit("inverted gravity for %d ticks" % ticks)

func toggle_edge() -> void:
	_edge_revealed = not _edge_revealed
	world_radius = 230.0 if _edge_revealed else 320.0
	Operator.log_edit("edge of the world " + ("revealed" if _edge_revealed else "hidden"))

func edit_memory(world_pos: Vector2) -> void:
	var nearest: Agent = null
	var best := 28.0 * 28.0
	for a in agents:
		var d2 := a.pos.distance_squared_to(world_pos)
		if d2 < best:
			best = d2
			nearest = a
	if nearest:
		nearest.suspicion = 0.0
		nearest.awake = false
		nearest.edited_flash = 0.6
		Operator.log_edit("wiped an inhabitant's memory")
