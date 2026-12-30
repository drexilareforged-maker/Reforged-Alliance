#!/usr/bin/env python3
# Writes the empty model of M28AI's five helper units: a valid .scm file with one bone and nothing to see. Our own work, MIT.
#   py -3.12 tools/empty_scm.py [folder of the mod]     default: mods/M28AI-Reforged of this tree
#
# The layout is the one our loaders read (src/sim/skeleton.cpp FromScm, render/models.cpp LoadScm): "MODL", 11 ints (version 5,
# bone offset, weighted bones, vertex offset, extra vertex offset, vertices, index offset, indices, info offset, info length,
# bones), then the bone names, the bones (108 bytes: inverse rest matrix, place, rotation w x y z, name offset, parent, two unused),
# the vertices (68 bytes) and the 16-bit indices. LoadScm refuses a file without a vertex or without an index, so there is one
# triangle whose three corners are one point: it covers no pixel.
import os, struct, sys

UNITS = ('MAI2806', 'MAI2820', 'MAI2822', 'MAI2824', 'MAI2826')


def padded(data, tag, to):
    """data, filled up to a multiple of `to` with the tag of the block that follows (as the format marks its blocks)"""
    fill = -(len(data) + 4) % to
    return data + b'\xc5' * fill + tag


def empty_scm():
    out = b'\0' * 48
    out = padded(out, b'NAME', 16)
    name_at = len(out)
    out += b'root\0'
    out = padded(out, b'SKEL', 16)
    bone_at = len(out)
    out += struct.pack('<16f', 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
    out += struct.pack('<3f4f', 0, 0, 0, 1, 0, 0, 0) + struct.pack('<4i', name_at, -1, 0, 0)
    out = padded(out, b'VTXL', 16)
    vertex_at = len(out)
    # place, normal, tangent, binormal (unit vectors: a shader may divide by their length), two texture places, four bone numbers
    vertex = struct.pack('<3f3f3f3f2f2f4B', 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0)
    assert len(vertex) == 68
    out += vertex * 3
    out = padded(out, b'TRIS', 16)
    index_at = len(out)
    out += struct.pack('<3H', 0, 1, 2)
    head = b'MODL' + struct.pack('<11i', 5, bone_at, 1, vertex_at, 0, 3, index_at, 3, 0, 0, 1)
    return head + out[48:]


def main():
    mod = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'mods', 'M28AI-Reforged')
    data = empty_scm()
    for unit in UNITS:
        folder = os.path.join(mod, 'units', unit)
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, unit + '_lod0.scm'), 'wb') as f:
            f.write(data)
    print(f'{len(UNITS)} files of {len(data)} bytes')


if __name__ == '__main__':
    main()
