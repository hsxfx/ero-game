class_name PackLoader
extends RefCounted
## Loads a content pack from:
##   - a directory containing manifest.json (+ the files listed in manifest.content)
##   - a single .json file holding the manifest plus inline content arrays
##   - a .zip archive with manifest.json at its root
## Content collections are merged in order: manifest inline arrays first, then each file.

const COLLECTIONS := ["characters", "chapters", "nodes", "encounters", "items", "rules_entries", "art_slots", "factions"]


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


static func from_documents(manifest: Dictionary, docs: Array, source_path: String = "") -> Dictionary:
	var merged := {}
	for k in COLLECTIONS:
		merged[k] = []
	for doc in [manifest] + docs:
		for k in COLLECTIONS:
			if doc.has(k):
				merged[k].append_array(doc[k])
	var v := PackValidator.validate(manifest, merged)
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
	for r in merged.rules_entries:
		p.rules_entries[r.id] = r
	for a in merged.art_slots:
		p.art_slots[a.id] = a
	for f in merged.factions:
		p.factions[f.id] = f
	return {"pack": p, "errors": [], "warnings": v.warnings}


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


## Candidate pack locations in priority order. `--pack=<path>` on the command line wins.
static func candidate_paths() -> Array[String]:
	var out: Array[String] = []
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--pack="):
			out.append(a.substr(7))
	out.append("user://packs/chapter-1")
	out.append("user://packs/chapter-1.zip")
	out.append("res://packs/chapter-1")
	if OS.has_feature("editor") or not OS.has_feature("template"):
		out.append(ProjectSettings.globalize_path("res://").path_join("../packs/chapter-1"))
	out.append("res://packs/placeholder")
	return out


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
