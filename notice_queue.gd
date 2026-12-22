extends RefCounted
## Messages that wait for their turn: the game shows one at a time, and a new one replaces it. The trials and
## the hauls put their texts here, the game takes one out per step. No scene.
const MESSAGE_TIME := 2.5 # s before the next message may replace the last one

var _messages: Array[String] = []
var _hold := 0.0 # s until the next message may leave

func push(text: String) -> void:
    _messages.append(text)

## Takes back a message that still waits; nothing happens when it has left already.
func withdraw(text: String) -> void:
    _messages.erase(text)

func is_empty() -> bool:
    return _messages.is_empty()

## Drops all waiting messages, whoever pushed them: only for the owner, the game. The time after the last one goes on.
func clear() -> void:
    _messages.clear()

## No message leaves for at least `seconds`.
func hold(seconds: float) -> void:
    _hold = maxf(_hold,seconds)

## Once per physics frame, after everyone has pushed. Returns the message to show now, or "".
func step(dt: float) -> String:
    _hold = maxf(_hold-dt,0.0)
    if _messages.is_empty() or _hold>0.0:
        return ""
    _hold = MESSAGE_TIME
    return _messages.pop_front()
