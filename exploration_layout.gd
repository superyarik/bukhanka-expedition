extends RefCounted
## Coordinates and landforms for the optional free-roam destinations.
const Drift = preload("res://drift_layout.gd")
const TowYard = preload("res://trailer_layout.gd")
const Hangar = preload("res://mountain_hangar_layout.gd")
const Temple = preload("res://lost_temple_layout.gd")
const Summit = preload("res://summit_layout.gd")
const TOWN := Vector2(-375,-91)
const TRACK := Vector2(148,52)
const FORD := Vector2(468,65)
const QUARRY := Vector2(-418,430)
const STATION := Vector2(245,627)
const CARDBOARD := Vector2(218,-55)
const WATER := 2.85
const FLOOD_REACH := 56.0 # metres from the middle of the stone ford to both ends of its water
const FLOOD_STEP := 4.0   # metres between the cross sections of the strip
const FLOOD_HALF := 10.6  # half the width of the strip at the crossing
const PLACES := [
 {"id":"town","name":"Посёлок Северный","map_name":"Северный","x":-375.0,"z":-91.0,"radius":74.0,"color":Color("#ead09c"),"hint":"Улицы, площадь и открытый гараж"},
 {"id":"obstacles","name":"Полоса испытаний","map_name":"Полигон","x":148.0,"z":52.0,"radius":56.0,"color":Color("#ecc47e"),"hint":"Пять секций, объезд сбоку, без таймера"},
 {"id":"ford","name":"Каменный брод","map_name":"Каменный брод","x":468.0,"z":65.0,"radius":35.0,"color":Color("#79d3d5"),"hint":"Держись вех и включи пониженную"},
 {"id":"quarry","name":"Белый карьер","map_name":"Белый карьер","x":-418.0,"z":430.0,"radius":63.0,"color":Color("#e0aa88"),"hint":"Спуск на дно и выезд по серпантину"},
 {"id":"station","name":"Станция Тихая","map_name":"Тихая","x":245.0,"z":627.0,"radius":64.0,"color":Color("#cabdf0"),"hint":"Платформа, вагоны и складской двор"},
 {"id":"cardboard","name":"Картонный городок","map_name":"Картонный городок","x":218.0,"z":-55.0,"radius":48.0,"color":Color("#ffb96a"),"hint":"Проедь сквозь дома: картон разлетится"},
 {"id":"climb","name":"Глинистый подъём","map_name":"Глинистый подъём","x":-344.0,"z":550.0,"radius":26.0,"color":Color("#e9ad76"),"hint":"Глина в колее, гравий и каменная обочина"},
 {"id":"mud_wash","name":"Грязевая яма и автомойка","map_name":"Грязь и мойка","x":240.0,"z":-198.0,"radius":27.0,"color":Color("#84dcd2"),"hint":"Испачкай кузов в яме и остановись под аркой мойки"},
 {"id":"drift","name":"Дрифт-полигон","map_name":"Дрифт-полигон","x":290.0,"z":181.5,"radius":48.0,"color":Color("#71d7e5"),"hint":"Автопакет на въезде · газ, контрруление и ручник"},
 {"id":"garage_north","name":"Гараж Северный","map_name":"Гараж Северный","x":-369.0,"z":-116.5,"radius":13.0,"color":Color("#cce2cb"),"hint":"Остановись у выбранной машины и нажми U"},
 {"id":"garage_station","name":"Гараж Тихая","map_name":"Гараж Тихая","x":284.0,"z":618.5,"radius":13.0,"color":Color("#cce2cb"),"hint":"Серая, Экспедиция и Mint"},
 TowYard.POI,
 Hangar.POI,
 Temple.TEMPLE_POI,
 Temple.DIG_POI,
 Summit.POI
]
const LINKS := [
 [Vector2(7,7),Vector2(46,8),Vector2(91,21),Vector2(123,34),Vector2(136,52),Vector2(148,53),Vector2(173,61),Vector2(218,66),Vector2(263,80),Vector2(356,79)],
 [Vector2(-304,-84),Vector2(-323,-91),Vector2(-430,-91),Vector2(-430,-125),Vector2(-323,-125),Vector2(-323,-91),Vector2(-323,-60),Vector2(-430,-60),Vector2(-430,-91)],
 [Vector2(-389,-150),Vector2(-389,-47)],
 [Vector2(-350,68),Vector2(-379,4),Vector2(-400,-34),Vector2(-389,-61)],
 [Vector2(344,20),Vector2(383,1),Vector2(431,-6),Vector2(468,15),Vector2(468,65),Vector2(468,110),Vector2(431,158),Vector2(360,169)],
 [Vector2(-303,384),Vector2(-349,367),Vector2(-390,372),Vector2(-441,388),Vector2(-474,410),Vector2(-452,441),Vector2(-422,451),Vector2(-407,432),Vector2(-419,422)],
 [Vector2(-419,422),Vector2(-391,428),Vector2(-370,456),Vector2(-392,489),Vector2(-360,500),Vector2(-319,455),Vector2(-255,446)],
 [Vector2(133,563),Vector2(164,579),Vector2(193,602),Vector2(232,611),Vector2(260,620),Vector2(303,614),Vector2(352,573),Vector2(376,513),Vector2(407,443),Vector2(433,378),Vector2(425,304)],
 [Vector2(173,61),Vector2(182,45),Vector2(196,24),Vector2(207,4),Vector2(218,-18),Vector2(218,-96)],
 [Vector2(190,-49),Vector2(246,-49)],
 [Vector2(-360,500),Vector2(-354,513),Vector2(-344,525),Vector2(-344,573)],
 [Vector2(218,-96),Vector2(234,-133),Vector2(240,-160),Vector2(240,-219)],
 [Vector2(228,-211),Vector2(240,-219),Vector2(253,-211),Vector2(253,-181),Vector2(240,-174),Vector2(228,-181)],
 [Vector2(263,80),Vector2(273,96),Vector2(285,115),Vector2(290,137),Vector2(290,151)],
 Hangar.BRANCH
]
const LINK_BOUNDS := [
 Rect2(-12,-13,390,112),Rect2(-448,-147,166,107),Rect2(-411,-173,44,149),Rect2(-422,-83,95,172),
 Rect2(323,-27,167,217),Rect2(-496,343,213,132),Rect2(-440,400,212,125),Rect2(112,282,344,362),Rect2(152,-119,90,201),Rect2(167,-72,102,46),Rect2(-384,476,64,121),Rect2(194,-241,69,166),Rect2(206,-242,70,91),Rect2(239,54,76,122),Hangar.BRANCH_BOUNDS
]
static func paths() -> Array[PackedVector2Array]:
    var out: Array[PackedVector2Array] = []
    for line: Array in LINKS:
        out.append(PackedVector2Array(line))
    out.append(PackedVector2Array(TowYard.BRANCH))
    out.append(PackedVector2Array(Temple.BRANCH))
    out.append(PackedVector2Array(Temple.LOOP))
    out.append(Summit.path())
    return out

static func route_distance(p: Vector2, include_tow_yard := true) -> float:
    var dist := 24.0
    for i in LINKS.size():
        if not LINK_BOUNDS[i].has_point(p):
            continue
        var route: Array = LINKS[i]
        for j in range(route.size()-1):
            var a: Vector2 = route[j]
            var b: Vector2 = route[j+1]
            var d := b-a
            var t := clampf((p-a).dot(d)/d.length_squared(),0.0,1.0)
            dist = minf(dist,p.distance_to(a+d*t))
    # The tow yard and the temple came after the trees were scattered: the scatter asks without them.
    return minf(dist,minf(TowYard.branch_distance(p),Temple.branch_distance(p))) if include_tow_yard else dist

static func flood_axis(x: float) -> float:
    return FORD.y + 2.1*sin((x-FORD.x)*0.041)

## Half the width of the strip of water at the stone ford. Nothing is cut off at its edge: it lies inside the banks
## of `ford_bed` all along, and both ends under the ground (tests/gfx_water.gd).
static func flood_width(x: float) -> float:
    var dx := absf(x-FORD.x)
    return FLOOD_HALF*lerpf(1.0,0.8,smoothstep(15.0,25.0,dx))*lerpf(0.42,1.0,smoothstep(0.0,18.0,FLOOD_REACH-dx))

## Metres from the axis of that water, counted as at the crossing: 8.7 is the shore there, and about the shore
## where the strip is narrower too.
static func from_flood(x: float,z: float) -> float:
    return absf(z-flood_axis(x))*FLOOD_HALF/flood_width(x)

## The crossing is wide and shallow. Beside it a deeper channel runs between closer banks and narrows to its ends,
## where a low bank shuts it: the water comes out of stones and is lost in stones. The ground has a row only
## every 5 m here: a steeper bank would have teeth.
static func ford_bed(x: float,z: float) -> float:
    var dx := absf(x-FORD.x)
    var dz := absf(z-flood_axis(x))
    var channel := smoothstep(10.0,30.0,dx) # 0 on the crossing
    var closer := smoothstep(10.0,24.0,dx)  # the banks come in before it is deep, or the shore bulges beside the crossing
    var narrow := 1.0-0.55*smoothstep(30.0,60.0,dx)
    var bed := lerpf(lerpf(2.51,0.98,smoothstep(8.5,26.0,dx)),1.7,channel)
    bed = lerpf(bed,3.54,smoothstep(42.0,60.0,dx))
    return lerpf(bed,3.54,smoothstep(lerpf(4.2,1.0,closer)*narrow,lerpf(16.0,11.0,closer)*narrow,dz))

static func shape_height(p: Vector2, height: float) -> float:
    var q := (p-TOWN).abs()
    if q.x<117.0 and q.y<118.0:
        var w := 1.0-maxf(smoothstep(72.0,117.0,q.x),smoothstep(66.0,118.0,q.y))
        height=lerpf(height,-28.15,w)
    q = (p-TRACK).abs()
    if q.x<57.0 and q.y<106.0:
        var w := 1.0-maxf(smoothstep(19.0,57.0,q.x),smoothstep(69.0,106.0,q.y))
        height = lerpf(height,12.15,w)
    q = (p-FORD).abs()
    if q.x<101.0 and q.y<79.0:
        var w := (1.0-smoothstep(64.0,101.0,q.x))*(1.0-smoothstep(33.0,76.0,absf(p.y-flood_axis(p.x))))
        var local_height := ford_bed(p.x,p.y)
        if is_finite(local_height): height=lerpf(height,local_height,w)
    var radius := ((p-QUARRY)*Vector2(0.94,1.0)).length()
    if radius<121.0:
        # Rounded ramps on the way down and a wide work area beneath the rim.
        var bowl := 7.60 + smoothstep(25.0,86.0,radius)*11.3
        bowl += sin(p.x*.109+p.y*.052)*0.18*smoothstep(32.0,70.0,radius)
        height=lerpf(height,bowl,1.0-smoothstep(91.0,121.0,radius))
    q = (p-STATION).abs()
    if q.x<125.0 and q.y<89.0:
        var w := 1.0-maxf(smoothstep(82.0,125.0,q.x),smoothstep(32.0,89.0,q.y))
        height=lerpf(height,3.68,w)
    q=(p-CARDBOARD).abs()
    if q.x<77.0 and q.y<91.0:
        var w := 1.0-maxf(smoothstep(38.0,77.0,q.x),smoothstep(48.0,91.0,q.y))
        height=lerpf(height,18.55,w)
    return Temple.shape_height(p,TowYard.height(p,Hangar.shape_height(p,height)))

static func is_town_asphalt(p: Vector2) -> bool:
    var q := (p-TOWN).abs()
    return q.x<=66.0 and q.y<=63.0 and route_distance(p)<4.0

static func feature_mask(p: Vector2) -> float:
    # Same footprint used to keep random trees out of authored streets and props.
    if Drift.footprint(p) or Hangar.footprint(p): return 1.0
    var q := (p-TOWN).abs()
    if q.x<82.0 and q.y<72.0: return 1.0
    q=(p-TRACK).abs()
    if q.x<30.0 and q.y<68.0: return 1.0
    q=(p-FORD).abs()
    if q.x<80.0 and q.y<27.0: return 1.0
    if p.distance_to(QUARRY)<93.0: return 1.0
    q=(p-STATION).abs()
    if q.x<84.0 and q.y<37.0: return 1.0
    q=(p-CARDBOARD).abs()
    if q.x<42.0 and q.y<51.0: return 1.0
    return 0.0

static func terrain_tint(p: Vector2, tint: Color) -> Color:
    var q := (p-TRACK).abs()
    if q.x<25.0 and q.y<65.0:
        tint=tint.lerp(Color("#83705a"),(1.0-smoothstep(13.0,25.0,q.x))*.67)
    q=(p-FORD).abs()
    if q.x<86.0 and q.y<25.0:
        var dz := from_flood(p.x,p.y)
        tint=tint.lerp(Color("#5a6965").lerp(Color("#958773"),smoothstep(3.5,13.8,dz)),(1.0-smoothstep(8.5,20.0,dz))*(1.0-smoothstep(48.0,64.0,q.x)))
    var radius := p.distance_to(QUARRY)
    if radius<103.0:
        var layer := .53+.23*sin(p.x*.19+p.y*.07)
        tint=tint.lerp(Color("#776f67").lerp(Color("#b3a797"),layer),1.0-smoothstep(76.0,103.0,radius))
    q=(p-STATION).abs()
    if q.x<88.0 and q.y<32.0:
        tint=tint.lerp(Color("#696868"),(1.0-smoothstep(17.0,32.0,q.y))*.76)
    q=(p-CARDBOARD).abs()
    if q.x<45.0 and q.y<53.0:
        var yard := 1.0-maxf(smoothstep(30.0,45.0,q.x),smoothstep(39.0,53.0,q.y))
        tint=tint.lerp(Color("#b5a080"),yard*0.68)
    tint=Temple.tint(p,tint)
    var road := route_distance(p)
    var ink := Color("#a38c67")
    if is_town_asphalt(p): ink=Color("#545655")
    return TowYard.tint(p,Hangar.tint(p,tint.lerp(ink,1.0-smoothstep(3.6,9.3,road))))
