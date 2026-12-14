## Аналог localStorage: строки по ключу, хранятся в user://store.cfg
class_name Store
extends RefCounted

static var _cfg: ConfigFile = null
static func _load() -> void:
	if _cfg: return
	_cfg = ConfigFile.new(); _cfg.load("user://store.cfg")
static func getItem(key: String):
	_load(); return _cfg.get_value("ls", key) if _cfg.has_section_key("ls", key) else null
static func setItem(key: String, value: String) -> void:
	_load(); _cfg.set_value("ls", key, value); _cfg.save("user://store.cfg")
