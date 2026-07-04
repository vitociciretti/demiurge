extends Node
## Autoload "Settings" — LLM config, movement inputs, persistence.
##
## The operator of the vat (Incarnate mode) speaks through an OpenAI-compatible
## chat endpoint. Leave api_key empty and Demiurge falls back to a built-in
## scripted operator, so Descend works with no setup. To use a real model, set
## the key in user://settings.json, or launch with env DEMIURGE_API_KEY / _MODEL
## / _BASEURL.

const SAVE_PATH := "user://settings.json"

var base_url := "https://api.cerebras.ai/v1"
var api_key := ""
var model := "zai-glm-4.7"

## Set by the dialogue box; gates body movement while you're typing.
var chat_focused := false


func _ready() -> void:
	_register_inputs()
	load_settings()
	# env overrides win — handy for launching with a key without editing files
	var k := OS.get_environment("DEMIURGE_API_KEY")
	if k != "":
		api_key = k
	var m := OS.get_environment("DEMIURGE_MODEL")
	if m != "":
		model = m
	var b := OS.get_environment("DEMIURGE_BASEURL")
	if b != "":
		base_url = b


func has_llm() -> bool:
	return api_key.strip_edges() != ""


func _register_inputs() -> void:
	# Incarnate-mode body steering. Arrow keys only — D is reserved for Descend.
	_add_key("move_up", KEY_UP)
	_add_key("move_down", KEY_DOWN)
	_add_key("move_left", KEY_LEFT)
	_add_key("move_right", KEY_RIGHT)


func _add_key(action: String, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action, ev)


func load_settings() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return
	base_url = data.get("base_url", base_url)
	api_key = data.get("api_key", api_key)
	model = data.get("model", model)
