class_name LLMClient
extends Node
## Streaming OpenAI-compatible chat client (SSE) built on HTTPClient.
## Serial queue, 429/5xx exponential backoff, delta callbacks for
## word-by-word delivery. Works with Cerebras, OpenAI, Groq, llama.cpp…

var _busy := false
var _queue: Array = []


## Non-streaming convenience: cb(text: String, err: String), err "" on success.
func chat(messages: Array, cb: Callable) -> void:
	chat_stream(messages, Callable(), cb)


## Streaming: on_delta(text_so_far) fires as tokens arrive; cb(final, err) at end.
func chat_stream(messages: Array, on_delta: Callable, cb: Callable) -> void:
	_queue.append([messages, on_delta, cb])
	_pump()


func _pump() -> void:
	if _busy or _queue.is_empty():
		return
	_busy = true
	_run_item(_queue.pop_front())


func _run_item(item: Array) -> void:
	var text := ""
	var err := ""
	for attempt in range(4):
		var res: Array = await _attempt_stream(item[0], item[1])
		text = res[0]
		err = res[1]
		var retryable: bool = res[2]
		if err == "" or not retryable or attempt == 3:
			break
		# Rate limits and hiccups get a patient retry — waiting is the point.
		await get_tree().create_timer(2.5 * pow(2.0, attempt)).timeout
	_busy = false
	item[2].call(text, err)
	_pump()


## Returns [text, err, retryable]
func _attempt_stream(messages: Array, on_delta: Callable) -> Array:
	var base: String = Settings.base_url.strip_edges().rstrip("/")
	var use_tls := base.begins_with("https://")
	var rest := base.trim_prefix("https://").trim_prefix("http://")
	var slash := rest.find("/")
	var host := rest if slash < 0 else rest.substr(0, slash)
	var path := "" if slash < 0 else rest.substr(slash)
	var port := 443 if use_tls else 80
	if ":" in host:
		var hp := host.split(":")
		host = hp[0]
		port = int(hp[1])

	var client := HTTPClient.new()
	var e := client.connect_to_host(host, port, TLSOptions.client() if use_tls else null)
	if e != OK:
		return ["", "connect failed (%d)" % e, true]
	while client.get_status() == HTTPClient.STATUS_CONNECTING \
			or client.get_status() == HTTPClient.STATUS_RESOLVING:
		client.poll()
		await get_tree().process_frame
	if client.get_status() != HTTPClient.STATUS_CONNECTED:
		return ["", "cannot reach %s — check base URL / connection" % host, true]

	var headers := [
		"Content-Type: application/json",
		"Authorization: Bearer " + Settings.api_key,
		"Accept: text/event-stream",
	]
	# Generous budget: reasoning models burn hidden thinking tokens first.
	var body := JSON.stringify({
		"model": Settings.model,
		"messages": messages,
		"temperature": 0.85,
		"max_tokens": 4000,
		"stream": true,
	})
	e = client.request(HTTPClient.METHOD_POST, path + "/chat/completions",
			PackedStringArray(headers), body)
	if e != OK:
		return ["", "request failed (%d)" % e, true]
	while client.get_status() == HTTPClient.STATUS_REQUESTING:
		client.poll()
		await get_tree().process_frame

	if client.get_status() != HTTPClient.STATUS_BODY \
			and client.get_status() != HTTPClient.STATUS_CONNECTED:
		return ["", "no response (status %d)" % client.get_status(), true]

	var code := client.get_response_code()
	var line_buf := PackedByteArray()
	var raw_err := PackedByteArray()
	var full := ""
	while client.get_status() == HTTPClient.STATUS_BODY:
		client.poll()
		var chunk := client.read_response_body_chunk()
		if chunk.size() == 0:
			await get_tree().process_frame
			continue
		if code < 200 or code >= 300:
			raw_err.append_array(chunk)
			continue
		line_buf.append_array(chunk)
		var nl := line_buf.find(10)
		while nl >= 0:
			var line := line_buf.slice(0, nl).get_string_from_utf8().strip_edges()
			line_buf = line_buf.slice(nl + 1)
			nl = line_buf.find(10)
			if not line.begins_with("data:"):
				continue
			var payload := line.substr(5).strip_edges()
			if payload == "" or payload == "[DONE]":
				continue
			var data = JSON.parse_string(payload)
			if typeof(data) != TYPE_DICTIONARY or not data.has("choices"):
				continue
			var choices: Array = data["choices"]
			if choices.is_empty():
				continue
			var delta = choices[0].get("delta", {})
			if typeof(delta) == TYPE_DICTIONARY and delta.get("content") != null:
				full += str(delta["content"])
				if on_delta.is_valid():
					on_delta.call(full)
	client.close()

	if code == 429 or code >= 500:
		return ["", "API busy (%d)" % code, true]
	if code < 200 or code >= 300:
		return ["", "API error %d: %s" % [code, raw_err.get_string_from_utf8().left(300)], false]
	if full.strip_edges() == "":
		return ["", "empty reply — the model thought and said nothing", false]
	return [full, "", false]
