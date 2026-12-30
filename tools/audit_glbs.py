#!/usr/bin/env python3
import json
import os
import struct
import sys
from pathlib import Path

MODELS_DIR = Path("assets/models")
HARD_MAX_MB = 25.0
WARN_MAX_MB = 4.0
WARN_MAX_TRIS = 15000
WARN_MAX_VERTS = 65535
WARN_MAX_MATS = 4
WARN_MAX_TEX = 1024

def is_pot(n: int) -> bool:
    return n > 0 and (n & (n - 1)) == 0

def img_dims(mime: str, data: bytes):
    try:
        if mime == "image/png" or data.startswith(b"\x89PNG\r\n\x1a\n"):
            if len(data) >= 24:
                return struct.unpack(">II", data[16:24])
        if mime == "image/jpeg" or data.startswith(b"\xff\xd8"):
            i = 2
            n = len(data)
            while i < n:
                if data[i] != 0xFF:
                    break
                while i < n and data[i] == 0xFF:
                    i += 1
                if i >= n:
                    break
                m = data[i]
                i += 1
                if m in (0xD8, 0xD9, 0x01) or (0xD0 <= m <= 0xD7):
                    continue
                if i + 2 > n:
                    break
                seg_len = struct.unpack(">H", data[i:i + 2])[0]
                if seg_len < 2 or i + seg_len > n:
                    break
                if m in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                    h, w = struct.unpack(">HH", data[i + 3:i + 7])
                    return (w, h)
                i += seg_len
    except Exception:
        pass
    return None

def eye():
    return [[1.0 if i == j else 0.0 for j in range(4)] for i in range(4)]

def mul(a, c):
    return [[sum(a[i][k] * c[k][j] for k in range(4)) for j in range(4)] for i in range(4)]

def nmat(n):
    if "matrix" in n:
        v = n["matrix"]
        return [[v[c * 4 + r] for c in range(4)] for r in range(4)]
    tx, ty, tz = n.get("translation", [0.0, 0.0, 0.0])
    x, y, z, w = n.get("rotation", [0.0, 0.0, 0.0, 1.0])
    sx, sy, sz = n.get("scale", [1.0, 1.0, 1.0])
    return [
        [(1 - 2 * (y*y + z*z)) * sx, 2 * (x*y - w*z) * sy,       2 * (x*z + w*y) * sz,       tx],
        [2 * (x*y + w*z) * sx,       (1 - 2 * (x*x + z*z)) * sy, 2 * (y*z - w*x) * sz,       ty],
        [2 * (x*z - w*y) * sx,       2 * (y*z + w*x) * sy,       (1 - 2 * (x*x + y*y)) * sz, tz],
        [0.0,                        0.0,                        0.0,                        1.0],
    ]

def xf_pt(m, p):
    x, y, z = p
    return (
        m[0][0]*x + m[0][1]*y + m[0][2]*z + m[0][3],
        m[1][0]*x + m[1][1]*y + m[1][2]*z + m[1][3],
        m[2][0]*x + m[2][1]*y + m[2][2]*z + m[2][3],
    )

def audit_one(path: Path):
    errors, warns = [], []
    size_mb = path.stat().st_size / (1024 * 1024)
    raw = path.read_bytes()
    if len(raw) < 20:
        return {"file": path.name, "mb": size_mb, "tris": 0, "mats": 0, "max_tex": "?", "min_y": "?", "errors": ["Truncated GLB"], "warns": []}
    magic, ver, _ = struct.unpack_from("<4sII", raw, 0)
    if magic != b"glTF" or ver != 2:
        return {"file": path.name, "mb": size_mb, "tris": 0, "mats": 0, "max_tex": "?", "min_y": "?", "errors": [f"Not glTF 2.0 ({magic!r}, v{ver})"], "warns": []}
    jlen, jtype = struct.unpack_from("<I4s", raw, 12)
    if jtype != b"JSON" or 20 + jlen > len(raw):
        return {"file": path.name, "mb": size_mb, "tris": 0, "mats": 0, "max_tex": "?", "min_y": "?", "errors": ["Corrupt JSON chunk"], "warns": []}
    g = json.loads(raw[20:20 + jlen].decode("utf-8"))

    buf = b""
    bpos = 20 + jlen
    if bpos + 8 <= len(raw):
        blen, btype = struct.unpack_from("<I4s", raw, bpos)
        if btype == b"BIN\x00" and bpos + 8 + blen <= len(raw):
            buf = raw[bpos + 8:bpos + 8 + blen]

    exts = set(g.get("extensionsUsed", [])) | set(g.get("extensionsRequired", []))
    if "KHR_draco_mesh_compression" in exts:
        errors.append("Uses KHR_draco_mesh_compression (rejected by stock Godot)")
    if "EXT_meshopt_compression" in exts:
        errors.append("Uses EXT_meshopt_compression (rejected by stock Godot)")
    if size_mb > HARD_MAX_MB:
        errors.append(f"File {size_mb:.2f} MB > {HARD_MAX_MB:.0f} MB hard cap")
    elif size_mb > WARN_MAX_MB:
        warns.append(f"File {size_mb:.2f} MB > {WARN_MAX_MB:.0f} MB target")

    acc = g.get("accessors", [])
    bvs = g.get("bufferViews", [])
    meshes = g.get("meshes", [])
    nodes = g.get("nodes", [])
    mats = g.get("materials", [])

    tris = 0
    over_65k = 0
    non_unit_scale = False
    min_y = None

    def walk(ni, pm):
        nonlocal tris, over_65k, non_unit_scale, min_y
        n = nodes[ni]
        sc = n.get("scale")
        if sc and any(abs(v - 1.0) > 1e-3 for v in sc):
            non_unit_scale = True
        wm = mul(pm, nmat(n))
        if "mesh" in n and n["mesh"] < len(meshes):
            m = meshes[n["mesh"]]
            for pr in m.get("primitives", []):
                attrs = pr.get("attributes", {})
                if "POSITION" not in attrs:
                    continue
                pos = acc[attrs["POSITION"]]
                vcount = pos.get("count", 0)
                if vcount > WARN_MAX_VERTS:
                    over_65k += 1
                icount = acc[pr["indices"]].get("count", 0) if "indices" in pr else vcount
                tris += icount // 3
                if "min" in pos and "max" in pos:
                    lo, hi = pos["min"], pos["max"]
                    for mask in range(8):
                        pt = (lo[0] if mask & 1 else hi[0], lo[1] if mask & 2 else hi[1], lo[2] if mask & 4 else hi[2])
                        wy = xf_pt(wm, pt)[1]
                        min_y = wy if min_y is None else min(min_y, wy)
        for ch in n.get("children", []):
            walk(ch, wm)

    scenes = g.get("scenes", [])
    if scenes:
        roots = scenes[g.get("scene", 0)].get("nodes", [])
    else:
        child_ids = {c for n in nodes for c in n.get("children", [])}
        roots = [i for i in range(len(nodes)) if i not in child_ids]
    for r in roots:
        walk(r, eye())

    if tris > WARN_MAX_TRIS:
        warns.append(f"{tris:,} tris (> {WARN_MAX_TRIS:,})")
    if over_65k:
        warns.append(f"{over_65k} prim(s) > {WARN_MAX_VERTS:,} verts (32-bit indices)")
    if len(mats) > WARN_MAX_MATS:
        warns.append(f"{len(mats)} mats (> {WARN_MAX_MATS})")
    if non_unit_scale:
        warns.append("Unapplied node scale != 1.0")
    if min_y is not None and abs(min_y) > 0.05:
        warns.append(f"minY={min_y:.2f}m (pivot not flush at 0.0)")

    glossy = 0
    for mat in mats:
        pbr = mat.get("pbrMetallicRoughness", {})
        if pbr.get("metallicFactor", 1.0) > 0.2 and "metallicRoughnessTexture" not in pbr:
            glossy += 1
        elif pbr.get("roughnessFactor", 1.0) < 0.55 and "metallicRoughnessTexture" not in pbr:
            glossy += 1
    if glossy:
        warns.append(f"{glossy} mat(s) glossy/metallic default")

    max_dim = 0
    npot = 0
    unknown_img = 0
    for im in g.get("images", []):
        if "bufferView" in im and buf:
            bv = bvs[im["bufferView"]]
            off = bv.get("byteOffset", 0)
            blob = buf[off:off + bv["byteLength"]]
            dims = img_dims(im.get("mimeType", ""), blob)
            if dims:
                w, h = dims
                max_dim = max(max_dim, w, h)
                if not (is_pot(w) and is_pot(h)):
                    npot += 1
            else:
                unknown_img += 1
    if max_dim > WARN_MAX_TEX:
        warns.append(f"Max texture {max_dim}px (> {WARN_MAX_TEX}px)")
    if npot:
        warns.append(f"{npot} NPOT texture(s)")
    tex_str = f"{max_dim}px" if max_dim else ("?" if unknown_img else "none")
    miny_str = f"{min_y:.2f}m" if min_y is not None else "?"
    return {
        "file": path.name,
        "mb": size_mb,
        "tris": tris,
        "mats": len(mats),
        "max_tex": tex_str,
        "min_y": miny_str,
        "errors": errors,
        "warns": warns,
    }

def main():
    if not MODELS_DIR.exists():
        print("No assets/models/ directory found; skipping.")
        return 0
    files = sorted(MODELS_DIR.glob("*.glb"))
    if not files:
        print("No .glb files found in assets/models/.")
        return 0

    rows = [audit_one(p) for p in files]
    lines = [
        "### GLB Asset QA Report",
        "",
        "| File | Size | Tris | Mats | Max Tex | minY | Status |",
        "| :--- | ---: | ---: | ---: | ---: | ---: | :--- |",
    ]
    failed = 0
    for r in rows:
        if r["errors"]:
            failed += 1
            status = "FAIL: " + "; ".join(r["errors"])
            print(f"::error file=assets/models/{r['file']}::{'; '.join(r['errors'])}")
        elif r["warns"]:
            status = "WARN: " + "; ".join(r["warns"])
            print(f"::warning file=assets/models/{r['file']}::{'; '.join(r['warns'])}")
        else:
            status = "OK"
        lines.append(f"| `{r['file']}` | {r['mb']:.2f} MB | {r['tris']:,} | {r['mats']} | {r['max_tex']} | {r['min_y']} | {status} |")

    report = "\n".join(lines) + "\n"
    print(report)
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as sf:
            sf.write(report)
    if failed:
        print(f"GLB QA failed: {failed} file(s) violated hard blockers.")
        return 1
    return 0

if __name__ == "__main__":
    sys.exit(main())
