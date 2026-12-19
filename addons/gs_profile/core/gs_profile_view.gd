class_name GSProfileView
extends Node

## The "open this player's profile" service a scoreboard (GameSpice Menu's) asks for by name, so a row click needs no import of any profile screen. Add one to the tree; it registers as [constant SERVICE]. It shows nothing itself: [member opener] is the game's own profile screen, else [member url_template] opens the player's web profile. [signal requested] fires either way, for a game that prefers to connect.

const SERVICE := &"gs_profile_view"

## A player's profile was asked for.
signal requested(user_id: String)

## The game's profile screen: `func(user_id: String) -> void`.
var opener: Callable = Callable()
## The web profile, `{user_id}` replaced: "https://example.com/u/{user_id}". Empty means none.
@export var url_template: String = ""
## Register under [constant SERVICE] on entering the tree.
@export var register_service: bool = true

var _registered: bool = false


func _enter_tree() -> void:
	if register_service and not Engine.is_editor_hint():
		GSRegistry.register(SERVICE, self)
		_registered = true


func _exit_tree() -> void:
	if _registered:
		GSRegistry.unregister_instance(SERVICE, self)
		_registered = false


## True when [method open_profile] would show something: an opener or a web url.
func can_open() -> bool:
	return opener.is_valid() or url_template != ""


## Opens [param user_id]'s profile. An empty id opens nothing. Returns whether something was opened.
func open_profile(user_id: String) -> bool:
	if user_id == "":
		return false
	requested.emit(user_id)
	if opener.is_valid():
		opener.call(user_id)
		return true
	if url_template != "":
		OS.shell_open(url_template.replace("{user_id}", user_id.uri_encode()))
		return true
	return false
