extends SceneTree
## Logbook storage: places, counters, records, milestones, a damaged file, failed saves.
const Logbook = preload("res://logbook.gd")
const PATH := "user://t-logbook.cfg"
var failures := 0

## A full disk: the write reports success, but the file is empty.
class FullDisk extends Logbook:
	func _write(to: String) -> Error:
		FileAccess.open(to,FileAccess.WRITE).close()
		return OK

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
	DirAccess.remove_absolute(PATH+".tmp")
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

	_failed_saves()
	_foreign_values()
	_interrupted_rename()

	check(Logbook.milestone(9990.0,10010.0)==10,"10 km passed")
	check(Logbook.milestone(10010.0,10500.0)==0,"no step between 10 and 25 km")
	check(Logbook.milestone(0.0,1200.0)==1,"the first kilometre")
	check(Logbook.milestone(900.0,5100.0)==5,"the highest of the passed steps")

	DirAccess.remove_absolute(PATH)
	print("LOGBOOK failures=",failures)
	quit(int(failures!=0))

## The errors printed here by ConfigFile and the warnings of the logbook are expected.
func _failed_saves() -> void:
	var lost := Logbook.new()
	lost.load_from("user://no-such-dir/logbook.cfg")
	lost.add("taxi",1.0)
	lost.flush()
	check(lost.dirty and lost.save_failed,"a missing directory: the save fails and the counter stays unsaved")

	DirAccess.remove_absolute(PATH)
	var book := open()
	book.add("taxi",5.0)
	book.flush()
	var good := FileAccess.get_file_as_bytes(PATH)
	check(not good.is_empty() and not book.save_failed,"a good logbook is on disk")
	DirAccess.make_dir_absolute(PATH+".tmp")
	book.add("taxi",1.0)
	book.flush()
	check(FileAccess.get_file_as_bytes(PATH)==good and book.dirty and book.save_failed,"a blocked temporary file leaves the old logbook alone")
	DirAccess.remove_absolute(PATH+".tmp")
	book.flush()
	check(not book.dirty and not book.save_failed and open().count("taxi")==6.0,"the next successful save clears the failure")

	good = FileAccess.get_file_as_bytes(PATH)
	var full := FullDisk.new()
	full.load_from(PATH)
	full.add("taxi",1.0)
	full.flush()
	check(FileAccess.get_file_as_bytes(PATH)==good and full.dirty and full.save_failed,"an empty temporary file never replaces the old logbook")
	check(not FileAccess.file_exists(PATH+".tmp"),"the bad temporary file is removed")

func _foreign_values() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta","version",7)
	cfg.set_value("stats","ground_m",[1,2])
	cfg.set_value("records","drift/best","много")
	cfg.save(PATH)
	var book := open()
	check(book.count("ground_m")==0.0 and book.record("drift/best")==0.0,"values that are not numbers count as zero")
	book.mark_place("ford")
	cfg.load(PATH)
	check(cfg.get_value("meta","version")==7 and cfg.has_section_key("places","ford"),"the version of a later release is kept")

func _interrupted_rename() -> void:
	DirAccess.remove_absolute(PATH)
	var cfg := ConfigFile.new()
	cfg.set_value("places","ford",true)
	cfg.save(PATH+".tmp")
	check(open().places.has("ford"),"a logbook left in the temporary file is loaded")
	DirAccess.remove_absolute(PATH)
	DirAccess.remove_absolute(PATH+".tmp")
	var file := FileAccess.open(PATH+".tmp",FileAccess.WRITE)
	file.store_string("[[[мусор")
	file.close()
	check(open().places.is_empty(),"a damaged temporary file gives an empty logbook")
	DirAccess.remove_absolute(PATH+".tmp")
