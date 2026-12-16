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
        for mat, groups in self.parts.items():
            idx, base = [], 0
            for pos, _, faces in groups:
                idx.append(faces.ravel()+base)
                base += len(pos)
            p, n = [np.concatenate([g[i] for g in groups]) for i in (0, 1)]
            prim.append(dict(attributes=dict(POSITION=accessor(p, "<f4", 5126, "VEC3"),
                NORMAL=accessor(n, "<f4", 5126, "VEC3")), indices=accessor(np.concatenate(idx), "<u4", 5125, "SCALAR"),
                material=list(self.materials).index(mat)))
        desc = dict(asset=dict(version="2.0", generator="Lane Weaver vehicle workshop"), scene=0,
                    scenes=[dict(nodes=[0])], nodes=[dict(name=name, mesh=0)], meshes=[dict(primitives=prim)],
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
    for args in [("leather", "232931", .46), ("inset", "141920", .67), ("welt", "505962", .51),
                 ("paint", "304756", .18, .64), ("amber", "e99f52", .28, .42),
                 ("visor", "293848", .09, .76), ("lid", "19242e", .16, .60)]:
        m.mat(*args)
    L, T = m.loft, m.tube
    for z, w in [(-.72, .146), (.72, .224)]:
        m.wheel(0, z, .322, w)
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
    L("paint", [(0,.65,-.79,.084,.085),(0,.72,-.65,.21,.17),(0,.61,-.44,.234,.27),
                (0,.51,-.22,.199,.28),(0,.4,.06,.172,.14),(0,.37,.31,.095,.075)], power=.80)
    L("paint", [(0,.82,-.51,.13,.09),(0,.87,-.37,.193,.139),(0,.86,-.14,.176,.117),(0,.79,.05,.097,.067)])
    L("inset", [(0,.78,-.08,.098,.044),(0,.787,.17,.137,.057),(0,.845,.39,.141,.064),(0,.875,.54,.092,.032)])
    L("paint", [(0,.79,.22,.141,.068),(0,.846,.40,.172,.088),(0,.889,.62,.147,.072),(0,.91,.77,.081,.038)], power=.66)
    T("lamp", [(-.123,.907,.656),(-.066,.889,.742),(0,.878,.765),(.066,.889,.742),(.123,.907,.656)], .015, 8)
    T("dark", [(0,.85,.58),(0,.70,.83),(0,.64,.89)], [.03,.024,.021])
    L("white", [(0,.651,.873,.082,.037),(0,.651,.882,.082,.037)], power=.22)
    T("alloy", [(.135,.28,.14),(.167,.32,.40),(.209,.46,.66),(.216,.49,.70)], [.036,.056,.073,.065], 24)
    T("tread", [(.216,.49,.70),(.218,.498,.712)], .052, 24)
    for s in [-1,1]:
        T("dark", [(s*.12,.86,-.49),(s*.23,.89,-.45),(s*.275,.90,-.43)], [.015,.017,.024])
        T("rim", [(s*.16,.91,-.56),(s*.233,1.015,-.57),(s*.283,1.03,-.57)], .011)
        L("glass", [(s*.272,1.035,-.599,.049,.026),(s*.272,1.035,-.57,.05,.026)])
        T("amber", [(s*.16,.86,.54),(s*.21,.866,.58)], [.013,.019])
    # Rider: shaped jacket cross-sections, side gussets, raised spine protector,
    # articulated limbs, cuffs, knee sliders, boot welts and reflective piping.
    L("leather", [(0,.79,.19,.088,.09),(0,.858,.19,.161,.14),(0,.95,.15,.166,.133),
                  (0,1.10,.057,.183,.148),(0,1.236,-.044,.224,.146),
                  (0,1.297,-.085,.211,.119),(0,1.35,-.118,.099,.085)], "y", power=.82)
    L("inset", [(0,.945,.257,.079,.023),(0,1.04,.215,.123,.028),(0,1.17,.142,.144,.036),
                (0,1.245,.084,.111,.036),(0,1.29,.033,.066,.021)], "y")
    for s in [-1,1]:
        T("leather", [(s*.108,.884,.225),(s*.155,.786,.18),(s*.192,.67,-.045),(s*.192,.61,-.09)],
          [.088,.105,.082,.067], 26)
        T("inset", [(s*.192,.651,-.072),(s*.19,.591,-.04),(s*.164,.502,.145),(s*.161,.443,.20)],
          [.076,.075,.059,.046], 24)
        T("welt", [(s*.237,.68,-.026),(s*.25,.635,-.062),(s*.236,.612,-.068)], [.024,.033,.021])
        T("dark", [(s*.166,.54,.112),(s*.169,.47,.176),(s*.167,.405,.206),(s*.173,.38,.164),
                   (s*.19,.375,.047)], [.061,.064,.06,.063,.048], 20)
        T("rim", [(s*.18,.353,.04),(s*.168,.35,.19),(s*.166,.37,.244)], [.049,.059,.048], 12,.46)
        T("leather", [(s*.161,1.262,-.052),(s*.215,1.234,-.048),(s*.262,1.113,-.053),
                      (s*.27,1.045,-.13)], [.087,.088,.066,.059], 24)
        T("leather", [(s*.27,1.052,-.125),(s*.29,1.038,-.18),(s*.28,.974,-.284),
                      (s*.252,.921,-.395)], [.057,.062,.053,.042], 22)
        T("inset", [(s*.251,.934,-.373),(s*.248,.909,-.419),(s*.243,.894,-.456)], [.047,.054,.042])
        T("welt", [(s*.19,1.29,-.014),(s*.218,1.257,.02),(s*.263,1.151,.008)], .005)
        T("white", [(s*.10,1.268,.065),(s*.159,1.242,.077),(s*.197,1.218,.059)], [.007,.010,.006])
        T("welt", [(s*.125,1.181,.175),(s*.14,1.092,.194),(s*.127,1.025,.238)], .004)
        for i in range(5):
            T("welt", [(s*.212,1.23-i*.012,.025),(s*.231,1.213-i*.012,.013)], .0028, 6)
    for i in range(8):
        y = .928+i*.011
        T("welt", [(-.116,y,.259),(-.063,y+.003,.28),(0,y+.004,.282),
                   (.063,y+.003,.28),(.116,y,.259)], .0026, 6)
    L("inset", [(0,1.289,-.12,.096,.073),(0,1.367,-.145,.092,.086)], "y")
    L("lid", [(0,1.327,-.166,.084,.108),(0,1.366,-.172,.123,.143),
              (0,1.448,-.158,.148,.157),(0,1.539,-.148,.134,.146),
              (0,1.598,-.145,.09,.096),(0,1.62,-.147,.025,.033)], "y", n=48)
    for s in [-1,1]:
        T("visor", [(s*.093,1.412,-.274),(s*.131,1.426,-.227),(s*.145,1.435,-.173)],
          [.036,.039,.028], 16)
        T("welt", [(s*.107,1.545,-.116),(s*.087,1.562,-.071),(s*.061,1.548,-.018)], .007)
    T("dark", [(-.103,1.397,-.055),(-.067,1.391,-.023),(0,1.388,-.009),
               (.067,1.391,-.023),(.103,1.397,-.055)], .009)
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
        T("white", [(s*.82,.746,-1.91),(s*.75,.721,-2.08),(s*.49,.723,-2.125)], .035)
    L("dark", [(0,.427,1.98,.77,.071),(0,.427,2.073,.76,.064)], power=.33)
    L("white", [(0,.65,2.056,.197,.063),(0,.65,2.085,.197,.063)], power=.22)
    if suv:
        for s in [-1,1]:
            T("alloy", [(s*.53,1.47+h,-.25),(s*.53,1.50+h,-.14),(s*.53,1.51+h,.56),(s*.53,1.43+h,.77)], .019)
    m.save("touring" if suv else "saloon")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    motorcycle()
    car(False)
    car(True)
