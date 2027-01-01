extends "res://tests/bus.gd"
## The number plate of the bus behind the windscreen: its place in the model of the van, the number after every swap in
## a garage, bright during a lap and dim without one, the vans on show, no plate on the 8x8.
const DIM := Color("#7a6238")
const BRIGHT := Color("#ffb84a")
const DIGIT := 0.11 # m, the height of the number
var garage: Node3D

func _probe() -> void:
    if not start_game():
        return
    garage = game.garage
    await seconds(0.5)
    if plate(game.body_art)==null:
        check(false,"the van has a plate")
        quit(1)
        return
    _build()
    _behind_the_glass()
    _shown("at the start")
    await _swaps()
    await _lap_light()
    await _refused()
    await _eight()
    print("BUS PLATE failures=",failures)
    quit(int(failures!=0))

func plate(body: Node3D) -> Node3D:
    return body.get_node_or_null("BusPlate")

func digit(body: Node3D) -> Label3D:
    return plate(body).find_children("*","Label3D",true,false)[0]

func _build() -> void:
    var body: Node3D = game.body_art
    check(body.name=="ArtBody" and plate(body).get_parent()==body and body.find_children("BusPlate*","",true,false).size()==1,"the plate is a child of ArtBody, only one")
    check(plate(body).position.is_equal_approx(Vector3(0.58,1.13,-1.735)),"it is in the lower outer corner of the right half (%.2v)" % plate(body).position)
    var boards := plate(body).find_children("*","MeshInstance3D",true,false)
    var size: Vector3 = boards[0].mesh.get_aabb().size
    var black: StandardMaterial3D = boards[0].get_active_material(0)
    check(boards.size()==1 and absf(size.x-0.26)<0.001 and absf(size.y-0.14)<0.001 and size.z<0.02 and black.albedo_color.v<0.1,"a black board 0.26 by 0.14 m (%.3v)" % size)
    check(plate(body).find_children("*","Light3D",true,false).is_empty() and plate(body).find_children("*","CollisionObject3D",true,false).is_empty(),"no light and no collider")
    var number := digit(body)
    check(number.alpha_cut==Label3D.ALPHA_CUT_DISCARD and not number.shaded and not number.no_depth_test,"the number is cut out, unshaded and hidden behind things")
    var facing := body.global_basis.inverse()*number.global_basis.z
    check(facing.z<-0.85 and facing.y>0.0 and number.billboard==BaseMaterial3D.BILLBOARD_DISABLED,"it looks forward and leans like the glass (%.2v)" % facing)
    var high := _glyph(number).y
    check(absf(high-DIGIT)<0.006,"the number is %.3f m high" % high)

## The drawn size of the number in metres.
func _glyph(number: Label3D) -> Vector2:
    var server := TextServerManager.get_primary_interface()
    var font := (number.font if number.font!=null else ThemeDB.fallback_font).get_rids()[0]
    var size := Vector2i(number.font_size,0)
    var glyph := server.font_get_glyph_index(font,number.font_size,number.text.unicode_at(0),0)
    server.font_render_glyph(font,size,glyph)
    return server.font_get_glyph_size(font,size,glyph)*number.pixel_size

## Risk 6 of the design, as far as the model tells: the plate is clear of the body, behind the glass and out of the
## way of the wipers over their whole sweep. All of it in the frame of the plate.
func _behind_the_glass() -> void:
    var body: Node3D = game.body_art
    var own := plate(body)
    var box: AABB = (own.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D).get_aabb()
    var front := box.position.z-0.002 # the number is in front of the board
    var ahead := own.basis.inverse()*Vector3.FORWARD
    var touched := {}
    var gaps := [INF,INF,INF,INF,INF]
    var spots := [Vector2(-0.5,-0.5),Vector2(0.5,-0.5),Vector2(-0.5,0.5),Vector2(0.5,0.5),Vector2.ZERO]
    for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
        if own.is_ancestor_of(part) or part.name.begins_with("StockWiper"):
            continue
        var to_plate := own.global_transform.affine_inverse()*part.global_transform
        for surface in part.mesh.get_surface_count():
            var arrays := part.mesh.surface_get_arrays(surface)
            var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var order := PackedInt32Array(range(points.size()) if arrays[Mesh.ARRAY_INDEX]==null else arrays[Mesh.ARRAY_INDEX])
            var material := part.get_active_material(surface)
            var glass := material!=null and material.resource_name.begins_with("Clear glazing")
            for i in range(0,order.size(),3):
                var a := to_plate*points[order[i]]
                var b := to_plate*points[order[i+1]]
                var c := to_plate*points[order[i+2]]
                var room := box.grow(0.004)
                if room.intersects_segment(a,b) or room.intersects_segment(b,c) or room.intersects_segment(c,a):
                    touched[material.resource_name if material!=null else String(part.name)] = true
                if not glass:
                    continue
                for k in spots.size():
                    var from := Vector3(box.size.x*spots[k].x,box.size.y*spots[k].y,front)
                    var hit: Variant = Geometry3D.ray_intersects_triangle(from,ahead,a,b,c)
                    if hit!=null:
                        gaps[k] = minf(gaps[k],from.distance_to(hit))
    check(touched.is_empty(),"the plate touches nothing of the body %s" % [touched.keys()])
    check(gaps.min()>0.02 and gaps.max()<0.08,"the windscreen is in front of the middle and every corner, %.3f…%.3f m away" % [gaps.min(),gaps.max()])
    var near := INF
    var winter: Node = game.winter
    var room := Rect2(box.position.x,box.position.y,box.size.x,box.size.y).grow(0.02)
    for step in 61:
        for i in winter.wiper_rigs.size():
            var pivot: Node3D = winter.wiper_rigs[i]
            var side := 1.0 if pivot.name==&"StockWiperLeft" else -1.0
            var rest: Basis = pivot.basis
            pivot.basis = winter.wiper_rest[i]*Basis(Vector3.BACK,side*winter.WIPER_SWEEP*step/60.0)
            for part: MeshInstance3D in pivot.find_children("*","MeshInstance3D",true,false):
                var to_plate := own.global_transform.affine_inverse()*part.global_transform
                for surface in part.mesh.get_surface_count():
                    for point: Vector3 in part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
                        var at := to_plate*point
                        if room.has_point(Vector2(at.x,at.y)):
                            near = minf(near,front-at.z)
            pivot.basis = rest
    check(near>0.01 and near<INF,"the wipers pass %.3f m in front of it at the nearest over the whole sweep" % near)

## The plate of every van says the route of its trim. Those on show never light up.
func _shown(label: String) -> void:
    var active: int = garage.active_id
    var number: int = Routes.VAN_ROUTE[active]
    check(bus.route==number and digit(game.body_art).text==str(number),"%s: %s has the route %d (%s)" % [label,garage.TRIM_NAMES[active],bus.route,digit(game.body_art).text])
    var wrong := []
    for i in garage.parked.size():
        var van: Node3D = garage.slot_vis[i].art
        var own := plate(van)
        if own==null or digit(van).text!=str(Routes.VAN_ROUTE[garage.slots[i%3]]) or digit(van).modulate!=DIM or not own.position.is_equal_approx(plate(game.body_art).position):
            wrong.append(i)
    check(wrong.is_empty() and garage.parked.size()==6,"%s: the vans on show have the dim numbers of their trims %s" % [label,wrong])

func swap(index: int) -> void:
    var at: Vector2 = garage.approach(index)
    game._teleport(Vector3(at.x,game.course.sample(at.x,at.y)+0.62,at.y),PI)
    await ticks(75)
    await press("garage_swap")

func _swaps() -> void:
    for one: Array in [[0,1,"the northern garage"],[4,2,"the station garage"],[5,3,"the station garage"]]:
        await swap(one[0])
        check(garage.active_id==one[1],"U takes the van %d" % one[1])
        _shown("after U at "+one[2])
        check(digit(game.body_art).modulate==DIM,"without a lap the number is dim")

func _lap_light() -> void:
    car.freeze = true
    place("lug")
    await ticks(3)
    bus.seed = SEED
    place("southbank")
    await ticks(3)
    check(bus.active() and digit(game.body_art).modulate==BRIGHT,"during a lap the number is bright")
    _shown("during a lap")
    await exchange()
    await ticks(2)
    check(digit(game.body_art).modulate==BRIGHT,"with the door shut too")
    bus.leave()
    await ticks(2)
    check(not bus.active() and digit(game.body_art).modulate==DIM,"after the lap it is dim again")

func _refused() -> void:
    await lap("southbank")
    var queues: Array = bus.run.queues.duplicate(true)
    bus.set_route(1)
    await ticks(2)
    check(bus.active() and bus.route==4 and digit(game.body_art).text=="4" and bus.run.queues==queues and bus.target()==Routes.STOPS.northbank.park,"during a lap the route does not change")
    bus.leave()
    await ticks(2)

func _eight() -> void:
    game._set_eight_variant(0)
    await ticks(3)
    check(not plate(game.body_art).is_visible_in_tree(),"the plate of the van is not seen on the 8x8")
    var others := 0
    for skin: Node3D in game.big_body_art:
        others += skin.find_children("BusPlate*","",true,false).size()
    check(others==0 and bus.route==4,"the 8x8 has none of its own")
    game._set_eight_variant(-1)
    await ticks(3)
    check(plate(game.body_art).is_visible_in_tree() and digit(game.body_art).text=="4","back in the van it is there")
