class_name SyncClient
extends Node
## HTTP save-sync client for the ero-game server (server/).
## Contract: docs/runtime/save-sync-api.md. Plain HTTP is accepted for now; HTTPS later.
## Settings (server, token, device id, last synced revisions) persist in user://sync.cfg.
##
## Conflict model: optimistic concurrency on `revision`. A push sends `base_revision`
## (the server revision this save was derived from); the server answers 409 with its
## current header when someone else pushed in between.

signal completed(op: String, ok: bool, status: int, body: Variant)
signal conflict(slot: String, server_header: Dictionary)

const API_PREFIX := "/v1"

static var config_path := "user://sync.cfg"

var base_url := ""
var token := ""
var device_id := ""
## slot -> last server revision we synced with
var known_revisions := {}


func configure(p_base_url: String, p_token: String, p_device_id: String = "") -> void:
	base_url = p_base_url.strip_edges().trim_suffix("/")
	token = p_token.strip_edges()
	device_id = p_device_id if p_device_id != "" else (device_id if device_id != "" else new_device_id())


static func new_device_id() -> String:
	var c := Crypto.new()
	return c.generate_random_bytes(8).hex_encode()


## The web build is served by the sync server itself, so the page origin is the server.
static func default_base_url() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("window.location.origin", true))
	return ""


func load_config() -> void:
	var cfg := ConfigFile.new()
	cfg.load(config_path)
	var url_v := str(cfg.get_value("sync", "base_url", ""))
	configure(url_v if url_v != "" else default_base_url(), str(cfg.get_value("sync", "token", "")), str(cfg.get_value("sync", "device_id", "")))
	known_revisions = cfg.get_value("sync", "known_revisions", {})
	if str(cfg.get_value("sync", "device_id", "")) == "":
		save_config()


func save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("sync", "base_url", base_url)
	cfg.set_value("sync", "token", token)
	cfg.set_value("sync", "device_id", device_id)
	cfg.set_value("sync", "known_revisions", known_revisions)
	cfg.save(config_path)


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
	var err := req.request(url(path), headers(), method, payload)
	if err != OK:
		req.queue_free()
		_on_done.call_deferred(op, HTTPRequest.RESULT_CANT_CONNECT, 0, null)
	return OK


func _on_done(op: String, result: int, code: int, body: Variant) -> void:
	var ok := result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300
	if typeof(body) == TYPE_DICTIONARY and body.has("header"):
		var h: Dictionary = body.header
		if ok and op != "pull":
			known_revisions[str(h.get("slot", ""))] = int(h.get("revision", 0))
			save_config()
		elif code == 409:
			conflict.emit(str(h.get("slot", "")), h)
	completed.emit(op, ok, code, body)


## Checks a pulled envelope and returns it ready for SaveManager.write_envelope, or {"error"}.
## The caller records the revision with mark_synced once the local copy is written.
static func accept_pulled(slot: String, body: Variant) -> Dictionary:
	if typeof(body) != TYPE_DICTIONARY or not body.has("header"):
		return {"error": "云端返回的存档格式错误"}
	var env: Dictionary = body.duplicate(true)
	env.erase("base_revision")
	env.erase("ok")
	if str(env.header.get("slot", "")) != slot:
		return {"error": "云端存档位不匹配"}
	var err := SaveManager.verify(env)
	if err != "":
		return {"error": err}
	return env


func mark_synced(slot: String, revision: int) -> void:
	known_revisions[slot] = revision
	save_config()


static func error_text(code: int) -> String:
	match code:
		0:
			return "无法连接服务器，请检查地址与网络。"
		401:
			return "访问令牌不正确。"
		404:
			return "服务器上没有这个存档。"
		409:
			return "云端存档已被其他设备更新。"
		422:
			return "服务器拒绝了存档（校验失败）。"
	return "服务器返回错误（%d）。" % code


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
