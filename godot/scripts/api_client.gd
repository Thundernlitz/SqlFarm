extends Node
## Lightweight HTTP client autoload for the SqlFarm v2 FastAPI backend.

const BASE_URL: String = "http://127.0.0.1:8001"

var token: String = ""


func request_json(method: int, path: String, body: Variant, callback: Callable) -> void:
	var req: HTTPRequest = HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, raw_body: PackedByteArray) -> void:
		var text: String = raw_body.get_string_from_utf8()
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS:
			callback.call(false, {"detail": "Backend unreachable (%d). Start FastAPI on %s" % [result, BASE_URL]}, 0)
			return
		var parsed: Variant = JSON.parse_string(text)
		if parsed == null:
			parsed = {"raw": text}
		var ok: bool = response_code >= 200 and response_code < 300
		callback.call(ok, parsed, response_code)
	)
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	var payload_str: String = ""
	if body != null:
		payload_str = JSON.stringify(body)
	var err: int = req.request(BASE_URL + path, headers, method, payload_str)
	if err != OK:
		req.queue_free()
		callback.call(false, {"detail": "HTTPRequest error: %d" % err}, 0)


func get_json(path: String, callback: Callable) -> void:
	request_json(HTTPClient.METHOD_GET, path, null, callback)


func post_json(path: String, body: Variant, callback: Callable) -> void:
	request_json(HTTPClient.METHOD_POST, path, body if body != null else {}, callback)


func put_json(path: String, body: Variant, callback: Callable) -> void:
	request_json(HTTPClient.METHOD_PUT, path, body if body != null else {}, callback)


func delete_json(path: String, callback: Callable) -> void:
	request_json(HTTPClient.METHOD_DELETE, path, null, callback)
