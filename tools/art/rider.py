"""Rebuild the rider: blender -b -P tools/art/rider.py  (after vehicles.py)

Sculpts and drapes the rider, then writes rider.glb and its three textures.
Pass a path ending in .npz to keep the cloth simulation between paint changes.
"""
import json
import math
import struct
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import rider_gear as gear
from rider_form import (ANKLE, ELBOW, HIP, KNEE, SHOULDER, V, WRIST, add_object, arm_sdf, fold,
                        garments, gradient, leg_sdf, mesh_from, torso_sdf)

ART = Path(__file__).resolve().parents[2] / "godot" / "art"
SIZE = 2048
LIMBS = [("Arm", SHOULDER, ELBOW, .060, .044), ("Forearm", ELBOW, WRIST, .044, .030),
         ("Thigh", HIP, KNEE, .088, .057), ("Shin", KNEE, ANKLE, .056, .040)]
# Triangle budget and relative texture density.
PIECES = dict(jacket=(13000, 1.25), jeans=(8000, .95), helmet=(4200, 1.25), boot=(4200, .8),
              glove=(6000, .85), collar=(1000, .8))


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def triangles(quads):
    return np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])


class Surface:
    """Dense source mesh: draped shape, undraped positions, occlusion and curvature."""

    def __init__(self, points, faces, rest=None, normals=None):
        self.p, self.f = points, faces
        self.rest = points if rest is None else rest
        if normals is None:
            a, b, c = (points[faces[:, i]] for i in range(3))
            face = np.cross(b - a, c - a)
            normals = np.zeros_like(points)
            for i in range(3):
                np.add.at(normals, faces[:, i], face)
        self.n = unit(normals)
        self.tree = BVHTree.FromPolygons(points.tolist(), faces.tolist())
        self._curvature()

    def _curvature(self):
        edges = np.concatenate([self.f[:, [0, 1]], self.f[:, [1, 2]], self.f[:, [2, 0]]])
        d = self.p[edges[:, 1]] - self.p[edges[:, 0]]
        k = np.sum((self.n[edges[:, 1]] - self.n[edges[:, 0]]) * d, 1) / np.maximum(np.sum(d * d, 1), 1e-10)
        count = np.maximum(np.bincount(edges.ravel(), minlength=len(self.p)), 1)

        def gather(a, b):
            return sum(np.bincount(edges[:, i], w, minlength=len(self.p)) for i, w in ((0, a), (1, b))) / count
        bend = gather(k, k)
        for _ in range(3):
            bend = .5 * bend + .5 * gather(bend[edges[:, 1]], bend[edges[:, 0]])
        self.bend = bend

    def occlude(self, scene):
        rays = unit(np.random.default_rng(4).normal(size=(56, 3)))
        self.ao = np.empty(len(self.p))
        for i, (p, n) in enumerate(zip(self.p, self.n)):
            origin = Vector(p + n * .004)
            hits = sum(scene.ray_cast(origin, Vector(d), .35)[0] is not None for d in rays + n * 1.02)
            self.ao[i] = 1 - hits / len(rays)

    def sample(self, points):
        index, near = np.empty(len(points), dtype=int), np.empty((len(points), 3))
        for i, p in enumerate(points.tolist()):
            near[i], _, index[i], _ = self.tree.find_nearest(p)
        f = self.f[index]
        a, b, c = (self.p[f[:, i]] for i in range(3))
        v0, v1, v2 = b - a, c - a, near - a
        d00, d01, d11 = np.sum(v0 * v0, 1), np.sum(v0 * v1, 1), np.sum(v1 * v1, 1)
        d20, d21 = np.sum(v2 * v0, 1), np.sum(v2 * v1, 1)
        det = np.maximum(d00 * d11 - d01 * d01, 1e-18)
        v = np.clip((d11 * d20 - d01 * d21) / det, 0, 1)
        w = np.clip((d00 * d21 - d01 * d20) / det, 0, 1)
        k = np.stack([1 - v - w, v, w], 1)
        return [np.einsum("ij,ij...->i...", k, x[f]) for x in (self.n, self.rest, self.ao, self.bend)]


def modified(points, faces, corners, *modifiers):
    obj = add_object("work", points, faces)
    for kind, settings in modifiers:
        mod = obj.modifiers.new(kind, kind)
        for key, value in settings.items():
            setattr(mod, key, value)
    mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    p, f = np.empty(len(mesh.vertices) * 3), np.empty(len(mesh.loops), dtype=np.int32)
    mesh.vertices.foreach_get("co", p)
    mesh.loops.foreach_get("vertex_index", f)
    bpy.data.objects.remove(obj)
    return p.reshape(-1, 3), f.reshape(-1, corners)


def refine(points, quads, relax=0):
    smooth = [("SMOOTH", dict(iterations=relax, factor=.5))] if relax else []
    return modified(points, quads, 4, *smooth, ("SUBSURF", dict(levels=1)))


def reduce(surface, target):
    return modified(surface.p, surface.f, 3, ("DECIMATE", dict(
        ratio=min(1, target / len(surface.f)), use_collapse_triangulate=True)))


def along(a, b):
    return (b - a) / np.linalg.norm(b - a)


def halves(q, start, joint, end, facing):
    """Split a bent limb lengthwise so each half unrolls flat."""
    far = (q - joint) @ (along(start, joint) + along(joint, end)) > 0
    axis = np.where(far[:, None], end - joint, joint - start)
    return np.cross(axis, q - joint) @ facing > 0


def jacket_charts(c):
    _, out = gear.torso_space(c)
    half = halves(fold(c), SHOULDER, ELBOW, WRIST, V(.75, -.15, -.65))
    return np.where(arm_sdf(c) < torso_sdf(c), 2 + (c[:, 0] > 0) * 2 + half, out > 0)


def jeans_charts(c):
    return (c[:, 0] > 0) * 2 + halves(fold(c), HIP, KNEE, ANKLE, V(0, 1, 0))


def part_of(kind, c):
    """Name the breakaway body part that owns each face centre."""
    q = fold(c)
    side = np.where(c[:, 0] < 0, "Left", "Right")

    def limb(owned, a, b, d, start, upper, lower):
        near = owned & ((q - a) @ along(a, b) > start)
        far = near & ((q - b) @ (along(a, b) + along(b, d)) > 0)
        return np.where(far, np.char.add(side, lower), np.where(near, np.char.add(side, upper), "Torso"))
    if kind == "jacket":
        return limb(arm_sdf(c) < torso_sdf(c), SHOULDER, ELBOW, WRIST, .028, "Arm", "Forearm")
    if kind == "jeans":
        return limb(leg_sdf(c) < torso_sdf(c) + .02, HIP, KNEE, ANKLE, .045, "Thigh", "Shin")
    if kind == "boot":
        return np.char.add(side, "Shin")
    if kind == "glove":
        return np.char.add(side, "Forearm")
    return np.full(len(c), "Helmet" if kind == "helmet" else "Torso")


def unwrap(models):
    """Lay every piece out on one atlas. Returns UVs per face corner."""
    objects = {}
    for kind, (p, f) in models.items():
        obj = objects[kind] = add_object(kind, p, f)
        obj.data.uv_layers.new(name="UV")
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        charts = dict(jacket=jacket_charts, jeans=jeans_charts).get(kind)
        if charts:
            chart, owners = charts(p[f].mean(1)), {}
            for i, face in enumerate(f.tolist()):
                for a, b in zip(face, face[1:] + face[:1]):
                    owners.setdefault((min(a, b), max(a, b)), set()).add(chart[i])
            for edge in obj.data.edges:
                edge.use_seam = len(owners[tuple(sorted(edge.vertices))]) > 1
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        if charts:
            bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=.002)
        else:
            bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=.002)
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.select_set(False)
    for obj in objects.values():
        obj.select_set(True)

    def edit(*operators):
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        for operator, settings in operators:
            operator(**settings)
        bpy.ops.object.mode_set(mode="OBJECT")

    def coordinates(obj):
        uv = np.empty(len(obj.data.loops) * 2)
        obj.data.uv_layers[0].data.foreach_get("uv", uv)
        return uv
    edit((bpy.ops.uv.average_islands_scale, {}))
    for kind, obj in objects.items():
        obj.data.uv_layers[0].data.foreach_set("uv", coordinates(obj) * PIECES[kind][1])
    edit((bpy.ops.uv.pack_islands, dict(margin=.003, rotate=True, scale=True, shape_method="CONCAVE")))
    return {kind: coordinates(obj).reshape(-1, 3, 2) * V(1, -1) + V(0, 1) for kind, obj in objects.items()}


def raster(uv):
    """Texel coverage: linear texel index, face index and barycentric weights."""
    where, face, weight = [], [], []
    for i, t in enumerate(uv * SIZE - .5):
        lo = np.maximum(np.floor(t.min(0)).astype(int), 0)
        hi = np.minimum(np.ceil(t.max(0)).astype(int), SIZE - 1)
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        (ax, ay), (bx, by), (cx, cy) = t
        det = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(det) < 1e-9:
            continue
        u = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / det
        v = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / det
        k = np.stack([u, v, 1 - u - v], -1)
        inside = k.min(-1) > -1e-6
        where.append(y[inside] * SIZE + x[inside])
        face.append(np.full(inside.sum(), i))
        weight.append(k[inside])
    return np.concatenate(where), np.concatenate(face), np.concatenate(weight)


def spread(image, filled, rounds=12):
    """Bleed chart edges outwards so filtering and mipmaps never pick up gaps."""
    for _ in range(rounds):
        total, count = np.zeros_like(image), np.zeros(filled.shape)
        for axis, shift in ((0, 1), (0, -1), (1, 1), (1, -1)):
            total += np.roll(image * filled[..., None], shift, axis)
            count += np.roll(filled, shift, axis)
        grow = (filled == 0) & (count > 0)
        image[grow] = total[grow] / count[grow][:, None]
        filled = np.maximum(filled, grow)
    return image


def save_image(name, pixels, size, quality):
    image = bpy.data.images.new(name, SIZE, SIZE, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    rgba = np.ones((SIZE, SIZE, 4), dtype=np.float32)
    rgba[..., :3] = pixels[::-1]
    image.pixels.foreach_set(rgba.ravel())
    if size != SIZE:
        image.scale(size, size)
    image.file_format = "WEBP"
    image.save(filepath=str(ART / name), quality=quality)


def bike_mesh():
    raw = (ART / "apex.glb").read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    doc, blob = json.loads(raw[20:20 + size]), raw[28 + size:]

    def read(i, kind, width):
        a = doc["accessors"][i]
        start = doc["bufferViews"][a["bufferView"]]["byteOffset"]
        return np.frombuffer(blob, kind, a["count"] * width, start).reshape(-1, width)
    points, faces, base = [], [], 0
    for node in doc["nodes"]:
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            points.append(read(prim["attributes"]["POSITION"], "<f4", 3) + np.array(node["translation"]))
            faces.append(read(prim["indices"], "<u4", 1).reshape(-1, 3).astype(int) + base)
            base += len(points[-1])
    return np.concatenate(points), np.concatenate(faces)


def lining():
    """Closed limbs under the suit, seen only when a crash bends the joints."""
    parts = {}
    for name, a, b, ra, rb in LIMBS:
        axis = along(a, b)
        u = unit(np.cross(axis, V(0, 0, 1)))
        circle = np.array([math.cos(j * math.tau / 12) * u + math.sin(j * math.tau / 12) * np.cross(axis, u)
                           for j in range(12)])
        rings, centres = [], []
        for c, r, angles in ((a, ra, (-88, -60, -30, 0)), (b, rb, (0, 30, 60, 88))):
            for angle in np.radians(angles):
                centres.append(np.tile(c, (12, 1)))
                rings.append(c + axis * r * math.sin(angle) + circle * r * math.cos(angle))
        p, centre = np.concatenate(rings), np.concatenate(centres)
        f = np.array([(i * 12 + j, (i + 1) * 12 + j, (i + 1) * 12 + (j + 1) % 12, i * 12 + (j + 1) % 12)
                      for i in range(7) for j in range(12)])
        f = triangles(f)
        facing = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
        if np.sum(facing * (p - centre)[f].mean(1)) < 0:
            f = f[:, ::-1]
        parts["Right" + name], parts["Left" + name] = (p, f), (p * V(-1, 1, 1), f[:, ::-1])
    p, f = mesh_from(lambda x: torso_sdf(x) + .008, (-.32, .80, -.36), (.32, 1.50, .48), .035)
    parts["Torso"] = (p, triangles(f))
    return {name: (p, Surface(p, f).n, f) for name, (p, f) in parts.items()}


def write_glb(parts, path):
    blob, views, accessors, nodes, meshes = bytearray(), [], [], [], []

    def accessor(array, dtype, code, kind):
        blob.extend(b"\0" * (-len(blob) % 4))
        data = np.asarray(array, dtype=dtype).tobytes()
        views.append(dict(buffer=0, byteOffset=len(blob), byteLength=len(data)))
        blob.extend(data)
        entry = dict(bufferView=len(views) - 1, componentType=code, count=len(array), type=kind)
        if kind == "VEC3":
            entry.update(min=np.min(array, 0).tolist(), max=np.max(array, 0).tolist())
        accessors.append(entry)
        return len(accessors) - 1
    for name, prims in parts.items():
        cloud = np.concatenate([p[0] for p in prims])
        origin, out = (cloud.min(0) + cloud.max(0)) / 2, []
        for material, (p, n, f, *skin) in enumerate(prims):
            attributes = dict(POSITION=accessor(p - origin, "<f4", 5126, "VEC3"),
                              NORMAL=accessor(n, "<f4", 5126, "VEC3"))
            if skin:
                attributes.update(TANGENT=accessor(skin[0], "<f4", 5126, "VEC4"),
                                  TEXCOORD_0=accessor(skin[1], "<f4", 5126, "VEC2"))
            out.append(dict(attributes=attributes, indices=accessor(f.ravel(), "<u4", 5125, "SCALAR"),
                            material=material))
        nodes.append(dict(name=name, mesh=len(meshes), translation=origin.tolist()))
        meshes.append(dict(primitives=out))
    suit = dict(name="suit", normalTexture=dict(index=2), occlusionTexture=dict(index=1),
                pbrMetallicRoughness=dict(baseColorTexture=dict(index=0), metallicFactor=0,
                                          metallicRoughnessTexture=dict(index=1)))
    inside = dict(name="lining", pbrMetallicRoughness=dict(
        baseColorFactor=[.006, .006, .007, 1], roughnessFactor=.9, metallicFactor=0))
    doc = dict(asset=dict(version="2.0", generator="Lane Weaver rider workshop"), scene=0,
               scenes=[dict(nodes=list(range(len(nodes))))], nodes=nodes, meshes=meshes, materials=[suit, inside],
               extensionsUsed=["EXT_texture_webp"], extensionsRequired=["EXT_texture_webp"],
               images=[dict(uri="rider_%s.webp" % n) for n in ("color", "surface", "normal")],
               textures=[dict(extensions=dict(EXT_texture_webp=dict(source=i))) for i in range(3)],
               buffers=[dict(byteLength=len(blob))], bufferViews=views, accessors=accessors)
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob))
                     + struct.pack("<I4s", len(text), b"JSON") + text
                     + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def dense_surfaces(cloth):
    dense = {}
    for kind, relax in (("jacket", 3), ("jeans", 1)):
        rest, quads, draped = cloth[kind]
        p, f = refine(draped, quads, relax)
        dense[kind] = Surface(p, triangles(f), refine(rest, quads)[0])
    for kind, lo, hi, voxel in (("helmet", (-.16, 1.29, -.42), (.16, 1.66, .02), .0045),
                                ("boot", (-.27, .34, .02), (.27, .56, .36), .0040),
                                ("glove", (-.38, .83, -.53), (.38, 1.06, -.25), .0034),
                                ("collar", (-.12, 1.26, -.29), (.12, 1.46, -.02), .0050)):
        sdf = getattr(gear, kind + "_sdf")
        p, f = mesh_from(sdf, lo, hi, voxel)
        dense[kind] = Surface(p, triangles(f), normals=gradient(sdf, p, .0012))
    points, faces = bike_mesh()
    points, faces, base = [points], [faces], len(points)
    for s in dense.values():
        points.append(s.p)
        faces.append(s.f + base)
        base += len(s.p)
    everything = BVHTree.FromPolygons(np.concatenate(points).tolist(), np.concatenate(faces).tolist())
    for s in dense.values():
        s.occlude(everything)
    return dense


def tangents(p, n, tex, tri):
    a, b, c = (p[tri[:, i]] for i in range(3))
    ta, tb, tc = (tex[tri[:, i]] for i in range(3))
    d1, d2 = tb - ta, tc - ta
    sign = np.sign(d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1])[:, None]
    du = unit((b - a) * d2[:, 1:] - (c - a) * d1[:, 1:]) * sign
    dv = unit((c - a) * d1[:, :1] - (b - a) * d2[:, :1]) * sign
    t, up = np.zeros_like(p), np.zeros_like(p)
    for i in range(3):
        np.add.at(t, tri[:, i], du)
        np.add.at(up, tri[:, i], -dv)
    t = unit(t - n * np.sum(t * n, 1, keepdims=True))
    return t, np.where(np.sum(np.cross(n, t) * up, 1) < 0, -1., 1.)


def build(cloth):
    dense = dense_surfaces(cloth)
    models = {kind: reduce(s, PIECES[kind][0]) for kind, s in dense.items()}
    uvs = unwrap(models)
    color, surface, normal = (np.zeros((SIZE * SIZE, 3)) for _ in range(3))
    filled, parts = np.zeros(SIZE * SIZE), {}
    for kind, (p, f) in models.items():
        s, uv, paint = dense[kind], uvs[kind], getattr(gear, "paint_" + kind)
        # Split vertices at chart borders but keep their shared normals.
        corners = np.column_stack([f.ravel(), np.round(uv.reshape(-1, 2) * 65536).astype(int)])
        _, first, inverse = np.unique(corners, axis=0, return_index=True, return_inverse=True)
        tex, tri = uv.reshape(-1, 2)[first], inverse.reshape(-1, 3)
        n = unit(s.sample(p)[0])[f.ravel()[first]]
        owner, p = part_of(kind, p[f].mean(1)), p[f.ravel()[first]]
        tangent, hand = tangents(p, n, tex, tri)

        at, face, weights = raster(uv)

        def blend(x):
            return np.einsum("ij,ijk->ik", weights, x[tri[face]])
        N, T = unit(blend(n)), blend(tangent)
        T = unit(T - N * np.sum(T * N, 1, keepdims=True))
        B = np.cross(N, T) * hand[tri[face, 0]][:, None]
        detail, rest, ao, bend = s.sample(blend(p))
        wear = np.clip(bend / (90. if kind in ("jacket", "jeans") else 160.), -1, 1)
        rgb, rough, _ = paint(rest, wear)

        def slope(d, e=.0007):
            return ((paint(rest + d * e, wear)[2] - paint(rest - d * e, wear)[2]) / (2 * e))[:, None]
        detail = unit(unit(detail) - T * slope(T) - B * slope(B))
        normal[at] = np.stack([np.sum(detail * axis, 1) for axis in (T, B, N)], 1) * .5 + .5
        # Sunlight ignores occlusion maps, so part of the contact shade goes in the colour.
        rgb = np.clip(rgb * (.55 + .45 * np.clip(ao * 1.25, 0, 1))[:, None], 0, 1)
        color[at] = np.where(rgb <= .0031308, rgb * 12.92, 1.055 * rgb ** (1 / 2.4) - .055)
        surface[at] = np.stack([np.clip(ao * 1.15, 0, 1), np.clip(rough, .04, 1), np.zeros(len(at))], 1)
        filled[at] = 1
        for name in np.unique(owner):
            used, local = np.unique(tri[owner == name], return_inverse=True)
            parts.setdefault(str(name), []).append(
                (p[used], n[used], local.reshape(-1, 3), np.column_stack([tangent[used], hand[used]]), tex[used]))
        print(kind, "triangles", len(f), "texels", len(at), flush=True)
    print("atlas used", round(filled.mean(), 2))
    filled = filled.reshape(SIZE, SIZE)
    for name, image, size, quality in (("color", color, SIZE, 88), ("surface", surface, SIZE // 2, 82),
                                       ("normal", normal, SIZE, 88)):
        save_image("rider_%s.webp" % name, spread(image.reshape(SIZE, SIZE, 3), filled), size, quality)
    inner, merged = lining(), {}
    for name, groups in parts.items():
        offsets = np.cumsum([0] + [len(g[0]) for g in groups])
        arrays = [np.concatenate([g[i] + (o if i == 2 else 0) for g, o in zip(groups, offsets)]) for i in range(5)]
        merged[name] = [tuple(arrays)] + ([inner[name]] if name in inner else [])
    write_glb(merged, ART / "rider.glb")


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cache = Path(sys.argv[-1]) if sys.argv[-1].endswith(".npz") else None
    if cache and cache.exists():
        saved = np.load(cache)
        cloth = {kind: tuple(saved[kind + s] for s in "pfd") for kind in ("jacket", "jeans")}
    else:
        cloth = garments()
        if cache:
            np.savez(cache, **{kind + s: v for kind, t in cloth.items() for s, v in zip("pfd", t)})
    build(cloth)
