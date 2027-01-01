class_name GSProfileSet
extends GSSimProfileSet

## A directory of per-entity profiles (NPCs, weapons, classes): lists, loads and validates them. See docs/profiles.md.
## One file per profile (`<kind>/<id>.yml`, or a folder with child sets). Tiers, weakest first: schema defaults < addon < game
## < server < environment < command line; a stronger tier overrides single keys. The player `user` tier sits between game and server.

const CHANNEL := "profile"
const EXTENSION := "yml"
## A server-tier file `<id>.deleted` hides a profile that a lower tier ships.
const TOMBSTONE := "deleted"
const FOLDER_FILE := "profile"
## Top-level key that holds keys the schema does not know; passed through untouched.
const EXTRA_KEY := "extra"
const EXTENDS_KEY := "extends"
const TIER_ADDON := "addon"
const TIER_GAME := "game"
const TIER_USER := "user"
const TIER_SERVER := "server"

## Whether the user tier (`user://cfg/user/`) is read. Off: a dedicated server or a connected client
## must never obey a file on the player's disk. The solo or listen-host game turns it on.
static var user_tier_enabled: bool:
	get:
		return GSAddonConfig.user_tier_enabled
	set(value):
		GSAddonConfig.user_tier_enabled = value

## Owning addon (`cfg/addon/<addon>/`), empty to skip the addon tier.
var addon_name := ""
## Game id (`cfg/game/<game>/`), empty to skip the game tier.
var game := ""
## Path below the tier directory: `npc`, `weapon`, or `weapon/pistol/upgrades` for a child set.
var rel_path := ""
## Fields built with [method field].
var schema: Array = []
## Unknown top-level keys fail when true; put them under `extra:` instead.
var strict := true
## Names that environment and command line may never set, on top of the secret words.
var sensitive := PackedStringArray()
## Prefix for environment (`PROFILE_NPC_ZOMBIE_HEALTH`) and command line (`--profile.npc/zombie.health=5`).
var override_prefix := "profile"
## Ids that exist with no file on disk: every field at its default until a file or the runtime layer says otherwise.
var implicit_ids := PackedStringArray()
## Ids made at runtime by [method add_id]: they exist from the runtime layer alone until saved.
var added_ids := PackedStringArray()
## Ids removed at runtime by [method remove_id], hidden from listing and loading.
var removed_ids := PackedStringArray()
## Config roots, weakest first. Empty means [method default_roots].
var roots := PackedStringArray()
## Command-line arguments to read overrides from; empty means the process's own.
var cmdline := PackedStringArray()
## Where the user tier lives: `<user_root>/user/<kind>/<id>.yml`.
var user_root := "user://cfg"

## Runtime layer, above every file tier: profile id -> {dotted path: value}. Written by
## [GSProfileRuntime]; `extra.a.b` paths land in `extra`, `stats.hp` in a dict field.
var runtime: Dictionary = {}
## Optional `func(profile: GSProfile) -> GSResult`, run after the schema on every load: the keys a schema cannot say (a map's contents). A failure refuses the load, so a live edit that breaks it is rolled back.
var validator: Callable = Callable()

var _cache: Dictionary = {}


## Builds a set for [param p_rel_path] (a singular kind such as `npc`) and its [param p_schema].
static func create(p_addon: String, p_game: String, p_rel_path: String, p_schema: Array = []) -> GSProfileSet:
	var s := GSProfileSet.new()
	s.addon_name = p_addon
	s.game = p_game
	s.rel_path = p_rel_path
	s.schema = p_schema
	return s


## Script methods over the native ones, so that a subclass override (a weapon group, a workbench view)
## is what a typed caller runs: GDScript binds a call to a native method name straight to the native method.
func list_ids() -> PackedStringArray:
	return stock_list_ids()


func has_id(id: String) -> bool:  # hot-script: rules not on a traced tick path (events, setup or a script override). Per-tick work here: WRITE IT IN RUST.
	return stock_has_id(id)


func clear_cache() -> void:
	stock_clear_cache()


## One schema entry. [param opts] may hold `min`, `max`, `enum` (Array) and `required` (bool).
## [param type] is int, float, string, bool, list, dict or any.
static func field(p_name: String, type: String, default: Variant = null, opts: Dictionary = {}) -> Dictionary:
	var d := {"name": p_name, "type": type, "default": default}
	d.merge(opts, true)
	return d


## Turns the user tier on for a solo or listen-host process, off for a server or a connected client.
static func set_user_tier(enabled: bool) -> void:
	GSAddonConfig.user_tier_enabled = enabled


## Makes a new profile [param id] that exists in the runtime layer only. Refuses a taken or bad id.
func add_id(id: String) -> GSResult:
	if not _id_ok(id):
		return GSResult.fail(GSError.CODE_INVALID, "bad profile id")
	if has_id(id):
		return GSResult.fail(GSError.CODE_INVALID, "%s/%s: already exists" % [rel_path, id])
	removed_ids.erase(id)
	if not added_ids.has(id):
		added_ids.append(id)
	_cache.erase(id)
	return GSResult.success(id)


## Hides [param id] and drops its runtime layer. Files in lower tiers are not touched (see
## [method GSProfileRuntime.handle_request] for the file side).
func remove_id(id: String) -> GSResult:
	if not has_id(id):
		return GSResult.fail(GSError.CODE_INVALID, "%s/%s: no such profile" % [rel_path, id])
	var at := added_ids.find(id)
	if at >= 0:
		added_ids.remove_at(at)
	if not removed_ids.has(id):
		removed_ids.append(id)
	runtime.erase(id)
	_cache.erase(id)
	return GSResult.success(id)


## Loads, extends-resolves, overrides and validates one profile. Value: a [GSProfile].
func load_profile(id: String) -> GSResult:
	if _cache.has(id):
		return GSResult.success(_cache[id])
	if is_removed(id):
		return GSResult.fail(GSError.CODE_INVALID, "%s/%s: removed" % [rel_path, id])
	var res := _load(id)
	if res.ok and validator.is_valid():
		res = validator.call(res.value)
	if res.ok:
		_cache[id] = res.value
	return res


## Replaces the runtime layer of [param id] (empty [param paths] clears it) and drops its cache.
func set_runtime(id: String, paths: Dictionary) -> void:
	if paths.is_empty():
		runtime.erase(id)
	else:
		runtime[id] = paths.duplicate(true)
	_cache.erase(id)


## The runtime layer of [param id] as a copy.
func runtime_paths(id: String) -> Dictionary:
	return (runtime.get(id, {}) as Dictionary).duplicate(true)


## Checks one runtime edit against the schema without applying it. Value: `{path, value}` with
## the value coerced to the field's type. NaN, infinity, unknown keys and secrets are refused.
func check_edit(id: String, path: String, value: Variant) -> GSResult:
	if not has_id(id):
		return GSResult.fail(GSError.CODE_INVALID, "%s: " % id + "no such profile")
	var parts := path.split(".")
	if path.is_empty() or parts.has(""):
		return GSResult.fail(GSError.CODE_INVALID, "%s: " % id + "bad key path '%s'" % path)
	if not GSAddonConfig.is_finite_value(value):
		return GSResult.fail(GSError.CODE_INVALID, "%s: " % id + "%s: NaN or infinity is refused" % path)
	if GSAddonConfig._is_sensitive(parts[parts.size() - 1], sensitive):
		return GSResult.fail(GSError.CODE_FORBIDDEN, "%s: " % id + "%s: secrets cannot be edited at runtime" % path)
	if parts[0] == EXTRA_KEY:
		if parts.size() < 2:
			return GSResult.fail(GSError.CODE_INVALID, "%s: " % id + "name a key under '%s'" % EXTRA_KEY)
		return GSResult.success({"path": path, "value": value})
	var f := {}
	for e in schema:
		if e["name"] == parts[0]:
			f = e
	if f.is_empty():
		return GSResult.fail(GSError.CODE_INVALID, "%s: " % id + "unknown key '%s'" % parts[0])
	if parts.size() > 1:
		if f["type"] != "dict" and f["type"] != "any":
			return GSResult.fail(GSError.CODE_INVALID, "%s: " % id + "%s is not a mapping" % parts[0])
		return GSResult.success({"path": path, "value": value})
	var checked := GSAddonConfig.check_field(f, value)
	if checked.has("error"):
		return GSResult.fail(GSError.CODE_INVALID, "%s: " % id + "%s: %s" % [path, checked["error"]])
	return GSResult.success({"path": path, "value": checked["value"]})


## Path of the user-tier file for [param id].
func user_file(id: String) -> String:
	return user_root.path_join(TIER_USER).path_join(rel_path).path_join(id + "." + EXTENSION)


## The user tier's own `{dotted path: value}` for [param id], read even when the tier is off.
func user_paths(id: String) -> Dictionary:
	var file := user_file(id)
	if not _id_ok(id) or not FileAccess.file_exists(file):
		return {}
	var res := GSYaml.parse_file(file)
	var out := {}
	if res.ok and res.value is Dictionary:
		_flatten(res.value, "", out)
	return out


## Writes [param paths] (`{dotted path: value}`) into the user file, keeping its other keys. Each
## is checked against the schema and the profile must still load, else the file is restored.
func save_user(id: String, paths: Dictionary) -> GSResult:
	if not user_tier_enabled:
		return GSResult.fail(GSError.CODE_STATE, "%s/%s: the user tier is off in this process" % [rel_path, id])
	if not has_id(id):
		return GSResult.fail(GSError.CODE_INVALID, "%s/%s: no such profile" % [rel_path, id])
	var tree := {}
	var file := user_file(id)
	var had := FileAccess.file_exists(file)
	var before := ""
	if had:
		var existing := GSYaml.parse_file(file)
		if not existing.ok:
			return existing.wrap("saving %s" % file)
		if existing.value is Dictionary:
			tree = existing.value
		before = FileAccess.get_file_as_string(file)
	for path in paths:
		var ok := check_edit(id, String(path), paths[path])
		if not ok.ok:
			return ok
		GSAddonConfig.set_nested(tree, String(path).split("."), ok.value["value"])
	var text: Variant = GSYaml.emit(tree)
	if text == null:
		return GSResult.fail(GSError.CODE_INVALID, "%s/%s holds a value yml cannot carry" % [rel_path, id])
	var dir := GSPaths.ensure_parent_dir(file)
	if not dir.ok:
		return dir
	var wrote := GSPaths.write_text(file, text)
	if not wrote.ok:
		return wrote.wrap("saving %s" % file)
	_cache.erase(id)
	var loaded := load_profile(id)
	if not loaded.ok:
		if had:
			GSPaths.write_text(file, before)
		else:
			DirAccess.remove_absolute(file)
		_cache.erase(id)
		GSWeb.sync_filesystem()
		return loaded
	GSWeb.sync_filesystem()
	GSLog.info(CHANNEL, "profile saved to user layer", {"kind": rel_path, "id": id, "keys": paths.size()})
	return GSResult.success({"saved": file})


## Removes the user file of [param id]: back to the tiers below. Value: true when a file was removed.
func reset_user(id: String) -> GSResult:
	if not _id_ok(id):
		return GSResult.fail(GSError.CODE_INVALID, "bad profile id")
	var file := user_file(id)
	if not FileAccess.file_exists(file):
		return GSResult.success(false)
	var err := DirAccess.remove_absolute(file)
	if err != OK:
		return GSResult.fail(GSError.CODE_IO, "cannot remove %s" % file)
	_cache.erase(id)
	GSWeb.sync_filesystem()
	GSLog.info(CHANNEL, "profile user layer reset", {"kind": rel_path, "id": id})
	return GSResult.success(true)


## The set below profile [param id]: `<rel>/<id>/<child_kind>`, with its own schema.
func child_set(id: String, child_kind: String, child_schema: Array = []) -> GSProfileSet:
	var s := GSProfileSet.create(addon_name, game, rel_path.path_join(id).path_join(child_kind), child_schema)
	s.strict = strict
	s.sensitive = sensitive
	s.override_prefix = override_prefix
	s.roots = roots
	s.cmdline = cmdline
	s.user_root = user_root
	return s


## Names of the sub-folders of profile [param id] (its child kinds), sorted.
func child_kinds(id: String) -> PackedStringArray:
	var seen := {}
	for dirs in _tier_dirs(rel_path.path_join(id)).values():
		for d in dirs:
			for sub in DirAccess.get_directories_at(d):
				seen[sub] = true
	var out := PackedStringArray(seen.keys())
	out.sort()
	return out


func describe() -> String:
	return "\n".join(describe_lines())


func describe_lines() -> PackedStringArray:
	var out := PackedStringArray(["GSProfileSet %s (addon '%s', game '%s', %d fields, strict %s)" % [rel_path, addon_name, game, schema.size(), strict]])
	for tier in _tier_dirs():
		for d in _tier_dirs()[tier]:
			out.append("  %s: %s" % [tier, d])
	return out


# Internals

## Legacy server dir -> its mirrored counterpart (empty when the set has no addon or game: then it is not legacy).
var _legacy_new: Dictionary = {}


func _fail(code: String, id: String, msg: String) -> GSResult:
	GSLog.error(CHANNEL, "profile failed", {"kind": rel_path, "id": id, "why": msg})
	return GSResult.fail(code, "%s/%s: %s" % [rel_path, id, msg])


## File-level resolution: tiers merged, then over its parent. {data, sources, chain}.
func _raw(id: String, visiting: PackedStringArray) -> GSResult:
	if not _id_ok(id):
		return _fail(GSError.CODE_INVALID, id, "bad profile id")
	var files := _files_for(id)
	if files.is_empty() and not implicit_ids.has(id) and not added_ids.has(id):
		return _fail(GSError.CODE_INVALID, id, "no such profile")
	var merged := {}
	var sources := PackedStringArray()
	for f in files:
		var res := GSYaml.parse_file(f["path"])
		if not res.ok:
			GSLog.error(CHANNEL, "bad profile file", {"file": f["path"]})
			return res.wrap("profile file %s" % f["path"])
		if res.value == null:
			continue
		if not (res.value is Dictionary):
			return _fail(GSError.CODE_PARSE, id, "%s must hold a mapping at the top level" % f["path"])
		GSAddonConfig.merge(merged, res.value as Dictionary)
		sources.append("%s: %s" % [f["tier"], f["path"]])
	var chain := PackedStringArray([id])
	var parent: Variant = merged.get(EXTENDS_KEY, "")
	merged.erase(EXTENDS_KEY)
	if not (parent is String):
		return _fail(GSError.CODE_INVALID, id, "extends must be a profile id")
	if parent != "":
		var trail := visiting + PackedStringArray([id])
		if trail.has(parent):
			return _fail(GSError.CODE_INVALID, id, "extends cycle: %s" % " -> ".join(trail + PackedStringArray([parent])))
		var up := _raw(parent, trail)
		if not up.ok:
			return up.wrap("%s/%s extends %s" % [rel_path, id, parent])
		var base: Dictionary = (up.value["data"] as Dictionary).duplicate(true)
		GSAddonConfig.merge(base, merged)
		merged = base
		chain.append_array(up.value["chain"])
		sources = up.value["sources"] + sources
	return GSResult.success({"data": merged, "sources": sources, "chain": chain})


## Dotted leaf paths of [param d] (dictionaries descended, arrays and scalars are leaves).
static func _flat_keys(d: Dictionary, prefix: String, out: PackedStringArray) -> void:
	for k in d:
		var path := "%s%s" % [prefix, k]
		if d[k] is Dictionary and not (d[k] as Dictionary).is_empty():
			_flat_keys(d[k], path + ".", out)
		else:
			out.append(path)


func _load(id: String) -> GSResult:
	var raw := _raw(id, PackedStringArray())
	if not raw.ok:
		return raw
	var data: Dictionary = raw.value["data"]
	var errors := PackedStringArray()
	var values := {}
	var names := {}
	for f in schema:
		names[f["name"]] = f
	var extra: Variant = data.get(EXTRA_KEY, {})
	if not (extra is Dictionary):
		errors.append("'%s' must be a mapping" % EXTRA_KEY)
		extra = {}
	if strict:
		for k in data:
			if k != EXTRA_KEY and not names.has(k):
				errors.append("unknown key '%s' (put it under '%s:')" % [k, EXTRA_KEY])
	var overrides := PackedStringArray()
	var refused := PackedStringArray()
	var supplied := {}
	for k in names:
		supplied[k] = data.has(k)
	for k in names:
		var f: Dictionary = names[k]
		var v: Variant = data[k] if data.has(k) else f.get("default")
		if v is Dictionary or v is Array:
			v = v.duplicate(true)
		var o := _override(id, k, f, v, overrides, refused)
		if o != null:
			v = o["value"]
			supplied[k] = true
		values[k] = v
	for path in runtime.get(id, {}):
		var parts: PackedStringArray = String(path).split(".")
		if parts[0] == EXTRA_KEY and parts.size() > 1 and extra is Dictionary:
			GSAddonConfig.set_nested(extra, parts.slice(1), runtime[id][path])
		elif names.has(parts[0]):
			if parts.size() == 1:
				values[parts[0]] = runtime[id][path]
			elif values[parts[0]] is Dictionary:
				GSAddonConfig.set_nested(values[parts[0]], parts.slice(1), runtime[id][path])
			supplied[parts[0]] = true
	for k in names:
		var f: Dictionary = names[k]
		if f.get("required", false) and not supplied[k]:
			errors.append("%s: required" % k)
			continue
		var checked := GSAddonConfig.check_field(f, values[k])
		if checked.has("error"):
			errors.append("%s: %s" % [k, checked["error"]])
		else:
			values[k] = checked["value"]
	if not errors.is_empty():
		return _fail(GSError.CODE_INVALID, id, "; ".join(errors))
	var p := GSProfile.new()
	p.id = id
	p.set_ref = self
	p.values = values
	p.extra = (extra as Dictionary).duplicate(true)
	p.chain = raw.value["chain"]
	p.sources = raw.value["sources"]
	p.overrides = overrides
	p.refused = refused
	var rt_keys := PackedStringArray((runtime.get(id, {}) as Dictionary).keys())
	rt_keys.sort()
	p.runtime_keys = rt_keys
	var fk := PackedStringArray()
	_flat_keys(data, "", fk)
	fk.sort()
	p.file_keys = fk
	GSLog.debug(CHANNEL, "loaded", {"kind": rel_path, "id": id, "files": p.sources.size(), "overrides": overrides.size()})
	return GSResult.success(p)


## {value} when environment or command line set [param key], else null.
func _override(id: String, key: String, f: Dictionary, current: Variant, overrides: PackedStringArray, refused: PackedStringArray) -> Variant:
	if f["type"] == "dict":
		return null
	var env_name := ("%s_%s_%s_%s" % [override_prefix, rel_path, id, key]).to_upper().replace("-", "_").replace(".", "_").replace("/", "_")
	var cli := "--%s.%s/%s.%s" % [override_prefix, rel_path, id, key]
	var raw: Variant = null
	var from := ""
	if OS.has_environment(env_name):
		raw = OS.get_environment(env_name)
		from = "env " + env_name
	var argv := cmdline if not cmdline.is_empty() else OS.get_cmdline_user_args() + OS.get_cmdline_args()
	for i in argv.size():
		var a: String = argv[i]
		if a.begins_with(cli + "="):
			raw = a.substr(cli.length() + 1)
			from = "cli " + cli
		elif a == cli and i + 1 < argv.size() and not String(argv[i + 1]).begins_with("--"):
			raw = argv[i + 1]
			from = "cli " + cli
	if raw == null:
		return null
	if GSAddonConfig._is_sensitive(key, sensitive):
		refused.append("%s (%s)" % [key, from])
		GSLog.warn(CHANNEL, "secret refused from environment/argv", {"kind": rel_path, "id": id, "key": key})
		return null
	var proto: Variant = current
	if proto == null:
		proto = {"int": 0, "float": 0.0, "string": "", "bool": false, "list": []}.get(f["type"])
	var coerced: Variant = GSAddonConfig._coerce(str(raw), proto)
	if coerced == null:
		GSLog.warn(CHANNEL, "override has the wrong type", {"kind": rel_path, "id": id, "key": key, "from": from})
		return null
	overrides.append("%s <- %s" % [key, from])
	return {"value": coerced}


static func _flatten(tree: Dictionary, prefix: String, out: Dictionary) -> void:
	for k in tree:
		var key: String = prefix + str(k)
		if tree[k] is Dictionary and (tree[k] as Dictionary).size() > 0 and prefix == "" and str(k) == EXTRA_KEY:
			_flatten(tree[k], key + ".", out)
		else:
			out[key] = tree[k]
