"""Two tools for build_van.py that make a light model out of a detailed one: what of it is seen from outside, and the
same surface with fewer triangles. Needs the Python of Blender (numpy, mathutils)."""
import heapq

import numpy as np

PIXEL = 1.0 / 900.0  # radians: a picture of 720 lines at the field of view of the chase camera
SPACING = 0.07  # metres between the points of a triangle that are looked at
LIFT = 0.0003  # how far before a surface the looks start, and go on behind what does not count


def around(low, high, floor, away):
    """Eyes at `away` metres round a box that stands on the floor, from a child's height to high over the roof."""
    foot = [(x, z, 0.0, way) for x in np.linspace(low[0], high[0], 3) for z, way in ((low[2], -1.0), (high[2], 1.0))]
    foot += [(x, z, way, 0.0) for z in np.linspace(low[2], high[2], 5) for x, way in ((low[0], -1.0), (high[0], 1.0))]
    for x, z, start in ((high[0], high[2], 0.0), (low[0], high[2], 90.0), (low[0], low[2], 180.0), (high[0], low[2], 270.0)):
        foot += [(x, z, np.cos(np.radians(start + turn)), np.sin(np.radians(start + turn))) for turn in (30.0, 60.0)]
    eyes = [(x + a * away, floor + up, z + b * away) for x, z, a, b in foot for up in (0.3, 0.6, 1.0, 1.5, 2.1)]
    for up in np.radians((35.0, 65.0)):
        eyes += [(x + a * away * np.cos(up), high[1] - 0.4 + away * np.sin(up), z + b * away * np.cos(up)) for x, z, a, b in foot]
    return np.array(eyes)


def watched(points, clear, one_sided, eyes):
    """How many pixels of the front and of the back of every triangle one sees, from the eye that sees most of it, and
    whether all looks at it go through `clear` triangles. They also go from behind through `one_sided` ones, which are
    not drawn from there."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    across = np.cross(points[:, 1] - points[:, 0], points[:, 2] - points[:, 0])
    size = np.linalg.norm(across, axis=1)
    ways = across / np.maximum(size, 1e-12)[:, None]
    solid = np.nonzero(~clear & (size > 1e-12))[0]
    tree, panes = (BVHTree.FromPolygons([tuple(p) for p in points[some].reshape(-1, 3)],
                                        [(3 * i, 3 * i + 1, 3 * i + 2) for i in range(len(some))], all_triangles=True)
                   for some in (solid, np.nonzero(clear)[0]))

    def free(start, way, far):
        """Whether nothing stands between a point and an eye."""
        start = start + way * LIFT
        while far > 0.0:
            at, _, hit, gone = tree.ray_cast(start, way, far)
            if at is None:
                return True
            if not one_sided[solid[hit]] or ways[solid[hit]].dot(way) > 0.0:
                return False
            start, far = at + way * LIFT, far - gone - LIFT
        return True

    most, behind = np.zeros((len(points), 2)), np.ones(len(points), bool)
    for k in np.nonzero(size > 1e-12)[0]:
        a, b, c = points[k]
        steps = int(np.clip(np.ceil(max(np.linalg.norm(b - a), np.linalg.norm(c - b), np.linalg.norm(a - c)) / SPACING), 2, 8))
        i, j = (grid.ravel() for grid in np.meshgrid(np.arange(steps), np.arange(steps)))
        first, second = i + j < steps, i + j < steps - 1
        u = np.concatenate([i[first] + 1 / 3, i[second] + 2 / 3])[:, None] / steps
        v = np.concatenate([j[first] + 1 / 3, j[second] + 2 / 3])[:, None] / steps
        spots = a + u * (b - a) + v * (c - a)
        looks = eyes[None] - spots[:, None]
        far = np.linalg.norm(looks, axis=2)
        looks /= far[..., None]
        slant = looks.dot(ways[k])
        share = size[k] / 2.0 / len(spots) * np.abs(slant) / far ** 2 / PIXEL ** 2 * (np.abs(slant) > 0.03)
        for side in (0,) if one_sided[k] else (0, 1):
            could = np.where((slant < 0.0) == bool(side), share, 0.0)
            whole = could.sum(0)
            # The eyes that could see most come first: the others need no look once one has seen more than they could.
            for e in np.argsort(-whole, kind="stable"):
                if whole[e] <= most[k, side] and not behind[k] or whole[e] == 0.0:
                    break
                seen = 0.0
                for s in np.nonzero(could[:, e])[0]:
                    if free(Vector(spots[s]), Vector(looks[s, e]), far[s, e]):
                        seen += could[s, e]
                        if behind[k] and panes.ray_cast(Vector(spots[s]), Vector(looks[s, e]), far[s, e])[0] is None:
                            behind[k] = False
                most[k, side] = max(most[k, side], seen)
    return most, behind


def nearest(points, faces):
    """How far points (s, 3) are from triangles (k, 3, 3), and the shares of the corners at the nearest place."""
    a, one, two = faces[:, 0], faces[:, 1] - faces[:, 0], faces[:, 2] - faces[:, 0]
    aa, ab, bb = (one * one).sum(1), (one * two).sum(1), (two * two).sum(1)
    size = np.maximum(aa * bb - ab * ab, 1e-18)
    to = points[:, None] - a
    on_one, on_two = (to * one).sum(2), (to * two).sum(2)
    v, w = (bb * on_one - ab * on_two) / size, (aa * on_two - ab * on_one) / size
    shares = np.stack([1.0 - v - w, v, w], 2)
    far = np.where(shares.min(2) >= 0.0, np.linalg.norm(to - v[..., None] * one - w[..., None] * two, axis=2), np.inf)
    for i, k in ((0, 1), (1, 2), (2, 0)):
        side = faces[:, k] - faces[:, i]
        t = np.clip(((points[:, None] - faces[:, i]) * side).sum(2) / np.maximum((side * side).sum(1), 1e-18), 0.0, 1.0)
        away = np.linalg.norm(points[:, None] - faces[:, i] - t[..., None] * side, axis=2)
        closer = away < far
        far = np.where(closer, away, far)
        on_side = np.zeros_like(shares)
        on_side[..., i], on_side[..., k] = 1.0 - t, t
        shares = np.where(closer[..., None], on_side, shares)
    return far, shares


def beside(points, a, b):
    """How far points are from the line between a and b."""
    t = np.clip((points - a).dot(b - a) / max((b - a).dot(b - a), 1e-18), 0.0, 1.0)
    return np.linalg.norm(points - a - t[:, None] * (b - a), axis=1)


def thinned(points, normals, kept, weight, flat, edge, lean):
    """Those triangles of a surface (n, 3, 3) that are `kept`, as fewer ones. One point after the other goes into a
    neighbour, the one that changes least first. What was there stays within limits: every former point and middle of
    a side within `flat` metres of the new surface, which is shaded there as before up to `lean` (radians), and open
    edges within `edge`. An edge that is open only because what follows is not kept is nobody's outline and may move.
    Where the `weight` of a triangle is under 1.0, its limits are wider."""
    spots, face = np.unique(np.round(points.reshape(-1, 3), 5) + 0.0, axis=0, return_inverse=True)
    face = face.reshape(-1, 3)
    full = (face != np.roll(face, 1, 1)).all(1)
    sides = np.sort(np.stack([face[full], np.roll(face[full], -1, 1)], 2).reshape(-1, 2), 1)
    sides, often = np.unique(sides, axis=0, return_counts=True)
    shared = set(map(tuple, sides[often > 1].tolist()))
    full &= kept
    face, normals = face[full].tolist(), normals[full] / np.linalg.norm(normals[full], axis=2, keepdims=True)
    at = [set() for _ in spots]  # the triangles round every point
    former = []  # what each triangle stands for: places, normals, whether on an open edge, weights
    weight = weight[full]
    for i, corners in enumerate(face):
        for p in corners:
            at[p].add(i)
        between = normals[i] + np.roll(normals[i], -1, 0)
        former.append((((spots[corners] + spots[np.roll(corners, -1)]) / 2.0),
                       between / np.maximum(np.linalg.norm(between, axis=1, keepdims=True), 1e-9), np.zeros(3, bool), np.full(3, weight[i])))

    def ring(u):
        """The neighbours of a point and how many triangles they share with it."""
        count = {}
        for i in at[u]:
            for p in face[i]:
                if p != u:
                    count[p] = count.get(p, 0) + 1
        return count

    def trial(u, v, count):
        """What it costs to put u into v, 1.0 is the limit, and what there is then. None if it cannot be."""
        ends = [p for p, n in count.items() if n == 1]
        if len(ends) == 2 and all((min(u, p), max(u, p)) in shared for p in ends):
            ends = []
        if max(count.values()) > 2 or len(ends) not in (0, 2) or (ends and v not in ends):
            return None
        own = sorted(at[u])
        moved = [i for i in own if v not in face[i]]
        tips = {p for i in own if v in face[i] for p in face[i]} - {u, v}
        if not moved or set(count) & set(ring(v)) != tips:
            return None
        before = spots[[face[i] for i in moved]]
        after = np.where((np.array([face[i] for i in moved]) == u)[..., None], spots[v], before)
        was, now = (np.cross(f[:, 1] - f[:, 0], f[:, 2] - f[:, 0]) for f in (before, after))
        size = np.linalg.norm(now, axis=1)
        longest = ((after - np.roll(after, 1, 1)) ** 2).sum(2).max(1)
        if (size < np.maximum(1e-9, 0.02 * longest)).any() or ((now * was).sum(1) <= 0.0).any():
            return None
        # A corner takes the normal that is there already and fits best.
        there = np.array([normals[i][face[i].index(v)] for i in sorted(at[v])])
        ways = normals[moved].copy()
        for k, i in enumerate(moved):
            corner = face[i].index(u)
            ways[k][corner] = there[int(np.argmax(there.dot(normals[i][corner])))]
        if ((ways.sum(1) * now).sum(1) < 0.3 * np.linalg.norm(ways.sum(1), axis=1) * size).any():
            return None  # it would be lit from a side that it does not look to
        places = np.concatenate([former[i][0] for i in own] + [np.repeat(spots[u][None], len(own), 0)])
        shading = np.concatenate([former[i][1] for i in own] + [[normals[i][face[i].index(u)] for i in own]])
        rim = np.concatenate([former[i][2] for i in own] + [np.full(len(own), bool(ends))])
        heavy = np.concatenate([former[i][3] for i in own] + [weight[own]])
        far, shares = nearest(places, after)
        new = (shares[..., None] * ways[None]).sum(2)
        new /= np.maximum(np.linalg.norm(new, axis=2, keepdims=True), 1e-9)
        cost = np.maximum(far / flat, np.linalg.norm(new - shading[:, None], axis=2) / lean) * heavy[:, None]
        worst = cost.min(1).max()
        if ends:
            worst = max(worst, (beside(places[rim], spots[v], spots[sum(ends) - v]) * heavy[rim]).max() / edge)
        return worst, moved, ways, places, shading, rim, heavy, cost.argmin(1)

    queue, age = [], [0] * len(spots)

    def enter(u):
        """Puts a point into the queue with its best neighbour."""
        age[u] += 1
        count = ring(u)
        ways = [(got[0], v) for v, got in ((v, trial(u, v, count)) for v in count) if got]
        if ways and min(ways)[0] <= 1.0:
            heapq.heappush(queue, (min(ways)[0], u, age[u], min(ways)[1]))

    for u in range(len(spots)):
        if at[u]:
            enter(u)
    while queue:
        _, u, known, v = heapq.heappop(queue)
        if known != age[u]:
            continue
        _, moved, ways, places, shading, rim, heavy, home = trial(u, v, ring(u))
        touched = set(ring(u)) | set(ring(v))
        for i in at[u] - set(moved):
            for p in face[i]:
                if p != u:
                    at[p].discard(i)
            face[i] = None
        for k, i in enumerate(moved):
            face[i] = [v if p == u else p for p in face[i]]
            normals[i], former[i] = ways[k], (places[home == k], shading[home == k], rim[home == k], heavy[home == k])
            at[v].add(i)
        at[u], age[u] = set(), -1
        for p in sorted(touched - {u}):
            if at[p]:
                enter(p)
    left = [i for i, corners in enumerate(face) if corners]
    return spots[[face[i] for i in left]], normals[left]
