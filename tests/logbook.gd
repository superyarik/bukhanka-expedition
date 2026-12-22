extends SceneTree
## Logbook storage: places, counters, records, milestones, a damaged file.
const Logbook = preload("res://logbook.gd")
const PATH := "user://t-logbook.cfg"
var failures := 0

func _initialize() -> void:
	call_deferred("_probe")

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	failures += int(not ok)

func open(known: Array = []) -> RefCounted:
	var book := Logbook.new()
	book.load_from(PATH,known)
	return book

func _probe() -> void:
	DirAccess.remove_absolute(PATH)
	var book := open()
	check(book.places.is_empty() and book.count("ground_m")==0.0 and book.record("drift/best")==0.0,"a new logbook is empty")

	check(book.mark_place("ford"),"a new place is reported")
	check(not book.mark_place("ford"),"the same place is new only once")
	check(open(["ford","town"]).places.has("ford"),"a place is on disk at once")
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	check(cfg.get_value("meta","version",0)==1,"the file carries its version")
	cfg.set_value("places","bogus",true)
	cfg.save(PATH)
	var known := open(["ford","town"])
	check(known.places.has("ford") and not known.places.has("bogus"),"unknown places are left out")
	check(open().places.has("bogus"),"an empty list of places keeps them all")
	var saved: Dictionary = book.places
	book.load_from(PATH,["ford","town"])
	check(is_same(book.places,saved) and saved.has("ford"),"loading refills the same dictionary")

	book.add("ground_m",1500.0)
	check(book.dirty and book.count("ground_m")==1500.0 and open().count("ground_m")==0.0,"a counter stays in memory until flushed")
	book.flush()
	check(not book.dirty and open().count("ground_m")==1500.0,"flush writes the counter")
	check(not FileAccess.file_exists(PATH+".tmp"),"no temporary file is left")

	check(book.submit("drift/best",300.0),"a first record is an improvement")
	check(not book.submit("drift/best",200.0),"a worse result is not")
	check(book.record("drift/best")==300.0 and open().record("drift/best")==300.0,"the best result is kept and saved")

	var file := FileAccess.open(PATH,FileAccess.WRITE)
	file.store_string("[[[мусор")
	file.close()
	book.load_from(PATH)
	check(book.places.is_empty() and book.count("ground_m")==0.0 and book.record("drift/best")==0.0 and not book.dirty,"a damaged file gives an empty logbook")
	book.add("washes",1.0)
	book.flush()
	check(cfg.load(PATH)==OK and open().count("washes")==1.0,"the damaged file is replaced by a readable one")

	check(Logbook.milestone(9990.0,10010.0)==10,"10 km passed")
	check(Logbook.milestone(10010.0,10500.0)==0,"no step between 10 and 25 km")
	check(Logbook.milestone(0.0,1200.0)==1,"the first kilometre")
	check(Logbook.milestone(900.0,5100.0)==5,"the highest of the passed steps")

	DirAccess.remove_absolute(PATH)
	print("LOGBOOK failures=",failures)
	quit(int(failures!=0))
