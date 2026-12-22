"""Rebuild Lane Weaver's original, metre-scale GLBs: python tools/art/vehicles.py (numpy)."""
import json
import math
import struct
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parents[2] / "godot" / "art"
TAU = math.tau


def unit(v):
    return v / max(np.linalg.norm(v), 1e-10)


class Model:
    def __init__(self):
        self.parts = {}
        self.materials = {}
        self.moving = []

    def mat(self, name, rgb, rough=.42, metal=0, emission=None):
        color = [((int(rgb[i:i+2], 16) / 255 + .055) / 1.055) ** 2.4 for i in (0, 2, 4)]
        mat = dict(name=name, pbrMetallicRoughness=dict(baseColorFactor=color + [1],
                   roughnessFactor=rough, metallicFactor=metal))
        if emission:
            mat["emissiveFactor"] = emission
        self.materials[name] = mat
        return name

    def rings(self, mat, rings, flip=False):
        points = np.array(rings, dtype=float)
        m, n, _ = points.shape
        faces = []
        for i in range(m-1):
            for j in range(n):
                a, b = i*n+j, i*n+(j+1) % n
                faces.extend(((a, b, b+n), (a, b+n, a+n)))
        # End fans are separate from the shell so the rim stays crisp.
        pts = points.reshape(-1, 3).tolist()
        for ring, reverse in [(0, True), (-1, False)]:
            start = len(pts)
            pts.extend(points[ring].tolist())
            pts.append(points[ring].mean(axis=0).tolist())
            for j in range(n):
                a, b = start+j, start+(j+1) % n
                faces.append((b, a, start+n) if reverse else (a, b, start+n))
        p = np.array(pts)
        f = np.array(faces, dtype=np.uint32)
        if flip:
            f = f[:, ::-1]
        normals = np.zeros_like(p)
        xyz = p[f]
        v = np.cross(xyz[:, 1]-xyz[:, 0], xyz[:, 2]-xyz[:, 0])
        for i in range(3):
            np.add.at(normals, f[:, i], v)
        normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-10)
        self.parts.setdefault(mat, []).append((p, normals, f))

    def loft(self, mat, sections, axis="z", power=1, n=32):
        rings = []
        for x, y, z, w, h in sections:
            ring = []
            for j in range(n):
                a = TAU*j/n
                u, v = math.cos(a), math.sin(a)
                u, v = math.copysign(abs(u)**power, u)*w, math.copysign(abs(v)**power, v)*h
                ring.append((x+u, y+v, z) if axis == "z" else
                            (x+u, y, z+v) if axis == "y" else (x, y+u, z+v))
            rings.append(ring)
        self.rings(mat, rings, axis == "y")

    def tube(self, mat, coords, radii, n=12, ellipse=1):
        p = np.array(coords, dtype=float)
        if isinstance(radii, (int, float)):
            radii = [radii]*len(p)
        axis = unit(p[-1] - p[0])
        ref = np.eye(3)[np.argmin(np.abs(axis))]
        rings = []
        for i, center in enumerate(p):
            t = unit(p[min(i+1, len(p)-1)] - p[max(i-1, 0)])
            u = unit(ref - t*np.dot(t, ref))
            v = np.cross(t, u)
            rings.append([center + radii[i]*(math.cos(TAU*j/n)*u + math.sin(TAU*j/n)*v*ellipse)
                          for j in range(n)])
        self.rings(mat, rings)

    def wheel(self, x, z, r, w, car=False, detail=True):
        # A rounded tyre section, inset alloy lips, brake rotors and hub.
        def lathe(mat, profile):
            self.loft(mat, [(x+d, r, z, h, h) for d, h in profile], "x", n=48 if detail else 24)
        lathe("tyre", [(-w*.5, r*.65), (-w*.52, r*.78), (-w*.46, r*.94),
                        (-w*.31, r*.99), (0, r), (w*.31, r*.99), (w*.46, r*.94),
                        (w*.52, r*.78), (w*.5, r*.65)])
        for side in (-1, 1):
            dx = x+side*w*.515
            for radius, mat, thick in [(r*.70, "alloy", .014), (r*.61, "rim", .013)]:
                self.tube(mat, [(dx, r+radius*math.cos(TAU*j/40), z+radius*math.sin(TAU*j/40))
                                for j in range(41)], thick, 6)
            for j in range(7 if not car else 10):
                a = TAU*j/(7 if not car else 10)
                self.tube("alloy", [(dx, r+math.cos(a)*r*.16, z+math.sin(a)*r*.16),
                                    (dx-side*.017, r+math.cos(a+.13)*r*.48, z+math.sin(a+.13)*r*.48),
                                    (dx, r+math.cos(a+.24)*r*.68, z+math.sin(a+.24)*r*.68)],
                          [.015, .019, .025], 6)
        lathe("rim", [(-w*.48, r*.15), (w*.48, r*.15)])
        if not car:
            lathe("rotor", [(-w*.34, r*.47), (-w*.30, r*.47)])
            for j in range(44):
                a = TAU*j/44
                for s in (-1, 1):
                    self.tube("tread", [(x+s*w*k, r+math.cos(a+v)*r*q, z+math.sin(a+v)*r*q)
                              for k, v, q in [(.05, 0, 1.002), (.26, .07, .997), (.42, .12, .964)]], .0024, 4)

    def finish_part(self, name, origin=None):
        self.moving.append((name, origin, self.parts))
        self.parts = {}

    def save(self, name):
        blob = bytearray()
        views, accessors, prim = [], [], []

        def accessor(array, dtype, ctype, kind):
            while len(blob) % 4:
                blob.append(0)
            data = np.asarray(array, dtype=dtype).tobytes()
            views.append(dict(buffer=0, byteOffset=len(blob), byteLength=len(data)))
            blob.extend(data)
            ac = dict(bufferView=len(views)-1, componentType=ctype, count=len(array), type=kind)
            if kind == "VEC3":
                ac.update(min=array.min(axis=0).tolist(), max=array.max(axis=0).tolist())
            accessors.append(ac)
            return len(accessors)-1
        meshes, nodes = [], []
        fixed = [(name, [0,0,0], self.parts)] if self.parts else []
        for node_name, origin, parts in fixed + self.moving:
            if origin is None:
                points = np.concatenate([p for groups in parts.values() for p, _, _ in groups])
                origin = ((points.min(axis=0) + points.max(axis=0)) * .5).tolist()
            prim = []
            for mat, groups in parts.items():
                idx, base = [], 0
                for pos, _, faces in groups:
                    idx.append(faces.ravel()+base)
                    base += len(pos)
                p, n = [np.concatenate([g[i] for g in groups]) for i in (0, 1)]
                prim.append(dict(attributes=dict(POSITION=accessor(p-origin, "<f4", 5126, "VEC3"),
                    NORMAL=accessor(n, "<f4", 5126, "VEC3")), indices=accessor(np.concatenate(idx), "<u4", 5125, "SCALAR"),
                    material=list(self.materials).index(mat)))
            nodes.append(dict(name=node_name, mesh=len(meshes), translation=origin))
            meshes.append(dict(primitives=prim))
        desc = dict(asset=dict(version="2.0", generator="Lane Weaver vehicle workshop"), scene=0,
                    scenes=[dict(nodes=list(range(len(nodes))))], nodes=nodes, meshes=meshes,
                    materials=list(self.materials.values()), buffers=[dict(byteLength=len(blob))],
                    bufferViews=views, accessors=accessors)
        text = json.dumps(desc, separators=(",", ":")).encode()
        text += b" "*(-len(text) % 4)
        blob.extend(b"\0"*(-len(blob) % 4))
        (OUT / (name+".glb")).write_bytes(struct.pack("<4sII", b"glTF", 2, 28+len(text)+len(blob))
            + struct.pack("<I4s", len(text), b"JSON")+text+struct.pack("<I4s", len(blob), b"BIN\0")+blob)


def base():
    m = Model()
    for args in [("tyre", "262528", .82), ("tread", "14171a", .93), ("rim", "242933", .23, .62),
                 ("alloy", "9fa9ae", .26, .78), ("rotor", "676d71", .39, .82),
                 ("panel", "253244", .25, .48), ("dark", "151c24", .38, .22),
                 ("lamp", "f02c29", .21, .1, [.62, .006, .002]),
                 ("white", "dedeca", .37), ("glass", "394f61", .12, .63)]:
        m.mat(*args)
    return m


def motorcycle():
    m = base()
    for args in [("leather", "22242a", .36), ("inset", "18191a", .60), ("welt", "424349", .49),
                 ("paint", "293540", .16, .69), ("amber", "c88d48", .28, .42),
                 ("visor", "293848", .09, .76), ("lid", "19242e", .16, .60)]:
        m.mat(*args)
    L, T = m.loft, m.tube
    for z, w in [(-.72, .146), (.72, .238)]:
        m.wheel(0, z, .322, w)
        m.finish_part("FrontWheel" if z < 0 else "RearWheel", [0,.322,z])
    for s in [-1, 1]:
        T("alloy", [(s*.107,.316,.72),(s*.133,.39,.39),(s*.126,.455,.02)], [.037,.046,.039], 8)
        T("amber", [(s*.105,.78,-.56),(s*.105,.53,-.665)], .032)
        T("alloy", [(s*.105,.53,-.665),(s*.105,.313,-.72)], .022)
        T("rim", [(s*.14,.73,-.31),(s*.175,.56,-.1),(s*.13,.43,.06)], .041)
        T("alloy", [(s*.105,.70,.70),(s*.135,.48,.12),(s*.17,.73,-.10)], .022)
        T("dark", [(s*.10,.425,-.25),(s*.12,.25,-.25),(s*.10,.24,.25)], .026)
    L("dark", [(0,.46,-.35,.098,.09),(0,.48,-.22,.172,.143),(0,.48,.06,.168,.146),(0,.46,.17,.098,.084)], power=.63)
    for i in range(7):
        T("rotor", [(-.142,.42+i*.028,-.2),(.142,.42+i*.028,-.2)], .012)
    m.finish_part("Chassis")
    L("paint", [(0,.65,-.79,.084,.085),(0,.72,-.65,.21,.17),(0,.61,-.44,.234,.27),
                (0,.51,-.22,.199,.28),(0,.4,.06,.172,.14),(0,.37,.31,.095,.075)], power=.80)
    L("paint", [(0,.82,-.51,.13,.09),(0,.87,-.37,.193,.139),(0,.86,-.14,.176,.117),(0,.79,.05,.097,.067)])
    m.finish_part("Fairing")
    L("inset", [(0,.78,-.08,.098,.044),(0,.787,.17,.137,.057),(0,.845,.39,.141,.064),(0,.875,.54,.092,.032)])
    L("paint", [(0,.79,.22,.141,.068),(0,.846,.40,.172,.088),(0,.889,.62,.147,.072),(0,.91,.77,.081,.038)], power=.66)
    for s in [-1,1]:
        T("dark", [(s*.151,.874,.58),(s*.129,.905,.68),(s*.080,.919,.762)], [.035,.037,.021], 8)
        T("lamp", [(s*.142,.925,.61),(s*.128,.927,.68),(s*.086,.921,.745),(s*.028,.904,.795)],
          [.009,.014,.017,.012], 10)
        T("alloy", [(s*.123,.80,.52),(s*.114,.831,.64),(s*.068,.867,.72)], .008)
        # Thin, rising flank panels leave daylight through the tail frame.
        L("panel", [(s*.120,.749,.23,.033,.036),(s*.164,.787,.39,.033,.053),
                    (s*.154,.833,.57,.036,.051),(s*.096,.879,.76,.020,.025)],power=.58)
        T("dark", [(s*.161,.781,.38),(s*.178,.81,.47),(s*.144,.846,.64)], [.016,.023,.011])
        T("alloy", [(s*.131,.46,.03),(s*.19,.40,.16),(s*.213,.398,.18)], [.019,.016,.018])
    T("dark", [(0,.85,.58),(0,.70,.83),(0,.64,.89)], [.03,.024,.021])
    L("white", [(0,.651,.873,.071,.032),(0,.651,.887,.071,.032)], power=.22)
    for i in [-2,-1,0,1,2]:
        T("dark", [(i*.019-.005,.655,.889),(i*.019+.005,.655,.889),(i*.019+.005,.641,.889)], .0017, 5)
    m.finish_part("Tail")
    T("alloy", [(.135,.28,.14),(.167,.32,.40),(.209,.46,.66),(.216,.49,.70)], [.036,.056,.073,.065], 24)
    T("tread", [(.216,.49,.70),(.218,.498,.712)], .054, 24)
    for j in range(7):
        a = TAU*j/6
        x,y=.218+(.031*math.cos(a) if j<6 else 0),.499+(.031*math.sin(a) if j<6 else 0)
        T("rotor", [(x,y,.713),(x+.001,y+.002,.718)],.012,8)
        T("inset", [(x+.001,y+.002,.718),(x+.001,y+.002,.719)],.009,8)
    m.finish_part("Exhaust")
    for s in [-1,1]:
        T("dark", [(s*.12,.86,-.49),(s*.23,.89,-.45),(s*.275,.90,-.43)], [.015,.017,.024])
        T("tyre", [(s*.205,.884,-.462),(s*.338,.914,-.402)], .0165)
        T("alloy", [(s*.336,.9135,-.403),(s*.352,.917,-.396)], .0185)
        T("rim", [(s*.16,.91,-.56),(s*.233,1.015,-.57),(s*.283,1.03,-.57)], .011)
        L("glass", [(s*.272,1.035,-.599,.049,.026),(s*.272,1.035,-.57,.05,.026)])
        T("amber", [(s*.16,.86,.54),(s*.21,.866,.58)], [.013,.019])
    m.finish_part("Controls")
    m.save("apex")


def car(suv):
    m = base()
    L, T = m.loft, m.tube
    m.mat("bodywork", "748b96", .22, .58)
    h = .18 if suv else 0
    # Slight shoulders, tumblehome, sloping windscreen and boot by cross-section.
    L("bodywork", [(0,.54,-2.14,.76,.19),(0,.61,-2.01,.88,.25),(0,.66,-1.47,.918,.30),
                   (0,.66,-.83,.925,.31),(0,.66,.97,.931,.31),(0,.70,1.70,.911,.33),
                   (0,.66,2.01,.868,.30),(0,.63,2.07,.79,.235)], power=.32)
    L("glass", [(0,.927,-1.12,.80,.028),(0,1.121+h*.5,-.58,.771,.226+h*.5),
                (0,1.21+h*.5,-.28,.738,.253+h*.5),(0,1.22+h*.5,.53,.73,.265+h*.5),
                (0,1.174+h*.6,.86,.75,.218+h*.6),(0,.97,1.68 if suv else 1.45,.81,.053)], power=.40)
    L("bodywork", [(0,1.423+h,-.4,.51,.018),(0,1.459+h,-.23,.661,.026),
                   (0,1.471+h,.48,.652,.025),(0,1.401+h,.85,.59,.024)], power=.65)
    for s in [-1,1]:
        for offset in [-1.34,1.35]:
            m.wheel(s*.85, offset, .337 if suv else .317, .20, car=True, detail=False)
        T("alloy", [(s*.80,.957,-1.06),(s*.83,.976,-.65),(s*.851,.976,.86),(s*.79,1.001,1.42)], .014)
        for z in [-.10,.87]:
            T("alloy", [(s*.927,.841,z),(s*.929,.841,z+.138)], .018)
        T("dark", [(s*.823,.964,.11),(s*.733,1.408+h,.12)], .031, 6)
        T("bodywork", [(s*.79,.958,1.52),(s*.756,1.14+h*.6,1.05),(s*.681,1.405+h,.76)], [.035,.043,.039])
        T("bodywork", [(s*.80,1.01,-.81),(s*.94,1.032,-.72),(s*1.014,1.035,-.71)], [.023,.068,.054])
        T("lamp", [(s*.83,.786,1.85),(s*.84,.786,2.004),(s*.74,.786,2.07),(s*.46,.786,2.085)], .042, 10,.64)
        T("lamp", [(s*.80,.821,1.99),(s*.712,.822,2.062),(s*.45,.822,2.082)], .012)
        T("dark", [(s*.429,.921,1.977),(s*.478,.832,2.064),(s*.474,.744,2.076),
                   (s*.378,.711,2.082)], .006)
        T("alloy", [(s*.775,.414,2.029),(s*.612,.40,2.087),(s*.49,.395,2.087)], .014)
        for k in range(2):
            z=-.82+k*.90
            T("dark", [(s*.84,.972,z),(s*.908,.90,z+.05),(s*.934,.66,z+.027),
                       (s*.916,.47,z+.06)], .005, 6)
        T("white", [(s*.82,.746,-1.91),(s*.75,.721,-2.08),(s*.49,.723,-2.125)], .035)
    L("dark", [(0,.427,1.98,.77,.071),(0,.427,2.073,.76,.064)], power=.33)
    L("white", [(0,.65,2.056,.197,.063),(0,.65,2.085,.197,.063)], power=.22)
    for i in [-3,-2,-1,0,1,2,3]:
        T("dark",[(i*.041-.012,.677,2.088),(i*.041+.009,.677,2.088),(i*.041+.006,.638,2.088)],.004,5)
    rear=1.68 if suv else 1.45
    for i in range(1,8):
        t=i/8.
        z=.86+(rear-.86)*t
        y=(1.392+h*1.2)*(1-t)+1.023*t+.008
        T("rotor",[(-.60,y-.014,z),(0,y,z),(.60,y-.014,z)], .0028,5)
    if suv:
        for s in [-1,1]:
            T("alloy", [(s*.53,1.47+h,-.25),(s*.53,1.50+h,-.14),(s*.53,1.51+h,.56),(s*.53,1.43+h,.77)], .019)
    m.save("touring" if suv else "saloon")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    motorcycle()
    car(False)
    car(True)
