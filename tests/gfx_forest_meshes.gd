extends RefCounted
## What tests/gfx_forest.gd asks of the meshes and of the atlas of the trees; see art/tools/build_forest.py,
## build_forest_pc.py and build_foliage.py for what the vertices and the picture hold.
const OldTrees = preload("res://forest_old.gd")
const Forest = preload("res://forest_visuals.gd")
const NEAR_TRIANGLES := 320 # of one near tree, the budget of a weak phone
const FAR_TRIANGLES := 90   # of one far tree: the whole forest is drawn with it
const FULL_TRIANGLES := 1500 # of a tree of a PC up to 30 m
const SPARSE_TRIANGLES := 350 # and up to 80 m
const SCISSOR := 0.45 # ALPHA_SCISSOR_THRESHOLD of foliage_cards.gdshader
# The cells of the atlas, as build_foliage.py lays them out: two columns of bark, then branches.
const BARK_WIDTH := 320
const CELL := Vector2i(352,256)

var check: Callable # (ok, label)
var old := {} # kind -> box of the leaves of a tree of 0.39.0, 1 high

func _init(check_: Callable, props: Dictionary) -> void:
    check = check_
    for kind: String in ["fir","birch"]:
        var parts: Array = OldTrees.parts([StringName(kind),Vector3.ZERO,1.0,0.0,Color.WHITE,Color.WHITE])
        for part: Array in parts.slice(1):
            var piece: AABB = part[1]*(OldTrees.cone() if part[0] == "pine" else props[part[0]]).get_aabb()
            old[kind] = old[kind].merge(piece) if old.has(kind) else piece

## The box of the vertices that carry the tint of the tree (the leaves), or of the others.
static func box_of(mesh: Mesh, leaves: bool) -> AABB:
    var arrays := mesh.surface_get_arrays(0)
    var box: Variant = null
    for i in arrays[Mesh.ARRAY_VERTEX].size():
        if (arrays[Mesh.ARRAY_COLOR][i].a > 0.0) != leaves: continue
        box = AABB(arrays[Mesh.ARRAY_VERTEX][i],Vector3.ZERO) if box == null else box.expand(arrays[Mesh.ARRAY_VERTEX][i])
    return AABB() if box == null else box

## Points round the crown of a tree 1 high, whatever way it is turned: in slices, each as wide as it gets.
static func ring_of(mesh: Mesh) -> PackedVector3Array:
    var arrays := mesh.surface_get_arrays(0)
    var slices := {}
    for i in arrays[Mesh.ARRAY_VERTEX].size():
        if arrays[Mesh.ARRAY_COLOR][i].a == 0.0: continue
        var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
        var slice := floori(at.y*12.0)
        slices[slice] = maxf(slices.get(slice,0.0),Vector2(at.x,at.z).length())
    var top := box_of(mesh,true).end.y
    var points := PackedVector3Array()
    for slice: int in slices:
        for turn in 8:
            for y: float in [slice/12.0,minf((slice+1)/12.0,top)]:
                points.append(Vector3(cos(turn*TAU/8.0)*slices[slice],y,sin(turn*TAU/8.0)*slices[slice]))
    return points

## How well the place of a vertex holds snow: [on this tree, on the far tree], out of UV2.y.
static func holds(mark: float) -> Vector2:
    return Vector2(fposmod(mark,1.0)/0.99,floorf(mark)/100.0)

func opaque_trees(models: Dictionary) -> void:
    var names := models.keys().filter(func(name: String) -> bool: return name.ends_with("_near") or name.ends_with("_far"))
    names.sort()
    check.call(names == ["birch_far","birch_near","fir_far","fir_near"],"four opaque meshes: %s" % [names])
    var formats := {}
    for name: String in names:
        var mesh: ArrayMesh = models[name]
        var near := name.ends_with("near")
        formats[mesh.surface_get_format(0)] = true
        _plain(name,mesh,NEAR_TRIANGLES if near else FAR_TRIANGLES)
        _outline(name,mesh,0.08)
        var arrays := mesh.surface_get_arrays(0)
        var strange := 0
        var moving := 0
        var catching := 0
        for i in arrays[Mesh.ARRAY_VERTEX].size():
            var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
            var marks: Vector2 = arrays[Mesh.ARRAY_TEX_UV2][i]
            var hold := holds(marks.y)
            strange += int(marks.x > -0.99 if not near else marks.x < -0.01 or marks.x > 1.001)
            strange += int(hold.x < 0.0 or hold.x > 1.001 or hold.y < 0.0 or hold.y > 1.001)
            strange += int(near and at.y < 0.05 and marks.x > 0.01)
            strange += int(not near and absf(hold.x-hold.y) > 0.02)
            moving += int(marks.x > 0.7)
            catching += int(hold.x > 0.5)
        check.call(strange == 0 and (moving > 0) == near and catching > 0,"%s: marks of level, wind (0 at the root) and snow are in UV2" % name)
    check.call(formats.size() == 1,"one vertex format for all: one shader variant")
    # At the hand-over UV has brought the leaves of the near tree to the outline of the far one.
    for kind: String in old:
        var arrays: Array = (models[kind+"_near"] as ArrayMesh).surface_get_arrays(0)
        var box: Variant = null
        for i in arrays[Mesh.ARRAY_VERTEX].size():
            if arrays[Mesh.ARRAY_COLOR][i].a == 0.0: continue
            var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
            var way: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
            at = Vector3(at.x*way.x,at.y+way.y,at.z*way.x)
            box = AABB(at,Vector3.ZERO) if box == null else box.expand(at)
        var far := box_of(models[kind+"_far"],true)
        check.call(box.position.distance_to(far.position) < 0.03 and box.end.distance_to(far.end) < 0.03,
            "%s: drawn in, the near tree fills the outline of the far one (%.3v, %.3v against %.3v, %.3v)" % [kind,box.position,box.end,far.position,far.end])

## The trees of a PC: a full one and a sparse one of each kind, with cards from the atlas.
func trees_of_cards(models: Dictionary) -> void:
    var names := models.keys().filter(func(name: String) -> bool: return name.ends_with("_full") or name.ends_with("_sparse"))
    names.sort()
    check.call(names == ["birch_full","birch_sparse","fir_full","fir_sparse"],"four meshes with cards: %s" % [names])
    var formats := {}
    for name: String in names:
        var mesh: ArrayMesh = models[name]
        formats[mesh.surface_get_format(0)] = true
        _plain(name,mesh,FULL_TRIANGLES if name.ends_with("full") else SPARSE_TRIANGLES)
        _outline(name,mesh,0.12)
        var arrays := mesh.surface_get_arrays(0)
        var strange := 0
        var leaves := 0
        for i in arrays[Mesh.ARRAY_VERTEX].size():
            var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
            var marks: Vector2 = arrays[Mesh.ARRAY_TEX_UV2][i]
            var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
            var leaf: bool = arrays[Mesh.ARRAY_COLOR][i].a > 0.0
            leaves += int(leaf)
            strange += int(marks.x < 0.0 or marks.x > 1.0 or marks.y < 0.0 or marks.y > 1.0 or (at.y < 0.05 and marks.x > 0.01))
            strange += int(uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0 or leaf != (uv.x > BARK_WIDTH/1024.0))
        check.call(strange == 0 and leaves > 100,"%s: leaves and bark each in their part of the atlas, wind 0 at the root" % name)
    check.call(formats.size() == 1 and formats.keys()[0]&Mesh.ARRAY_FORMAT_CUSTOM0,"one vertex format for both: one shader variant")
    # Thinned out, the full tree is the sparse one: every leaf vertex of that is there, and nothing else is left.
    for kind: String in old:
        var full: Array = (models[kind+"_full"] as ArrayMesh).surface_get_arrays(0)
        var sparse: Array = (models[kind+"_sparse"] as ArrayMesh).surface_get_arrays(0)
        var ends := {}
        for i in full[Mesh.ARRAY_VERTEX].size():
            if full[Mesh.ARRAY_COLOR][i].a == 0.0: continue
            var way := Vector3(full[Mesh.ARRAY_CUSTOM0][i*4],full[Mesh.ARRAY_CUSTOM0][i*4+1],full[Mesh.ARRAY_CUSTOM0][i*4+2])
            ends[((full[Mesh.ARRAY_VERTEX][i]+way)*500.0).round()] = true
        var missed := 0
        var cards := 0
        for i in sparse[Mesh.ARRAY_VERTEX].size():
            if sparse[Mesh.ARRAY_COLOR][i].a == 0.0: continue
            cards += 1
            var at: Vector3 = (sparse[Mesh.ARRAY_VERTEX][i]*500.0).round()
            var found := false
            for x in [0,1,-1]:
                for y in [0,1,-1]:
                    for z in [0,1,-1]:
                        found = found or ends.has(at+Vector3(x,y,z))
            missed += int(not found)
        check.call(missed == 0,"%s: thinned out, the full tree has every card of the sparse one (%d of %d vertices missed)" % [kind,missed,cards])
        var off := _off_the_cards(full,sparse)
        check.call(off[0] == 0,"%s: and every triangle of its leaves lies on the same card there or has shrunk to nothing (%d of %d do not, up to %.4f off)" % [kind,off[0],off[1],off[2]])
        # The trunk is the first thing to show a hand-over: a bright one looks up to the light as much on both sides.
        var up := [_trunk_up(full),_trunk_up(sparse),_trunk_up((models[kind+"_near"] as ArrayMesh).surface_get_arrays(0))]
        check.call(up.max()-up.min() < 0.05,"%s: the trunks of all levels take the light alike %s" % [kind,up])

## [triangles of leaves that end neither on a card of their bough nor in nothing, all of them, the worst distance].
func _off_the_cards(full: Array, sparse: Array) -> Array:
    var cards := {} # number of the bough -> triangles
    for i in range(0,sparse[Mesh.ARRAY_INDEX].size(),3):
        var corners: Array = [0,1,2].map(func(k: int) -> int: return sparse[Mesh.ARRAY_INDEX][i+k])
        if sparse[Mesh.ARRAY_COLOR][corners[0]].a == 0.0: continue
        var number: float = sparse[Mesh.ARRAY_CUSTOM0][corners[0]*4+3]
        if not cards.has(number): cards[number] = []
        cards[number].append(corners.map(func(v: int) -> Vector3: return sparse[Mesh.ARRAY_VERTEX][v]))
    var off := [0,0,0.0]
    for i in range(0,full[Mesh.ARRAY_INDEX].size(),3):
        var corners: Array = [0,1,2].map(func(k: int) -> int: return full[Mesh.ARRAY_INDEX][i+k])
        if full[Mesh.ARRAY_COLOR][corners[0]].a == 0.0: continue
        var way: PackedFloat32Array = full[Mesh.ARRAY_CUSTOM0]
        var ends: Array = corners.map(func(v: int) -> Vector3: return full[Mesh.ARRAY_VERTEX][v]+Vector3(way[v*4],way[v*4+1],way[v*4+2]))
        off[1] += 1
        if (ends[1]-ends[0]).cross(ends[2]-ends[0]).length() < 1.0e-6: continue
        var worst := 0.0
        for end: Vector3 in ends:
            var best := INF
            for card: Array in cards.get(way[corners[0]*4+3],[]):
                var share := Geometry3D.get_triangle_barycentric_coords(end,card[0],card[1],card[2])
                if minf(share.x,minf(share.y,share.z)) > -0.02:
                    best = minf(best,end.distance_to(share.x*card[0]+share.y*card[1]+share.z*card[2]))
            worst = maxf(worst,best)
        off[0] += int(worst > 0.001)
        off[2] = maxf(off[2],worst)
    return off

## How far the normals of the lower trunk look up; the most of them, for those of the marks on the opaque birch do less.
func _trunk_up(arrays: Array) -> float:
    var up := 0.0
    for i in arrays[Mesh.ARRAY_VERTEX].size():
        if arrays[Mesh.ARRAY_COLOR][i].a == 0.0 and arrays[Mesh.ARRAY_VERTEX][i].y < 0.31:
            up = maxf(up,arrays[Mesh.ARRAY_NORMAL][i].y)
    return snappedf(up,0.01)

## Every tree fits in the box that forest_visuals.gd gives it: leaning, bent and blown by the wind.
## The amplitudes are read from the shaders.
func fit_their_boxes(models: Dictionary) -> void:
    var numbers := {}
    for file: String in ["res://foliage.gdshaderinc","res://foliage_cards.gdshader"]:
        for found: RegExMatch in RegEx.create_from_string("const float (\\w+) = ([0-9.]+);").search_all(FileAccess.get_file_as_string(file)):
            numbers[found.get_string(1)] = found.get_string(2).to_float()
    for name: String in models:
        var arrays: Array = (models[name] as ArrayMesh).surface_get_arrays(0)
        var cards: bool = name.ends_with("_full") or name.ends_with("_sparse")
        var wide := 0.0
        var high := 0.0
        var low := 0.0
        for i in arrays[Mesh.ARRAY_VERTEX].size():
            var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
            var out := Vector2(at.x,at.z).length()
            var up := at.y
            if cards and arrays[Mesh.ARRAY_COLOR][i].a > 0.0:
                out *= 1.0+numbers.LONGER
                up += numbers.LOWER*out
            var wind: float = 0.0 if name.ends_with("_far") else 1.95*numbers.SWAY*up*up+numbers.FLUTTER*arrays[Mesh.ARRAY_TEX_UV2][i].x
            var bend: float = numbers.BEND if cards else 0.0
            wide = maxf(wide,out*cos(Forest.LEAN)+maxf(up,0.0)*sin(Forest.LEAN)+wind+bend)
            high = maxf(high,up*cos(Forest.LEAN)+out*sin(Forest.LEAN)+wind)
            low = minf(low,at.y*cos(Forest.LEAN)-out*sin(Forest.LEAN))
        check.call(wide <= Forest.SPREAD and high <= Forest.TOP and low >= -Forest.UNDER,
            "%s: %.3f wide, %.3f .. %.3f high with lean and wind, in a box of %.2f, %.2f .. %.2f" % [name,wide,low,high,Forest.SPREAD,-Forest.UNDER,Forest.TOP])

func atlas(texture: Texture2D) -> void:
    var image := texture.get_image()
    check.call(image != null and image.get_size() == Vector2i(1024,1024) and image.is_compressed() and image.has_mipmaps(),"the atlas: 1024, compressed, with mipmaps")
    image.decompress()
    image.convert(Image.FORMAT_RGBA8)
    var data := image.get_data()
    var worst := 0.0
    var first := {}
    var fringe := 0.0
    var edge := 0
    for level in 5:
        var side := 1024>>level
        var from := image.get_mipmap_offset(level)
        for row in 4:
            for column in 2:
                var cell := Rect2i(BARK_WIDTH+column*CELL.x,row*CELL.y,CELL.x,CELL.y)
                var small := Rect2i(cell.position/(1<<level),cell.size/(1<<level))
                var solid := 0
                var shapes := 0.0
                var around := 0.0
                var empty := 0
                for y in range(small.position.y,small.end.y):
                    for x in range(small.position.x,small.end.x):
                        var i := from+(y*side+x)*4
                        var alpha := data[i+3]/255.0
                        solid += int(alpha >= SCISSOR)
                        if level == 0:
                            edge += int(alpha > 0.1 and (y < cell.position.y+6 or y >= cell.end.y-6 or x < cell.position.x+3 or x >= cell.end.x-6))
                            if alpha >= SCISSOR: shapes += data[i+1]
                            elif alpha < 0.02:
                                around += data[i+1]
                                empty += 1
                var cover := solid/float(small.get_area())
                if level == 0:
                    first[[row,column]] = cover
                    fringe = maxf(fringe,absf(around/empty-shapes/solid)/255.0)
                worst = maxf(worst,absf(cover/first[[row,column]]-1.0))
    check.call(first.values().min() > 0.2 and first.values().max() < 0.8,"the atlas: eight branches, %.0f to %.0f %% of their cells" % [first.values().min()*100,first.values().max()*100])
    check.call(worst < 0.25,"the atlas: as much of a branch passes the alpha test at 1/16 of its size (off by %.0f %%)" % (worst*100))
    check.call(fringe < 0.12,"the atlas: the colour runs on past the edges of the shapes (off by %.2f)" % fringe)
    check.call(edge == 0,"the atlas: the branches keep off the edges of their cells")

func _plain(name: String, mesh: ArrayMesh, budget: int) -> void:
    var arrays := mesh.surface_get_arrays(0)
    var triangles: int = arrays[Mesh.ARRAY_INDEX].size()/3
    check.call(mesh.get_surface_count() == 1 and mesh.shadow_mesh == null and RenderingServer.mesh_get_surface(mesh.get_rid(),0).get("lods",[]).is_empty() and triangles <= budget,
        "%s: one surface, no extras, %d triangles, %d vertices" % [name,triangles,arrays[Mesh.ARRAY_VERTEX].size()])

func _outline(name: String, mesh: Mesh, loose: float) -> void:
    var was: AABB = old[name.get_slice("_",0)]
    var crown := box_of(mesh,true)
    var trunk := box_of(mesh,false)
    var wide := (crown.size.x+crown.size.z)/(was.size.x+was.size.z)
    check.call(absf(crown.end.y/was.end.y-1.0) < loose*0.5 and absf(wide-1.0) < loose,
        "%s: as high and wide as the old one (%.3f and %.3f of it)" % [name,crown.end.y/was.end.y,wide])
    check.call(absf(trunk.position.y+0.05) < 0.003,"%s: the trunk goes 5 %% into the ground" % name)
