extends RefCounted
## The persistent logbook: visited places, distance and event counters, best results. No scene.

const DEFAULT_PATH := "user://logbook.cfg"
const VERSION := 1
## Distances worth a message, km.
const KM_STEPS: Array[int] = [1,5,10,25,50,100,250,500,1000]

var path := DEFAULT_PATH
var places: Dictionary = {} # id -> true; the same object for the life of the logbook
var dirty := false
var _cfg := ConfigFile.new()

## A missing or damaged file gives an empty logbook. An empty `known_places` keeps every place.
func load_from(from := DEFAULT_PATH, known_places: Array = []) -> void:
	path = from
	dirty = false
	places.clear()
	_cfg = ConfigFile.new()
	if _cfg.load(path) != OK:
		_cfg = ConfigFile.new()
		return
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
	return float(_cfg.get_value("stats",stat,0.0))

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
	return float(_cfg.get_value("records",key,0.0))

## Highest step of `KM_STEPS` passed between the two distances (metres), or 0.
static func milestone(before_m: float, after_m: float) -> int:
	var passed := 0
	for km in KM_STEPS:
		if before_m < km*1000.0 and after_m >= km*1000.0:
			passed = km
	return passed

## Written aside and renamed, so an interrupted save never leaves half a file.
func _save() -> void:
	_cfg.set_value("meta","version",VERSION)
	var tmp := path+".tmp"
	dirty = _cfg.save(tmp) != OK or DirAccess.rename_absolute(tmp,path) != OK
