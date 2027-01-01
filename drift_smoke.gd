extends Node3D
## Bounded, world-space tire smoke. No smoke without contact and actual lateral slip or wheelspin.
var puffs: Array[CPUParticles3D] = []

func _ready() -> void:
    var sprite := QuadMesh.new()
    sprite.size = Vector2(0.82,0.64)
    var material := StandardMaterial3D.new()
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES # these puffs do not turn: one shader with the smoke of the train
    # A billboard drops the particle scale, and unborn particles (scale 0, colour black) then show
    # as a black disc at the wheel for the first lifetime of every smoke start. Keep the scale.
    material.billboard_keep_scale = true
    material.vertex_color_use_as_albedo = true
    var mask := GradientTexture2D.new()
    mask.fill = GradientTexture2D.FILL_RADIAL
    mask.fill_from = Vector2(0.5,0.5)
    mask.fill_to = Vector2(1.0,0.50)
    var gradient := Gradient.new()
    gradient.offsets = PackedFloat32Array([0.0,0.31,1.0])
    gradient.colors = PackedColorArray([Color(0.86,0.88,0.89,0.56),Color(0.82,0.86,0.88,0.35),Color(1,1,1,0)])
    mask.gradient = gradient
    material.albedo_texture = mask
    sprite.material = material
    var fade := Gradient.new()
    fade.offsets = PackedFloat32Array([0.0,0.15,0.65,1.0])
    fade.colors = PackedColorArray([Color(1,1,1,0),Color.WHITE,Color(1,1,1,0.60),Color(1,1,1,0)])
    for i in 2:
        var fx := CPUParticles3D.new()
        fx.emitting = false
        fx.amount = 76
        fx.lifetime = 1.48
        fx.local_coords = false
        fx.spread = 69.0
        fx.gravity = Vector3(0,0.65,0)
        fx.direction = Vector3.UP
        fx.initial_velocity_min = 0.18
        fx.initial_velocity_max = 1.22
        # Scale 1: the size the puffs always had on screen, when the billboard still dropped the scale.
        fx.scale_amount_min = 1.0
        fx.scale_amount_max = 1.0
        fx.color_ramp = fade
        fx.mesh = sprite
        fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(fx)
        puffs.append(fx)

func sample(car: Vehicle,on_track: bool) -> void:
    for i in puffs.size():
        var puff := puffs[i]
        var w := car.rear_left_wheel if i==0 else car.rear_right_wheel
        var overspin := absf(w.spin*w.tire_radius) - absf(w.local_velocity.z)
        var smoking := on_track and w.is_colliding() and w.spring_force > 50.0 and w.surface_type=="DriftRoad" and (absf(w.local_velocity.x)>1.65 or overspin>2.65 and car.throttle_input>0.28)
        if smoking:
            puff.global_position = w.last_collision_point+Vector3.UP*0.16
        puff.emitting = smoking
