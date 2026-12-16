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
        T("rim", [(s*.16,.91,-.56),(s*.233,1.015,-.57),(s*.283,1.03,-.57)], .011)
        L("glass", [(s*.272,1.035,-.599,.049,.026),(s*.272,1.035,-.57,.05,.026)])
        T("amber", [(s*.16,.86,.54),(s*.21,.866,.58)], [.013,.019])
    m.finish_part("Controls")
    first_rider_part = len(m.moving)
    profile=np.array([(.79,.19,.088,.09),(.858,.19,.161,.14),(.95,.15,.166,.133),
                      (1.10,.057,.183,.148),(1.236,-.044,.224,.146),
                      (1.297,-.085,.211,.119),(1.35,-.118,.099,.085)])
    def jacket(y, a):
        z,w,h = [np.interp(y,profile[:,0],profile[:,j]) for j in (1,2,3)]
        u,v=math.cos(a),math.sin(a)
        fold=(.007*math.sin(113*y+4*u+1.6*math.cos(3*a))+.003*math.sin(77*y-5*u))
        fold*=math.exp(-((y-.986)/.135)**2)
        return (w*math.copysign(abs(u)**.82,u)*(1+fold*4), y,
                z+(h+fold)*math.copysign(abs(v)**.82,v))
    m.rings("leather",[[jacket(y, TAU*j/52) for j in range(52)]
                       for y in np.linspace(.79,1.35,62)],True)
    def piping(points, mat, radius):
        coords=[]
        for a,b in zip(points[:-1],points[1:]):
            for u in np.linspace(0,1,7,endpoint=False):
                y,angle=np.array(a)*(1-u)+np.array(b)*u
                x,y,z=jacket(y,angle)
                coords.append((x,y,z+.0015))
        coords.append(jacket(*points[-1]))
        T(mat,coords,radius,6)
    for sign in [-1,1]:
        def line(points, mat="welt", radius=.0026):
            piping([(y,math.pi/2+sign*a) for y,a in points],mat,radius)
        line([(1.28,.27),(1.247,.74),(1.22,1.02),(1.173,1.18)])
        line([(1.20,.94),(1.10,.82),(1.00,.97),(.899,1.12)],"inset",.0037)
        line([(.98,.04),(.97,.45),(.956,.87)],"welt",.002)
    # Original chevron crest, printed onto the back, follows the leather surface.
    piping([(1.145,1.92),(1.124,1.64),(1.144,1.53),(1.129,1.39),(1.16,1.17)],"white",.0048)
    for s in [-1,1]:
        T("white", [(s*.10,1.268,.065),(s*.159,1.242,.077),(s*.197,1.218,.059)], [.007,.010,.006])
        T("welt", [(s*.125,1.181,.175),(s*.14,1.092,.194),(s*.127,1.025,.238)], .004)
    L("inset", [(0,1.289,-.12,.096,.073),(0,1.367,-.145,.092,.086)], "y")
    m.finish_part("Torso")
    for s in [-1,1]:
        side = "Left" if s < 0 else "Right"
        T("leather", [(s*.108,.884,.225),(s*.155,.786,.18),(s*.192,.67,-.045),(s*.192,.61,-.09)],
          [.088,.105,.082,.067], 26)
        m.finish_part(side+"Thigh")
        T("inset", [(s*.192,.651,-.072),(s*.19,.591,-.04),(s*.164,.502,.145),(s*.161,.443,.20)],
          [.076,.075,.059,.046], 24)
        T("welt", [(s*.237,.68,-.026),(s*.25,.635,-.062),(s*.236,.612,-.068)], [.024,.033,.021])
        T("dark", [(s*.166,.54,.112),(s*.169,.47,.176),(s*.167,.405,.206),(s*.173,.38,.164),
                   (s*.19,.375,.047)], [.061,.064,.06,.063,.048], 20)
        T("rim", [(s*.18,.353,.04),(s*.168,.35,.19),(s*.166,.37,.244)], [.049,.059,.048], 12,.46)
        for i in range(4):
            T("welt", [(s*.194,.51-i*.020,.146+i*.014),(s*.205,.50-i*.020,.156+i*.014),
                       (s*.193,.49-i*.020,.179+i*.014)], .0045, 6)
        m.finish_part(side+"Shin")
        T("leather", [(s*.161,1.262,-.052),(s*.215,1.234,-.048),(s*.262,1.113,-.053),
                      (s*.27,1.045,-.13)], [.087,.088,.066,.059], 24)
        T("welt", [(s*.19,1.29,-.014),(s*.218,1.257,.02),(s*.263,1.151,.008)], .005)
        for i in range(5):
            T("welt", [(s*.212,1.23-i*.012,.025),(s*.231,1.213-i*.012,.013)], .0028, 6)
        m.finish_part(side+"Arm")
        T("leather", [(s*.27,1.052,-.125),(s*.29,1.038,-.18),(s*.28,.974,-.284),
                      (s*.252,.921,-.395)], [.057,.062,.053,.042], 22)
        T("inset", [(s*.251,.934,-.373),(s*.248,.909,-.419),(s*.243,.894,-.456)], [.047,.054,.042])
        m.finish_part(side+"Forearm")
    L("lid", [(0,1.327,-.166,.084,.108),(0,1.366,-.172,.123,.143),
              (0,1.448,-.158,.148,.157),(0,1.539,-.148,.134,.146),
              (0,1.598,-.145,.09,.096),(0,1.62,-.147,.025,.033)], "y", n=48)
    for s in [-1,1]:
        T("visor", [(s*.093,1.412,-.274),(s*.131,1.426,-.227),(s*.145,1.435,-.173)],
          [.036,.039,.028], 16)
        T("welt", [(s*.107,1.545,-.116),(s*.087,1.562,-.071),(s*.061,1.548,-.018)], .007)
        T("rim", [(s*.126,1.484,-.091),(s*.105,1.475,-.046),(s*.077,1.461,-.014)], [.003,.005,.009])
        T("alloy", [(s*.086,1.455,-.019),(s*.057,1.451,-.004),(s*.025,1.452,.000)], .0027, 8)
    T("dark", [(-.103,1.397,-.055),(-.067,1.391,-.023),(0,1.388,-.009),
               (.067,1.391,-.023),(.103,1.397,-.055)], .009)
    m.finish_part("Helmet")
    # Lower the upper body over the tank; keep the wrists on the clip-ons.
    for _, _, parts in m.moving[first_rider_part:]:
        for p, normals, _ in (group for groups in parts.values() for group in groups):
            dy=np.maximum(0,p[:,1]-.86)
            p[:,2]-=dy*.47
            p[:,0]*=1+.1*np.clip(dy/.2,0,1)
            p[:,1]-=dy*.11
            normals[:,1]+=normals[:,2]*.47
            normals[:]/=np.maximum(1e-8,np.linalg.norm(normals,axis=1,keepdims=True))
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
