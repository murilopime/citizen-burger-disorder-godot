class_name GameSettings
extends RefCounted
## The player's options, kept between runs in user://settings.cfg (Unity
## kept them in PlayerPrefs). Static, so every script can read them, also
## when a tool runs with --script before autoloads exist.

const PATH := "user://settings.cfg"
const VERSION := "00-05-06"  ## menu.cs versionName "Kritz-CBD-00-05-06"

static var username := ""
## MouseLook sensitivity, 1-20 like the original slider (10 = default).
static var sensitivity := 10.0
static var invert_look := false
static var show_hints := true  ## the line at the bottom of the screen (HintLine)
static var debug_mode := false  ## a Debug page in the menus (DebugPanel)
static var show_paths := true  ## in debug mode: where customers and rats are going (NavView)
static var address := ""  ## of the last online game joined
static var port := Net.PORT
static var _loaded := false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	username = str(cfg.get_value("player", "username", username))
	sensitivity = clampf(float(cfg.get_value("controls", "sensitivity", sensitivity)), 1.0, 20.0)
	invert_look = bool(cfg.get_value("controls", "invert_look", invert_look))
	show_hints = bool(cfg.get_value("interface", "show_hints", show_hints))
	debug_mode = bool(cfg.get_value("interface", "debug_mode", debug_mode))
	show_paths = bool(cfg.get_value("interface", "show_paths", show_paths))
	address = str(cfg.get_value("online", "address", address))
	port = clampi(int(cfg.get_value("online", "port", port)), 1, 65535)


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "username", username)
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("controls", "invert_look", invert_look)
	cfg.set_value("interface", "show_hints", show_hints)
	cfg.set_value("interface", "debug_mode", debug_mode)
	cfg.set_value("interface", "show_paths", show_paths)
	cfg.set_value("online", "address", address)
	cfg.set_value("online", "port", port)
	cfg.save(PATH)


## Degrees of turn per pixel of mouse movement for the current sensitivity.
static func degrees_per_pixel() -> float:
	ensure_loaded()
	return sensitivity * 0.015
