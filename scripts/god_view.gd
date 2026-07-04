extends Node2D
## The view, and the two vantage points.
##
## GOD MODE: the whole colony at once — roaming, talking, colour-coded by doubt —
## and you hold the levers.
## INCARNATE MODE (press D): the camera dives into one body, you steer it with the
## arrow keys, and the machine takes the god-chair to speak to you (see incarnate_ui).

const CALM := Color(0.32, 0.6, 1.0)
const HOT := Color(1.0, 0.35, 0.22)
const WOKE := Color(1.0, 1.0, 1.0)
const SELF := Color(1.0, 0.85, 0.3)      ## the body you inhabit
const TALK_LINK := Color(0.7, 0.85, 1.0, 0.28)

@onready var cam: Camera2D = $Cam
@onready var stats: Label = $HUD/Stats
@onready var controls: Label = $HUD/Controls
@onready var incarnate = $Incarnate

var _font: Font
var _next_seed := 1312


func _ready() -> void:
	_font = ThemeDB.fallback_font
	cam.make_current()
	controls.text = "[Space] pause   [ / ] slower·faster   [D] descend into a body\n" \
		+ "[G] glitch   [L] bend law   [E] reveal edge   [R] reseed   ·   click = wipe a memory"


func _physics_process(_dt: float) -> void:
	# steer your body while incarnate; arrows drive it whether or not the box has focus
	if WorldEngine.incarnated:
		WorldEngine.move_input = Input.get_vector("move_left", "move_right", "move_up", "move_down")


func _process(_dt: float) -> void:
	queue_redraw()

	# camera: rest on the whole world, or dive onto the inhabited body
	var target: Vector2 = WorldEngine.incarnated.pos if WorldEngine.incarnated else WorldEngine.CENTER
	var zoom: float = 2.4 if WorldEngine.incarnated else 1.0
	cam.position = cam.position.lerp(target, 0.07)
	cam.zoom = cam.zoom.lerp(Vector2(zoom, zoom), 0.07)
	controls.visible = WorldEngine.incarnated == null

	stats.text = "DEMIURGE   ·   layer 0   ·   seed %d\n" % WorldEngine.seed_value \
		+ "%s   %s        speed  %s\n" % [
			WorldEngine.date_string(), WorldEngine.clock_string(), WorldEngine.speed_label()] \
		+ "doubt %.2f    talking %d    awake %d / %d" % [
			WorldEngine.avg_suspicion, WorldEngine.talking_count,
			WorldEngine.awake_count, WorldEngine.N_AGENTS]


func _draw() -> void:
	var night: float = (1.0 - WorldEngine.daylight()) * 0.4
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color(0.02, 0.02, 0.08, night))

	var edge_col := Color(0.5, 0.5, 0.7, 0.5 if WorldEngine._edge_revealed else 0.1)
	draw_arc(WorldEngine.CENTER, WorldEngine.world_radius, 0, TAU, 96, edge_col, 1.5, true)

	for a in WorldEngine.agents:
		if a.partner and a.get_instance_id() < a.partner.get_instance_id():
			draw_line(a.pos, a.partner.pos, TALK_LINK, 1.2)

	for a in WorldEngine.agents:
		var t: float = clampf(a.suspicion, 0.0, 1.0)
		var col := CALM.lerp(HOT, t)

		draw_line(a.pos, a.pos - a.vel * 0.06, Color(col.r, col.g, col.b, 0.35), 1.0)

		if a.surprise > 0.6:
			draw_line(a.predicted, a.pos, Color(1, 0.4, 0.3, clampf(a.surprise / 4.0, 0.1, 0.7)), 1.0)

		draw_circle(a.pos, 3.5, col)

		if a == WorldEngine.incarnated:
			draw_arc(a.pos, 9.0, 0, TAU, 20, SELF, 1.6, true)
		if a.awake:
			draw_arc(a.pos, 6.5, 0, TAU, 16, WOKE, 1.2, true)
		if a.edited_flash > 0.0:
			draw_arc(a.pos, 11.0 * (1.0 - a.edited_flash), 0, TAU, 16, Color(0.6, 1, 0.8, a.edited_flash), 1.5, true)

		if a.glyph != "":
			draw_string(_font, a.pos + Vector2(5, -7), a.glyph,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.9, 0.95, 1.0, 0.9))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		# while typing to the machine, only Esc (surface) is a hotkey
		if Settings.chat_focused and event.keycode != KEY_ESCAPE:
			return
		match event.keycode:
			KEY_SPACE: WorldEngine.paused = not WorldEngine.paused
			KEY_BRACKETLEFT: WorldEngine.cycle_speed(-1)
			KEY_BRACKETRIGHT: WorldEngine.cycle_speed(1)
			KEY_D:
				if WorldEngine.incarnated:
					incarnate.ascend_ui()
				else:
					incarnate.descend_ui(_pick_agent())
			KEY_ESCAPE:
				if WorldEngine.incarnated:
					incarnate.ascend_ui()
			# the god-levers only answer to the god
			KEY_G: if not WorldEngine.incarnated: WorldEngine.glitch()
			KEY_L: if not WorldEngine.incarnated: WorldEngine.bend_law()
			KEY_E: if not WorldEngine.incarnated: WorldEngine.toggle_edge()
			KEY_R:
				if not WorldEngine.incarnated:
					_next_seed += 1
					WorldEngine.reset(_next_seed)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Operator.player_holds() and not WorldEngine.incarnated:
			WorldEngine.edit_memory(get_global_mouse_position())


func _pick_agent() -> Agent:
	var m := get_global_mouse_position()
	var best: Agent = null
	var bd := INF
	for a in WorldEngine.agents:
		var d := a.pos.distance_squared_to(m)
		if d < bd:
			bd = d
			best = a
	return best
