"""Build the light models of the van out of the owner's detailed one. The source is not in the repository:
its path is an argument, and nothing of it but the shape gets into the result (no names, extras, textures).
Usage: blender --background --factory-startup --python build_van.py -- wheel --lod1 <glb> --out art/van_wheel.glb
       blender --background --factory-startup --python build_van.py -- body --lod1 <glb> --lod2 <glb>
               --paint <png> --former art/tools/old_van/bukhanka_body.glb --out art/van_body.glb --door art/van_door.glb --wipers art/van_wipers.glb
       blender --background --factory-startup --python build_van.py -- parked --lod1 <glb> --lod2 <glb>
               --paint <png> --former art/tools/old_van/bukhanka_body.glb --out art/van_parked.glb
(Blender for its numpy and, for the body, to read the picture.)

wheel   One mesh for all wheels, the axle on X, two surfaces: `rubber` and `rim`, which takes the paint of
        the rims. The outline of the tyre, the disc with its slots, the hub and its cap are the rings of the
        front wheel of the source, laid again with fewer sides. What the source has only in its textures is
        modelled: the tread and the five nuts. The game turns no wheel round, so both sides are outer sides,
        and the inner hub reaches over the end of the axle beam (axle_art.gd). What must stay dark under
        every paint is `rubber`: the cap of the hub and a plate behind the slots.

body    The body with the cabin, the side door and the two wipers, all in the frame of the body: nose to -Z,
        +X on the right, the wheel centres at y 0 and z +-1.15. From the finer source come the panels of the
        shell, with normals laid anew: its own follow long uneven triangles, which show as light and dark
        patches without its normal map. From the coarser one: glass, seals, mirrors, hinges,
        handles, bumpers. Laid again with fewer triangles: the roof with its ribs, the gutter, the lamps, the
        grille, the seams, the arches and the underside, which show what the sources have only in textures.
        From the former body of the game: seats, bench, transfer case, emblem; the dashboard and the panels
        are fitted to the new shell. --paint is the picture that marks the coachwork on the finer source.
        Surfaces: `olive` is the paint, `bumper` and `underside` as before, `steel` what shines. `cabin`
        holds everything small and dull inside and outside with its colours in the vertices, seen from one
        side: one draw call. It must get no baked shade and no paint. The reflectors of the bumper are in it
        too: they must not glow with the tail lamps. On `vanlamp_head` the game lays the picture of the flutes
        (fluting() of eight_by_eight_art.gd).

parked  The van that stands in a garage, out of the same pieces: body, shut door, resting wipers, four wheels, and the
        fog lamps and the ball of the hitch that the code hangs on the driven van, in one mesh of four surfaces. No lamp
        burns in it, so all but the paint (`olive`), the glass and the rims is in the colours of `cabin`. What one does
        not see from outside at 2 m is left out, the rest has fewer triangles (lighter_mesh.py, LIMITS). Its paint is laid
        out by height for the van of two colours (_height_uv() of van_variants.gd). Takes three minutes or four.

Points for the game code, in metres (every run of `body` prints those with a range):
    headlamps                +-0.504..0.688, 0.584..0.768, the lens in front at z -2.068; middle +-0.596, 0.676
    corner lamps             +-0.604..0.712, amber 0.430..0.484 over white 0.376..0.430, z -2.050..-2.084
    repeaters on the sides   +-0.831..0.859, 1.467..1.518, z -0.791..-0.739
    rear lamps               +-0.787..0.891, blinker 0.653..0.722, tail 0.581..0.649, brake 0.508..0.577, z 2.123..2.144
    third brake lamp         -0.116..0.116, 1.514..1.543, z 1.982..1.997
    reversing lamp           -0.486..-0.374, 0.654..0.740, z 2.164..2.188
    side door                0.789..0.939, 0.176..1.534, z -0.257..0.653; its glass 1.088..1.474, z -0.217..0.613
    its opening              y 0.163..1.545, z -0.273..0.669, the floor of the step well at 0.150
    its hinge line           upright at x 0.950, z -0.268; open at +1.24 rad about +Y
    glass of the windscreen  z = 0.1189 x2 + 0.4920 y - 2.3703
    pivots of the wipers     -+0.524, 1.040, -1.872, their -Z looks out of the glass
    roof                     flat top 1.687, ribs 1.695; ceiling inside 1.66, its edge 1.541 at the ends, 1.514 at the sides
    bumpers                  z -2.127..2.219; hitch as before: -0.104..0.104, 0.057..0.186, z 2.108..2.269
    steering wheel, mirror   hub at -0.490, 0.997, -1.499, radius 0.215; mirror 0.0, 1.365..1.449, z -1.606..-1.533
"""
from pathlib import Path
import argparse
import json
import struct
import sys

import numpy as np

RADIUS = 0.36  # of the wheel in the physics; the source has 0.369
FRONT_WHEEL = "Wheel_FL"
HUB_END = 0.150  # from the middle of the wheel: the beam ends at 0.14, a thruster sits at 0.165
CREASE = np.cos(np.radians(35.0))  # bands of a lathe that meet at more than this keep a hard edge

SIDES = 32  # of the tyre
HUB_SIDES = 15  # three to a nut
GROOVE = 0.015  # depth of the tread
SHOULDER = 0.092  # half the width of the floor of the tread
LUGS = 26  # on each half of the tread, the halves half a step apart
# A lug: [out from the middle, radius, half its width in degrees, how far it is swept in degrees]
LUG_INNER = (-0.010, RADIUS, 2.6, -1.5)
LUG_OUTER = (0.093, RADIUS - 0.003, 3.7, 2.5)
LUG_FOOT = (0.1005, 0.312, 3.2, 3.0)
NUTS, NUT_CIRCLE, NUT_RADIUS, NUT_FROM, NUT_TO = 5, 0.076, 0.0135, 0.084, 0.107
PLATE = 0.185  # radius of the dark plate behind the slots: under the bed of the tyre

# ---- the body
SHIFT = np.array([0.0, -0.369, -1.15])  # from the ground and the front axle of the source to the wheel centres and the middle
SIDE = {-1.0: "l", 1.0: "r"}
SHELL, SIDE_DOOR = ("Body", "Door"), "Door_Side"  # nodes of the source
AXLE_Z = 1.15
BODY = ["olive", "bumper", "underside", "steel", "Clear glazing", "cabin", "vanlamp_head", "vanlamp_reverse", "vanlamp_tail",
        "vanlamp_stop", "vanlamp_corner_l", "vanlamp_corner_r", "vanlamp_blinker_l", "vanlamp_blinker_r"]
DOOR = ["olive", "Clear glazing", "cabin"]

ROOF_COLUMNS = [0.0, 0.22, 0.42, 0.57, 0.68, 0.755, 0.80, 0.823]  # out from the middle
ROOF_CAPS = (-1.30, 1.66)  # beyond these the rows follow the round ends
RIBS, RIB = (-0.747, -0.278, 0.190, 0.658, 1.126, 1.594), 0.024  # where the ribs are and half their width
GUTTER = ((0.0, 1.532), (0.015, 1.539), (0.015, 1.552), (-0.004, 1.549))  # its section: out from the rim, height
BELT = (0.25, 0.45, 0.66, 0.88, 0.941, 0.981, 1.006, 1.031, 1.30)  # heights at which the walls bend

# Middles of the lamps, on the right: x, y and what else they need.
HEAD, CORNER = (0.596, 0.676), (0.658, 0.430)
REPEATER = (0.8277, 1.4908, -0.765)
CLUSTER = (0.839, (0.542, 0.615, 0.688), 2.125)  # x, the heights of its three glasses, z of the case
REVERSE, THIRD = (-0.4305, 0.697), 1.5285

GRILLE = (0.293, 0.603, 0.450, 0.346)  # bottom, top, half the width at the bottom and at the top
BAR_STEP, BAR_WIDE = 0.055, 0.0085

ARCH = [(-0.429, 0.100), (-0.429, 0.1685), (-0.387, 0.338), (-0.335, 0.4135), (-0.2945, 0.4238),
        (0.2945, 0.4238), (0.335, 0.4135), (0.387, 0.338), (0.429, 0.1685), (0.429, 0.100)]  # z from the axle, height
ARCH_INNER = (0.415, 0.547)  # the inner walls of the front and the rear arches; a wheel at full lock reaches to 0.42
# How far the normals of the side and rear walls look up, in degrees: height, lean. The last four are the belt.
LEAN = ((0.24, -7.0), (0.32, -5.5), (0.40, -3.8), (0.48, -2.4), (0.56, -1.1), (0.64, 0.2), (0.72, 1.6), (0.80, 3.6), (0.88, 7.0),
        (0.941, 11.0), (0.981, 29.0), (1.006, 30.0), (1.031, 7.5))
FLAT_FROM = (-1.75, -1.60)  # z from where on the walls are flat; before it the nose goes round
ROUND = (0.72, 1.92)  # |x| and z from where on the rear corners go round
SPREAD = (0.025, 0.035)  # round a point the normals are averaged over this: on the walls, and on the nose, dented round its lamps
PILLAR_SEAM = [(0.165, -1.816), (0.391, -1.812), (0.541, -1.806), (0.651, -1.802), (0.731, -1.797), (0.821, -1.786), (0.891, -1.769),
               (0.941, -1.751), (0.970, -1.738), (0.996, -1.722), (1.016, -1.705), (1.031, -1.695), (1.091, -1.664), (1.251, -1.579),
               (1.411, -1.494), (1.525, -1.434)]  # y and z: before the front doors
REAR_SEAM = [(0.322, 0.712), (0.45, 0.713), (0.66, 0.713), (0.88, 0.713), (0.94, 0.713), (0.98, 0.709), (0.995, 0.705), (1.005, 0.701),
             (1.011, 0.699), (1.018, 0.696), (1.04, 0.693), (1.30, 0.6845), (1.52, 0.677)]  # y and x: beside the rear doors

PAN = 0.232  # the floor from below
# Its two ends along the lower edge of the shell, x, y, z, one half: the points lie up to 8 mm outside of it, so that the chords between them reach it.
PAN_FRONT = [(0.354, 0.238, -2.019), (0.711, 0.238, -1.991), (0.789, 0.229, -1.963), (0.852, 0.181, -1.908), (0.881, 0.138, -1.843)]
PAN_REAR = [(0.764, 0.287, 2.074), (0.830, 0.244, 2.047), (0.878, 0.205, 1.991), (0.895, 0.197, 1.930)]
WELL = (0.620, -0.255, 0.645)  # the step well of the side door: its inner wall and its ends
FLOOR, FRONT_FLOOR, STEP = 0.545, 0.579, 0.150  # heights inside: the floor, under the front seats, in the step well
PANEL, PANEL_TOP = 0.893, 0.952  # how far out the panels under the windows stand, and how high
DASH = 0.940, 0.850  # the front of the dashboard: its upper and its lower edge

WHEEL_SHIFT = np.array([0.0, 0.045, -0.070])  # the steering wheel: the seat of the game stands higher and further ahead
SEAT_DROP = 0.045  # and the seat of the driver gives way a little
MIRROR_SHIFT = np.array([0.0, 0.0, -0.035])
EMBLEM_SHIFT = np.array([0.0, 0.030, 0.010])
GAUGES = [(-0.555, 0.052, 7, -40.0), (-0.440, 0.042, 5, -70.0), (-0.350, 0.034, 5, -60.0)]  # x, radius, marks, angle of the hand
WIPER, BLADE_X = (0.524, 1.040, -1.872), 0.26  # the left pivot, on the right; the middle of the sweep

# Colours of the vertices of `cabin`, linear like those of the materials, from the former body.
TINTS = {
    "seal": [0.016, 0.017, 0.016], "seam": [0.012, 0.014, 0.010], "case": [0.018, 0.020, 0.019], "black": [0.008, 0.010, 0.008],
    "handle": [0.024, 0.027, 0.025], "backs": [0.040, 0.043, 0.041], "grille": [0.075, 0.082, 0.075], "plate": [0.65, 0.665, 0.61],
    "reflector": [0.28, 0.019, 0.016], "tyre": [0.016, 0.017, 0.016], "rim": [0.18, 0.196, 0.185], "exhaust": [0.115, 0.105, 0.085],
    "seat": [0.158, 0.141, 0.116], "bench": [0.092, 0.127, 0.142], "piping": [0.17, 0.18, 0.156], "steel": [0.052, 0.058, 0.052],
    "floor": [0.038, 0.044, 0.038], "panel": [0.34, 0.32, 0.25], "liner": [0.34, 0.32, 0.25],
    "dash": [0.096, 0.108, 0.103], "hood": [0.022, 0.024, 0.023], "ink": [0.67, 0.75, 0.66], "amber": [0.93, 0.322, 0.036],
    "glass": [0.30, 0.34, 0.37],
}

# Coachwork of the finer source that is not taken: the bulkhead and the inside of the front.
REPLACED = [([-0.846, 0.238, -0.643], [0.846, 0.754, -0.637]), ([-0.772, 0.696, -1.943], [0.772, 0.950, -1.703]),
            ([-0.741, 0.913, -1.872], [0.741, 0.973, -1.761])]
HATCH = ((-0.223, 0.652, -2.067), (0.223, 0.770, -2.021))  # the flap in the front
# The upright seams of the doors are about this wide: a finer line falls apart into dashes on a small screen, seen aslant from 7 m.
SEAM = 0.016
# By how much the doors and the flap end earlier for that: at their low and at their high end along the wall, below, above.
GAPS = {"Door_FL": (SEAM - 0.0025, SEAM - 0.007, 0.011, 0.007), "Door_FR": (SEAM - 0.0025, SEAM - 0.007, 0.011, 0.007),
        "Door_RL": (SEAM - 0.005, SEAM / 2.0 - 0.002, 0.008, 0.008), "Door_RR": (SEAM / 2.0 - 0.002, SEAM - 0.005, 0.008, 0.008),
        SIDE_DOOR: (SEAM - 0.010, SEAM - 0.010, 0.007, 0.005), HATCH: (0.008, 0.008, 0.006, 0.006)}
# What comes from the coarser source: a box, how many parts it holds, the surface (none: laid anew or not taken), the
# colour, and how many parts the box holds that is its mirror image. What a row has found is gone for the next ones.
SMALL = [
    ([0.685, 0.212, 2.203], [0.835, 0.290, 2.222], 2, None, None, 2),  # reflectors
    ([-0.920, 0.432, -0.023], [-0.844, 0.492, 0.051], 1, "cabin", "handle", 0),  # caps of the fillers
    ([0.846, 0.432, -0.561], [0.920, 0.492, -0.487], 1, "cabin", "handle", 0),
    ([0.961, 1.060, -1.597], [1.097, 1.306, -1.541], 1, "steel", None, 1),  # glass of the mirrors
    ([0.860, 1.022, -1.657], [1.114, 1.312, -1.542], 5, "cabin", "backs", 5),  # the mirrors
    ([-0.780, 1.022, -1.884], [0.780, 1.500, -1.595], 1, "cabin", "seal", 0),
    ([0.808, 1.069, -1.551], [0.890, 1.493, 1.577], 9, "cabin", "seal", 9),
    ([0.051, 1.089, 1.969], [0.629, 1.461, 2.054], 1, "cabin", "seal", 1),
    ([0.790, 0.125, -1.826], [0.935, 1.547, -1.413], 1, None, None, 1),  # the cord behind the front pillar
    ([0.921, 0.349, -1.886], [0.954, 0.926, -1.676], 8, "cabin", "handle", 8),  # hinges
    ([0.938, 0.887, -1.050], [0.971, 0.915, 0.620], 2, "cabin", "handle", 1),
    ([-0.338, 0.670, 2.119], [-0.224, 0.712, 2.171], 1, "cabin", "handle", 0),
    ([0.055, 0.898, 2.121], [0.166, 0.924, 2.151], 1, "cabin", "handle", 0),
    ([-0.972, 0.197, -2.129], [0.972, 0.319, -1.838], 3, "bumper", None, 0),
    ([0.426, 0.191, 2.049], [0.944, 0.312, 2.221], 1, "bumper", None, 1),
    ([0.088, 0.194, 2.078], [0.445, 0.327, 2.221], 3, "bumper", None, 3),  # its steps
    ([0.601, -0.142, -0.742], [0.873, 0.182, -0.674], 1, "bumper", None, 1),  # mud flaps
    ([0.601, -0.142, 1.558], [0.873, 0.182, 1.626], 1, "bumper", None, 1),
    ([0.598, 0.116, -1.781], [0.874, 0.154, -1.559], 1, "bumper", None, 1),  # steps
    ([0.619, 0.110, -0.248], [0.935, 0.155, 0.632], 1, "bumper", None, 0),
    ([0.478, -0.071, -0.573], [0.776, 0.111, 0.505], 1, "underside", None, 1),  # tanks
    ([-0.371, -0.080, 1.312], [0.371, 0.136, 2.054], 3, "cabin", "tyre", 0),  # the spare
    ([-0.587, -0.066, 1.036], [-0.155, 0.156, 2.137], 1, "cabin", "exhaust", 0),
    ([-0.303, -0.025, 0.046], [-0.155, 0.058, 0.654], 2, None, None, 0),  # clamps of the exhaust
    ([-0.343, -0.081, -0.442], [-0.118, 0.109, 1.041], 3, "cabin", "exhaust", 0),
]
SEAT = [([-0.682, 0.780, -1.457], [-0.278, 0.905, -1.062]), ([-0.682, 0.851, -1.197], [-0.278, 1.343, -1.009])]  # the left one
BENCH = [([-0.745, 0.732, 0.910], [0.745, 0.878, 1.530]), ([-0.745, 0.792, 1.472], [0.745, 1.280, 1.668])]  # of the former body

# What the game puts its own things at: name, model, surface and a box round the place.
POINTS = [
    ("headlamp, right", "body", "vanlamp_head", [0.45, 0.52, -2.2], [0.75, 0.83, -1.9]),
    ("corner lamp, white half", "body", "vanlamp_head", [0.55, 0.35, -2.2], [0.75, 0.50, -1.9]),
    ("corner lamp, amber half", "body", "vanlamp_corner_r", [0.5, 0.3, -2.2], [0.8, 0.6, -1.9]),
    ("repeater on the side", "body", "vanlamp_blinker_r", [0.7, 1.4, -0.9], [0.9, 1.6, -0.6]),
    ("rear lamp, blinker", "body", "vanlamp_blinker_r", [0.7, 0.5, 2.0], [0.95, 0.8, 2.3]),
    ("rear lamp, tail", "body", "vanlamp_tail", [0.7, 0.5, 2.0], [0.95, 0.8, 2.3]),
    ("rear lamp, brake", "body", "vanlamp_stop", [0.7, 0.4, 2.0], [0.95, 0.8, 2.3]),
    ("third brake lamp", "body", "vanlamp_stop", [-0.3, 1.4, 1.8], [0.3, 1.7, 2.2]),
    ("reversing lamp", "body", "vanlamp_reverse", [-0.6, 0.6, 2.0], [-0.3, 0.8, 2.3]),
    ("side door, panel", "door", "olive", [0.0, 0.0, -1.0], [1.1, 2.0, 1.0]),
    ("side door, glass", "door", "Clear glazing", [0.0, 0.0, -1.0], [1.1, 2.0, 1.0]),
    ("bumpers", "body", "bumper", [-1.0, 0.19, -2.2], [1.0, 0.33, 2.23]),
    ("hitch", "body", "bumper", [-0.12, 0.05, 2.1], [0.12, 0.19, 2.3]),
    ("roof", "body", "olive", [-0.70, 1.6, -1.3], [0.70, 1.8, 1.7]),
]

# As in the former models: seen from both sides, no texture, so that no shader is new. Colour, metal, roughness.
AMBER, RED = ([0.93, 0.322, 0.036, 1.0], 0.19, 0.29), ([0.494, 0.032, 0.018, 1.0], 0.16, 0.30)
WHITE_LENS = ([0.54, 0.56, 0.52, 1.0], 0.23, 0.26)
MATERIALS = {
    "rubber": ([0.016, 0.017, 0.016, 1.0], 0.0, 0.80),
    "rim": ([0.230, 0.240, 0.220, 1.0], 0.58, 0.49),
    "olive": ([0.285, 0.299, 0.199, 1.0], 0.17, 0.46),
    "bumper": ([0.076, 0.078, 0.073, 1.0], 0.43, 0.67),
    "underside": ([0.036, 0.039, 0.033, 1.0], 0.26, 0.80),
    "steel": ([0.265, 0.302, 0.327, 1.0], 0.83, 0.24),
    "Clear glazing": ([0.29, 0.50, 0.53, 0.145], 0.0, 0.14),
    "cabin": ([1.0, 1.0, 1.0, 1.0], 0.0, 0.70),
    "vanlamp_head": WHITE_LENS, "vanlamp_reverse": WHITE_LENS, "vanlamp_tail": RED, "vanlamp_stop": RED,
    "vanlamp_corner_l": AMBER, "vanlamp_corner_r": AMBER, "vanlamp_blinker_l": AMBER, "vanlamp_blinker_r": AMBER,
}
ONE_SIDED = ["cabin"]  # the batches of prop_batch.gd have this shader already
GLASS_SPECULAR = 0.24


# ---------------------------------------------------------------- reading the source

class Source:
    def __init__(self, path):
        data = Path(path).read_bytes()
        length, = struct.unpack_from("<I", data, 12)
        self.head = json.loads(data[20:20 + length])
        self.blob = data[28 + length:]

    def array(self, index):
        entry = self.head["accessors"][index]
        view = self.head["bufferViews"][entry["bufferView"]]
        kind = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[entry["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[entry["type"]]
        assert view.get("byteStride", np.dtype(kind).itemsize * width) == np.dtype(kind).itemsize * width
        start = view.get("byteOffset", 0) + entry.get("byteOffset", 0)
        return np.frombuffer(self.blob, kind, entry["count"] * width, start).reshape(-1, width)

    def triangles(self, name):
        """The corners (n, 3, 3) of a node in its own coordinates, and where the node stands."""
        node = next(n for n in self.head["nodes"] if n.get("name") == name)
        parts = [self.array(p["attributes"]["POSITION"])[self.array(p["indices"]).ravel()]
                 for p in self.head["meshes"][node["mesh"]]["primitives"]]
        return np.concatenate(parts).reshape(-1, 3, 3).astype(float), np.array(node.get("translation", [0.0, 0.0, 0.0]))


def labels(corners):
    """A number for every triangle, the same within a part that touches no other."""
    _, place = np.unique(np.round(corners.reshape(-1, corners.shape[2]), 5) + 0.0, axis=0, return_inverse=True)
    place = place.reshape(-1, 3)
    label = np.arange(place.max() + 1)
    while True:
        low = label[place].min(1)
        fresh = label.copy()
        np.minimum.at(fresh, place.ravel(), np.repeat(low, 3))
        if (fresh == label).all():
            break
        label = fresh
    return label[place[:, 0]]


def loose(corners):
    """The parts of a mesh that touch nowhere."""
    label = labels(corners)
    return [corners[label == one] for one in np.unique(label)]


def polar(corners):
    """(out along the axle, distance from it, angle round it in degrees) of every corner."""
    return np.stack([corners[..., 0], np.hypot(corners[..., 1], corners[..., 2]),
                     np.degrees(np.arctan2(corners[..., 2], corners[..., 1]))], -1)


def rings(part):
    """The circles that a turned part is made of, (out, radius) each, the widest first."""
    flat = np.unique(np.round(polar(part).reshape(-1, 3)[:, :2], 3), axis=0)
    kept = []
    for ring in flat[np.lexsort((flat[:, 0], -flat[:, 1]))]:
        if all(np.abs(ring - other).max() > 0.0021 for other in kept):
            kept.append(ring)
    return np.array(kept)


def open_edges(corners):
    """The sides of triangles that no other triangle shares."""
    seen = {}
    for face in corners:
        spots = [tuple(np.round(p, 5)) for p in face]
        for a, b in zip(spots, spots[1:] + spots[:1]):
            seen.setdefault(frozenset((a, b)), []).append((a, b))
    return [pairs[0] for pairs in seen.values() if len(pairs) == 1]


def slots(part):
    """How many windows the disc has and half their width in degrees at their outer and inner edge."""
    outer, inner = [], []
    for edge in open_edges(part):
        low, high = sorted(polar(np.array(edge)), key=lambda p: p[1])
        if high[1] - low[1] > 0.015:  # a side of a window
            outer.append(high[2] % 360.0)
            inner.append(low[2] % 360.0)
    count = len(outer) // 2
    step = 360.0 / count
    middle = np.degrees(np.angle(np.exp(1j * np.radians(np.array(outer) * count)).mean())) / count
    away = [np.abs((np.array(side) - middle + step / 2) % step - step / 2).mean() for side in (outer, inner)]
    return count, away[0], away[1]


# ---------------------------------------------------------------- building

class Mesh:
    def __init__(self, tint=None):
        self.points, self.normals, self.index = [], [], []
        self.tint, self.tints = tint, []  # the colour of what is added next, for a mesh with colours
        self.discs = []  # middle (x, y) and radius of round glasses: a picture lies on them from edge to edge
        self.by_height = False  # a picture lies on it over the height, as _height_uv() of van_variants.gd has it

    def face(self, points, normals):
        """A flat face through three or four points, seen from the side its normals look to."""
        points, normals = np.array(points, float), np.array(normals, float)
        order = [(0, 1, 2), (0, 2, 3)][:len(points) - 2]
        across = np.cross(points[1] - points[0], points[2] - points[0])
        if len(points) == 4:
            across = across + np.cross(points[2] - points[0], points[3] - points[0])
        assert np.linalg.norm(normals, axis=1).min() > 0.0, points
        first = len(self.points)
        self.points += list(points)
        self.normals += list(normals / np.linalg.norm(normals, axis=1, keepdims=True))
        self.tints += [self.tint] * len(points)
        for a, b, c in order:
            self.index += [first + a, first + b, first + c] if across.dot(normals.sum(0)) > 0.0 else [first + a, first + c, first + b]

    def flat(self, points, way):
        points = np.array(points, float)
        normal = np.cross(points[1] - points[0], points[2] - points[0]) + np.cross(points[2] - points[0], points[-1] - points[0])
        self.face(points, [normal if normal.dot(way) > 0.0 else -normal] * len(points))

    def lathe(self, profile, angles, gaps=None):
        """Turns `profile`, (out, radius) each, round the axle; `angles` holds the degrees of the corners of
        every ring. `gaps(band, side)` leaves a face out. The outside is on the left of the way along the
        profile."""
        profile = np.array(profile, float)
        way = np.diff(profile, axis=0)
        outward = np.stack([-way[:, 1], way[:, 0]], 1)
        outward /= np.linalg.norm(outward, axis=1, keepdims=True)
        sides = len(angles[0])
        for band in range(len(way)):
            ends = []
            for ring, other in ((band, band - 1), (band + 1, band + 1)):
                normal = outward[band]
                if 0 <= other < len(way) and normal.dot(outward[other]) > CREASE:
                    normal = normal + outward[other]
                ends.append((profile[ring], normal, angles[ring]))
            for side in range(sides):
                if gaps and gaps(band, side):
                    continue
                corners = [(ends[0], side), (ends[0], side + 1), (ends[1], side + 1), (ends[1], side)]
                points, normals = [], []
                for (at, normal, turn), k in corners:
                    angle = turn[k % sides] + 360.0 * (k // sides)
                    points.append(spot(at[0], at[1], angle))
                    normals.append(spot(normal[0], normal[1], angle))
                self.face(points, normals)

    def disc(self, out, radius, angles, way):
        ring = [spot(out, radius, angle) for angle in angles]
        for i in range(1, len(ring) - 1):
            self.face([ring[0], ring[i], ring[i + 1]], [[way, 0.0, 0.0]] * 3)

    def on_both_sides(self):
        """The same once more on the other side of the wheel."""
        count = len(self.points)
        self.points += [p * [-1.0, 1.0, 1.0] for p in self.points]
        self.normals += [n * [-1.0, 1.0, 1.0] for n in self.normals]
        self.tints += self.tints
        for a, b, c in np.array(self.index).reshape(-1, 3):
            self.index += [count + a, count + c, count + b]
        return self

    def add(self, other):
        count = len(self.points)
        self.points += other.points
        self.normals += other.normals
        self.tints += other.tints
        self.index += [count + i for i in other.index]
        return self

    def welded(self):
        """Every vertex once: position, normal, texture place."""
        points, normals = np.array(self.points), np.array(self.normals)
        # Where no texture lies, the engine still wants a place on one that changes in every direction.
        place = points[:, 1:] + points[:, :1] * [0.37, 0.53] + 0.5
        for middle, radius in self.discs:
            away = (points[:, :2] - middle) / radius
            place = np.where((np.linalg.norm(away, axis=1) < 1.0)[:, None], away / 2.0 + 0.5, place)
        if self.by_height:
            place[:, 1] = np.clip(points[:, 1] * 0.5, 0.005, 0.995)
        rows = np.round(np.concatenate([points, normals, place], 1), 6) + 0.0
        if self.tint is not None:
            # The renderer of the game takes the colour of a vertex as it is on the screen, not as linear.
            tints = np.array(self.tints, float)
            tints = np.where(tints <= 0.0031308, tints * 12.92, 1.055 * tints ** (1.0 / 2.4) - 0.055)
            rows = np.concatenate([rows, np.round(tints * 255.0)], 1)
        rows, back = np.unique(rows, axis=0, return_inverse=True)
        return rows, back.ravel()[np.array(self.index)]


def spot(out, radius, degrees):
    angle = np.radians(degrees)
    return np.array([out, radius * np.cos(angle), radius * np.sin(angle)])


FEWER = {}  # sides of a round thing: how many it has on the parked van instead
TALL = [-1.0, -0.4, 0.4, 1.0]  # the points along a flute of a headlamp


def even(sides, turn=0.0):
    sides = FEWER.get(sides, sides)
    return turn + np.arange(sides) * 360.0 / sides


def tyre(outline):
    """The carcass through the rings of the source, and the lugs on it."""
    bead = outline[-1]
    belly = outline[(outline[:, 1] < 0.32) & (outline[:, 1] > bead[1] + 0.01)].mean(0)
    half = [(SHOULDER, RADIUS - GROOVE), belly, bead]
    mesh = Mesh()
    mesh.lathe([(-out, radius) for out, radius in half[::-1]] + half, [even(SIDES)] * 6)
    lug = Mesh()
    for k in range(LUGS):
        for side in (1.0, -1.0):
            middle = (k + (0.0 if side > 0.0 else 0.5)) * 360.0 / LUGS
            rows = [[spot(side * out, radius, middle + swept + way * wide) for way in (-1.0, 1.0)]
                    for out, radius, wide, swept in (LUG_INNER, LUG_OUTER, LUG_FOOT)]
            floor = [spot(side * LUG_INNER[0], RADIUS - GROOVE - 0.003, middle + LUG_INNER[3] + way * LUG_INNER[2]) for way in (-1.0, 1.0)]
            up = [p * [0.0, 1.0, 1.0] for p in (rows[0][0], rows[0][1], rows[1][1], rows[1][0])]
            lug.face([rows[0][0], rows[0][1], rows[1][1], rows[1][0]], up)
            lug.flat([rows[1][0], rows[1][1], rows[2][1], rows[2][0]], [side, 0.0, 0.0])
            lug.flat([floor[0], floor[1], rows[0][1], rows[0][0]], [-side, 0.0, 0.0])
            for i, way in enumerate((-1.0, 1.0)):
                lug.flat([floor[i], rows[0][i], rows[1][i], rows[2][i]], way * (rows[0][1] - rows[0][0]))
    return mesh.add(lug)


def disc(outline, windows):
    """The disc from the lip of the rim to the hub, with its windows."""
    count, outer, inner = windows
    step = 360.0 / count
    outline = np.delete(outline[outline[:, 1] > 0.08], 1, 0)  # without the fold in the lip, which hides in the tyre
    window = int(np.argmax((outline[:-1, 1] < 0.17) & (outline[1:, 1] > 0.12)))  # the band of the windows
    angles = []
    for ring in range(len(outline)):
        wide = outer if ring <= window else inner
        angles.append(np.concatenate([[k * step - wide, k * step + wide, (k + 0.5) * step] for k in range(count)]))
    mesh = Mesh()
    mesh.lathe(outline, angles, lambda band, side: band == window and side % 3 == 0)
    return mesh


def hub(outline, sides=HUB_SIDES):
    """The hub with its nuts, grown to HUB_END beyond its flange, and the cap that closes it."""
    outline = outline[outline[:, 1] > 0.035]
    outline = outline[np.argsort(outline[:, 0])]
    outline[outline[:, 0] > 0.11, 0] += HUB_END - outline[-1, 0]
    angles = even(sides, 180.0 / sides)
    mesh = Mesh()
    mesh.lathe(outline, [angles] * len(outline))
    for k in range(NUTS):
        centre = spot(0.0, NUT_CIRCLE, k * 360.0 / NUTS)
        ring = [centre + spot(0.0, NUT_RADIUS, k * 360.0 / NUTS + 60.0 * i) for i in range(6)]
        low, high = np.array([NUT_FROM, 0.0, 0.0]), np.array([NUT_TO, 0.0, 0.0])
        for a, b in zip(ring, ring[1:] + ring[:1]):
            mesh.flat([a + low, b + low, b + high, a + high], a + b - 2.0 * centre)
        for i in range(1, 5):
            mesh.face([ring[0] + high, ring[i] + high, ring[i + 1] + high], [[1.0, 0.0, 0.0]] * 3)
    cap = Mesh()
    cap.disc(outline[-1, 0], outline[-1, 1], angles, 1.0)
    return mesh, cap


def wheel(source, hub_sides=HUB_SIDES):
    corners, at = source.triangles(FRONT_WHEEL)
    corners = corners * [np.sign(at[0]), 1.0, 1.0]  # the outer side to +X
    corners[..., 1:] *= RADIUS / polar(corners)[..., 1].max()
    parts = loose(corners)
    reach = [polar(part)[..., 1].max() for part in parts]
    # How far each part reaches from the axle. 0.36: the tyre. 0.20..0.25: the disc with its slots, up to its
    # lip in the bead (and the barrel of the rim, on the inner side). 0.14 and 0.077: the brake behind it.
    # 0.08..0.10: the flange of the hub. 0.03: the cap of the hub.
    carcass = parts[int(np.argmax(reach))]
    plate = next(p for p, r in zip(parts, reach) if 0.20 < r < 0.25 and p[..., 0].min() > 0.0)
    flange = next(p for p, r in zip(parts, reach) if 0.08 < r < 0.10 and p[..., 0].min() > 0.0)
    outline = rings(carcass)
    rubber = tyre(outline[outline[:, 0] > 0.0])
    rim = disc(rings(plate), slots(plate))
    middle, cap = hub(rings(flange), hub_sides)
    rim = rim.add(middle).on_both_sides()
    rubber.add(cap.on_both_sides())
    rubber.disc(0.0, PLATE, even(16), 1.0)
    return {"rubber": rubber, "rim": rim}


# ---------------------------------------------------------------- the body: its sources

class Part:
    """A connected part of a source in the frame of the body."""

    def __init__(self, node, points, normals, painted=False, glass=False):
        self.node, self.points, self.normals, self.painted, self.glass = node, points, normals, painted, glass
        self.low, self.high = points.min((0, 1)), points.max((0, 1))

    def within(self, low, high):
        return (self.low >= np.array(low) - 0.002).all() and (self.high <= np.array(high) + 0.002).all()


def parts_of(source, moved=True, paint=None):
    """All connected parts of all nodes. `moved`: out of the frame of the detailed model, which looks to +Z and
    stands on the ground. `paint` is the picture that marks the coachwork: 0 is something else, 1 is a rim."""
    found = []
    for node in source.head["nodes"]:
        if "mesh" not in node:
            continue
        for shape in source.head["meshes"][node["mesh"]]["primitives"]:
            index = source.array(shape["indices"]).ravel()
            points = source.array(shape["attributes"]["POSITION"])[index].astype(float) + node.get("translation", [0.0, 0.0, 0.0])
            normals = source.array(shape["attributes"]["NORMAL"])[index].astype(float)
            if moved:
                points, normals = points * [-1.0, 1.0, -1.0] + SHIFT, normals * [-1.0, 1.0, -1.0]
            points, normals = points.reshape(-1, 3, 3), normals.reshape(-1, 3, 3)
            marked = np.zeros(len(points))
            if paint is not None:
                place = source.array(shape["attributes"]["TEXCOORD_0"])[index].reshape(-1, 3, 2).mean(1) % 1.0
                marked = paint[(place[:, 1] * paint.shape[0]).astype(int), (place[:, 0] * paint.shape[1]).astype(int)]
            glass = source.head["materials"][shape["material"]].get("alphaMode") == "BLEND"
            label = labels(points)
            for one in np.unique(label):
                own = label == one
                found.append(Part(node["name"], points[own], normals[own], 0.0 < np.median(marked[own]) < 1.0, glass))
    return found


def picture(path):
    """The red channel of a picture, its first row at the top."""
    import bpy
    image = bpy.data.images.load(str(Path(path).resolve()))
    image.colorspace_settings.name = "Non-Color"
    values = np.empty(image.size[0] * image.size[1] * 4, "f4")
    image.pixels.foreach_get(values)
    return values.reshape(image.size[1], image.size[0], 4)[::-1, :, 0]


def take(parts, low, high, count):
    """The parts that lie in a box. A source with another number of them is not the one this was made for."""
    found = [part for part in parts if part.within(low, high)]
    assert len(found) == count, "%d parts between %s and %s, not %d" % (len(found), low, high, count)
    return found


class Skin:
    """Triangles to measure against."""

    def __init__(self, parts):
        self.points = np.concatenate([part.points for part in parts])
        self.normals = np.concatenate([part.normals for part in parts])

    def reach(self, start, way, normal=False):
        """The nearest point that a ray meets, with `normal` also how the surface is shaded there."""
        start, way = np.array(start, float), np.array(way, float)
        a, one, two = self.points[:, 0], self.points[:, 1] - self.points[:, 0], self.points[:, 2] - self.points[:, 0]
        across = np.cross(way, two)
        size = (one * across).sum(1)
        good = np.abs(size) > 1e-12
        size = np.where(good, size, 1.0)
        u = ((start - a) * across).sum(1) / size
        turned = np.cross(start - a, one)
        v, far = turned.dot(way) / size, (two * turned).sum(1) / size
        good &= (u > -1e-6) & (v > -1e-6) & (u + v < 1.0 + 1e-6) & (far > 0.0)
        assert good.any(), "nothing from %s along %s" % (start, way)
        at = start + way * far[good].min()
        if not normal:
            return at
        best = int(np.argmin(np.where(good, far, np.inf)))
        return at, np.array([1.0 - u[best] - v[best], u[best], v[best]]).dot(self.normals[best])

    def above(self, x, z):
        """The point and the normal of a roof at x, z; beside its rim those of the rim."""
        flat = self.points[:, :, [0, 2]]
        a, b, c = flat[:, 0], flat[:, 1], flat[:, 2]
        size = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
        good = np.abs(size) > 1e-9
        size = np.where(good, size, 1.0)
        u = ((x - a[:, 0]) * (c[:, 1] - a[:, 1]) - (z - a[:, 1]) * (c[:, 0] - a[:, 0])) / size
        v = ((b[:, 0] - a[:, 0]) * (z - a[:, 1]) - (b[:, 1] - a[:, 1]) * (x - a[:, 0])) / size
        share = np.stack([1.0 - u - v, u, v], 1)
        least = np.where(good, share.min(1), -np.inf)
        height = np.where(least > -1e-6, (share * self.points[:, :, 1]).sum(1), -np.inf)  # the rim is folded: the upper layer
        best = int(np.argmax(height if height.max() > -np.inf else least))
        share = np.clip(share[best], 0.0, None)
        share /= share.sum()
        return np.array([x, share.dot(self.points[best, :, 1]), z]), share.dot(self.normals[best])


# ---------------------------------------------------------------- the body: shapes

def aimed(mesh, way, up, at):
    """Turns a mesh that was made round the X axis so that this axis looks along `way`, and sets it at `at`."""
    way, up = np.array(way, float) / np.linalg.norm(way), np.array(up, float)
    up = up - way * up.dot(way)
    up /= np.linalg.norm(up)
    turn = np.stack([way, up, np.cross(way, up)])
    mesh.points = [np.dot(p, turn) + at for p in mesh.points]
    mesh.normals = [np.dot(n, turn) for n in mesh.normals]
    return mesh


def put(mesh, part, tint=None, shift=(0.0, 0.0, 0.0)):
    """A part of a source as it is."""
    first, count = len(mesh.points), 3 * len(part.points)
    mesh.points += list(part.points.reshape(-1, 3) + shift)
    mesh.normals += list(part.normals.reshape(-1, 3))
    mesh.tints += [tint] * count
    mesh.index += list(range(first, first + count))


def shrunk(part, gaps):
    """A panel that ends earlier at its edges, so that the seam round it shows; `gaps` as in GAPS."""
    along = 0 if part.high[0] - part.low[0] > part.high[2] - part.low[2] else 2
    low, high = np.zeros(3), np.zeros(3)
    low[along], high[along], low[1], high[1] = gaps
    size = part.high - part.low
    low, high = (np.where(size > 0.1, gap, 0.0) for gap in (low, high))
    return Part(part.node, part.low + low + (part.points - part.low) * (1.0 - (low + high) / size), part.normals)


def hollows(part):
    """The part with hard rims round the headlamps, which the source leaves to a normal map. Triangles that touch
    the inner ring lie in the hollow, the others round it; they count by their angle at the point."""
    far = np.hypot(np.abs(part.points[..., 0]) - HEAD[0], part.points[..., 1] - HEAD[1])
    near = (far < 0.165) & (part.points[..., 2] < -2.0)
    hollow = (near & (far < 0.115)).any(1)
    a, b = (np.roll(part.points, -k, 1) - part.points for k in (1, 2))
    flat = np.cross(a[:, 0], b[:, 0])
    flat /= np.maximum(np.linalg.norm(flat, axis=1, keepdims=True), 1e-12)
    angle = np.arctan2(np.linalg.norm(np.cross(a, b), axis=2), (a * b).sum(2))
    at = {}
    for i, k in zip(*np.nonzero(near)):
        at.setdefault((hollow[i], *part.points[i, k].round(5)), []).append((i, k))
    normals = part.normals.copy()
    for met in at.values():
        total = sum(flat[i] * angle[i, k] for i, k in met)
        for i, k in met:
            normals[i, k] = total / np.linalg.norm(total)
    return Part(part.node, part.points, normals)


def outer(part):
    """Which triangles of a panel are its outside: the largest of the groups that share points with one normal."""
    label = labels(np.concatenate([part.points, np.round(part.normals, 2)], 2))
    size = np.linalg.norm(np.cross(part.points[:, 1] - part.points[:, 0], part.points[:, 2] - part.points[:, 0]), axis=1)
    groups = np.unique(label)
    return label == groups[int(np.argmax([size[label == one].sum() for one in groups]))]


def cut(part, y, least):
    """The panel with a row of points at a height: a triangle that reaches over it by `least` on both sides is divided there."""
    points, normals = [], []
    for spots, ways in zip(part.points, part.normals):
        over = spots[:, 1] - y
        if over.min() > -least or over.max() < least:
            points.append(spots)
            normals.append(ways)
            continue
        ring = []
        for i in range(3):
            k = (i + 1) % 3
            ring.append((spots[i], ways[i], over[i]))
            if min(over[i], over[k]) < -least and max(over[i], over[k]) > least:
                # From the lower end, so that both triangles at an edge get the same point.
                low, high = (i, k) if over[i] < over[k] else (k, i)
                share = -over[low] / (over[high] - over[low])
                ring.append((spots[low] + (spots[high] - spots[low]) * share, ways[low] + (ways[high] - ways[low]) * share, 0.0))
        for kept in ([p for p in ring if p[2] < least], [p for p in ring if p[2] > -least]):
            for i in range(1, len(kept) - 1):
                points.append([p[0] for p in (kept[0], kept[i], kept[i + 1])])
                normals.append([p[1] for p in (kept[0], kept[i], kept[i + 1])])
    return Part(part.node, np.array(points), np.array(normals), part.painted)


def evened(parts):
    """The panels with normals that do not follow the triangles of the source, which are long and lie differently
    from panel to panel: every point of the outside gets the mean of the surface round it. At the belt, where the
    wall bends within a few centimetres, and round the rear corners, which are dented in the source, the lean of
    the normals depends on the height alone."""
    # Rows at the foot of the wall over the belt and, where a triangle would skip it, in the middle of the belt; not in the front.
    parts = [cut(cut(part, LEAN[-1][0], 0.004), LEAN[-2][0], 0.0095) if part.low[2] > -1.9 else part for part in parts]
    outside = [outer(part) for part in parts]
    middles, sizes = [], []
    for part, own in zip(parts, outside):
        for a, b, c in part.points[own]:  # cut into small ones of the same size
            steps = int(np.ceil(max(np.linalg.norm(b - a), np.linalg.norm(c - b), np.linalg.norm(a - c)) / 0.015))
            i, j = (grid.ravel() for grid in np.meshgrid(np.arange(steps), np.arange(steps)))
            first, second = i + j < steps, i + j < steps - 1
            u = np.concatenate([i[first] + 1 / 3, i[second] + 2 / 3]) / steps
            v = np.concatenate([j[first] + 1 / 3, j[second] + 2 / 3]) / steps
            middles.append(a + u[:, None] * (b - a) + v[:, None] * (c - a))
            sizes.append(np.tile(np.cross(b - a, c - a) / steps ** 2, (len(u), 1)))
    middles, sizes = np.concatenate(middles), np.concatenate(sizes)
    heights, leans = np.array(LEAN).T
    known, found = {}, []
    for part, own in zip(parts, outside):
        normals = part.normals.copy()
        for i, k in zip(*np.nonzero(np.repeat(own[:, None], 3, 1))):
            at, way = part.points[i, k], part.normals[i, k]
            key = tuple(at.round(4))
            if key not in known:
                spread = SPREAD[int(at[2] < FLAT_FROM[0])]
                near = np.nonzero((np.abs(middles - at) < 3.0 * spread).all(1))[0]
                near = near[sizes[near].dot(way) > 0.5 * np.linalg.norm(sizes[near], axis=1)]  # not round a hard edge
                weight = np.exp(-0.5 * ((middles[near] - at) ** 2).sum(1) / spread ** 2)
                mean = (sizes[near] * weight[:, None]).sum(0)
                mean /= np.linalg.norm(mean)
                corner = abs(at[0]) > ROUND[0] and at[2] > ROUND[1]
                share = np.clip((at[2] - FLAT_FROM[0]) / (FLAT_FROM[1] - FLAT_FROM[0]), 0.0, 1.0) * ((0.0 if corner else LEAN[-4][0]) < at[1] < 1.06)
                lean = np.arcsin(mean[1]) * (1.0 - share) + np.radians(np.interp(at[1], heights, leans)) * share
                level = mean[[0, 2]] / np.linalg.norm(mean[[0, 2]]) * np.cos(lean)
                known[key] = np.array([level[0], np.sin(lean), level[1]])
            normals[i, k] = known[key]
        found.append(Part(part.node, part.points, normals, part.painted))
    return found


def thinned(line, least, closed):
    """Which points of a line to keep: those that lie further than `least` from the line without them."""
    kept = [0]
    for i in range(1, len(line) if closed else len(line) - 1):
        to, between = line[(i + 1) % len(line)] - line[kept[-1]], line[i] - line[kept[-1]]
        if np.linalg.norm(between - to * between.dot(to) / to.dot(to)) > least:
            kept.append(i)
    return kept if closed else kept + [len(line) - 1]


def loops(corners, least):
    """The closed lines of open edges, without the points that lie within `least` of the line."""
    after = {}
    for a, b in open_edges(corners):
        after[a] = b
    found = []
    while after:
        line = [min(after)]
        while line[-1] in after:
            line.append(after.pop(line[-1]))
        line = np.array(line[:-1])
        found.append(line[thinned(line, least, True)])
    return found


def sheet(mesh, rows, way, normals=None):
    """A smooth surface through rows of points, seen from the side that `way` looks to."""
    grid = np.array(rows, float)
    if normals is None:
        cells = np.cross(grid[1:, 1:] - grid[:-1, :-1], grid[1:, :-1] - grid[:-1, 1:])
        if cells.sum((0, 1)).dot(way) < 0.0:
            cells = -cells
        normals = np.zeros_like(grid)
        for i, j in ((0, 0), (0, 1), (1, 0), (1, 1)):
            normals[i:len(grid) - 1 + i, j:grid.shape[1] - 1 + j] += cells
    for i in range(len(grid) - 1):
        for j in range(grid.shape[1] - 1):
            spots = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            mesh.face([grid[s] for s in spots], [normals[s[0]][s[1]] for s in spots])


def strip(mesh, line, half, way, normals=None):
    """A band along a line, `half` to each side of it. Paint is seen from both sides, a dull band gets a back."""
    rows = [[np.array(p) - half, np.array(p) + half] for p in line]
    sheet(mesh, rows, way, normals)
    if mesh.tint is not None:
        sheet(mesh, [[p - np.array(way) * 0.001 for p in row] for row in rows], -np.array(way))


def box(mesh, low, high, without=""):
    """A plain box; `without` names sides that nobody sees: x and X are its left and right side, and so on."""
    low, high = np.array(low, float), np.array(high, float)
    for axis in range(3):
        for name, value, way in (("xyz"[axis], low, -1.0), ("XYZ"[axis], high, 1.0)):
            if name in without:
                continue
            u, v = [k for k in range(3) if k != axis]
            corners = []
            for a, b in ((low, low), (high, low), (high, high), (low, high)):
                corner = value.copy()
                corner[u], corner[v] = a[u], b[v]
                corners.append(corner)
            mesh.flat(corners, way * np.eye(3)[axis])


def stud(mesh, at, way, up, size, inset):
    """A flat block on a surface: `size` is half its height, half its width and its depth; the front is smaller by `inset`."""
    at, way, up = np.array(at, float), np.array(way, float), np.array(up, float)
    side = np.cross(way, up)
    turns = ((-1.0, -1.0), (-1.0, 1.0), (1.0, 1.0), (1.0, -1.0))
    foot = [at + up * a * size[0] + side * b * size[1] for a, b in turns]
    top = [at + way * size[2] + up * a * (size[0] - inset) + side * b * (size[1] - inset) for a, b in turns]
    mesh.flat(top, way)
    for i in range(4):
        k = (i + 1) % 4
        mesh.flat([foot[i], foot[k], top[k], top[i]], foot[i] + foot[k] - 2.0 * at)


def cushion(mesh, part, bevel, shift=(0.0, 0.0, 0.0)):
    """A box with one round edge for a rounded one of the former body: 44 triangles in place of 108."""
    across = np.cross(part.points[:, 1] - part.points[:, 0], part.points[:, 2] - part.points[:, 0])
    size = np.linalg.norm(across, axis=1)
    ways, size = across[size > 1e-9] / size[size > 1e-9, None], size[size > 1e-9]
    axes = []
    while len(axes) < 2:  # the sides with the largest faces
        weight = [size[np.abs(ways.dot(way)) > 0.999].sum() if all(abs(way.dot(a)) < 0.1 for a in axes) else 0.0 for way in ways]
        axes.append(ways[int(np.argmax(weight))])
    axes = np.array(axes + [np.cross(*axes)])
    spots = part.points.reshape(-1, 3).dot(axes.T)
    middle, half = (spots.min(0) + spots.max(0)) / 2.0, (spots.max(0) - spots.min(0)) / 2.0
    bevel = min(bevel, half.min() * 0.6)

    def corner(sign, axis):
        """The corner of the face across `axis` that is next to the corner `sign` of the box."""
        at = half - bevel
        at[axis] = half[axis]
        return (middle + at * sign).dot(axes) + shift

    def signed(axis, way, u, a, v, b):
        sign = np.zeros(3)
        sign[axis], sign[u], sign[v] = way, a, b
        return sign

    ones = (-1.0, 1.0)
    for axis in range(3):
        u, v = [k for k in range(3) if k != axis]
        for way in ones:
            signs = [signed(axis, way, u, a, v, b) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            mesh.face([corner(sign, axis) for sign in signs], [way * axes[axis]] * 4)
        for a in ones:
            for b in ones:  # the edge along `axis`
                ring = [(signed(axis, way, u, a, v, b), face) for way, face in ((-1.0, u), (1.0, u), (1.0, v), (-1.0, v))]
                mesh.face([corner(sign, face) for sign, face in ring], [sign[face] * axes[face] for sign, face in ring])
    for sign in (np.array([a, b, c]) for a in ones for b in ones for c in ones):
        mesh.face([corner(sign, axis) for axis in range(3)], [sign[axis] * axes[axis] for axis in range(3)])


def rod(mesh, a, b, thick, sides=5):
    """A stick from a to b, open at its ends."""
    a, b = np.array(a, float), np.array(b, float)
    stick = Mesh(mesh.tint)
    stick.lathe([(0.0, thick), (np.linalg.norm(b - a), thick)], [even(sides)] * 2)
    mesh.add(aimed(stick, b - a, [0.0, 0.31, 0.95], a))


def dome(mesh, profile, angles, keep=lambda angle: True):
    """Turns `profile` round the axis and closes its end; `keep` says which directions."""
    steps = [(a, b if b > a else b + 360.0) for a, b in zip(angles, np.roll(angles, -1))]
    mesh.lathe(profile, [angles] * len(profile), lambda band, side: not keep(sum(steps[side]) / 2.0))
    out, radius = profile[-1]
    rise = (profile[-2][1] - radius) / 2.0
    fall = out - profile[-2][0]
    for step in steps:
        if keep(sum(step) / 2.0):
            mesh.face([spot(out, radius, turn) for turn in step] + [[out + fall * 0.3, 0.0, 0.0]],
                      [spot(rise, fall, turn) for turn in step] + [[1.0, 0.0, 0.0]])


# ---------------------------------------------------------------- the body: its outside

def outline(part, x):
    """The first and the last z of the open edge of a roof at x."""
    found = []
    for a, b in open_edges(part.points):
        if min(a[0], b[0]) <= x <= max(a[0], b[0]):
            found += [a[2], b[2]] if a[0] == b[0] else [a[2] + (b[2] - a[2]) * (x - a[0]) / (b[0] - a[0])]
    return min(found), max(found)


def roof(paint, part, walls):
    """The roof with its ribs on a coarser grid, and the gutter round it."""
    skin, shell = Skin([part]), Skin(walls)
    columns = np.concatenate([-np.array(ROOF_COLUMNS[:0:-1]), ROOF_COLUMNS])
    first, last = np.array([outline(part, x) for x in np.clip(columns, part.low[0] + 1e-4, part.high[0] - 1e-4)]).T
    rows = [first + (ROOF_CAPS[0] - first) * t for t in (0.0, 0.05, 0.2, 0.5, 1.0)]
    rows += [np.full(len(columns), rib + k * RIB) for rib in RIBS for k in (-1.0, 0.0, 1.0)]
    rows += [ROOF_CAPS[1] + (last - ROOF_CAPS[1]) * t for t in (0.0, 0.5, 0.8, 0.95, 1.0)]
    hits = [[skin.above(x, z) for x, z in zip(columns, row)] for row in rows]
    # The rear corners of the shell stand out under the round corners of the source's roof: it is drawn over them.
    over = [max(0.0, shell.reach([np.clip(x, -0.81, 0.81), 1.535, 3.0], [0.0, 0.0, -1.0])[2] + 0.008 - z) for x, z in zip(columns, last)]
    for row, t in zip(hits[-4:], (0.5, 0.8, 0.95, 1.0)):
        for (at, _), more in zip(row, over):
            at[2] += more * t
    path = np.array([hit[0] for hit in hits[0]] + [hit[0] for hit in hits[-1][::-1]])[:, [0, 2]]
    along = np.roll(path, -1, 0) - np.roll(path, 1, 0)
    outward = np.stack([along[:, 1], -along[:, 0]], 1) / np.linalg.norm(along, axis=1, keepdims=True)
    # At the rim the source folds in; the new edge looks out.
    edge = [np.array([n[0] * 0.92, 0.39, n[1] * 0.92]) for n in outward]
    normals = [edge[:len(columns)]] + [[hit[1] for hit in row] for row in hits[1:-1]] + [edge[:len(columns) - 1:-1]]
    sheet(paint, [[hit[0] for hit in row] for row in hits], [0.0, 1.0, 0.0], normals)
    rings = [[[p[0] + n[0] * out, y, p[1] + n[1] * out] for p, n in zip(path, outward)] for out, y in GUTTER]
    for low, high, (out, up) in zip(rings, rings[1:], ((0.0, -1.0), (1.0, 0.0), (0.1, 1.0))):
        for i in range(len(path)):
            k = (i + 1) % len(path)
            paint.face([low[i], low[k], high[k], high[i]], [[outward[j][0] * out, up, outward[j][1] * out] for j in (i, k, k, i)])
    # Over the windscreen the gutter stands out further than the shell: closed from below, from inside the gutter to the shell.
    across = np.array([-0.805, -0.69, -0.35, 0.35, 0.69, 0.805])
    rim = np.interp(across, path[:len(columns), 0], path[:len(columns), 1]) - 0.012
    sheet(paint, [[[x, 1.545, z] for x, z in zip(across, rim)],
                  [shell.reach([x, 1.538, -3.0], [0.0, 0.0, 1.0]) + [0.0, 0.0, 0.003] for x in across]], [0.0, -1.0, 0.0])


def seams(paint, dull, walls, weld):
    """What closes the seams of the shell: dark just behind those round the doors, so that they show from the side
    too, and painted over those where the panels are welded, `weld` to each side."""
    skin = Skin(walls)

    def along(mesh, side, seam, half, deep, aside):
        """Along a seam of a side wall through (y, z); `aside` are the ways along the van to where the wall is measured."""
        line, normals = [], []
        for y, z in seam:
            hits = [skin.reach([side * 1.5, np.clip(y, seam[0][0] + 0.02, 1.52), z + way], [-side, 0.0, 0.0], True) for way in aside]
            line.append([side * (min(abs(at[0]) for at, _ in hits) - deep), y, z])
            normals.append([hits[0][1]] * 2)
        strip(mesh, line, np.array([0.0, 0.0, half]), [side, 0.0, 0.0], None if mesh is dull else normals)

    def upright(mesh, side, z, low, half, deep, aside):
        along(mesh, side, [(y, z) for y in [low] + [y for y in BELT if y > low] + [1.54]], half, deep, [aside])

    def rear(line, half):
        """Behind a seam of the rear wall through points (x, y, where the wall is measured)."""
        spots = [[x, y, skin.reach([aside[0], aside[1], 1.5], [0.0, 0.0, 1.0])[2] - 0.002] for x, y, aside in line]
        strip(dull, spots, np.array(half), [0.0, 0.0, 1.0])

    dull.tint = TINTS["seam"]
    half = SEAM / 2.0 + 0.004  # of a strip: it reaches under both edges
    for side in (-1.0, 1.0):
        upright(dull, side, -0.8155 - SEAM / 2.0, 0.431, half, 0.0015, 0.02)
        along(dull, side, [(y, z - 0.0015 + SEAM / 2.0) for y, z in PILLAR_SEAM], half, 0.0015, [0.014, -0.014])
        upright(paint, side, 1.621, 0.147, weld, -0.0006, -0.02)
        rear([(side * (x + 0.007 - SEAM / 2.0), y, (side * (x + 0.023), max(y, 0.35))) for y, x in REAR_SEAM], [half + 0.003, 0.0, 0.0])
        # Over the seam of side and rear: the rear edge of the last panel of the side, with its normals.
        panel, = (part for part in walls if part.within([min(side * 0.78, side * 0.94), 0.13, 1.62], [max(side * 0.78, side * 0.94), 1.55, 1.96])
                  and part.high[2] > 1.9)
        own = outer(panel)
        edge = {p for pair in open_edges(panel.points[own]) for p in pair if p[2] > 1.875}
        rows = {tuple(p.round(5)): (p, n) for p, n in zip(panel.points[own].reshape(-1, 3), panel.normals[own].reshape(-1, 3)) if tuple(p.round(5)) in edge}
        rows = sorted(rows.values(), key=lambda row: row[0][1])
        # A row goes if the line keeps its shape and its shading without it: 1 mm counts as much as 3 degrees.
        rows = [rows[i] for i in thinned(np.array([[*p, *n * 0.02] for p, n in rows]), 0.001, False)]
        out, aside = np.array([side * 0.93, 0.0, 0.37]), np.array([-side * 0.37, 0.0, 0.93]) * 0.009
        sheet(paint, [[p + out * 0.0012 - aside, p + out * 0.0012 + aside] for p, _ in rows], out, [[n, n] for _, n in rows])
    upright(dull, 1.0, -0.273 + SEAM / 2.0, 0.102, half, 0.0015, -0.02)
    upright(dull, 1.0, 0.6695 - SEAM / 2.0, 0.102, half, 0.0015, 0.02)
    upright(paint, -1.0, -0.272, 0.102, weld, -0.0006, -0.02)
    upright(paint, -1.0, 0.668, 0.102, weld, -0.0006, 0.02)
    rear([(0.0, y, (0.03, y)) for y in [0.338] + [y for y, _ in REAR_SEAM[1:-1]] + [1.504]], [half + 0.006, 0.0, 0.0])
    for y, aside, end in ((0.335, 0.312, 0.72), (1.509, 1.530, 0.69)):
        rear([(x, y, (x, aside)) for x in (-end, -0.36, 0.0, 0.36, end)], [0.0, 0.014, 0.0])
    # Under the front doors, over the arch: there one could look through the van.
    for side in (-1.0, 1.0):
        x = side * (min(abs(skin.reach([side * 1.5, 0.47, z], [-side, 0.0, 0.0])[0]) for z in (-1.45, -1.15, -0.84)) - 0.002)
        dull.flat([[x, 0.422, -1.47], [x, 0.422, -0.82], [x, 0.455, -0.82], [x, 0.455, -1.47]], [side, 0.0, 0.0])
    # Over the side door and under it.
    for low, high in (((0.806, 1.530), (0.786, 1.556)), ((0.900, 0.150), (0.900, 0.185))):
        dull.flat([low + (-0.275,), low + (0.671,), high + (0.671,), high + (-0.275,)], [1.0, 0.0, 0.0])
    dull.tint = TINTS["steel"]  # one tone lighter: the finest frame of all
    line = [skin.reach([x, 0.711, -3.0], [0.0, 0.0, 1.0]) + [0.0, 0.0, 0.005] for x in (-0.236, -0.12, 0.0, 0.12, 0.236)]
    sheet(dull, [[p + [0.0, up, 0.16 * up] for p in line] for up in (-0.069, 0.069)], [0.0, 0.0, -1.0])  # the flap


def frames(body, door, walls):
    """The rubber round the windows as one sees it from the cabin; the seals of the source show outside only."""
    for part in walls:
        dull = (door if part.node == SIDE_DOOR else body)["cabin"]
        for loop in loops(part.points, 0.002):
            low, high = loop.min(0), loop.max(0)
            if low[1] < 1.03 or high[1] > 1.5 or high[1] - low[1] < 0.3:
                continue
            middle = (low + high) / 2.0
            along = np.roll(loop, -1, 0) - np.roll(loop, 1, 0)
            across = np.cross(loop - middle, np.roll(loop, -1, 0) - middle).sum(0)
            across *= np.sign(across.dot([0.0, 1.0, 0.0] - middle)) / np.linalg.norm(across)  # into the cabin
            out = np.cross(along, across)
            out /= np.linalg.norm(out, axis=1, keepdims=True)
            out *= np.sign((out * (loop - middle)).sum())
            dull.tint = TINTS["seal"]
            # Wide enough to leave no light line between it and the seal outside.
            rings = [loop - out * 0.016 + across * 0.001, loop + out * 0.013 + across * 0.001]
            for i in range(len(loop)):
                k = (i + 1) % len(loop)
                dull.face([rings[0][i], rings[0][k], rings[1][k], rings[1][i]], [across] * 4)


def headlamp(body, side):
    """A lens with upright flutes in a bright ring in a dark case."""
    seat = [0.0, 0.0, -1.0], [0.0, 1.0, 0.0], np.array([side * HEAD[0], HEAD[1], 0.0])
    case = Mesh(TINTS["case"])
    case.lathe([(1.985, 0.107), (2.043, 0.107), (2.052, 0.101)], [even(24)] * 3)
    body["cabin"].add(aimed(case, *seat))
    ring = Mesh()
    ring.lathe([(2.051, 0.102), (2.057, 0.097), (2.044, 0.085)], [even(24)] * 3)  # inside it goes under the edge of the lens
    body["steel"].add(aimed(ring, *seat))
    lens, radius, count = Mesh(), 0.092, 9
    edges = np.linspace(-radius, radius, 2 * count + 1)
    for i in range(2 * count):
        lean = 0.45 if i % 2 else -0.45
        for low, high in zip(TALL, TALL[1:]):
            spots, normals = [], []
            for k, share in ((i, low), (i + 1, low), (i + 1, high), (i, high)):
                across = edges[k]
                tall = share * np.sqrt(max(radius ** 2 - across ** 2, 0.0))
                swell = 0.020 * (1.0 - (across ** 2 + tall ** 2) / radius ** 2) + (0.0025 if k % 2 else 0.0)
                if [2.049 + swell, tall, across] not in spots:  # at its two sides the lens ends in a point
                    spots.append([2.049 + swell, tall, across])
                    normals.append([1.0, 4.0 * tall, 4.0 * across + lean])
            lens.face(spots, normals)
    body["vanlamp_head"].add(aimed(lens, *seat))
    body["vanlamp_head"].discs.append((seat[2][:2], 0.095))


def corner_lamp(body, side):
    """The round lamp under a headlamp, amber over white as in the source: the blinker and the position lamp."""
    seat = [0.0, 0.0, -1.0], [0.0, 1.0, 0.0], np.array([side * CORNER[0], CORNER[1], 0.0])
    turns = even(16)
    base = Mesh(TINTS["case"])
    base.lathe([(2.028, 0.064), (2.044, 0.064)], [turns] * 2)
    body["cabin"].add(aimed(base, *seat))
    ring = Mesh()
    ring.lathe([(2.044, 0.064), (2.052, 0.061), (2.050, 0.053)], [turns] * 3)
    body["steel"].add(aimed(ring, *seat))
    for name, upper in (("vanlamp_corner_" + SIDE[side], True), ("vanlamp_head", False)):
        glass = Mesh()
        dome(glass, [(2.050, 0.054), (2.074, 0.049), (2.082, 0.030)], turns, lambda angle: (np.cos(np.radians(angle)) > 0.0) == upper)
        body[name].add(aimed(glass, *seat))
    body["vanlamp_head"].discs.append((seat[2][:2], 0.110))  # wider than the glass: only the bright middle of the picture


def repeater(body, side):
    """The round blinker on the side."""
    seat = [side * 0.985, 0.172, 0.0], [0.0, 1.0, 0.0], np.array(REPEATER) * [side, 1.0, 1.0]
    base = Mesh(TINTS["case"])
    base.lathe([(-0.010, 0.035), (0.007, 0.034), (0.011, 0.024)], [even(12)] * 3)
    body["cabin"].add(aimed(base, *seat))
    glass = Mesh()
    dome(glass, [(0.008, 0.026), (0.024, 0.021), (0.030, 0.011)], even(12))
    body["vanlamp_blinker_" + SIDE[side]].add(aimed(glass, *seat))


def lamps(body):
    """All lamps; the ones at the rear are plain blocks with a bevel."""
    dull, back, up = body["cabin"], [0.0, 0.0, 1.0], [0.0, 1.0, 0.0]

    def block(surface, at, size, inset, tint=None):
        dull.tint = TINTS.get(tint, dull.tint)
        stud(body[surface], at, back, up, size, inset)

    for side in (-1.0, 1.0):
        headlamp(body, side)
        corner_lamp(body, side)
        repeater(body, side)
        x, heights, z = CLUSTER
        block("cabin", [side * x, heights[1], 2.010], (0.121, 0.061, z - 2.010), 0.006, "case")
        for name, y in zip(("vanlamp_stop", "vanlamp_tail", "vanlamp_blinker_" + SIDE[side]), heights):
            block(name, [side * x, y, z - 0.002], (0.0345, 0.052, 0.021), 0.007)
        block("cabin", [side * 0.760, 0.2507, 2.200], (0.037, 0.072, 0.018), 0.002, "seam")
        block("cabin", [side * 0.760, 0.2507, 2.217], (0.025, 0.061, 0.004), 0.002, "reflector")
    block("cabin", [REVERSE[0], REVERSE[1], 2.105], (0.052, 0.063, 0.061), 0.004, "case")
    block("vanlamp_reverse", [REVERSE[0], REVERSE[1], 2.164], (0.043, 0.056, 0.024), 0.010)
    block("cabin", [0.0, THIRD, 1.960], (0.020, 0.124, 0.024), 0.003, "case")
    block("vanlamp_stop", [0.0, THIRD, 1.982], (0.0145, 0.116, 0.015), 0.004)


def plates(dull):
    """Blank plates in dark frames."""
    for z, way, x, y in ((-2.128, -1.0, 0.0, 0.281), (2.126, 1.0, -0.281, 0.5055)):
        for tint, start, more, deep in (("case", z, 0.011, 0.010), ("plate", z + way * 0.009, 0.0, 0.003)):
            dull.tint = TINTS[tint]
            stud(dull, [x, y, start], [0.0, 0.0, way], [0.0, 1.0, 0.0], (0.055 + more, 0.260 + more, deep), 0.001)


def grille(dull, coarse):
    """A lattice of thin bars in the frame of the shell, and the dark behind it."""
    low, high, bottom, top = GRILLE
    for part in take(coarse, [-bottom, low, -2.053], [bottom, high, -2.032], 1):
        across = np.cross(part.points[:, 1] - part.points[:, 0], part.points[:, 2] - part.points[:, 0])
        front = across[:, 2] < 0.0
        put(dull, Part(part.node, part.points[front], part.normals[front]), TINTS["black"])
    dull.tint = TINTS["grille"]
    tall, slope = high - low, (bottom - top) / (high - low)
    for way, near in ((1.0, 0.0), (-1.0, 0.004)):
        for start in np.arange(-bottom - tall + BAR_STEP / 2.0, bottom, BAR_STEP):
            # A bar runs through x = way * (start + t), y = low + t, between the slanting sides of the frame.
            a, b = max(0.0, (-bottom - start) / (1.0 - slope)), min(tall, (bottom - start) / (1.0 + slope))
            if b - a < 0.012:
                continue
            spine = [np.array([way * (start + t), low + t, -2.063 + near + 0.09 * (start + t) ** 2]) for t in (a, b)]
            for turn in (-1.0, 1.0):
                aside = turn * np.array([way * 0.5, -0.5, 0.0])
                foot = aside * BAR_WIDE + [0.0, 0.0, 0.005]
                dull.face([spine[0], spine[1], spine[1] + foot, spine[0] + foot], [aside + [0.0, 0.0, -0.9]] * 4)


def louvres(dull, walls):
    """The slits in the right wall behind the front door."""
    skin = Skin(walls)
    dull.tint = TINTS["black"]
    for y in 0.7354 + 0.0432 * np.arange(4):  # every second valley between the pressed lips: all seven are a blur from some metres
        rows = [[skin.reach([1.5, h, z], [-1.0, 0.0, 0.0]) + [0.0012, 0.0, 0.0] for z in (-0.566, -0.474)] for h in (y - 0.0075, y + 0.0075)]
        sheet(dull, rows, [1.0, 0.0, 0.0])


def outside(body, door, fine, coarse):
    """The shell, the glass and what sits on them. Returns the walls, to measure against, and the roof."""
    paint = [part for part in fine if part.painted and part.node.startswith(SHELL)]
    gutter, top = sorted((part for part in paint if part.low[1] > 1.5), key=lambda part: part.high[1])
    gone = [gutter, top] + [part for part in paint if part.high[2] - part.low[2] < 0.02 and part.high[1] - part.low[1] > 1.0]
    gone += [part for low, high in REPLACED for part in take(paint, low, high, 1)]
    walls = [part for part in paint if not any(part is other for other in gone)]

    walls = evened(walls)

    def home(part):
        return door if part.node == SIDE_DOOR else body

    for part in walls:
        gaps = GAPS.get(HATCH if part.within(*HATCH) else part.node)
        put(home(part)["olive"], shrunk(hollows(part), gaps) if gaps else hollows(part))
    for part in coarse:
        if part.glass:
            put(home(part)["Clear glazing"], part)
    left = [part for part in coarse if not part.glass and part.node.startswith(SHELL)]
    for low, high, count, surface, tint, mirrored in SMALL:
        found = take(left, low, high, count)
        found += take(left, [-high[0], *low[1:]], [-low[0], *high[1:]], mirrored) if mirrored else []
        left = [part for part in left if not any(part is other for other in found)]
        for part in found if surface else []:
            put(home(part)[surface], part, TINTS.get(tint))
            if tint == "seal" and part.high[2] < -1.5:  # round the windscreen the driver sees its back
                put(home(part)[surface], Part(part.node, part.points[:, ::-1], -part.normals[:, ::-1]), TINTS[tint])
    for part in left:  # so that a new version of the source loses nothing unseen
        print("in no row of SMALL, not taken: %4d triangles, " % len(part.points)
              + ", ".join("%s %6.3f .. %6.3f" % row for row in zip("xyz", part.low, part.high)))
    return walls, top


# ---------------------------------------------------------------- the body: its underside

def underside(body, former):
    """Liners in the arches, the floor from below, the frame, and the transfer case that axle_art.gd aims at."""
    dark, dull = body["underside"], body["cabin"]
    for front in (True, False):
        inner = ARCH_INNER[0 if front else 1]
        axle = -AXLE_Z if front else AXLE_Z
        for side in (-1.0, 1.0):
            sheet(dark, [[[side * np.interp(y, (0.168, 0.424), (0.900, 0.930)), y, axle + z], [side * inner, y, axle + z]] for z, y in ARCH], [0.0, -1.0, 0.0])
            for (a, low), (b, high) in zip(ARCH[1:], ARCH[2:-1]):
                dark.flat([[side * inner, y, axle + z] for z, y in ((a, 0.10), (b, 0.10), (b, high), (a, low))], [side, 0.0, 0.0])
    x, near, far = WELL
    reach = np.interp(PAN, [ARCH[-2][1], ARCH[-3][1]], [ARCH[-2][0], ARCH[-3][0]])  # there the arch meets the floor
    for low, high in (((-ARCH_INNER[0], -AXLE_Z - reach), (ARCH_INNER[0], -AXLE_Z + reach)), ((-0.90, -AXLE_Z + reach), (0.90, near)),
                      ((-0.90, near), (x, far)), ((-0.90, far), (0.90, AXLE_Z - reach)), ((-ARCH_INNER[1], AXLE_Z - reach), (ARCH_INNER[1], AXLE_Z + reach))):
        dark.flat([[low[0], PAN, low[1]], [high[0], PAN, low[1]], [high[0], PAN, high[1]], [low[0], PAN, high[1]]], [0.0, -1.0, 0.0])
    box(dark, [x, 0.146, near], [0.90, PAN, far], "XY")
    # Before the front wheels and behind the rear ones it follows the lower edge of the shell.
    for edge, end in ((PAN_FRONT, -AXLE_Z - reach), (PAN_REAR, AXLE_Z + reach)):
        points = [[-a, b, c] for a, b, c in edge[::-1]] + [list(p) for p in edge]
        sheet(dark, [points, [[p[0], min(p[1], PAN), end] for p in points]], [0.0, -1.0, 0.0])
    for side in (-1.0, 1.0):
        box(dark, [min(side * 0.322, side * 0.412), 0.040, -1.975], [max(side * 0.322, side * 0.412), 0.204, 1.965], "Y")
        if side < 0.0:
            box(dark, [-0.862, 0.150, -0.70], [-0.80, PAN, 0.70], "Y")
    for z, wide, low, high in ((-1.92, 0.322, 0.11, 0.19), (-0.62, 0.322, 0.11, 0.19), (0.46, 0.322, 0.11, 0.19), (2.02, 0.42, 0.10, 0.27)):
        box(dark, [-wide, low, z - 0.03], [wide, high, z + 0.03], "xXY")
    put(dark, *take(former, [0.05, -0.09, -0.26], [0.29, 0.16, 0.16], 1))
    # The hitch of the game, in the gap of the bumper.
    for low, high in (([-0.104, 0.07, 2.108], [0.104, 0.186, 2.212]), ([-0.045, 0.057, 2.147], [0.045, 0.13, 2.269])):
        cushion(body["bumper"], *take(former, low, high, 1), 0.012)


# ---------------------------------------------------------------- the body: the cabin

def liner(dull, fine_roof, walls):
    """The ceiling: it hangs under the roof and comes down to the edge of the shell all round."""
    top, shell = Skin([fine_roof]), Skin(walls)
    columns = np.array([-0.785, -0.68, -0.40, 0.0, 0.40, 0.68, 0.785])
    ahead = np.array([shell.reach([x, 1.53, -1.0], [0.0, 0.0, -1.0])[2] + 0.004 for x in np.clip(columns, -0.77, 0.77)])
    behind = np.array([shell.reach([x, 1.53, 1.6], [0.0, 0.0, 1.0])[2] - 0.004 for x in np.clip(columns, -0.77, 0.77)])
    rows = []
    for t, over in ((0.0, False), (0.04, True), (0.25, True), (0.5, True), (0.75, True), (0.96, True), (1.0, False)):
        row = []
        for i, x in enumerate(columns):
            length = behind[i] - ahead[i]
            z = ahead[i] + length * t
            # Measured a little further out: the roof is hollow between there and its rim.
            outer = np.clip(x * 1.09, -0.80, 0.80), z + np.sign(t - 0.5) * (0.07 if abs(t - 0.5) > 0.3 else 0.0)
            inside = over and 0 < i < len(columns) - 1
            edge = 1.541 if 0 < i < len(columns) - 1 else 1.514  # on the sides down to the rubber of the windows
            row.append([x, top.above(*outer)[0][1] - 0.022 if inside else edge, z])
        rows.append(row)
    dull.tint = TINTS["liner"]
    sheet(dull, rows, [0.0, -1.0, 0.0])
    dull.tint = TINTS["ink"]
    box(dull, [-0.077, 1.618, -0.516], [0.077, 1.640, -0.424], "Y")


def floors(dull):
    """The floor of the game, cut to the new shell, with the step well of the side door."""
    x, near, far = WELL
    wide = 0.915
    dull.tint = TINTS["floor"]
    up = [0.0, 1.0, 0.0]
    for corners in ([(-0.80, -1.95), (0.80, -1.95), (0.90, -1.80), (0.90, -1.03), (-0.90, -1.03), (-0.90, -1.80)],):
        for i in range(1, len(corners) - 1):
            dull.face([[a, FRONT_FLOOR, b] for a, b in (corners[0], corners[i], corners[i + 1])], [up] * 3)
    for low, high in (((-wide, -1.03), (wide, near)), ((-wide, near), (x, far)), ((-wide, far), (wide, 1.90)), ((-0.86, 1.90), (0.86, 2.07))):
        dull.flat([[low[0], FLOOR, low[1]], [high[0], FLOOR, low[1]], [high[0], FLOOR, high[1]], [low[0], FLOOR, high[1]]], up)
    dull.flat([[-0.90, FLOOR, -1.03], [0.90, FLOOR, -1.03], [0.90, FRONT_FLOOR, -1.03], [-0.90, FRONT_FLOOR, -1.03]], [0.0, 0.0, 1.0])
    dull.flat([[x, STEP, near], [x, STEP, far], [x, FLOOR, far], [x, FLOOR, near]], [1.0, 0.0, 0.0])
    dull.flat([[x, STEP, near], [0.905, STEP, near], [0.905, STEP, far], [x, STEP, far]], up)
    for z, way in ((near, 1.0), (far, -1.0)):
        dull.flat([[x, STEP, z], [0.905, STEP, z], [wide, FLOOR, z], [x, FLOOR, z]], [0.0, 0.0, way])


def panel(dull, side, near, far):
    """A panel on a wall under the windows."""
    face, top = side * PANEL, PANEL_TOP
    dull.tint = TINTS["panel"]
    dull.flat([[face, FLOOR, near], [face, FLOOR, far], [face, top, far], [face, top, near]], [-side, 0.0, 0.0])
    dull.tint = TINTS["seal"]  # a dark edge: on a light one the sun through the window draws a bright jagged line
    dull.flat([[face, top, near], [face, top, far], [side * 0.916, top + 0.006, far], [side * 0.916, top + 0.006, near]], [0.0, 1.0, 0.0])
    dull.tint = TINTS["panel"]
    for z, way in ((near, -1.0), (far, 1.0)):
        dull.flat([[face, FLOOR, z], [side * 0.926, FLOOR, z], [side * 0.916, top + 0.006, z], [face, top, z]], [0.0, 0.0, way])


def dashboard(dull, walls):
    """The dashboard of the game drawn to the new windscreen, and what hangs on it."""
    shell = Skin(walls)
    columns = [-0.86, -0.72, -0.45, 0.0, 0.45, 0.72, 0.86]
    edge = [shell.reach([x, 0.99, -1.3], [0.0, 0.0, -1.0])[2] + 0.010 for x in columns]
    toe = [shell.reach([x, 0.60, -1.3], [0.0, 0.0, -1.0])[2] for x in (-0.45, 0.0, 0.45)]
    lip = [-1.655 if abs(x) > 0.8 else -1.640 for x in columns]
    high, low = DASH
    dull.tint = TINTS["dash"]
    sheet(dull, [[[x, 0.990, z] for x, z in zip(columns, edge)], [[x, 0.985, z] for x, z in zip(columns, lip)],
                 [[x, 0.970, z + 0.018] for x, z in zip(columns, lip)], [[x, high, z + 0.022] for x, z in zip(columns, lip)]], [0.0, 0.8, 0.6])
    sheet(dull, [[[x, high, z + 0.022] for x, z in zip(columns, lip)], [[x, low, z - 0.005] for x, z in zip(columns, lip)]], [0.0, 0.0, 1.0])
    dull.tint = TINTS["black"]
    sheet(dull, [[[x, low, z - 0.005] for x, z in zip(columns, lip)], [[x * 0.95, 0.575, max(toe) + 0.12] for x in columns]], [0.0, 0.0, 1.0])
    back, up = [0.0, 0.0, 1.0], [0.0, 1.0, 0.0]
    dull.tint = TINTS["hood"]
    stud(dull, [-0.48, 0.955, -1.70], back, up, (0.075, 0.185, 0.100), 0.010)
    for x, radius, ticks, hand in GAUGES:
        at = np.array([x, 0.958, -1.598])
        for tint, size, out in (("rim", radius, 0.0), ("black", radius * 0.90, 0.0015)):
            disc = Mesh(TINTS[tint])
            disc.disc(out, size, even(12), 1.0)
            dull.add(aimed(disc, back, up, at))
        marks = Mesh(TINTS["ink"])
        for k in range(ticks):
            angle = -125.0 + 250.0 * k / (ticks - 1)
            marks.face([spot(0.003, radius * r, angle + w) for r, w in ((0.66, -5.0), (0.66, 5.0), (0.86, 4.0), (0.86, -4.0))], [[1.0, 0.0, 0.0]] * 4)
        marks.tint = TINTS["amber"]
        marks.face([spot(0.004, radius * 0.12, hand - 90.0), spot(0.004, radius * 0.12, hand + 90.0), spot(0.004, radius * 0.80, hand)], [[1.0, 0.0, 0.0]] * 3)
        dull.add(aimed(marks, back, up, at))
    dull.tint = TINTS["black"]
    for x, wide in ((0.025, 0.070), (0.250, 0.069), (0.690, 0.069)):
        stud(dull, [x, 0.930, -1.622], back, up, (0.022, wide, 0.008), 0.002)
    dull.tint = TINTS["dash"]
    stud(dull, [0.470, 0.893, -1.638], back, up, (0.038, 0.185, 0.014), 0.004)


def seats(dull, former):
    """The bench and the two front seats of the former body on new legs."""
    dull.tint = TINTS["bench"]
    for low, high in BENCH:
        cushion(dull, *take(former, low, high, 1), 0.035)
    for x, drop in ((-0.48, SEAT_DROP), (0.48, 0.0)):
        dull.tint = TINTS["seat"]
        for low, high in SEAT:
            cushion(dull, *take(former, low, high, 1), 0.035, (x + 0.48, -drop, 0.0))
        dull.tint = TINTS["steel"]
        box(dull, [x - 0.17, FRONT_FLOOR, -1.41], [x + 0.17, 0.785 - drop, -1.10], "yY")
    # The bench: its seams, its legs and the box of the locker behind it.
    dull.tint = TINTS["piping"]
    for x in (-0.28, 0.0, 0.28):
        dull.flat([[x - 0.004, 0.881, 1.06], [x + 0.004, 0.881, 1.06], [x + 0.004, 0.881, 1.47], [x - 0.004, 0.881, 1.47]], [0.0, 1.0, 0.0])
        dull.flat([[x - 0.004, 0.900, 1.4425], [x + 0.004, 0.900, 1.4425], [x + 0.004, 1.225, 1.4875], [x - 0.004, 1.225, 1.4875]], [0.0, 0.0, -1.0])
    dull.tint = TINTS["steel"]
    for x in (-0.47, 0.47):
        box(dull, [x - 0.034, FLOOR, 1.02], [x + 0.034, 0.75, 1.44], "yY")


def controls(dull):
    """The levers, the pedals, the armrests on the front doors."""
    for foot, head, tint in (([0.060, 0.80, -1.030], [0.054, 1.000, -0.918], "hood"), ([0.170, 0.80, -0.960], [0.197, 0.905, -0.881], "hood")):
        dull.tint = TINTS["steel"]
        rod(dull, foot, head, 0.009)
        knob = Mesh(TINTS[tint])
        dome(knob, [(-0.024, 0.008), (-0.004, 0.025), (0.014, 0.018)], even(8))
        dull.add(aimed(knob, np.subtract(head, foot), [0.0, 0.31, 0.95], np.array(head)))
    dull.tint = TINTS["hood"]
    for x in (-0.670, -0.550, -0.430):
        stud(dull, [x, 0.680, -1.700], [0.0, 0.5, 0.866], [0.0, 0.866, -0.5], (0.036, 0.034, 0.020), 0.004)
    for side in (-1.0, 1.0):
        dull.tint = TINTS["dash"]
        box(dull, [min(side * 0.835, side * PANEL), 0.845, -1.33], [max(side * 0.835, side * PANEL), 0.900, -0.96], "X" if side > 0.0 else "x")


def steering(dull, coarse):
    """The steering wheel of the source, moved ahead of the seat of the game. Its rim is laid anew, and a smaller
    hub leaves the gauges in sight."""
    *_, column, rim = sorted((part for part in coarse if part.node == "Steering"), key=lambda part: len(part.points))
    put(dull, column, TINTS["steel"], WHEEL_SHIFT)
    ring = np.unique(np.round(rim.points.reshape(-1, 3), 5), axis=0)
    at = (ring.min(0) + ring.max(0)) / 2.0
    axle = np.linalg.svd(ring - at)[2][2]
    out = (ring - at).dot(axle)
    radii = np.linalg.norm(ring - at - out[:, None] * axle, axis=1)
    radius, thick = (radii.max() + radii.min()) / 2.0, (radii.max() - radii.min()) / 2.0
    turned = Mesh(TINTS["hood"])
    turned.lathe([(np.sin(a) * thick, radius - np.cos(a) * thick) for a in np.linspace(0.0, 2.0 * np.pi, 7)], [even(22)] * 7)
    dome(turned, [(-0.050, 0.040), (-0.012, 0.062), (-0.002, 0.056), (0.003, 0.034)], even(12))
    at, axle = at + WHEEL_SHIFT, axle * np.sign(axle[2])
    dull.add(aimed(turned, axle, [1.0, 0.0, 0.0], at))
    dull.tint = TINTS["hood"]
    for side in (-1.0, 1.0):
        stud(dull, at + [side * 0.125, 0.0, 0.0] - axle * 0.020, axle, np.cross(axle, [1.0, 0.0, 0.0]), (0.015, 0.083, 0.014), 0.004)


def cabin(body, door, former, coarse, walls, fine_roof):
    """Seats, bench and engine cover of the former body; floor, panels and dashboard to the new shell."""
    dull, paint = body["cabin"], body["olive"]
    liner(dull, fine_roof, walls)
    floors(dull)
    dashboard(dull, walls)
    for side, near, far in ((-1.0, -1.72, -0.835), (1.0, -1.72, -0.835), (-1.0, -0.80, -0.285), (1.0, -0.80, -0.285), (-1.0, -0.26, 0.655),
                            (-1.0, 0.68, 1.61), (1.0, 0.68, 1.61), (-1.0, 1.63, 1.92), (1.0, 1.63, 1.92)):
        panel(dull, side, near, far)
    panel(door["cabin"], 1.0, -0.245, 0.640)
    for side, near, far in ((-1.0, -0.075, 0.103), (1.0, -0.613, -0.435)):  # over the hollows of the fillers
        box(dull, [min(side * 0.830, side * PANEL), FLOOR, near], [max(side * 0.830, side * PANEL), 0.612, far], "yX" if side > 0.0 else "yx")
    for side in (-1.0, 1.0):  # on the rear doors
        dull.flat([[side * x, y, z] for x, y, z in ((0.03, FLOOR, 2.066), (0.69, FLOOR, 2.066), (0.69, 0.95, 2.056), (0.03, 0.95, 2.056))], [0.0, 0.0, -1.0])
    # The engine cover and the low wall behind the front seats are in the paint, as they were.
    for low, high in (([-0.23, 0.527, -1.685], [0.23, 0.853, -0.895]), ([-0.855, 0.544, -0.942], [0.855, 0.804, -0.899])):
        cushion(paint, *take(former, low, high, 1), 0.03)
    seats(dull, former)
    controls(dull)
    steering(dull, coarse)
    # The mirror of the source, its glass laid anew.
    for part in take(coarse, [-0.125, 1.36, -1.575], [0.125, 1.452, -1.488], 1):
        put(dull, part, TINTS["hood"], MIRROR_SHIFT)
    dull.tint = TINTS["glass"]
    box(dull, [-0.112, 1.375, -1.5335], [0.112, 1.440, -1.5325], "xXyYz")


# ---------------------------------------------------------------- the wipers

def wipers(coarse, glass):
    """The left wiper of the source and its mirror image, each round its pivot on the windscreen."""
    nodes = {}
    own = [part for part in coarse if part.node == "Wiper_L"]
    for side in (-1.0, 1.0):
        pivot = np.array(WIPER) * [side, 1.0, 1.0]
        mesh = Mesh()
        for part in own:
            put(mesh, part)
        if side > 0.0:
            mesh.points = [p * [-1.0, 1.0, 1.0] for p in mesh.points]
            mesh.normals = [n * [-1.0, 1.0, 1.0] for n in mesh.normals]
            mesh.index = [i for a, b, c in np.array(mesh.index).reshape(-1, 3) for i in (a, c, b)]
        # Z looks into the cabin across the glass, where the middle of the sweep is; X lies level on it.
        slope = (glass[0] * 2.0 * side * BLADE_X, glass[1])
        turn = np.array([-slope[0], -slope[1], 1.0])
        turn /= np.linalg.norm(turn)
        level = np.cross([0.0, 1.0, 0.0], turn)
        level /= np.linalg.norm(level)
        turn = np.stack([level, np.cross(turn, level), turn])
        mesh.points = [turn.dot(p - pivot) for p in mesh.points]
        mesh.normals = [turn.dot(n) for n in mesh.normals]
        name = "StockWiper" + ("Left" if side < 0.0 else "Right")
        nodes[name + "Geometry"] = ({"rubber": mesh}, name, pivot, quaternion(turn.T))
    return nodes


def quaternion(m):
    """x, y, z, w of a rotation by less than half a turn."""
    w = np.sqrt(1.0 + m[0][0] + m[1][1] + m[2][2]) / 2.0
    return [float(v) for v in ((m[2][1] - m[1][2]) / (4 * w), (m[0][2] - m[2][0]) / (4 * w), (m[1][0] - m[0][1]) / (4 * w), w)]


def windscreen(parts):
    """The glass as z = a x² + b y + c."""
    points = max((part for part in parts if part.glass and part.high[2] < -1.5), key=lambda part: part.high[0] - part.low[0]).points.reshape(-1, 3)
    terms = np.stack([points[:, 0] ** 2, points[:, 1], np.ones(len(points))], 1)
    return np.linalg.lstsq(terms, points[:, 2], rcond=None)[0]


def van(args):
    if args.part == "parked":
        FEWER.update({24: 14, 16: 12, 12: 8})
        TALL[:] = [-1.0, 0.0, 1.0]
    paint = picture(args.paint)
    fine, coarse = parts_of(Source(args.lod1), paint=paint), parts_of(Source(args.lod2))
    former = parts_of(Source(args.former), moved=False)
    body = {name: Mesh([0.0, 0.0, 0.0] if name in ONE_SIDED else None) for name in BODY}
    door = {name: Mesh([0.0, 0.0, 0.0] if name in ONE_SIDED else None) for name in DOOR}
    walls, fine_roof = outside(body, door, fine, coarse)
    roof(body["olive"], fine_roof, walls)
    welds = Mesh() if args.part == "parked" else body["olive"]
    seams(welds, body["cabin"], walls, WELD if args.part == "parked" else 0.006)
    frames(body, door, walls)
    lamps(body)
    plates(body["cabin"])
    grille(body["cabin"], coarse)
    louvres(body["cabin"], walls)
    for part in take(former, [-0.089, 0.816, -2.045], [0.089, 0.867, -2.016], 1):
        put(body["steel"], part, shift=EMBLEM_SHIFT)
    underside(body, former)
    cabin(body, door, former, coarse, walls, fine_roof)
    glass = windscreen(coarse)
    if args.part == "parked":
        return parked(args, {**body, "weld": welds}, door, wipers(coarse, glass), wheel(Source(args.lod1), 10))
    glb(args.out, {"VanBody": body})
    glb(args.door, {"VanDoor": door})
    glb(args.wipers, wipers(coarse, glass))
    for text, model, name, low, high in POINTS:
        held = np.array((door if model == "door" else body)[name].points)
        held = held[((held >= low) & (held <= high)).all(1)]
        print("point: %-29s x %6.3f .. %6.3f, y %6.3f .. %6.3f, z %6.3f .. %6.3f" % (text, *np.stack([held.min(0), held.max(0)], 1).ravel()))
    print("point: glass of the windscreen       z = %.4f x2 + %.4f y %+.4f" % tuple(glass))
    print("point: pivots of the wipers          x -+%.3f, y %.3f, z %.3f" % WIPER)


# ---------------------------------------------------------------- the parked van

# What the vertices of `cabin` say for a part that has a material of its own on the driven van: linear, as bright as it looks there.
TONES = {"bumper": [0.066, 0.068, 0.064], "underside": [0.033, 0.036, 0.031], "steel": [0.20, 0.23, 0.25], "rubber": [0.016, 0.017, 0.016],
         "lug": [0.016, 0.017, 0.016], "inner": [0.100, 0.110, 0.115], "axle": [0.023, 0.027, 0.025], "head": [0.50, 0.52, 0.48],
         "reverse": [0.50, 0.52, 0.48], "tail": [0.47, 0.030, 0.017], "stop": [0.47, 0.030, 0.017], "corner": [0.88, 0.305, 0.034],
         "blinker": [0.88, 0.305, 0.034], "black": [0.010, 0.012, 0.013], "bright": [0.50, 0.53, 0.54], "yellow": [0.262, 0.189, 0.043],
         "red": [0.262, 0.002, 0.001]}
# How near the lighter surface stays to the driven one: places, open edges (metres) and normals (radians), see thinned().
# What is not here stays as it is; for the colours of `cabin` without limits of their own (seats, dashboard) there is "cabin".
LIMITS = {"olive": (0.005, 0.0012, 0.25), "roof": (0.005, 0.005, 0.5), "weld": (0.002, 0.002, 0.40), "Clear glazing": (0.004, 0.003, 0.20),
          "bumper": (0.012, 0.012, 1.3), "steel": (0.004, 0.004, 1.2), "corner": (0.003, 0.003, 0.6), "blinker": (0.003, 0.003, 0.6),
          "rim": (0.012, 0.012, 1.5), "rubber": (0.008, 0.008, 1.3), "underside": (0.012, 0.003, 1.3), "axle": (0.012, 0.012, 1.3),
          "cabin": (0.014, 0.012, 1.4), "cabin seal": (0.010, 0.004, 1.6), "cabin seam": (0.0015, 0.002, 1.0),
          "cabin handle": (0.008, 0.004, 1.3), "cabin backs": (0.003, 0.003, 1.3), "cabin case": (0.004, 0.004, 1.2),
          "cabin grille": (0.006, 0.002, 1.2), "cabin exhaust": (0.020, 0.020, 1.5), "cabin plate": None, "cabin reflector": None}
# With fewer triangles the paint is no longer exactly where the strips behind its seams and over its welds count on it: up to 3 mm
# further in. So these go out of their wall by so much, and the bands over the welds are wider, or one looks under them aslant.
MOVED = {"cabin seam": -0.003}
WELD = 0.018
SHEETS = ("bumper", "underside")  # have parts that one sees from both sides: each side is a surface of its own in `cabin`
THROUGH_GLASS = 0.5  # the weight of what one sees only through the windows: its limits are twice as wide
HIDDEN, LEAST = 4.0, 30.0  # pixels that the nearest eye must see of a triangle, before the rest gets fewer triangles and after,
SHARE = 0.3  # or this part of it, as if it were flat to the eye at 2 m
WHOLE = {"lug": 0.0, "rubber": 1.0, "lamp": 1.0, "cabin backs": 1.0}  # or these: the tyres down to where they touch the floor, the rings that
# hold the glass of the lamps, the mirrors before the sky
STANCE = -0.125  # the height of the wheel centres when the van stands still; the floor is RADIUS below them
TRACK = 0.74


def axles():
    """The dark of the two axles behind the wheels: the beam, the housing, the drums and the shaft to the transfer case, see axle_art.gd."""
    mesh = Mesh()
    for end, case in ((-AXLE_Z, -0.22), (AXLE_Z, 0.12)):
        one = Mesh()
        one.lathe([(-0.60, 0.048), (0.60, 0.048)], [even(6)] * 2)
        one.lathe([(0.07, 0.048), (0.135, 0.148), (0.245, 0.148), (0.31, 0.048)], [even(8)] * 4)
        one.lathe([(-0.600, 0.088), (-0.575, 0.154), (-0.545, 0.154)], [even(8)] * 3)
        one.lathe([(0.545, 0.154), (0.575, 0.154), (0.600, 0.088)], [even(8)] * 3)
        one.points = [p + [0.0, STANCE, end] for p in one.points]
        rod(one, [0.19, STANCE, end], [0.19, 0.02, case], 0.035)
        mesh.add(one)
    return mesh


def coded():
    """What the code of the game hangs on the driven van: the fog lamps (fog_front_case(), fog_rear_case() and lamp_mounts() of
    eight_by_eight_art.gd) and the ball for the trailers (trailer_rig.gd)."""
    found = {name: Mesh() for name in ("black", "bright", "yellow", "red")}
    for side in (-1.0, 1.0):
        at = np.array([side * 0.505, 0.425, -2.17])
        pot, ring, glass = Mesh(), Mesh(), Mesh()
        pot.lathe([(-0.072, 0.052), (-0.002, 0.078)], [even(8)] * 2)
        ring.lathe([(-0.006, 0.082), (0.006, 0.076), (-0.001, 0.066)], [even(11)] * 3)
        glass.disc(0.0, 0.068, even(11), 1.0)
        for name, mesh in (("black", pot), ("bright", ring), ("yellow", glass)):
            found[name].add(aimed(mesh, [0.0, 0.0, -1.0], [0.0, 1.0, 0.0], at))
        box(found["black"], at + [-0.0175, -0.140, 0.035], at + [0.0175, -0.050, 0.055], "yY")
    at = np.array([-0.826, 0.150, 2.16])
    box(found["black"], at + [-0.0825, -0.0425, -0.053], at + [0.0825, 0.0425, -0.003])
    box(found["black"], at + [-0.025, 0.035, -0.040], at + [0.025, 0.105, -0.020], "yY")
    box(found["red"], at + [-0.0725, -0.0325, -0.010], at + [0.0725, 0.0325, 0.010], "z")
    at = np.array([0.0, -0.015, 2.37])
    box(found["black"], at + [-0.10, -0.11, -0.32], at + [0.10, 0.01, 0.04], "z")
    ball = Mesh()
    ball.lathe([(0.047 * np.sin(a), 0.047 * np.cos(a)) for a in np.radians([-20.0, 25.0, 65.0, 90.0])], [even(7)] * 4)
    found["bright"].add(aimed(ball, [0.0, 1.0, 0.0], [0.0, 0.0, 1.0], at))
    return found


def outer_half(wheel, side):
    """Of a wheel what one sees from outside: no rim on the inner side but a plate, of nuts and outer lugs only the tops.
    The tread is as high as the inner lugs, which are not there, and between the outer ones, without their flanks, not as deep."""
    rim, rubber = wheel["rim"], wheel["rubber"]

    def some(mesh, points, kept):
        """Triangles of a mesh: `kept` gets their middles, normals and numbers."""
        index = np.array(mesh.index).reshape(-1, 3)
        part = Mesh()
        part.points, part.normals, part.tints = list(points), list(mesh.normals), list(mesh.tints)
        part.index = index[kept(points[index].mean(1), np.array(mesh.normals)[index].mean(1), np.arange(len(index)))].ravel().tolist()
        return part

    def faces(middle, way, number):
        out = np.hypot(middle[:, 1], middle[:, 2])
        nut = (np.abs(out - NUT_CIRCLE) < NUT_RADIUS) & (middle[:, 0] * side > NUT_FROM) & (np.abs(way[:, 0]) < 0.1)
        return (middle[:, 0] * side > 0.0) & ~nut

    # tyre() lays the carcass first and then ten triangles for each lug: two on top, two on the shoulder, the flanks.
    first, last = 10 * SIDES, 10 * SIDES + 20 * LUGS
    points = np.array(rubber.points)
    carcass = np.unique(np.array(rubber.index)[:3 * first])
    out, far = points[carcass, 0] * side, np.hypot(points[carcass, 1], points[carcass, 2])
    tread = np.abs(far - RADIUS + GROOVE) < 0.001
    grown = points.copy()
    grown[carcass[tread], 1:] *= np.where(out[tread] < 0.0, RADIUS - 0.002, RADIUS - GROOVE + 0.005)[:, None] / (RADIUS - GROOVE)
    dark = some(rubber, grown, lambda middle, way, number: (number < first) | (number >= last) & (middle[:, 0] * side > 0.1))
    dark.disc(0.0, PLATE, even(16), side)
    inner = Mesh()
    bead = np.argmin(np.where(out < 0.0, far, 1.0))
    inner.disc(out[bead] * side, far[bead], even(16), -side)
    return {"rim": some(rim, np.array(rim.points), faces), "rubber": dark, "inner": inner,
            "lug": some(rubber, points, lambda middle, way, number: (number >= first) & (number < last) & (number % 10 < 4) & (middle[:, 0] * side > 0.0))}


def turned(mesh, pivot, rotation):
    """A wiper at rest, in the frame of the body."""
    x, y, z, w = rotation
    turn = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    mesh.points = [turn.dot(p) + pivot for p in mesh.points]
    mesh.normals = [turn.dot(n) for n in mesh.normals]
    return mesh


def fluted(points):
    """The colour of the lens of a headlamp where the driven van has the picture of fluting() in eight_by_eight_art.gd."""
    found = np.tile(np.array(TONES["head"]), (*points.shape[:2], 1))
    for middle, radius in ((HEAD, 0.095), (CORNER, 0.110)):
        place = np.stack([np.abs(points[..., 0]) - middle[0], points[..., 1] - middle[1]], 2) / radius
        away = np.linalg.norm(place, axis=2)
        t = np.clip((away - 0.10) / 0.85, 0.0, 1.0)
        shine = (0.13 + 0.87 * (1.0 - t * t * (3.0 - 2.0 * t))) * (0.72 + 0.28 * np.cos(place[..., 0] * np.pi * 7.0))
        found = np.where((away < 1.0)[..., None], shine[..., None] ** 2.2 * [0.584, 0.631, 0.644], found)
    return found


def round_lamps(names, points):
    """The front lamps have fewer sides than on the driven van: so far out that they still close their holes in the front.
    Their cases and rings must stay as they are, or the parts of a lamp no longer fit together."""
    for (x, y), reach, sides in ((HEAD, 0.110, FEWER[24]), (CORNER, 0.068, FEWER[16])):
        middle = points.mean(1)
        own = np.isin(names, ("steel", "cabin case", "head", "corner")) & (np.hypot(np.abs(middle[:, 0]) - x, middle[:, 1] - y) < reach) & (middle[:, 2] < -1.98)
        centre = np.stack([np.where(middle[own, 0] > 0.0, x, -x), np.full(own.sum(), y)], 1)[:, None]
        points[own, :, :2] = centre + (points[own, :, :2] - centre) / np.cos(np.pi / sides)
        names[own & np.isin(names, ("steel", "cabin case"))] = "lamp"


def parked(args, body, door, blades, wheels):
    """The van as it stands in a garage, out of the pieces of the driven one: without what one does not see from outside
    at 2 m, with fewer triangles, all in one mesh: the paint, the glass, the rims, and the rest in the colours of `cabin`."""
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from lighter_mesh import PIXEL, around, thinned as lighter, watched

    def shows(names, points, seen, least):
        """Which triangles are worth their place: of which one sees enough, or what there is of a small one."""
        least = np.array([WHOLE.get(name, least) for name in names])
        size = np.linalg.norm(np.cross(points[:, 1] - points[:, 0], points[:, 2] - points[:, 0]), axis=1) / 2.0
        return (seen >= least) | (seen > SHARE * size / (2.0 * PIXEL) ** 2)

    here = [0.0, 0.0, 0.0]
    pieces = [(name, mesh, here) for model in (body, door) for name, mesh in model.items()]
    pieces += [("rubber", turned(held["rubber"], at, turn), here) for held, _, at, turn in blades.values()]
    pieces += [(name, mesh, [side * TRACK, STANCE, end]) for side in (-1.0, 1.0) for end in (-AXLE_Z, AXLE_Z) for name, mesh in outer_half(wheels, side).items()]
    pieces += [("axle", axles(), here)] + [(name, mesh, here) for name, mesh in coded().items()]
    words = {tuple(tint): word for word, tint in reversed(TINTS.items())}
    rows = []
    for name, mesh, at in pieces:
        name = name.split("_")[1] if name.startswith("vanlamp_") else name
        index = np.array(mesh.index).reshape(-1, 3)
        points = np.array(mesh.points)[index] + at
        own = [mesh.tints[i] for i in index[:, 0]] if name == "cabin" else [TONES.get(name, here)] * len(index)
        tints = fluted(points) if name == "head" else np.repeat(np.array(own, float)[:, None], 3, 1)
        names = ["cabin " + words[tuple(tint)] for tint in own] if name == "cabin" else [name] * len(index)
        rows.append((np.array(names, "U16"), np.full(len(index), name in ("olive", "weld", "Clear glazing", "rim")), points, np.array(mesh.normals)[index], tints))
    names, twofold, points, normals, tints = (np.concatenate(part) for part in zip(*rows))
    for name, out in MOVED.items():
        own = names == name
        way = np.abs(normals[own].sum(1))
        points[own] += out * np.where(way == way.max(1, keepdims=True), np.sign(points[own].mean(1)), 0.0)[:, None]
    round_lamps(names, points)
    eyes = around(points[names == "olive"].min((0, 1)), points[names == "olive"].max((0, 1)), STANCE - RADIUS, 2.0)
    seen, indoors = watched(points, names == "Clear glazing", ~twofold & ~np.isin(names, SHEETS), eyes)
    weight = np.where(indoors, THROUGH_GLASS, 1.0)
    rows = []
    for name in dict.fromkeys(names):
        mine = names == name
        over = mine & (name == "olive") & (points[..., 1].min(1) > 1.53)
        for some, limits in ((mine & ~over, LIMITS.get(name, LIMITS.get(name.split()[0]))), (over, LIMITS["roof"])):
            for side in (0, 1) if name in SHEETS else (0,):
                own = some & shows(names, points, seen.sum(1) if twofold[mine][0] else seen[:, side], HIDDEN)
                if not own.any():
                    continue
                flip = -1 if side else 1
                a, b, tint = points[:, ::flip], normals[:, ::flip] * flip, tints[own]
                if limits:
                    a, b = lighter(a[some], b[some], own[some], weight[some], *limits)
                    tint = np.repeat(tint[:1], len(a), 0)
                else:
                    a, b = a[own], b[own]
                rows.append((np.full(len(a), name), np.full(len(a), "cabin" if not twofold[mine][0] else "olive" if name == "weld" else name), a, b, tint, np.full(len(a), not limits)))
    was = {name: (names == name).sum() for name in names}
    names, surface, points, normals, tints, whole = (np.concatenate(part) for part in zip(*rows))
    seen, indoors = watched(points, surface == "Clear glazing", surface == "cabin", eyes)
    stays = whole | shows(names, points, seen.sum(1) * np.where(indoors, THROUGH_GLASS, 1.0), LEAST)
    for name, count in was.items():
        print("parked: %-16s %5d triangles of the driven van, %5d here" % (name, count, (stays & (names == name)).sum()))
    van = {name: Mesh([0.0, 0.0, 0.0] if name in ONE_SIDED else None) for name in ("olive", "Clear glazing", "cabin", "rim")}
    van["olive"].by_height = True
    for name, mesh in van.items():
        own = stays & (surface == name)
        mesh.points, mesh.normals, mesh.tints = (list(part[own].reshape(-1, 3)) for part in (points, normals, tints))
        mesh.index = list(range(len(mesh.points)))
    glb(args.out, {"VanParked": van})


# ---------------------------------------------------------------- writing

def glb(path, nodes, looks=MATERIALS):
    """A binary glTF of {node: {material: Mesh}} with nothing in it that changes from run to run.
    A node may stand elsewhere, {node: ({material: Mesh}, place)}, or hang on a pivot:
    {node: ({material: Mesh}, pivot, place, rotation)}."""
    blob = bytearray()
    views, accessors, shapes, used = [], [], [], []

    def accessor(data, component, kind, target, bounds=False):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": target})
        entry = {"bufferView": len(views) - 1, "componentType": component, "count": len(data), "type": kind}
        if bounds:
            entry["min"], entry["max"] = data.min(0).tolist(), data.max(0).tolist()
        blob.extend(data.tobytes())
        accessors.append(entry)
        return len(accessors) - 1

    places = {name: held[1] for name, held in nodes.items() if isinstance(held, tuple) and len(held) == 2}
    pivots = {name: held[1:] for name, held in nodes.items() if isinstance(held, tuple) and len(held) == 4}
    for name, surfaces in nodes.items():
        surfaces = surfaces[0] if isinstance(surfaces, tuple) else surfaces
        primitives, total = [], 0
        for material, mesh in surfaces.items():
            rows, index = mesh.welded()
            assert len(rows) <= 65535, "%s: %d vertices, the indices are 16 bit" % (material, len(rows))
            tints = rows[:, 8:].astype("u1")
            rows = rows[:, :8].astype("<f4")
            if material not in used:
                used.append(material)
            primitives.append({"attributes": {
                "POSITION": accessor(rows[:, 0:3], 5126, "VEC3", 34962, bounds=True),
                "NORMAL": accessor(rows[:, 3:6], 5126, "VEC3", 34962),
                "TEXCOORD_0": accessor(rows[:, 6:8], 5126, "VEC2", 34962)},
                "indices": accessor(index.astype("<u2"), 5123, "SCALAR", 34963), "material": used.index(material)})
            if mesh.tint is not None:
                tints = np.concatenate([tints, np.full((len(tints), 1), 255, "u1")], 1)
                primitives[-1]["attributes"]["COLOR_0"] = accessor(tints, 5121, "VEC4", 34962)
                accessors[-1]["normalized"] = True
            total += len(index) // 3
            print("%s, %s: %d triangles, %d vertices, %s .. %s" % (name, material, len(index) // 3, len(rows), rows[:, :3].min(0).round(4), rows[:, :3].max(0).round(4)))
        print("%s: %d triangles" % (name, total))
        shapes.append({"name": name, "primitives": primitives})
    while len(blob) % 4:
        blob.append(0)
    materials = [{"name": name, "doubleSided": name not in ONE_SIDED, "pbrMetallicRoughness": {
        "baseColorFactor": looks[name][0], "metallicFactor": looks[name][1], "roughnessFactor": looks[name][2]}} for name in used]
    head = {"asset": {"version": "2.0", "generator": "build_van.py"}}
    for material in materials:
        if material["pbrMetallicRoughness"]["baseColorFactor"][3] < 1.0:
            material["alphaMode"] = "BLEND"
            material["extensions"] = {"KHR_materials_specular": {"specularFactor": GLASS_SPECULAR}}
            head["extensionsUsed"] = ["KHR_materials_specular"]
    placed = [{"name": name, "mesh": i} for i, name in enumerate(nodes)]
    for node in placed:
        if node["name"] in places:
            node["translation"] = [float(v) for v in places[node["name"]]]
    placed += [{"name": pivot, "children": [list(nodes).index(name)], "translation": [float(v) for v in at], "rotation": turn}
               for name, (pivot, at, turn) in pivots.items()]
    head.update({"scene": 0, "scenes": [{"nodes": [i for i, node in enumerate(placed) if node["name"] not in pivots]}],
                 "nodes": placed, "meshes": shapes, "materials": materials,
                 "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]})
    text = json.dumps(head, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    Path(path).write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text
                           + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))
    print("wrote", Path(path).name, Path(path).stat().st_size, "bytes")


def main():
    parser = argparse.ArgumentParser(prog="build_van.py")
    parts = parser.add_subparsers(dest="part", required=True)
    one = parts.add_parser("wheel", help="the wheel of the van and its spare")
    one.add_argument("--lod1", required=True, help="the source with the detailed wheel")
    one.add_argument("--out", required=True)
    one = parts.add_parser("body", help="the body with the cabin, the side door and the wipers")
    one.add_argument("--lod1", required=True, help="the finer source")
    one.add_argument("--lod2", required=True, help="the coarser source")
    one.add_argument("--paint", required=True, help="the picture that marks the coachwork of the finer source")
    one.add_argument("--former", required=True, help="the former body of the game")
    for name in ("--out", "--door", "--wipers"):
        one.add_argument(name, required=True)
    two = parts.add_parser("parked", help="the standing van as one light mesh")
    for name in ("--lod1", "--lod2", "--paint", "--former", "--out"):
        two.add_argument(name, required=True, help="as for the body")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
    if args.part == "wheel":
        glb(args.out, {"VanWheel": wheel(Source(args.lod1))})
    else:
        van(args)


if __name__ == "__main__":
    main()
