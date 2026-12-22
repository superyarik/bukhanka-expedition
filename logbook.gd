extends RefCounted
## The persistent logbook: visited places, distance and event counters, best results. No scene.

const DEFAULT_PATH := "user://logbook.cfg"
const VERSION := 1
## Distances worth a message, km.
const KM_STEPS: Array[int] = [1,5,10,25,50,100,250,500,1000]

var path := DEFAULT_PATH
var places: Dictionary = {} # id -> true; the same object for the life of the logbook
var dirty := false
var save_failed := false # the outcome of the last write
var _cfg := ConfigFile.new()

## A missing or damaged file gives an empty logbook. An empty `known_places` keeps every place.
## Without the file, a temporary one is read: the game was killed just before the rename.
func load_from(from := DEFAULT_PATH, known_places: Array = []) -> void:
	path = from
	dirty = false
	save_failed = false
	places.clear()
	_cfg = ConfigFile.new()
	var tmp := path+".tmp"
	var interrupted := not FileAccess.file_exists(path) and FileAccess.file_exists(tmp)
	if _cfg.load(tmp if interrupted else path) != OK:
		_cfg = ConfigFile.new()
		return
	if interrupted: # finish the rename: the next save overwrites the temporary file
		DirAccess.rename_absolute(tmp,path)
	if _cfg.has_section("places"):
		for id in _cfg.get_section_keys("places"):
			if known_places.is_empty() or id in known_places:
				places[id] = true

## True when the place is new. Saved at once.
func mark_place(id: String) -> bool:
	if places.has(id):
		return false
	places[id] = true
	_cfg.set_value("places",id,true)
	_save()
	return true

## Memory only: call `flush()` to write.
func add(stat: String, amount: float) -> void:
	_cfg.set_value("stats",stat,count(stat)+amount)
	dirty = true

func count(stat: String) -> float:
	return _number("stats",stat)

func flush() -> void:
	if dirty:
		_save()

## Keeps the largest value. True on an improvement, which is saved at once.
func submit(key: String, value: float) -> bool:
	if value <= record(key):
		return false
	_cfg.set_value("records",key,value)
	_save()
	return true

func record(key: String) -> float:
	return _number("records",key)

## 0 for a missing value and for one that is not a number.
func _number(section: String, key: String) -> float:
	var value: Variant = _cfg.get_value(section,key,0.0)
	return float(value) if value is int or value is float else 0.0

## Highest step of `KM_STEPS` passed between the two distances (metres), or 0.
static func milestone(before_m: float, after_m: float) -> int:
	var passed := 0
	for km in KM_STEPS:
		if before_m < km*1000.0 and after_m >= km*1000.0:
			passed = km
	return passed

func _write(to: String) -> Error:
	return _cfg.save(to)

## Written aside, read back and renamed: neither an interrupted save nor a full disk harms the old file.
func _save() -> void:
	_cfg.set_value("meta","version",maxi(int(_number("meta","version")),VERSION)) # a later release may have written it
	var tmp := path+".tmp"
	# On a full disk ConfigFile.save() may return OK and leave an empty file.
	var written := _write(tmp) == OK and FileAccess.get_file_as_bytes(tmp) == _cfg.encode_to_text().to_utf8_buffer()
	if not written and FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
	save_failed = not written or DirAccess.rename_absolute(tmp,path) != OK
	dirty = save_failed
	if save_failed:
		push_warning("Logbook is not saved: "+path)
