class_name WindowTitle
extends RefCounted

## The desktop window's title bar: "GraveBound Client v1.1.42" from the version CI
## stamps into application/config/version. The project name stays as it is, since
## Godot keys the user data folder (settings, saved sign-in) on it.

const NAME := "GraveBound Client"


static func text(version: String) -> String:
	var trimmed := version.strip_edges().trim_prefix("v")
	if trimmed == "":
		return NAME
	if trimmed.substr(0, 1).is_valid_int():
		return "%s v%s" % [NAME, trimmed]
	return "%s (%s)" % [NAME, trimmed]


## Native builds only: a web page keeps its own tab title, a phone has no title bar.
static func apply(window: Window) -> void:
	if OS.has_feature("web") or OS.has_feature("android") or DisplayServer.get_name() == "headless":
		return
	window.title = text(String(ProjectSettings.get_setting("application/config/version", "")))
