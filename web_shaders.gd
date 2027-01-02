extends RefCounted
## The game's side of tools/web/shader_primer.js, which builds the shaders of the game beside it while the page loads.
## Whatever is missing there (the list, a worker, a cache that the browser shares) makes the answer no, and then the
## game draws nothing beforehand and loads as it would without a list.
const COVER_S := 3.0   # the cover waits so long for a worker that has nearly done
const SWITCH_S := 12.0 # and the change of the graphics, while the game goes on

## Asks the page; a test gives its own.
static var page := func(question: String) -> Variant:
    return JavaScriptBridge.eval("window.shaderPrimer ? shaderPrimer.%s : 0" % question) if OS.has_feature("web") else 0

## The graphics in force: other ones have other shaders. Before a change of them too: `ready` waits for the new ones.
static func choose(profile: StringName) -> void:
    _ask("choose('%s')" % profile)

## The graphics of the next start: the page reads them before the engine is there. Not what is for this run only.
static func remember(profile: StringName) -> void:
    _ask("remember('%s')" % profile)

## Before the world is built, and once the graphics are known. On a phone whose browser builds no shaders in a worker the
## page hands them over now: they are built beside the world.
static func hand() -> void:
    _ask("hand()")

static func ready(tree: SceneTree) -> void:
    await _answer(tree,"prepared()",SWITCH_S)

## After the first picture: whether the browser has the rest of what the warm-up would draw.
static func help(tree: SceneTree) -> bool:
    return await _answer(tree,"helps()",COVER_S)

## The cover goes, and the drive needs the processor.
static func stop() -> void:
    _ask("stop()")

## 1 yes, 0 no, -1 not known yet.
static func _ask(question: String) -> int:
    var answer: Variant = page.call(question)
    return int(answer) if answer is int or answer is float else 0

static func _answer(tree: SceneTree, question: String, seconds: float) -> bool:
    var until := Time.get_ticks_msec()+int(seconds*1000.0)
    var answer := _ask(question)
    while answer<0 and Time.get_ticks_msec()<until:
        await tree.process_frame
        answer = _ask(question)
    return answer>0
