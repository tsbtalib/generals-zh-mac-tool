"""Add the 9 Zero Hour general AI slots to a custom map that only has the 3 original ones.
Usage: python fix_map_ai.py <file.map> [...]   (writes the map back uncompressed)
"""
import struct
import sys

import mapfile

GENERALS = ["AmericaAirForceGeneral", "AmericaLaserGeneral", "AmericaSuperWeaponGeneral",
            "ChinaTankGeneral", "ChinaNukeGeneral", "ChinaInfantryGeneral",
            "GLADemolitionGeneral", "GLAToxinGeneral", "GLAStealthGeneral"]


def w_dict(cf, items):
    out = struct.pack("<H", len(items))
    for key, t, val in items:
        out += struct.pack("<i", (cf.ids[key] << 8) | t)
        if t == 0:
            out += bytes([1 if val else 0])
        elif t == 3:
            b = val.encode("latin-1")
            out += struct.pack("<H", len(b)) + b
        else:
            raise ValueError(t)
    return out


def fix(path):
    d = mapfile.load(path)
    cf = mapfile.ChunkFile(d)
    for name, ver, a, b, h in cf.chunks(cf.first, len(d)):
        if name == "SidesList":
            break
    else:
        return "no SidesList"
    p = a
    ns = struct.unpack_from("<i", d, p)[0]; p += 4
    names = []
    for _ in range(ns):
        dd, p = cf.read_dict(p)
        bl = struct.unpack_from("<i", d, p)[0]; p += 4
        if bl:
            return "has build lists (not a plain skirmish map)"
        names.append(dd.get("playerName", ""))
    sides_end = p
    nt = struct.unpack_from("<i", d, p)[0]; p += 4
    for _ in range(nt):
        _, p = cf.read_dict(p)
    teams_end = p
    if "SkirmishAmerica" not in names:
        return "no skirmish slots"
    missing = [g for g in GENERALS if "Skirmish" + g not in names]
    if not missing:
        return "already ok"
    for k in ("playerName", "playerIsHuman", "playerDisplayName", "playerFaction", "playerAllies",
              "playerEnemies", "teamName", "teamOwner", "teamIsSingleton"):
        if k not in cf.ids:
            return f"missing key {k}"
    new_sides = b"".join(
        w_dict(cf, [("playerName", 3, "Skirmish" + g), ("playerIsHuman", 0, False),
                    ("playerDisplayName", 3, "Skirmish" + g), ("playerFaction", 3, "Faction" + g),
                    ("playerAllies", 3, ""), ("playerEnemies", 3, "")]) + struct.pack("<i", 0)
        for g in missing)
    new_teams = b"".join(
        w_dict(cf, [("teamName", 3, "teamSkirmish" + g), ("teamOwner", 3, "Skirmish" + g),
                    ("teamIsSingleton", 0, True)])
        for g in missing)
    # nested PlayerScriptsList: one ScriptList per side -> append empty ones
    rest = bytearray(d[teams_end:b])
    script_id = cf.ids["ScriptList"]
    out_rest = bytearray()
    for name, ver, a2, b2, h2 in cf.chunks(teams_end, b):
        chunk = bytearray(d[h2:b2])
        if name == "PlayerScriptsList":
            extra = b"".join(struct.pack("<IHi", script_id, 1, 0) for _ in missing)
            chunk += extra
            struct.pack_into("<i", chunk, 6, struct.unpack_from("<i", chunk, 6)[0] + len(extra))
        out_rest += chunk
    body = (struct.pack("<i", ns + len(missing)) + d[a + 4:sides_end] + new_sides
            + struct.pack("<i", nt + len(missing)) + d[sides_end + 4:teams_end] + new_teams + out_rest)
    header = bytearray(d[h:a])
    struct.pack_into("<i", header, 6, len(body))
    new = d[:h] + bytes(header) + body + d[b:]
    open(path, "wb").write(new)
    return f"added {len(missing)} general slots"


if __name__ == "__main__":
    for f in sys.argv[1:]:
        print(f, "->", fix(f))
