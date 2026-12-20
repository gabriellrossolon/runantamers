"""Add a rest skeleton and skin to the decimated SparkTamers GLBs."""
from pathlib import Path
import struct
import json
import numpy as np

PIVOTS = {
    "Bloomback": dict(Crown=(0,.41,-.29), Quills=(0,.38,.045), Foot=(.205,.2,-.17), Rear=(.205,.2,.11)),
    "Runebark": dict(Crown=(0,.61,-.15), Arm=(.29,.44,-.16), Rear=(.25,.33,.27)),
    "Shroom": dict(Crown=(0,.49,0), Arm=(.205,.32,-.04), Foot=(.14,.17,-.04)),
    "Mossy": dict(Crown=(0,.69,0), Foot=(.26,.16,-.23), Rear=(.26,.16,.23)),
    "Grumble": dict(Crown=(0,.54,0), Arm=(.255,.63,0), Foot=(.13,.32,0)),
    "Bark": dict(Crown=(0,.59,0), Foot=(.155,.24,-.21), Rear=(.155,.24,.21)),
    "Sylvar": dict(Crown=(0,.48,-.19), Foot=(.09,.31,-.25), Rear=(.09,.31,.09), Tail=(0,.36,.19)),
    # Amethyst Moon Guardian: lua, mangas do manto e cauda espectral.
    "Void": dict(Crown=(0,.8,0), Sleeve=(.24,.42,0), Tail=(0,.28,0)),
    # Evoluções (Config/Evolution): "<Espécie>_<Estágio>".
    "Mossy_Jovem": dict(Crown=(0,.62,-.1), Foot=(.22,.15,-.27), Rear=(.22,.15,.2), Tail=(0,.32,.36)),
    # Leafwarden (Mossy Adulto): cabeça na frente, 4 patas grossas e a copa de árvore nas costas (osso Tail).
    "Mossy_Adulto": dict(Crown=(0,.5,-.22), Foot=(.25,.22,-.34), Rear=(.25,.22,.25), Tail=(0,.58,.22)),
}


def ramp(lo, hi, x):
    u = min(1, max(0, (x-lo)/(hi-lo)))
    return u*u*(3-2*u)


def influence(name, point):
    x, y, z = point
    side = "R" if x > 0 else "L"
    x = abs(x)
    if name == "Bloomback":
        # Paws flank the belly. Keep the muzzle and the flower cap on separate bones.
        if y < .255 and x > .09 and -.32 < z < .24:
            foot = ramp(.09,.17,x) * (1-ramp(.09,.255,y))
            return ("Foot" if z < -.03 else "Rear")+side, foot
        if z < -.23 and x < .3 and y < .69:
            return "Crown", ramp(.23,.34,-z)*ramp(.21,.34,y)*(1-ramp(.54,.69,y))*(1-ramp(.205,.3,x))
        return "Quills", ramp(.28,.56,y)*(1-ramp(.16,.34,-z))
    if name == "Runebark":
        if y < .49 and z > .095:
            return "Rear"+side, (1-ramp(.17,.44,y))*ramp(.095,.21,z)
        if y < .52 and x > .11:
            return "Arm"+side, (1-ramp(.23,.52,y))*ramp(.11,.22,x)*(1-ramp(-.04,.12,z))
        return "Crown", ramp(.48,.76,y)*(1-ramp(.04,.31,z))
    if name == "Grumble":
        if y < .34 and x < .218+.09*(1-ramp(.07,.18,y)):
            return "Foot"+side, 1-ramp(.16,.34,y)
        if x > .18 and y < .76:
            edge = .215+.038*ramp(.37,.65,y)+.05*(1-ramp(.08,.16,y))
            return "Arm"+side, ramp(edge,edge+.035,x)*ramp(.075,.105,y)*(1-ramp(.56,.76,y))
        return "Crown", ramp(.44,.63,y)*(1-ramp(.16,.24,x))
    if name == "Sylvar":
        if z > .19 and y > .24:
            return "Tail", ramp(.19,.36,z)
        if y < .33:
            return ("Foot" if z < -.085 else "Rear")+side, 1-ramp(.13,.33,y)
        return "Crown", ramp(.37,.59,y)
    if name == "Bark":
        if y < .25:
            return ("Foot" if z < 0 else "Rear")+side, 1-ramp(.08,.25,y)
        return "Crown", ramp(.55,.73,y)
    if name == "Mossy_Adulto":
        if y < .27 and x > .1:
            return ("Foot" if z < -.05 else "Rear")+side, 1-ramp(.13,.27,y)
        if z > .02 and y > .55:
            return "Tail", ramp(.55,.72,y)*ramp(.02,.14,z)
        return "Crown", ramp(.14,.26,-z)*ramp(.28,.4,y)
    if name == "Mossy_Jovem":
        if z > .33 and y > .2:
            return "Tail", ramp(.33,.43,z)
        if y < .2 and x > .08:
            return ("Foot" if z < -.03 else "Rear")+side, 1-ramp(.08,.2,y)
        return "Crown", ramp(.66,.8,y)
    if name == "Void":
        if x > .19 and y < .47:
            return "Sleeve"+side, ramp(.19,.31,x)*(1-ramp(.34,.47,y))
        if y < .29:
            return "Tail", 1-ramp(.14,.29,y)
        return "Crown", ramp(.77,.815,y)
    if name == "Shroom":
        if x > .205 and y < .39:
            return "Arm"+side, ramp(.205,.28,x)*(1-ramp(.29,.39,y))
        if y < .18:
            return "Foot"+side, 1-ramp(.07,.18,y)
        return "Crown", ramp(.4,.61,y)
    if y < .19:
        return ("Foot" if z < 0 else "Rear")+side, (1-ramp(.065,.19,y))*ramp(.06,.17,x)*ramp(.015,.11,abs(z))
    return "Crown", ramp(.64,.79,y)


def rig(path):
    name = path.stem
    raw = path.read_bytes()
    n = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20+n])
    data = bytearray(raw[28+n:])
    attrs = doc["meshes"][0]["primitives"][0]["attributes"]
    pos = doc["accessors"][attrs["POSITION"]]
    start = doc["bufferViews"][pos["bufferView"]].get("byteOffset",0)+pos.get("byteOffset",0)
    verts = np.frombuffer(data, "<f4", pos["count"]*3, start).reshape(-1,3).copy()
    # Roblox rotates the imported GLB 180 degrees around Y.
    extent = np.ptp(verts, axis=0)*[-1,1,-1]
    base = (verts.min(0)+verts.max(0))/2 - extent*[0,.5,0]
    anchors = {"PoseRoot": np.zeros(3)}
    for key, (x,y,z) in PIVOTS[name].items():
        if x:
            anchors[key+"L"] = base+extent*[-x,y,z]
            anchors[key+"R"] = base+extent*[x,y,z]
        else:
            anchors[key] = base+extent*[0,y,z]
    ids = list(range(1,len(anchors)+1))
    doc["nodes"][0].update(name="Body", skin=0)
    doc["scenes"][0]["nodes"].append(1)
    inverse = np.tile(np.eye(4,dtype="<f4"), (len(ids),1,1))
    for i,(joint,v) in enumerate(anchors.items()):
        doc["nodes"].append(dict(name=joint, translation=v.tolist()))
        inverse[i,3,:3] = -v
    doc["nodes"][1]["children"] = ids[1:]
    joints = np.zeros((len(verts),4),dtype="<u2")
    weights = np.zeros_like(joints,dtype="<f4")
    for i, point in enumerate((verts-base)/extent):
        joint, weight = influence(name, point)
        joints[i,1] = list(anchors).index(joint)
        weights[i,:2] = 1-weight,weight
    assert np.allclose(weights.sum(axis=1),1)
    assert set(joints[weights>.5]) == set(range(len(ids)))

    def add(array, kind, fmt):
        doc["bufferViews"].append(dict(buffer=0, byteOffset=len(data), byteLength=array.nbytes))
        data.extend(array.tobytes())
        doc["accessors"].append(dict(bufferView=len(doc["bufferViews"])-1, componentType=fmt,
                                     count=len(array), type=kind))
        return len(doc["accessors"])-1

    attrs["JOINTS_0"] = add(joints,"VEC4",5123)
    attrs["WEIGHTS_0"] = add(weights,"VEC4",5126)
    doc["skins"] = [dict(joints=ids, skeleton=1, inverseBindMatrices=add(inverse,"MAT4",5126))]
    doc["buffers"][0]["byteLength"] = len(data)
    header = json.dumps(doc,separators=(",",":")).encode()
    header += b" "*(-len(header)%4)
    dest = path.parent.parent/"rigged"/path.name
    dest.parent.mkdir(exist_ok=True)
    dest.write_bytes(struct.pack("<4sIII4s", b"glTF",2,28+len(header)+len(data),len(header),b"JSON")
                     +header+struct.pack("<I4s",len(data),b"BIN\0")+data)
    print(dest, len(ids), "bones")


if __name__ == "__main__":
    import sys
    for species in sys.argv[1:] or PIVOTS:
        rig(Path("assets/creatures/roblox")/(species+".glb"))
