class_name GSProfileView
extends Node

## The "open this player's profile" service a scoreboard (GameSpice Menu's) asks for by name, so a row click needs no import of any profile screen. Add one to the tree; it registers as [constant SERVICE]. [member opener] is the game's own profile screen, else [member url_template] opens the player's web profile, else (when [member card_enabled]) a minimal in-game card shows the name and every figure the scoreboard row had, so a click is never a no-op. [signal requested] fires in every case, for a game that prefers to connect.

const SERVICE := &"gs_profile_view"

## A player's profile was asked for.
signal requested(user_id: String)

## The game's profile screen: `func(user_id: String) -> void`.
var opener: Callable = Callable()
## The web profile, `{user_id}` replaced: "https://example.com/u/{user_id}". Empty means none.
@export var url_template: String = ""
## Show the built-in card when there is no opener and no url.
@export var card_enabled: bool = true
## Register under [constant SERVICE] on entering the tree.
@export var register_service: bool = true

var _registered: bool = false
var _card_layer: CanvasLayer = null

## Row keys that are plumbing, not figures: left off the card.
const HIDDEN_KEYS := ["user_id", "is_bot", "bot", "peer", "id", "key", "you", "name", "color", "colour", "team_color"]


func _enter_tree() -> void:
	if register_service and not Engine.is_editor_hint():
		GSRegistry.register(SERVICE, self)
		_registered = true


func _exit_tree() -> void:
	close_card()
	if _registered:
		GSRegistry.unregister_instance(SERVICE, self)
		_registered = false


## True when [method open_profile] would show something: an opener or a web url.
func can_open() -> bool:
	return opener.is_valid() or url_template != "" or card_enabled


## Opens [param user_id]'s profile. An empty id opens nothing. Returns whether something was opened.
func open_profile(user_id: String) -> bool:
	return open_row({"user_id": user_id})


## Opens the profile of a scoreboard [param row] (`user_id`, `name`, and its figures). The opener and the url get the user id; the card gets the whole row. Returns whether something was opened.
func open_row(row: Dictionary) -> bool:
	var user_id := str(row.get("user_id", ""))
	if user_id == "":
		return false
	requested.emit(user_id)
	if opener.is_valid():
		opener.call(user_id)
		return true
	if url_template != "":
		OS.shell_open(url_template.replace("{user_id}", user_id.uri_encode()))
		return true
	if card_enabled:
		return show_card(row)
	return false


## True while the built-in card is up.
func card_open() -> bool:
	return _card_layer != null and is_instance_valid(_card_layer)


## Shows the minimal profile card for [param row]: name, id, and each figure of the row. Replaces a card already up.
func show_card(row: Dictionary) -> bool:
	if not is_inside_tree():
		return false
	close_card()
	_card_layer = CanvasLayer.new()
	_card_layer.layer = 120
	var shade := Control.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_card())
	_card_layer.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "ProfileCard"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var box_style := StyleBoxFlat.new()
	box_style.bg_color = Color(0.09, 0.1, 0.13, 0.96)
	box_style.border_color = Color(0.35, 0.55, 0.9)
	box_style.set_border_width_all(2)
	box_style.set_corner_radius_all(8)
	box_style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", box_style)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(280, 0)
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var title := Label.new()
	title.name = "Name"
	title.text = str(row.get("name", "Player"))
	title.add_theme_font_size_override("font_size", 22)
	v.add_child(title)
	var uid := Label.new()
	uid.name = "UserId"
	uid.text = str(row.get("user_id", ""))
	uid.modulate = Color(1, 1, 1, 0.55)
	v.add_child(uid)
	v.add_child(HSeparator.new())
	for k in row:
		if str(k) in HIDDEN_KEYS or row[k] is Dictionary or row[k] is Array:
			continue
		var line := HBoxContainer.new()
		var key := Label.new()
		key.text = str(k).capitalize()
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		key.modulate = Color(1, 1, 1, 0.7)
		var val := Label.new()
		val.text = str(row[k])
		line.add_child(key)
		line.add_child(val)
		v.add_child(line)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	close.pressed.connect(close_card)
	v.add_child(close)
	add_child(_card_layer)
	return true


func close_card() -> void:
	if card_open():
		_card_layer.queue_free()
	_card_layer = null
