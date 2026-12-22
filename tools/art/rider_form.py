"""The rider's body and draped clothing, built inside Blender.

An anatomical body is modelled as a distance field, then leather and denim are
draped over it with a cloth simulation so the folds fall where a rider bends.
Coordinates match the game: metres, +Y up, -Z forward, the bike on the origin.
"""
import bpy
import numpy as np
import openvdb


def V(*a):
    return np.array(a, dtype=float)


HIP, KNEE, ANKLE = V(.095, .955, .305), V(.232, .755, -.05), V(.182, .478, .262)
SHOULDER, ELBOW, WRIST = V(.192, 1.262, -.075), V(.345, 1.092, -.19), V(.268, .937, -.375)
NECK, HEAD = V(0, 1.335, -.14), V(0, 1.468, -.222)
SPINE = V(0, .66, -.75)


def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def cone(p, a, b, ra, rb):
    ab = b - a
    t = np.clip((p - a) @ ab / (ab @ ab), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * ab, axis=-1) - (ra + (rb - ra) * t)


def across(p, x, y, z, r):
    return cone(p, V(-x, y, z), V(x, y, z), r, r)


def fold(p):
    q = p.copy()
    q[..., 0] = np.abs(q[..., 0])
    return q


def torso_sdf(p):
    q = fold(p)
    d = across(p, .070, .968, .295, .112)
    d = smin(d, across(p, .056, 1.055, .195, .108), .08)
    d = smin(d, across(p, .088, 1.165, .065, .118), .09)
    d = smin(d, across(p, .112, 1.235, -.03, .100), .07)
    d = smin(d, cone(q, NECK, SHOULDER + V(-.02, .012, .005), .058, .062), .06)
    return smin(d, cone(q, NECK - V(0, .03, -.02), HEAD, .066, .058), .05)


def arm_sdf(p):
    q = fold(p)
    d = cone(q, SHOULDER, ELBOW, .068, .049)
    d = smin(d, cone(q, SHOULDER * .45 + ELBOW * .55, SHOULDER * .5 + ELBOW * .5 + V(.004, -.008, .008), .054, .056), .03)
    d = smin(d, cone(q, ELBOW, WRIST, .048, .034), .025)
    return smin(d, cone(q, ELBOW * .75 + WRIST * .25, ELBOW * .6 + WRIST * .4, .052, .048), .03)


def leg_sdf(p):
    q = fold(p)
    d = cone(q, HIP, KNEE, .096, .064)
    d = smin(d, cone(q, HIP + V(-.012, -.028, .035), HIP * .8 + KNEE * .2 + V(0, -.02, .02), .100, .090), .04)
    d = smin(d, cone(q, KNEE, ANKLE, .061, .045), .03)
    return smin(d, cone(q, KNEE * .72 + ANKLE * .28 + V(0, -.012, .012), KNEE * .5 + ANKLE * .5, .061, .055), .04)


def body_sdf(p):
    return smin(smin(torso_sdf(p), arm_sdf(p), .045), leg_sdf(p), .035)


def mesh_from(sdf, lo, hi, voxel):
    lo, hi = V(*lo), V(*hi)
    shape = np.ceil((hi - lo) / voxel).astype(int) + 1
    axes = [lo[i] + np.arange(shape[i]) * voxel for i in range(3)]
    field = np.empty(shape, dtype=np.float32)
    yz = np.stack(np.meshgrid(axes[1], axes[2], indexing="ij"), -1)
    for i, x in enumerate(axes[0]):
        p = np.concatenate([np.full(yz.shape[:2] + (1,), x), yz], -1)
        field[i] = sdf(p)
    grid = openvdb.FloatGrid(voxel * 4)
    grid.gridClass = openvdb.GridClass.LEVEL_SET
    grid.copyFromArray(np.clip(field, -voxel * 4, voxel * 4))
    points, quads = grid.convertToQuads(isovalue=0.)
    points = points.astype(float) * voxel + lo
    # Pull the dual vertices onto the exact surface to remove voxel stepping.
    for _ in range(3):
        n = gradient(sdf, points)
        points -= n * sdf(points)[:, None]
    f = quads.astype(int)
    a, b, c = points[f[:, 0]], points[f[:, 1]], points[f[:, 2]]
    if np.mean(np.sum(np.cross(b - a, c - a) * gradient(sdf, points[f[:, 0]]), 1) > 0) < .5:
        f = f[:, ::-1]
    return points, f


def gradient(sdf, p, e=.0008):
    g = np.stack([sdf(p + V(*d) * e) - sdf(p - V(*d) * e) for d in np.eye(3)], -1)
    return g / np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-9)


def trim(points, faces, keep):
    faces = faces[keep(points[faces].mean(1))]
    used, inverse = np.unique(faces, return_inverse=True)
    return points[used], inverse.reshape(faces.shape)


def snap(points, faces, planes):
    """Straighten a trimmed edge by sliding its vertices onto the nearest cut plane."""
    edges = np.sort(np.concatenate([faces[:, [i, (i + 1) % 4]] for i in range(4)]), 1)
    pairs, counts = np.unique(edges, axis=0, return_counts=True)
    rim = np.unique(pairs[counts == 1])
    for origin, normal, mirrored in planes:
        n = normal / np.linalg.norm(normal)
        sign = np.where(points[rim, 0] < 0, -1., 1.) if mirrored else np.ones(len(rim))
        flip = np.stack([sign, np.ones(len(rim)), np.ones(len(rim))], 1)
        q = points[rim] * flip
        d = (q - origin) @ n
        near = np.abs(d) < .019
        q[near] -= d[near, None] * n
        points[rim[near]] = (q * flip)[near]
    return points


def add_object(name, points, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points.tolist(), [], faces.tolist())
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def bump(p, centre, radius):
    return np.exp(-np.sum((p - centre) ** 2, -1) / radius ** 2)


def drape(name, points, faces, slack, pins, stiffness, frames):
    """Give the garment extra material where `slack` is high and let it settle."""
    obj = add_object(name, points, faces)
    groups = {"slack": slack, "pin": pins}
    for key, weights in groups.items():
        group = obj.vertex_groups.new(name=key)
        for i, w in enumerate(np.clip(weights, 0, 1)):
            group.add([i], float(w), "REPLACE")
    cloth = obj.modifiers.new("Cloth", "CLOTH")
    s = cloth.settings
    s.quality = 6
    s.mass = .35
    s.air_damping = 3.
    s.tension_stiffness = s.compression_stiffness = 60.
    s.shear_stiffness = 25.
    s.bending_stiffness = stiffness
    s.tension_damping = s.compression_damping = 12.
    s.bending_damping = 2.
    s.vertex_group_mass = "pin"
    s.pin_stiffness = 6.
    s.vertex_group_shrink = "slack"
    s.shrink_min = -.012
    s.shrink_max = -.17
    c = cloth.collision_settings
    c.distance_min = .003
    c.collision_quality = 2
    c.use_self_collision = True
    c.self_distance_min = .004
    c.friction = 8.
    cloth.point_cache.frame_start = 1
    cloth.point_cache.frame_end = frames
    scene = bpy.context.scene
    for frame in range(1, frames + 1):
        scene.frame_set(frame)
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    out = np.empty(len(points) * 3)
    evaluated.vertices.foreach_get("co", out)
    bpy.data.objects.remove(obj)
    return out.reshape(-1, 3)


def garments():
    scene = bpy.context.scene
    scene.gravity = (0, -9.8, 0)
    scene.frame_end = 200
    p, f = mesh_from(body_sdf, (-.48, .40, -.48), (.48, 1.56, .50), .014)
    body = add_object("Body", p, f)
    hit = body.modifiers.new("Collision", "COLLISION")
    body.collision.thickness_outer = .003
    body.collision.cloth_friction = 12.
    out = {}

    def jacket(p):
        d = smin(torso_sdf(p) - .013, arm_sdf(p) - .012, .05)
        # A sport cut: flat back with a slight aerodynamic hump below the collar.
        return smin(d, cone(p, V(0, 1.31, -.045), V(0, 1.24, .035), .062, .06), .07)

    p, f = mesh_from(jacket, (-.48, .85, -.48), (.48, 1.48, .50), .012)
    waist = V(0, .985, .30)
    hem = waist - SPINE * .022
    wrist = (WRIST - ELBOW) / np.linalg.norm(WRIST - ELBOW)
    neck = (HEAD - NECK) / np.linalg.norm(HEAD - NECK)
    p, f = trim(p, f, lambda c: ((c - hem) @ SPINE > 0) & ((c - NECK) @ neck < .052)
                & ((fold(c) - WRIST) @ wrist < -.028))
    p = snap(p, f, [(hem, SPINE, False), (NECK + neck * .052, neck, False), (WRIST - wrist * .028, wrist, True)])
    q = fold(p)
    slack = (.95 * bump(q, ELBOW, .085) + .55 * bump(q, SHOULDER + V(-.02, -.07, .0), .075)
             + .55 * np.exp(-(((p - waist) @ SPINE - .075) / .055) ** 2)
             + .35 * bump(q, ELBOW * .45 + WRIST * .55, .08) + .12)
    pins = np.maximum.reduce([np.clip(1 - ((p - hem) @ SPINE) / .022, 0, 1),
                              np.clip(1 - (.052 - (p - NECK) @ neck) / .02, 0, 1),
                              np.clip(1 - (-.028 - (q - WRIST) @ wrist) / .02, 0, 1)])
    draped = drape("Jacket", p, f, slack, pins * .9, 4.5, 45)
    # The hem sits proud of the jeans, and the waistband tucks in beneath it.
    draped += gradient(torso_sdf, p) * (.008 * np.clip(1 - (p - hem) @ SPINE / .05, 0, 1))[:, None]
    out["jacket"] = (p, f, draped)

    def jeans(p):
        return smin(torso_sdf(p) - .006, leg_sdf(p) - .011, .035)

    p, f = mesh_from(jeans, (-.40, .36, -.24), (.40, 1.16, .52), .012)
    shin = (ANKLE - KNEE) / np.linalg.norm(ANKLE - KNEE)
    p, f = trim(p, f, lambda c: (((c - waist) @ SPINE < .035) | (leg_sdf(c) < torso_sdf(c) - .012)) & ((fold(c) - ANKLE) @ shin < -.035))
    p = snap(p, f, [(waist + SPINE * .035, SPINE, False), (ANKLE - shin * .035, shin, True)])
    q = fold(p)
    slack = (.95 * bump(q, KNEE + V(0, -.02, .05), .10) + .7 * bump(q, HIP + V(.02, .02, -.09), .09)
             + .8 * bump(q, ANKLE + (KNEE - ANKLE) * .2, .10) + .3 * bump(q, HIP * .5 + KNEE * .5, .12) + .1)
    pins = np.maximum(np.clip(1 - (.035 - (p - waist) @ SPINE) / .03, 0, 1),
                      np.clip(1 - (-.035 - (q - ANKLE) @ shin) / .015, 0, 1))
    draped = drape("Jeans", p, f, slack, pins * .9, 1.2, 45)
    draped -= gradient(torso_sdf, p) * (.012 * np.clip(1 + (p - hem) @ SPINE / .02, 0, 1) * (np.abs(p[:, 0]) < .2))[:, None]
    out["jeans"] = (p, f, draped)
    return out
