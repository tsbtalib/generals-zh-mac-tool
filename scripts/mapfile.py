"""Read / write Generals Zero Hour .map files (EAR/RefPack compressed "CkMp" chunk files).

Used to find maps whose embedded skirmish AI scripts only cover the original three
factions (made with the original Generals WorldBuilder). Zero Hour then skips its own
SkirmishScripts.scb, so every general (Superweapon, Air Force, Toxin...) stays idle.
"""
import struct


# ---------------------------------------------------------------- RefPack
def refpack_decode(src: bytes) -> bytes:
    i = 0
    flags = src[0]
    if src[1] != 0xFB:
        raise ValueError("not refpack")
    i = 2
    if flags & 0x01:                      # compressed size present
        i += 4 if flags & 0x80 else 3
    n = 4 if flags & 0x80 else 3
    size = int.from_bytes(src[i:i + n], "big")
    i += n
    out = bytearray()
    while i < len(src):
        b0 = src[i]
        if b0 < 0x80:
            b1 = src[i + 1]; i += 2
            plain, length, dist = b0 & 3, ((b0 >> 2) & 7) + 3, ((b0 & 0x60) << 3) + b1 + 1
        elif b0 < 0xC0:
            b1, b2 = src[i + 1], src[i + 2]; i += 3
            plain, length, dist = b1 >> 6, (b0 & 0x3F) + 4, ((b1 & 0x3F) << 8) + b2 + 1
        elif b0 < 0xE0:
            b1, b2, b3 = src[i + 1], src[i + 2], src[i + 3]; i += 4
            plain, length, dist = b0 & 3, ((b0 & 0x0C) << 6) + b3 + 5, ((b0 & 0x10) << 12) + (b1 << 8) + b2 + 1
        elif b0 < 0xFC:
            plain, length, dist = ((b0 & 0x1F) << 2) + 4, 0, 0; i += 1
        else:
            plain, length, dist = b0 & 3, 0, 0; i += 1
            out += src[i:i + plain]
            break
        out += src[i:i + plain]; i += plain
        for _ in range(length):
            out.append(out[-dist])
    if len(out) != size:
        raise ValueError(f"refpack size {len(out)} != {size}")
    return bytes(out)


def load(path):
    data = open(path, "rb").read()
    if data[:4] == b"EAR\0":
        return refpack_decode(data[8:])
    return data


# ---------------------------------------------------------------- chunks
class ChunkFile:
    def __init__(self, data: bytes):
        assert data[:4] == b"CkMp", "not a CkMp file"
        self.data = data
        n = struct.unpack_from("<i", data, 4)[0]
        p = 8
        self.names = {}
        for _ in range(n):
            ln = data[p]; p += 1
            name = data[p:p + ln].decode("latin-1"); p += ln
            cid = struct.unpack_from("<I", data, p)[0]; p += 4
            self.names[cid] = name
        self.first = p
        self.ids = {v: k for k, v in self.names.items()}

    def chunks(self, start, end):
        """(name, version, data_start, data_end, header_start) for chunks in [start, end)."""
        p = start
        while p + 10 <= end:
            cid, ver, size = struct.unpack_from("<IHi", self.data, p)
            yield self.names.get(cid, f"?{cid}"), ver, p + 10, p + 10 + size, p
            p += 10 + size

    # Dict: u16 count, then (int key<<8|type, value)
    def read_dict(self, p):
        cnt = struct.unpack_from("<H", self.data, p)[0]; p += 2
        d = {}
        for _ in range(cnt):
            kt = struct.unpack_from("<i", self.data, p)[0]; p += 4
            t, key = kt & 0xFF, self.names.get((kt >> 8) & 0xFFFFFF, "?")
            if t == 0:   v = bool(self.data[p]); p += 1
            elif t == 1: v = struct.unpack_from("<i", self.data, p)[0]; p += 4
            elif t == 2: v = struct.unpack_from("<f", self.data, p)[0]; p += 4
            elif t == 3:
                ln = struct.unpack_from("<H", self.data, p)[0]; p += 2
                v = self.data[p:p + ln].decode("latin-1"); p += ln
            elif t == 4:
                ln = struct.unpack_from("<H", self.data, p)[0]; p += 2
                v = self.data[p:p + 2 * ln].decode("utf-16-le"); p += 2 * ln
            else:
                raise ValueError(f"dict type {t}")
            d[key] = v
        return d, p
