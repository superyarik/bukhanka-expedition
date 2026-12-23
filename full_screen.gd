extends RefCounted
## The whole screen for the game: a key on a computer, a ☰ button in a phone's browser.
## A phone app owns the screen already and needs neither.

## What an iPhone's browser gets instead: it lets no page take the screen,
## only a game opened from its home-screen icon runs without the browser's bars.
const HOME_SCREEN_HINT := "Во весь экран: «Поделиться» → «На экран „Домой“»"

## Whether the game may take the whole screen here.
static func available() -> bool:
    if OS.has_feature("web"):
        return bool(JavaScriptBridge.eval("!!(document.fullscreenEnabled||document.webkitFullscreenEnabled)",true))
    return not OS.has_feature("mobile")

## The screen is the game's already: it was opened from its home-screen icon (an installed web app).
static func given() -> bool:
    if not OS.has_feature("web"):
        return false
    return bool(JavaScriptBridge.eval("matchMedia('(display-mode: fullscreen)').matches||navigator.standalone===true",true))

## A phone's browser turns the picture with the phone; a full screen holds it on its long side.
## A computer refuses the lock, which is fine.
static func keep_landscape() -> void:
    if OS.has_feature("web"):
        JavaScriptBridge.eval("document.addEventListener('fullscreenchange',function(){if(document.fullscreenElement&&screen.orientation&&screen.orientation.lock){screen.orientation.lock('landscape').catch(function(){})}})",true)

static func on(window: Window) -> bool:
    return window.mode==Window.MODE_FULLSCREEN or window.mode==Window.MODE_EXCLUSIVE_FULLSCREEN

## A browser obeys only inside the handler of a key or a touch: call it from `_input` or `_unhandled_input`.
static func toggle(window: Window) -> void:
    window.mode = Window.MODE_WINDOWED if on(window) else Window.MODE_FULLSCREEN
