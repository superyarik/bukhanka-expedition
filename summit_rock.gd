extends Resource
## What tools/bake_summit.gd has worked out of the big rock over the mountain hangar: numbers only, summit_layout.gd
## reads them and summit.gd builds from them. World coordinates.

@export var made_from := ""                    ## bake_summit.gd, the numbers of summit_layout.gd and the land, as one hash
@export var road := PackedVector3Array()      ## the centre line of the road, a point every metre, from the gravel to the top
@export var half := PackedFloat32Array()      ## half of its width there
## The surface of the road and then of the rock, three corners for each triangle: the height of the world and what one
## bumps into. Seen from above no two of them lie over each other.
@export var faces := PackedVector3Array()
@export var road_corners := 0                 ## how many of these corners belong to the road
## What stands on it and is bumped into, but is no ground: the edge of the road and the blocks at the foot.
@export var loose_faces := PackedVector3Array()
## Squares of CELL metres from `corner` on, `across` of them in a row: in `listed` the first corners of their faces.
@export var corner := Vector2.ZERO
@export var across := 0
@export var starts := PackedInt32Array()
@export var listed := PackedInt32Array()
@export var road_at := PackedInt32Array()      ## for each square the metre of the road next to it, -1 far away
@export var outline := PackedVector2Array()   ## the foot of the rock
## Surface arrays of what is drawn. The first is all that the camera can see from before the gate and out of the hall
## (SummitLayout.before_gate): there the others are left out.
@export var chunks: Array = []
@export var shades: Array = []                ## the same without the road in small pieces, places only: what casts the shadow
## The same rock in few faces, with the hill under it: what one sees of it behind the view distance (summit_far.gdshader).
## Colours with the cover of the haze in a; UV.x 1 for what lies on a face.
@export var far_body: Array = []
