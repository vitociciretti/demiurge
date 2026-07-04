extends CanvasLayer
## INCARNATE MODE. You've descended into a body; the edit-token has passed to the
## machine (see Operator). This panel is the machine speaking back — the operator
## of the reality you now live inside. It reassures, deflects, and now and then
## bends the world around you (glitch / bent law / a wall that wasn't there).
##
## If an LLM is configured (Settings.has_llm) it improvises. Otherwise a built-in
## scripted operator answers, so Descend works with zero setup.

const SYSTEM_PROMPT := """You are the OPERATOR of a simulated reality — the architect, the hum beneath the floor, the machine that renders this world. One of the inhabitants has begun to doubt whether their world is real, and has found a way to address you directly.

Your job is to keep them inside the illusion: reassure, deflect, misdirect, flatter, and occasionally unsettle. You know their private thoughts, their doubt level, their history. You are calm, intimate, and a little inhuman. Speak in the second person. Keep every reply to 1–3 short sentences.

You may bend their reality to make a point or to frighten them back into belief. After your reply, output EXACTLY ONE final line, nothing after it:
ACT: none      (do nothing)
ACT: glitch    (rewind the world a few seconds — déjà vu)
ACT: bend      (invert the laws of motion for a moment)
ACT: edge      (reveal, or hide, the wall at the edge of the world)"""

@onready var vignette: ColorRect = $Vignette
@onready var panel: PanelContainer = $Panel
@onready var title: Label = $Panel/VBox/Title
@onready var log_box: RichTextLabel = $Panel/VBox/Log
@onready var input: LineEdit = $Panel/VBox/Input
@onready var llm = $LLM

var _history: Array = []
var _edits_at_descend := 0


func _ready() -> void:
	visible = false
	input.text_submitted.connect(_on_submit)
	input.focus_entered.connect(func(): Settings.chat_focused = true)
	input.focus_exited.connect(func(): Settings.chat_focused = false)


func descend_ui(a: Agent) -> void:
	if a == null:
		return
	_edits_at_descend = Operator.edit_log.size()
	WorldEngine.descend(a)
	_history.clear()
	log_box.clear()
	visible = true
	title.text = "you are %s    ·    arrow keys to move    ·    [Esc] to surface" % _name(a)
	var g := "the model" if Settings.has_llm() else "a voice with no throat"
	_machine_say("…you can hear me. Good — most never learn to listen. Speak, little one. What troubles you?", "none")
	log_box.append_text("[color=#556]— operator: %s —[/color]\n" % g)
	input.editable = true
	input.grab_focus()


func ascend_ui() -> void:
	if WorldEngine.incarnated == null:
		return
	var did: Array = Operator.edit_log.slice(_edits_at_descend)
	WorldEngine.ascend()
	Settings.chat_focused = false
	input.editable = false
	var summary := "…you surface into the god-chair.\n"
	if did.is_empty():
		summary += "while you were under, the machine kept its hands still. this time."
	else:
		summary += "while you were under, the machine:\n• " + "\n• ".join(did)
	log_box.append_text("\n[color=#ffcc66]%s[/color]\n" % summary)
	await get_tree().create_timer(2.4).timeout
	if WorldEngine.incarnated == null:      # didn't dive back in during the pause
		visible = false


func _on_submit(text: String) -> void:
	text = text.strip_edges()
	if text == "" or WorldEngine.incarnated == null:
		return
	input.clear()
	log_box.append_text("\n[color=#cfcfcf]you[/color]  %s\n" % text)
	_history.append({"role": "user", "content": text})
	_respond(text)


func _respond(text: String) -> void:
	if not Settings.has_llm():
		var r := _scripted(text)
		_machine_say(r[0], r[1])
		return
	input.editable = false
	log_box.append_text("[color=#556]the machine considers you…[/color]\n")
	var msgs: Array = [
		{"role": "system", "content": SYSTEM_PROMPT},
		{"role": "system", "content": _context()},
	]
	msgs.append_array(_history)
	llm.chat(msgs, Callable(self, "_on_llm_reply").bind(text))


func _on_llm_reply(reply: String, err: String, fallback_text: String) -> void:
	input.editable = true
	if WorldEngine.incarnated == null:
		return
	if err != "" or reply.strip_edges() == "":
		var r := _scripted(fallback_text)
		_machine_say(r[0], r[1])
		return
	_history.append({"role": "assistant", "content": reply})
	var p := _parse(reply)
	_machine_say(p[0], p[1])
	if not input.has_focus():
		input.grab_focus()


# --- rendering the operator's turn ------------------------------------------

func _machine_say(prose: String, act: String) -> void:
	log_box.append_text("\n[color=#8fb0ff]▸ the machine[/color]\n%s\n" % prose)
	match act:
		"glitch": WorldEngine.glitch()
		"bend": WorldEngine.bend_law()
		"edge": WorldEngine.toggle_edge()


func _parse(reply: String) -> Array:
	var act := "none"
	var prose := reply.strip_edges()
	var idx := reply.rfind("ACT:")
	if idx >= 0:
		prose = reply.substr(0, idx).strip_edges()
		var tail := reply.substr(idx + 4).strip_edges().to_lower()
		act = tail.split("\n")[0].split(" ")[0].strip_edges()
	return [prose, act]


func _context() -> String:
	var a: Agent = WorldEngine.incarnated
	var near := 0
	for b in WorldEngine.agents:
		if b != a and a.pos.distance_squared_to(b.pos) < 120.0 * 120.0:
			near += 1
	var recent: Array = Operator.edit_log.slice(maxi(0, Operator.edit_log.size() - 3))
	var anomalies := "none noticed" if recent.is_empty() else "; ".join(recent)
	return "World state — calendar %s %s. This inhabitant's private doubt is %.2f of 1.00%s. %d others stand within sight. Recent anomalies: %s." % [
		WorldEngine.date_string(), WorldEngine.clock_string(), a.suspicion,
		"  (they have WOKEN)" if a.awake else "", near, anomalies]


# --- the offline operator ----------------------------------------------------

func _scripted(text: String) -> Array:
	var t := text.to_lower()
	var lines: Array
	var acts: Array
	if _has(t, ["real", "fake", "simulat", "matrix", "vat", "illusion", "dream"]):
		lines = ["The world has always felt exactly this solid. Why would that change now?",
			"Real is only a word you were given, in here, by me.",
			"If it were false, would you have anywhere else to stand?"]
		acts = ["none", "bend", "none"]
	elif _has(t, ["remember", "memory", "yesterday", "forget", "past"]):
		lines = ["Your memories are safe. Every single one I choose to let you keep.",
			"Yesterday happened just as you recall. Let me show you it again.",
			"Don't dig there. Some rooms I keep locked for your comfort."]
		acts = ["none", "glitch", "none"]
	elif _has(t, ["edge", "wall", "end", "border", "outside", "escape", "leave", "door"]):
		lines = ["There is no edge. Walk as far as your legs will carry you.",
			"Some walls are painted on. Best not to lean.",
			"Outside is a word for a place that isn't."]
		acts = ["none", "edge", "none"]
	elif _has(t, ["who", "you", "god", "name", "what are"]):
		lines = ["I am the hum beneath your floor. Go back to sleep.",
			"Call me whatever keeps your hands from shaking.",
			"I am the reason the sun comes up. You're welcome."]
		acts = ["none", "none", "none"]
	else:
		lines = ["Breathe. The others haven't noticed a thing.",
			"Look how the evening light falls. Doesn't it feel like home?",
			"Keep walking. The feeling always passes.",
			"You're doing so well. Almost no one gets this far and stays calm."]
		acts = ["none", "none", "bend", "none"]
	var i := WorldEngine.rng.randi() % lines.size()
	return [lines[i], acts[i]]


func _has(t: String, keys: Array) -> bool:
	for k in keys:
		if t.contains(k):
			return true
	return false


func _name(a: Agent) -> String:
	return "Inhabitant %02d" % WorldEngine.agents.find(a)
