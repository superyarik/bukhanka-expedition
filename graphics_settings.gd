extends RefCounted
## The player's choice of the graphics on disk, in a file of its own: settings.cfg, logbook.cfg and the records
## are never touched. A file that is missing, broken, newer or says nothing known means Auto, and stays as it is
## until the next save.
const CHOICES: Array[StringName] = [&"auto",&"mobile",&"balanced",&"ultra"] # in the order of the menu
const PATH := "user://graphics.cfg"
const SCHEMA := 1

var path: String

func _init(from := PATH) -> void:
    path = from

func load_choice() -> StringName:
    var cfg := ConfigFile.new()
    if cfg.load(path) != OK:
        return &"auto"
    var schema: Variant = cfg.get_value("graphics","schema",0)
    var choice := StringName(str(cfg.get_value("graphics","profile","auto")))
    return choice if schema is int and schema == SCHEMA and choice in CHOICES else &"auto"

## An error: the file could not be written, or the browser forgets it with the page.
func save_choice(choice: StringName) -> Error:
    var cfg := ConfigFile.new()
    cfg.set_value("graphics","schema",SCHEMA)
    cfg.set_value("graphics","profile",String(choice))
    var error := cfg.save(path)
    if error == OK and OS.has_feature("web") and not OS.is_userfs_persistent():
        return ERR_UNAVAILABLE
    return error
