extends RefCounted
## Concrete inspection ramp beside the road at the start: a level deck with an incline at each end.
## Its long axis runs along Z, like the road there. The free ride starts on the deck.
const CENTER := Vector2(8.0,-23.0)   # x and z of the deck middle; the ground along x=8 is nearly level
const DECK := 7.2                    # level part, metres along Z
const INCLINE := 6.4                 # each end, metres along Z
const RISE := 1.05                   # deck top above the ground at CENTER
const BEAM := 1.1                    # width of one track beam; the van's wheels run 0.75 m from the axis
const GAP := 0.4                     # open slot between the two beams
const HALF_LENGTH := DECK*0.5+INCLINE
const HALF_WIDTH := GAP*0.5+BEAM

static func footprint(p: Vector2) -> bool:
    return absf(p.x-CENTER.x) < HALF_WIDTH+0.05 and absf(p.y-CENTER.y) < HALF_LENGTH+0.05

## No stones under the ramp, beside it or on the two approaches.
static func keep_clear(p: Vector2) -> bool:
    return absf(p.x-CENTER.x) < HALF_WIDTH+1.2 and absf(p.y-CENTER.y) < HALF_LENGTH+5.0
