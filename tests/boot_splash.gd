extends SceneTree
## The start-up screen and the icon show the game's own emblem, not the engine logo.
var fails := 0

func check(yes: bool, msg: String) -> void:
    print(("PASS " if yes else "FAIL ")+msg)
    fails += int(not yes)

func _initialize() -> void:
    var path := str(ProjectSettings.get_setting("application/boot_splash/image"))
    check(bool(ProjectSettings.get_setting("application/boot_splash/show_image")) and path == "res://art/splash.png","the boot splash is the game's own picture (%s)" % path)
    var picture := Image.load_from_file(ProjectSettings.globalize_path(path))
    check(picture != null and picture.get_width() >= 1280 and picture.get_width()*9 == picture.get_height()*16,"it is a 16:9 picture at least 1280 wide")
    var back: Color = ProjectSettings.get_setting("application/boot_splash/bg_color")
    if picture != null:
        var corner := picture.get_pixel(2,2)
        check(absf(corner.r-back.r)+absf(corner.g-back.g)+absf(corner.b-back.b) < 0.03,"the screen around the picture has the colour of its edge")
    check(int(ProjectSettings.get_setting("application/boot_splash/stretch_mode")) == 1,"the picture is fitted into the screen whole")
    # The icon in the dock, the taskbar and on the phone's home screen: the van alone, no title.
    var icon_path := str(ProjectSettings.get_setting("application/config/icon"))
    check(icon_path == "res://icon.png","the game icon is the emblem picture (%s)" % icon_path)
    var icon := Image.load_from_file(ProjectSettings.globalize_path(icon_path))
    check(icon != null and icon.get_width() == icon.get_height() and icon.get_width() >= 512,"the icon is square, at least 512 px")
    if icon != null:
        var last := icon.get_width()-1
        var middle := icon.get_pixel(last/2,last/2)
        check(icon.get_pixel(0,0).a < 0.02 and icon.get_pixel(last,last).a < 0.02 and middle.a > 0.98,"its corners are rounded off, the middle is solid")
        check(icon.get_pixel(last/2,2).a > 0.98 and icon.get_pixel(2,last/2).a > 0.98,"the picture fills the icon to its edges")
    # Android shows only the middle two thirds of its own layers; without them it would crop the
    # desktop icon, and themed icons would show the engine logo.
    var presets := ConfigFile.new()
    presets.load("res://export_presets.cfg")
    for key: String in ["adaptive_foreground_432x432","adaptive_monochrome_432x432"]:
        var layer_path := str(presets.get_value("preset.0.options","launcher_icons/"+key,""))
        var layer := Image.load_from_file(ProjectSettings.globalize_path(layer_path)) if layer_path != "" else null
        check(layer != null and layer.get_width() == 432 and layer.get_height() == 432,"the Android icon layer %s is a 432 px picture (%s)" % [key,layer_path])
    # The dock and the taskbar take `config/icon` when the game starts; a native icon would override it.
    # The web export makes the favicon and the home-screen icons from the same picture unless the
    # preset names its own.
    for key: String in ["macos_native_icon","windows_native_icon"]:
        check(str(ProjectSettings.get_setting("application/config/"+key,"")) == "","no separate %s: the dock and the taskbar show the game icon" % key)
    check(str(presets.get_value("preset.1","platform","")) == "Web","the second export preset is the web one")
    for key: String in ["icon_144x144","icon_180x180","icon_512x512"]:
        check(str(presets.get_value("preset.1.options","progressive_web_app/"+key,"")) == "","the web icon %s is made from the game icon" % key)
    quit(int(fails != 0))
