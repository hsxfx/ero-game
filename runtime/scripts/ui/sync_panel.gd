class_name SyncPanel
extends PanelContainer
## Cloud save sync: server address and token, local vs. cloud revision per slot, upload /
## download / sync, and the keep-local / keep-cloud choice when both sides moved.

signal closed

var _url: LineEdit
var _token: LineEdit
var _status: Label
var _slots: VBoxContainer
var _conflict: VBoxContainer
var _remote := {}
var _busy := false


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 160
	offset_top = 70
	offset_right = -160
	offset_bottom = -60
	var v := UiKit.vbox(10)
	add_child(v)
	var top := UiKit.hbox()
	var t := UiKit.label("云同步", 24, UiKit.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(UiKit.button("关闭", func(): visible = false; closed.emit(), 90))
	v.add_child(top)
	v.add_child(UiKit.label("服务器地址与访问令牌只保存在本机。当前连接未加密，请只在自己信任的网络中使用。", 14, UiKit.MUTED, true))
	_url = LineEdit.new()
	_url.placeholder_text = "服务器地址，例如 http://192.168.1.10:8787"  # zh-ok: URL example
	v.add_child(_row("服务器", _url))
	_token = LineEdit.new()
	_token.secret = true
	_token.placeholder_text = "访问令牌"
	v.add_child(_row("令牌", _token))
	var actions := UiKit.hbox()
	actions.add_child(UiKit.button("保存并连接", _save_settings, 140))
	actions.add_child(UiKit.button("刷新", refresh, 90))
	v.add_child(actions)
	_status = UiKit.label("", 15, UiKit.ACCENT_2, true)
	v.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	UiKit.drag_scroll(scroll)
	var body := UiKit.vbox(10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	_conflict = UiKit.vbox(8)
	_conflict.visible = false
	body.add_child(_conflict)
	_slots = UiKit.vbox(8)
	body.add_child(_slots)


func _row(caption: String, field: Control) -> HBoxContainer:
	var h := UiKit.hbox()
	var l := UiKit.label(caption, 16, UiKit.TEXT)
	l.custom_minimum_size.x = 80
	h.add_child(l)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = UiKit.tap_h(36)
	h.add_child(field)
	return h


func open() -> void:
	visible = true
	_url.text = Game.sync.base_url
	_token.text = Game.sync.token
	_conflict.visible = false
	refresh()
	UiKit.focus_later(_token if _token.text == "" else _url)


func _save_settings() -> void:
	Game.sync.configure(_url.text, _token.text)
	Game.sync.save_config()
	refresh()


func _await_op(op: String) -> Array:
	while true:
		var r: Array = await Game.sync.completed
		if r[0] == op:
			return r
	return []


func refresh() -> void:
	if _busy:
		return
	_remote = {}
	if not Game.sync.is_configured():
		_status.text = "尚未配置同步服务器。"
		_render()
		return
	if Game.sync.token == "":
		_status.text = "请填写访问令牌（服务器启动时设定的令牌），然后点“保存并连接”。"
		_render()
		return
	_busy = true
	_status.text = "正在连接……"
	Game.sync.list_remote()
	var r := await _await_op("list")
	_busy = false
	if not r[1]:
		_status.text = SyncClient.error_text(r[2])
	else:
		for h in r[3].get("saves", []):
			_remote[str(h.get("slot", ""))] = h
		_status.text = "已连接，云端共有 %d 个存档。" % _remote.size()
	_render()


func _describe(h: Dictionary) -> String:
	if h.is_empty():
		return "无"
	return "第 %d 版 · %s · %s" % [int(h.get("revision", 0)), str(h.get("chapter", "")), UiKit.local_time(int(h.get("saved_at", 0)))]


func _render() -> void:
	UiKit.clear(_slots)
	var shown := 0
	for slot in SaveManager.PLAYER_SLOTS:
		var local := SaveManager.read_envelope(slot)
		var lh: Dictionary = local.header if local.ok else {}
		var rh: Dictionary = _remote.get(slot, {})
		if lh.is_empty() and rh.is_empty():
			continue
		shown += 1
		var box := UiKit.vbox(4)
		box.add_child(UiKit.label(Zh.slot(slot), 18, UiKit.ACCENT_2))
		box.add_child(UiKit.label("本机：" + _describe(lh), 14, UiKit.TEXT, true))
		box.add_child(UiKit.label("云端：" + _describe(rh), 14, UiKit.TEXT, true))
		var h := UiKit.hbox()
		var configured := Game.sync.is_configured() and Game.sync.token != ""
		var sync_b := UiKit.button("同步", func(): _sync(slot), 90)
		var up := UiKit.button("上传", func(): _push(slot), 90)
		var down := UiKit.button("下载", func(): _pull(slot), 90)
		sync_b.disabled = not configured
		up.disabled = not configured or lh.is_empty()
		down.disabled = not configured or rh.is_empty()
		for b in [sync_b, up, down]:
			h.add_child(b)
		box.add_child(h)
		_slots.add_child(box)
	if shown == 0:
		_slots.add_child(UiKit.label("本机和云端都还没有存档。", 15, UiKit.MUTED, true))


func _sync(slot: String) -> void:
	var local := SaveManager.read_envelope(slot)
	var lh: Dictionary = local.header if local.ok else {}
	var rh: Dictionary = _remote.get(slot, {})
	match SyncClient.reconcile(lh, rh, int(Game.sync.known_revisions.get(slot, 0))):
		"push":
			_push(slot)
		"pull":
			_pull(slot)
		"conflict":
			_show_conflict(slot, rh)
		_:
			_status.text = "%s已是最新。" % Zh.slot(slot)


func _push(slot: String) -> void:
	_status.text = "正在上传%s……" % Zh.slot(slot)
	if not Game.push_save(slot):
		_status.text = "%s没有可上传的存档。" % Zh.slot(slot)
		return
	var r := await _await_op("push")
	if r[2] == 409:
		_show_conflict(slot, r[3].get("header", {}))
		return
	_status.text = "已上传%s。" % Zh.slot(slot) if r[1] else SyncClient.error_text(r[2])
	refresh()


func _pull(slot: String) -> void:
	_status.text = "正在下载%s……" % Zh.slot(slot)
	var res: Dictionary = await Game.pull_save(slot)
	_status.text = "已下载%s，可在标题画面或“读档”中读取。" % Zh.slot(slot) if res.ok else str(res.error)
	refresh()


func _show_conflict(slot: String, server_header: Dictionary) -> void:
	UiKit.clear(_conflict)
	_conflict.visible = true
	var local := SaveManager.read_envelope(slot)
	_conflict.add_child(UiKit.label("%s在本机和云端都有新进度，请选择保留哪一份：" % Zh.slot(slot), 16, UiKit.ACCENT, true))
	_conflict.add_child(UiKit.label("本机：" + _describe(local.header if local.ok else {}), 14, UiKit.TEXT, true))
	_conflict.add_child(UiKit.label("云端：" + _describe(server_header), 14, UiKit.TEXT, true))
	var h := UiKit.hbox()
	h.add_child(UiKit.button("保留本机（覆盖云端）", func():
		_conflict.visible = false
		if not Game.force_push(slot, int(server_header.get("revision", 0))):
			return
		var r := await _await_op("push")
		_status.text = "已用本机进度覆盖云端。" if r[1] else SyncClient.error_text(r[2])
		refresh()))
	h.add_child(UiKit.button("使用云端（覆盖本机）", func():
		_conflict.visible = false
		_pull(slot)))
	_conflict.add_child(h)
