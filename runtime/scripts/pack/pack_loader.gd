class_name PackLoader
extends RefCounted
## Loads a content pack from:
##   - a directory containing manifest.json (+ the files listed in manifest.content)
##   - a single .json file holding the manifest plus inline content arrays
##   - a .zip archive with manifest.json at its root
## Content collections are merged in order: manifest inline arrays first, then each file.

const PLACEHOLDER_PATH := "res://packs/placeholder"
const COLLECTIONS := ["characters", "chapters", "nodes", "encounters", "items", "rules_entries", "factions", "classes", "shops"]
## 暗红王座 is 18 packs. Item/journal parent walks must cover the whole campaign (audio already uses 24).
const CHAIN_WALK_DEPTH := 24


static func load_pack(path: String) -> Dictionary:
	var errors: Array[String] = []
	var docs: Array = []
	var manifest := {}
	if path.get_extension().to_lower() == "zip":
		var zr := ZIPReader.new()
		if zr.open(path) != OK:
			return _fail("Cannot open zip pack: %s" % path)
		manifest = _parse(zr.read_file("manifest.json").get_string_from_utf8(), "manifest.json", errors)
		for f in manifest.get("content", []):
			docs.append(_parse(zr.read_file(str(f)).get_string_from_utf8(), str(f), errors))
		zr.close()
	elif DirAccess.dir_exists_absolute(path):
		var mp := path.path_join("manifest.json")
		if not FileAccess.file_exists(mp):
			return _fail("No manifest.json in %s" % path)
		manifest = _parse(FileAccess.get_file_as_string(mp), mp, errors)
		for f in manifest.get("content", []):
			var fp := path.path_join(str(f))
			if not FileAccess.file_exists(fp):
				errors.append("Missing content file: %s" % f)
				continue
			docs.append(_parse(FileAccess.get_file_as_string(fp), str(f), errors))
	elif FileAccess.file_exists(path):
		manifest = _parse(FileAccess.get_file_as_string(path), path, errors)
	else:
		return _fail("Pack not found: %s" % path)
	if not errors.is_empty():
		return {"pack": null, "errors": errors, "warnings": []}
	return from_documents(manifest, docs, path)


## Art for a pack plus every pack it continues (`start.carry.from_pack`), nearest first.
static func _load_art(pack_dir: String, manifest: Dictionary, depth: int = 0) -> ArtResolver:
	var art := ArtResolver.load_dir(pack_dir)
	var from_pack := str(manifest.get("start", {}).get("carry", {}).get("from_pack", ""))
	var parent_dir := pack_dir.get_base_dir().path_join(from_pack)
	if from_pack != "" and depth < 8 and FileAccess.file_exists(parent_dir.path_join("art/art_slots.json")):
		var parent_manifest = JSON.parse_string(FileAccess.get_file_as_string(parent_dir.path_join("manifest.json")))
		art.parent = _load_art(parent_dir, parent_manifest if parent_manifest is Dictionary else {}, depth + 1)
	return art


## Audio for a pack plus every pack it continues, nearest first (same chain as art).
static func _load_audio(pack_dir: String, manifest: Dictionary, depth: int = 0) -> AudioResolver:
	var audio := AudioResolver.load_dir(pack_dir)
	var from_pack := str(manifest.get("start", {}).get("carry", {}).get("from_pack", ""))
	var parent_dir := pack_dir.get_base_dir().path_join(from_pack)
	# 暗红王座 is 18 packs; keep walking until the prologue audio_slots.json.
	if from_pack != "" and depth < 24 and FileAccess.file_exists(parent_dir.path_join("manifest.json")):
		var parent_manifest = JSON.parse_string(FileAccess.get_file_as_string(parent_dir.path_join("manifest.json")))
		var up := _load_audio(parent_dir, parent_manifest if parent_manifest is Dictionary else {}, depth + 1)
		if up.has_manifest():
			audio.parent = up
	return audio


## Chapters of every pack this one continues, oldest first: [{pack_id, chapter}]. The journal
## reads their titles and ending lists; their state arrives through carried flags.
static func _chain_chapters(pack_dir: String, manifest: Dictionary, depth: int = 0) -> Array:
	var from_pack := str(manifest.get("start", {}).get("carry", {}).get("from_pack", ""))
	var parent_dir := pack_dir.get_base_dir().path_join(from_pack)
	if from_pack == "" or depth >= CHAIN_WALK_DEPTH or not FileAccess.file_exists(parent_dir.path_join("manifest.json")):
		return []
	var pm = JSON.parse_string(FileAccess.get_file_as_string(parent_dir.path_join("manifest.json")))
	if not pm is Dictionary:
		return []
	var out := _chain_chapters(parent_dir, pm, depth + 1)
	var docs: Array = [pm]
	for f in pm.get("content", []):
		var fp := parent_dir.path_join(str(f))
		if FileAccess.file_exists(fp):
			var d = JSON.parse_string(FileAccess.get_file_as_string(fp))
			if d is Dictionary:
				docs.append(d)
	for d in docs:
		for ch in d.get("chapters", []):
			out.append({"pack_id": str(pm.get("id", from_pack)), "chapter": ch})
	return out


## Item definitions of every pack this one continues, nearest first, so items carried across
## a chapter boundary still have names, icons and effects.
static func _parent_items(pack_dir: String, manifest: Dictionary, depth: int = 0) -> Array:
	var from_pack := str(manifest.get("start", {}).get("carry", {}).get("from_pack", ""))
	var parent_dir := pack_dir.get_base_dir().path_join(from_pack)
	if from_pack == "" or depth >= CHAIN_WALK_DEPTH or not FileAccess.file_exists(parent_dir.path_join("manifest.json")):
		return []
	var pm := manifest_at(parent_dir)
	var out: Array = pm.get("items", []).duplicate()
	for f in pm.get("content", []):
		var doc = JSON.parse_string(FileAccess.get_file_as_string(parent_dir.path_join(str(f))))
		if doc is Dictionary and doc.get("items") is Array:
			out.append_array(doc.items)
	return out + _parent_items(parent_dir, pm, depth + 1)


static func from_documents(manifest: Dictionary, docs: Array, source_path: String = "") -> Dictionary:
	var merged := {}
	for k in COLLECTIONS:
		merged[k] = []
	for doc in [manifest] + docs:
		for k in COLLECTIONS:
			if doc.has(k):
				merged[k].append_array(doc[k])
	var own := {}
	for i in merged.items:
		own[str(i.get("id", ""))] = true
	for g in Gear.catalog():
		if not own.has(str(g.id)):
			merged.items.append(g.duplicate(true))
	var art := ArtResolver.new()
	var audio := AudioResolver.new()
	var chain: Array = []
	if source_path != "":
		var pack_dir := source_path if DirAccess.dir_exists_absolute(source_path) else source_path.get_base_dir()
		art = _load_art(pack_dir, manifest)
		audio = _load_audio(pack_dir, manifest)
		chain = _chain_chapters(pack_dir, manifest)
	var v := PackValidator.validate(manifest, merged)
	v.errors.append_array(art.errors)
	v.warnings.append_array(PackValidator.art_warnings(merged, art))
	v.errors.append_array(audio.errors)
	v.warnings.append_array(PackValidator.audio_warnings(merged, audio))
	if not v.errors.is_empty():
		return {"pack": null, "errors": v.errors, "warnings": v.warnings}
	var p := ContentPack.new()
	p.source_path = source_path
	p.manifest = manifest
	p.id = str(manifest.id)
	p.version = str(manifest.version)
	p.schema_version = str(manifest.schema_version)
	p.title = str(manifest.get("title", p.id))
	p.description = str(manifest.get("description", ""))
	p.start = manifest.get("start", {})
	for c in merged.characters:
		p.characters[c.id] = c
	for c in merged.chapters:
		p.chapters[c.id] = c
	for n in merged.nodes:
		p.nodes[n.id] = n
	for e in merged.encounters:
		p.encounters[e.id] = e
	for i in merged.items:
		p.items[i.id] = i
	if source_path != "":
		var pack_dir := source_path if DirAccess.dir_exists_absolute(source_path) else source_path.get_base_dir()
		for i in _parent_items(pack_dir, manifest):
			if not p.items.has(i.id):
				p.items[i.id] = i
	for r in merged.rules_entries:
		p.rules_entries[r.id] = r
	p.art = art
	p.audio = audio
	p.chain_chapters = chain
	for f in merged.factions:
		p.factions[f.id] = f
	p.set_classes(merged.classes)
	for s in merged.shops:
		p.shops[s.id] = s
	if source_path != "":
		var pack_dir := source_path if DirAccess.dir_exists_absolute(source_path) else source_path.get_base_dir()
		p.storybook = _load_studio_storybook(pack_dir)
	Gear.merge_into(p)
	return {"pack": p, "errors": [], "warnings": v.warnings}


## Studio sidecar the runtime otherwise ignores. Missing or malformed files are skipped.
static func _load_studio_storybook(pack_dir: String) -> Dictionary:
	var fp := pack_dir.path_join("_studio").path_join("storybook.json")
	if not FileAccess.file_exists(fp):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(fp))
	return data if data is Dictionary else {}


static func _parse(text: String, label: String, errors: Array[String]) -> Dictionary:
	var j := JSON.new()
	if j.parse(text) != OK:
		errors.append("%s: JSON error line %d: %s" % [label, j.get_error_line(), j.get_error_message()])
		return {}
	if typeof(j.data) != TYPE_DICTIONARY:
		errors.append("%s: top level must be an object" % label)
		return {}
	return j.data


static func _fail(msg: String) -> Dictionary:
	return {"pack": null, "errors": [msg], "warnings": []}


## Candidate pack locations in priority order:
##   1. `--pack=<path>` on the command line
##   2. user://packs/<id>/ (downloaded or synced packs) and user://packs/*.zip
##   3. res://packs/<id>/ bundled with the build (except the placeholder)
##   4. in dev runs, the repo's packs/<id>/ folders that have a manifest.json (e.g. ch01_elven_border_tavern)
##   5. res://packs/placeholder
## Within a location, folders sort by name so chapter packs (ch01_, ch02_ ...) come in order.
static func candidate_paths() -> Array[String]:
	var out: Array[String] = []
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--pack="):
			out.append(a.substr(7))
	out.append_array(_pack_dirs("user://packs", true))
	for p in _pack_dirs("res://packs", false):
		if p != PLACEHOLDER_PATH:
			out.append(p)
	if not OS.has_feature("template"):
		out.append_array(_pack_dirs(ProjectSettings.globalize_path("res://").path_join("../packs"), false))
	out.append(PLACEHOLDER_PATH)
	return out


static func _pack_dirs(root: String, include_zips: bool) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(root):
		return out
	var dirs := Array(DirAccess.get_directories_at(root))
	dirs.sort()
	for d in dirs:
		if FileAccess.file_exists(root.path_join(d).path_join("manifest.json")):
			out.append(root.path_join(d))
	if include_zips:
		var files := Array(DirAccess.get_files_at(root))
		files.sort()
		for f in files:
			if f.get_extension() == "zip":
				out.append(root.path_join(f))
	return out


## Pack directories to search for chapters of a campaign: the folder holding `near` first,
## then every place candidate_paths() looks.
static func _campaign_dirs(near: String) -> Array[String]:
	var out: Array[String] = []
	if near != "" and DirAccess.dir_exists_absolute(near):
		out.append_array(_pack_dirs(near.get_base_dir(), false))
	out.append_array(_pack_dirs("user://packs", false))
	out.append_array(_pack_dirs("res://packs", false))
	if not OS.has_feature("template"):
		out.append_array(_pack_dirs(ProjectSettings.globalize_path("res://").path_join("../packs"), false))
	return out


static func manifest_at(dir: String) -> Dictionary:
	var m = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("manifest.json")))
	return m if m is Dictionary else {}


## Directory of the pack with this id ("" if none is installed).
static func find_pack(pack_id: String, near: String = "") -> String:
	for d in _campaign_dirs(near):
		if str(manifest_at(d).get("id", "")) == pack_id:
			return d
	return ""


## Directories of the packs that continue `pack_id` (manifest `start.carry.from_pack`), one per
## pack id, sorted by id: the main line (`chNN_…`) sorts before side stories.
static func next_packs(pack_id: String, near: String = "") -> Array[String]:
	var by_id := {}
	for d in _campaign_dirs(near):
		var m := manifest_at(d)
		if str(m.get("start", {}).get("carry", {}).get("from_pack", "")) == pack_id and not by_id.has(str(m.get("id", ""))):
			by_id[str(m.get("id", ""))] = d
	var ids := by_id.keys()
	ids.sort()
	var out: Array[String] = []
	for i in ids:
		out.append(by_id[i])
	return out


## First pack that loads. Does not prefer `campaign.role: main` — unlabeled
## `--campaign-smoke` still boots the 银枝 chain. Title 新游戏 uses list_campaigns().
static func load_first_available() -> Dictionary:
	var tried: Array[String] = []
	var last := {}
	for p in candidate_paths():
		var exists := DirAccess.dir_exists_absolute(p) or FileAccess.file_exists(p)
		if not exists:
			continue
		var r := load_pack(p)
		if r.pack != null:
			r.path = p
			r.tried = tried
			return r
		tried.append("%s: %s" % [p, "; ".join(r.errors)])
		last = r
	if last.is_empty():
		last = _fail("No content pack found")
	last.tried = tried
	return last


## Start packs that declare `manifest.campaign` (no `start.carry.from_pack`): title campaign switch.
## Main-role campaigns sort first. Each entry: {id, title, role, flow, path, pack_id}.
static func list_campaigns(near: String = "") -> Array:
	var by_id := {}
	var seen_path := {}
	var dirs: Array[String] = []
	dirs.append_array(_campaign_dirs(near))
	for p in candidate_paths():
		if DirAccess.dir_exists_absolute(p):
			dirs.append(p)
	for d in dirs:
		if seen_path.has(d):
			continue
		seen_path[d] = true
		var m := manifest_at(d)
		if m.is_empty() or str(m.get("start", {}).get("carry", {}).get("from_pack", "")) != "":
			continue
		var camp = m.get("campaign", {})
		if typeof(camp) != TYPE_DICTIONARY or str(camp.get("id", "")) == "":
			continue
		var cid := str(camp.id)
		if by_id.has(cid):
			continue
		by_id[cid] = {
			"id": cid,
			"title": str(camp.get("title", m.get("title", cid))),
			"role": str(camp.get("role", "demo")),
			"flow": str(m.get("flow", "hub")),
			"path": d,
			"pack_id": str(m.get("id", "")),
		}
	var out: Array = by_id.values()
	out.sort_custom(func(a, b):
		if str(a.role) != str(b.role):
			return str(a.role) == "main"
		return str(a.title) < str(b.title))
	return out
