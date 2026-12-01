extends Node

## A/B test registry. Access via `Experiments` from anywhere.
##
## Any UX or gameplay decision with more than one strong candidate is
## registered in DEFINITIONS with every candidate implemented. The active
## variant is chosen in the Settings menu (persisted per machine) or forced
## from the command line for playtests:
##     godot -- --ab=<id>=<variant> [--ab=<id>=<variant> ...]
##
## Read with `Experiments.get_variant(&"id")` or `is_variant()`, and react to
## live switches via the `changed` signal so toggling needs no restart.

signal changed(id: StringName, variant: StringName)

const SAVE_PATH := "user://experiments.cfg"
const SAVE_SECTION := "variants"
const CLI_PREFIX := "--ab="

## Ordered list shown in Settings. Each entry:
##   id: StringName, label: String, variants: Array[StringName] (first is the
##   control), default: StringName, description: String (shown as tooltip).
const DEFINITIONS: Array[Dictionary] = [
	{
		"id": &"next_drop_vignette",
		"label": "Next-drop vignette",
		"variants": [&"off", &"edge", &"radial"],
		"default": &"edge",
		"description": "Screen-edge tint in the next baby's colour.",
	},
	{
		"id": &"next_drop_vignette_motion",
		"label": "Vignette motion",
		"variants": [&"steady", &"pulse"],
		"default": &"steady",
		"description": "Whether the next-drop vignette gently pulses.",
	},
	{
		"id": &"duck_vertical_motion",
		"label": "Duck climb/dive",
		"variants": [&"instant", &"eased"],
		"default": &"eased",
		"description": "Eased ramps climb/dive speed over ~0.2s so the path curves, not kinks.",
	},
	{
		"id": &"duck_tilt",
		"label": "Duck tilt",
		"variants": [&"off", &"on"],
		"default": &"on",
		"description": "Tilt the duck's nose along its climb/dive direction.",
	},
	{
		"id": &"baby_burn",
		"label": "Burning baby",
		"variants": [&"classic", &"flame"],
		"default": &"flame",
		"description": "Recolour the baby orange, or keep its colour and add a flame plume.",
	},
	{
		"id": &"baby_spawn",
		"label": "Baby spawning",
		"variants": [&"classic", &"guaranteed"],
		"default": &"guaranteed",
		"description": "Guaranteed only spawns babies that can be caught and delivered.",
	},
	{
		"id": &"capacity_bar_motion",
		"label": "Capacity bar motion",
		"variants": [&"flash", &"slide"],
		"default": &"slide",
		"description": "Flash a slot on pickup, or slide the stack down when a baby is dropped.",
	},
	{
		"id": &"background_render",
		"label": "Background",
		"variants": [&"full", &"buffered"],
		"default": &"buffered",
		"description": "Buffered draws the nebula small and upscales it (much faster).",
	},
	{
		"id": &"audio",
		"label": "Audio",
		"variants": [&"classic", &"polished"],
		"default": &"polished",
		"description": "Polished adds stings, pause and game-over music and feedback sounds.",
	},
]

## When false, set_variant() changes only this session (used by tests).
var persist := true

var _definitions: Dictionary = {}  # id -> definition
var _active: Dictionary = {}  # id -> variant
var _cli_overrides: Dictionary = {}  # id -> variant, never persisted
var _config := ConfigFile.new()


func _init() -> void:
	for definition in DEFINITIONS:
		_definitions[definition.id] = definition
	_config.load(SAVE_PATH)
	_parse_cli_overrides()
	for id: StringName in _definitions:
		_active[id] = _resolve_initial(id)


func _ready() -> void:
	if not _definitions.is_empty():
		print("[Experiments] ", describe())


func ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for definition in DEFINITIONS:
		result.append(definition.id)
	return result


## Tests that still offer a choice. A decided test may keep a single variant
## (so existing reads keep working) until its losing branches are deleted; those
## are hidden from Settings.
func open_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for id in ids():
		if definition(id).variants.size() > 1:
			result.append(id)
	return result


func definition(id: StringName) -> Dictionary:
	return _definitions.get(id, {})


func get_variant(id: StringName) -> StringName:
	if not _active.has(id):
		push_error("Unknown experiment '%s'" % id)
		return &""
	return _active[id]


func is_variant(id: StringName, variant: StringName) -> bool:
	return get_variant(id) == variant


func is_overridden(id: StringName) -> bool:
	return _cli_overrides.has(id)


func set_variant(id: StringName, variant: StringName) -> void:
	if not _is_valid(id, variant):
		push_error("Invalid variant '%s' for experiment '%s'" % [variant, id])
		return
	_cli_overrides.erase(id)
	if _active[id] == variant:
		return
	_active[id] = variant
	if persist:
		_config.set_value(SAVE_SECTION, id, String(variant))
		_config.save(SAVE_PATH)
	changed.emit(id, variant)


## Steps through the variants of `id` (wrapping), returning the new variant.
func cycle(id: StringName, step: int = 1) -> StringName:
	var variants: Array = definition(id).get("variants", [])
	if variants.is_empty():
		push_error("Unknown experiment '%s'" % id)
		return &""
	var index := posmod(variants.find(get_variant(id)) + step, variants.size())
	set_variant(id, variants[index])
	return variants[index]


func reset_all() -> void:
	for id in ids():
		set_variant(id, definition(id).default)


## One-line summary of every active variant, for logs and bug reports.
func describe() -> String:
	var parts: PackedStringArray = []
	for id in ids():
		parts.append("%s=%s" % [id, _active[id]])
	return ", ".join(parts)


func _resolve_initial(id: StringName) -> StringName:
	if _cli_overrides.has(id):
		return _cli_overrides[id]
	var saved := StringName(_config.get_value(SAVE_SECTION, id, ""))
	if _is_valid(id, saved):
		return saved
	return _definitions[id].default


func _parse_cli_overrides() -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with(CLI_PREFIX):
			continue
		var pair := arg.trim_prefix(CLI_PREFIX).split("=", false, 1)
		if pair.size() != 2 or not _is_valid(StringName(pair[0]), StringName(pair[1])):
			push_warning("Ignoring invalid A/B override '%s'" % arg)
			continue
		_cli_overrides[StringName(pair[0])] = StringName(pair[1])


func _is_valid(id: StringName, variant: StringName) -> bool:
	return _definitions.has(id) and variant in _definitions[id].variants
