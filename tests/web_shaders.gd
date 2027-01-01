extends SceneTree
## What is put into the page of a web build after its export. The list of shaders (tools/web/shader_list.cjs) belongs to
## this very build: otherwise the browser builds what nobody asks for, and the first visit stops as it did without the
## list. The pictures are the light ones (tools/web/page_pictures.py). Builds to check are named after "--", a folder
## with index.html or the single file:
##     godot --headless --path . --script res://tests/web_shaders.gd -- <web folder> <Bukhanka-Expedition.html>
## Without a build it shows on small made-up ones that each fault is seen, and that the light pictures are those of the
## present art/splash.png and icon.png.
const PRIMER := "res://tools/web/shader_primer.js"
const PICTURES := "res://tools/web/pictures"
const ENGINE := "<script src=\"index.js\"></script>"      # the folder
const ENGINE_INSIDE := "async function bundledAsset("     # the single file, tools/desktop/offline.py
const MOST := 1 << 20 # bytes that the list may add to the page
const LEAST := 100    # programs of one page; the start view alone needs more
const PAGES: Array[String] = ["desktop","desktop-mobile","touch","touch-balanced"] # of tools/web/shader_list.cjs
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _run() -> void:
    var builds := OS.get_cmdline_user_args()
    for build in builds:
        var found := faults(build)
        check(found.is_empty(),"%s has its own list of shaders and the light pictures%s" % [build.get_file() if build.get_file() else build,"" if found.is_empty() else ": "+"; ".join(found)])
    if builds.is_empty():
        _made_up()
        _pictures()
    quit(1 if failures else 0)

## What is wrong with a build; empty when all is well.
func faults(build: String) -> PackedStringArray:
    var single := build.ends_with(".html")
    var page := FileAccess.get_file_as_string(build if single else build.path_join("index.html"))
    if page.is_empty():
        return ["no page"]
    var words := _tag(page,"shader-list")
    if words.is_empty():
        return ["no list, run tools/web/shader_list.cjs after the export"]
    if words.length()>MOST:
        return ["the list takes %d KB" % (words.length()/1024)]
    var found: PackedStringArray = []
    var primer := page.find(FileAccess.get_file_as_string(PRIMER).strip_edges())
    if primer<0:
        found.append("another shader_primer.js")
    elif page.find("id=\"shader-list\"")>primer or page.find(ENGINE_INSIDE if single else ENGINE)<primer:
        found.append("the primer does not stand between the list and the engine")
    var packed := Marshalls.base64_to_raw(words)
    var list: Variant = JSON.parse_string(packed.decompress_dynamic(-1,FileAccess.COMPRESSION_GZIP).get_string_from_utf8()) if packed.size()>2 and packed[0]==0x1f else null
    if list is not Dictionary:
        return found+PackedStringArray(["the list cannot be read"])
    for part: Array in [["made",TYPE_DICTIONARY],["pages",TYPE_DICTIONARY],["under",TYPE_DICTIONARY],["programs",TYPE_ARRAY],["texts",TYPE_ARRAY],["lines",TYPE_ARRAY]]:
        if typeof(list.get(part[0]))!=part[1]:
            return found+PackedStringArray(["the list has no \"%s\"" % part[0]])
    for part: String in ["pck","wasm"]:
        var file := "index."+part
        var bytes := Marshalls.base64_to_raw(_tag(page,file)).decompress_dynamic(-1,FileAccess.COMPRESSION_GZIP) if single else FileAccess.get_file_as_bytes(build.path_join(file))
        if _sum(bytes)!=list.made.get(part):
            found.append("the list was made with another "+file)
    for name in PAGES:
        var programs: Array = list.pages[name] if list.pages.get(name) is Array else []
        var under: Variant = list.under.get(name)
        if under is not float or under<2 or under>programs.size():
            found.append("nobody knows which programs of the %s page are drawn under the cover" % name)
        if programs.size()<LEAST:
            found.append("only %d programs for the %s page" % [programs.size(),name])
        elif not programs.all(func(i: Variant) -> bool: return i is float and i<list.programs.size()):
            found.append("the %s page names programs that are not in the list" % name)
    var worker := FileAccess.get_file_as_string(build.path_join("index.service.worker.js")) if not single and FileAccess.file_exists(build.path_join("index.service.worker.js")) else ""
    if worker and not "CACHED_FILES = [\"index.html\"" in worker:
        found.append("the page with the list is not kept for playing without a network")
    for picture: Array in [["splash.webp","index.webp","webp"],["icon.png","index.icon.png","png"]]:
        var light := FileAccess.get_file_as_bytes(PICTURES.path_join(picture[0]))
        if not (("\"data:image/%s;base64,%s\"" % [picture[2],Marshalls.raw_to_base64(light)] if single else "\""+picture[1]+"\"") in page) or (not single and FileAccess.get_file_as_bytes(build.path_join(picture[1]))!=light):
            found.append("%s is not that of tools/web/pictures, run tools/web/page_pictures.py after the export" % picture[1])
    if not single and FileAccess.file_exists(build.path_join("index.png")):
        found.append("the heavy index.png is still there")
    return found

## What stands in <script ... id="name">...</script>.
func _tag(page: String, name: String) -> String:
    var head := "id=\"%s\">" % name
    var from := page.find(head)
    return "" if from<0 else page.substr(from+head.length(),page.find("<",from+head.length())-from-head.length())

func _sum(bytes: PackedByteArray) -> String:
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(bytes)
    return hash.finish().hex_encode()

## Their sources have not changed since they were made.
func _pictures() -> void:
    var lines := FileAccess.get_file_as_string(PICTURES.path_join("made_from.sha256")).strip_edges().split("\n")
    check(lines.size()==2,"the light pictures name their sources")
    for line in lines:
        var file := line.get_slice("  ",1)
        check(FileAccess.get_sha256("res://"+file)==line.get_slice("  ",0),"the light picture of the page is made from the present %s, see tools/web/page_pictures.py" % file)

func _made_up() -> void:
    var list := _list("game","engine")
    var primer := FileAccess.get_file_as_string(PRIMER).strip_edges()
    check(_seen(list,primer).is_empty(),"a folder with its own list is accepted")
    check(_seen(list,primer,true).is_empty(),"so is the single file")
    for single: bool in [false,true]:
        var where := " (single file)" if single else ""
        check("no list" in _seen("",primer,single),"no list is seen"+where)
        check("another index.pck" in _seen(_list("former game","engine"),primer,single),"the list of another game is seen"+where)
        check("another index.wasm" in _seen(_list("game","former engine"),primer,single),"the list of another engine is seen"+where)
        check("another shader_primer.js" in _seen(list,primer.replace("flush","finish"),single),"another primer is seen"+where)
        check("stand between" in _seen(list,primer,single,true),"a primer behind the engine is seen"+where)
        var heavy := _seen(list,primer,single,false,true)
        check("index.webp is not" in heavy and "index.icon.png is not" in heavy and ("heavy index.png" in heavy or single),"the heavy pictures of the export are seen"+where)
    check("only 3 programs for the touch page" in _seen(_list("game","engine",3),primer),"a list without the touch page is seen")
    check("cannot be read" in _seen("AAAA",primer),"a broken list is seen")
    for part: String in ["made","pages","under","programs","texts","lines"]:
        check("has no \"%s\"" % part in _seen(_list("game","engine",LEAST,part),primer),"a list without \"%s\" is seen" % part)
    for under: int in [1,LEAST+1]:
        check("drawn under the cover" in _seen(_list("game","engine",LEAST,"",under),primer),"a list with %d of %d programs under the cover is seen" % [under,LEAST])
    check("without a network" in _seen(list,primer,false,false,false,"index.js"),"a worker that does not keep the page is seen")
    check("takes" in _seen(list+"A".repeat(MOST),primer),"a list that is too heavy is seen")

func _list(game: String, engine: String, touch := LEAST, without := "", under := 2) -> String:
    var list := {"made":{"pck":_sum(game.to_utf8_buffer()),"wasm":_sum(engine.to_utf8_buffer())},"pages":{},"under":{},
        "programs":range(LEAST).map(func(i: int) -> Array: return [i,i]),"texts":[[0]],"lines":["x"]}
    for name in PAGES:
        list.pages[name] = range(touch if name=="touch" else LEAST)
        list.under[name] = under
    list.erase(without)
    return Marshalls.raw_to_base64(JSON.stringify(list).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))

func _seen(list: String, primer: String, single := false, behind := false, heavy := false, kept := "index.html") -> String:
    var folder := "user://web-shaders-test"
    DirAccess.make_dir_recursive_absolute(folder)
    var engine := ENGINE
    if single:
        engine = ""
        for part: String in ["pck game","wasm engine"]:
            engine += "<script type=\"application/octet-stream\" id=\"index.%s\">%s</script>\n" % [part.get_slice(" ",0),Marshalls.raw_to_base64(part.get_slice(" ",1).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))]
        engine += "<script>\n"+ENGINE_INSIDE+"name) {}\n</script>"
    var ours := "<script type=\"application/octet-stream\" id=\"shader-list\">%s</script>\n<script>\n%s\n</script>\n" % [list,primer] if list else ""
    var page := engine+ours if behind else ours+engine
    var splash := "index.png" if heavy else "index.webp"
    var bytes := {splash:"heavy".to_utf8_buffer() if heavy else FileAccess.get_file_as_bytes(PICTURES.path_join("splash.webp")),
        "index.icon.png":"heavy".to_utf8_buffer() if heavy else FileAccess.get_file_as_bytes(PICTURES.path_join("icon.png"))}
    for name in ["index.png","index.webp"]:
        DirAccess.remove_absolute(folder.path_join(name))
    for name: String in bytes:
        FileAccess.open(folder.path_join(name),FileAccess.WRITE).store_buffer(bytes[name])
        page += "<img src=\"%s\">" % ("data:image/%s;base64,%s" % [name.get_extension(),Marshalls.raw_to_base64(bytes[name])] if single else name)
    for file: Array in [["index.html","<body>\n"+page+"\n</body>"],["index.pck","game"],["index.wasm","engine"],["index.service.worker.js","const CACHED_FILES = [\"%s\"];" % kept]]:
        FileAccess.open(folder.path_join(file[0]),FileAccess.WRITE).store_string(file[1])
    return "; ".join(faults(folder.path_join("index.html") if single else folder))
