class_name SyncClient
extends Node
## HTTP save-sync client sketch for the future ero-game server.
## Contract: docs/runtime/save-sync-api.md. Plain HTTP is accepted for now; HTTPS later.
##
## Conflict model: optimistic concurrency on `revision`. A push sends `base_revision`
## (the server revision this save was derived from); the server answers 409 with its
## current header when someone else pushed in between.

signal completed(op: String, ok: bool, status: int, body: Variant)
signal conflict(slot: String, server_header: Dictionary)

const API_PREFIX := "/v1"

var base_url := ""
var token := ""
var device_id := ""
## slot -> last server revision we synced with
var known_revisions := {}


func configure(p_base_url: String, p_token: String, p_device_id: String = "") -> void:
	base_url = p_base_url.trim_suffix("/")
	token = p_token
	device_id = p_device_id if p_device_id != "" else OS.get_unique_id()


func is_configured() -> bool:
	return base_url != ""


func headers() -> PackedStringArray:
	var h := PackedStringArray(["Content-Type: application/json", "Accept: application/json", "X-Device-Id: " + device_id])  # zh-ok: HTTP headers
	if token != "":
		h.append("Authorization: Bearer " + token)  # zh-ok: HTTP header
	return h


func url(path: String) -> String:
	return base_url + API_PREFIX + path


func _request(op: String, method: int, path: String, body: Variant = null) -> Error:
	if not is_configured():
		completed.emit(op, false, 0, "尚未配置同步服务器")
		return ERR_UNCONFIGURED
	var req := HTTPRequest.new()
	req.timeout = 15.0
	add_child(req)
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, raw: PackedByteArray):
		req.queue_free()
		var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8()) if raw.size() > 0 else null
		_on_done(op, result, code, parsed))
	var payload := "" if body == null else JSON.stringify(body)
	return req.request(url(path), headers(), method, payload)


func _on_done(op: String, result: int, code: int, body: Variant) -> void:
	var ok := result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300
	if typeof(body) == TYPE_DICTIONARY and body.has("header"):
		var h: Dictionary = body.header
		if ok:
			known_revisions[str(h.get("slot", ""))] = int(h.get("revision", 0))
		elif code == 409:
			conflict.emit(str(h.get("slot", "")), h)
	completed.emit(op, ok, code, body)


## GET /v1/saves -> {"saves": [header, ...]}
func list_remote() -> Error:
	return _request("list", HTTPClient.METHOD_GET, "/saves")


## GET /v1/saves/{slot} -> envelope
func pull(slot: String) -> Error:
	return _request("pull", HTTPClient.METHOD_GET, "/saves/%s" % slot.uri_encode())


## PUT /v1/saves/{slot} body: envelope + base_revision. 200 -> {"header": ...}; 409 -> {"header": server_header}
func push(slot: String, envelope: Dictionary) -> Error:
	var body := envelope.duplicate(true)
	body.erase("ok")
	body.base_revision = int(known_revisions.get(slot, 0))
	return _request("push", HTTPClient.METHOD_PUT, "/saves/%s" % slot.uri_encode(), body)


## DELETE /v1/saves/{slot}
func delete_remote(slot: String) -> Error:
	return _request("delete", HTTPClient.METHOD_DELETE, "/saves/%s" % slot.uri_encode())


## Pure decision helper (unit-tested): which side wins for a slot.
## Returns "push", "pull", "conflict" or "noop".
static func reconcile(local_header: Dictionary, server_header: Dictionary, last_synced_revision: int) -> String:
	if server_header.is_empty():
		return "push" if not local_header.is_empty() else "noop"
	if local_header.is_empty():
		return "pull"
	var srv := int(server_header.get("revision", 0))
	var loc := int(local_header.get("revision", 0))
	var server_moved := srv > last_synced_revision
	var local_moved := loc > last_synced_revision
	if server_moved and local_moved:
		return "conflict"
	if server_moved:
		return "pull"
	if local_moved:
		return "push"
	return "noop"
