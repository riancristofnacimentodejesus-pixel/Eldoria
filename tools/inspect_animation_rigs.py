#!/usr/bin/env python3
"""Inspect GLB skin rigs and animation tracks before retargeting."""
import argparse
import json
import pathlib
import struct
import sys
import zipfile


def read_glb(path: pathlib.Path):
    data = path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise ValueError(f"Invalid GLB header: {path}")
    version, total = struct.unpack_from("<II", data, 4)
    if version != 2 or total > len(data):
        raise ValueError(f"Unsupported or truncated GLB: {path}")
    json_length, chunk_type = struct.unpack_from("<II", data, 12)
    if chunk_type != 0x4E4F534A:
        raise ValueError(f"Missing JSON chunk: {path}")
    doc = json.loads(data[20:20 + json_length])
    nodes = doc.get("nodes", [])
    skins = []
    for skin in doc.get("skins", []):
        joints = skin.get("joints", [])
        skins.append([nodes[i].get("name", f"joint_{i}") for i in joints])
    clips = [a.get("name", f"animation_{i}") for i, a in enumerate(doc.get("animations", []))]
    return doc, skins, clips


def norm(name):
    return "".join(c.lower() for c in name if c.isalnum())


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--models", nargs="+", required=True)
    parser.add_argument("--animations-zip", required=True)
    args = parser.parse_args()

    models = {}
    for item in args.models:
        path = pathlib.Path(item)
        doc, skins, clips = read_glb(path)
        joints = set(skins[0]) if skins else set()
        models[path.stem] = joints
        print(f"MODEL {path.name}: meshes={len(doc.get('meshes', []))}, skins={len(skins)}, joints={len(joints)}, clips={len(clips)}")
        accessors = doc.get("accessors", [])
        for node_index, node in enumerate(doc.get("nodes", [])):
            if "mesh" not in node:
                continue
            mesh_index = node["mesh"]
            print(f"  MESH_NODE[{node_index}] name={node.get('name', '<unnamed>')} mesh={mesh_index} skin={node.get('skin', 'none')} translation={node.get('translation', [0, 0, 0])}")
            for primitive_index, primitive in enumerate(doc.get("meshes", [])[mesh_index].get("primitives", [])):
                position_accessor = primitive.get("attributes", {}).get("POSITION")
                if position_accessor is not None and position_accessor < len(accessors):
                    accessor = accessors[position_accessor]
                    print(f"    PRIMITIVE[{primitive_index}] vertices={accessor.get('count', 0)} bounds_min={accessor.get('min', 'unknown')} bounds_max={accessor.get('max', 'unknown')}")
        if skins:
            print("  JOINTS:", ", ".join(skins[0]))
        else:
            print("  STATUS: no skin/skeleton found; skeletal retargeting cannot be applied to this model as-is")

    archive = pathlib.Path(args.animations_zip)
    extracted = pathlib.Path("/tmp/eldoria_kinemiq_glb")
    extracted.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as zf:
        zf.extractall(extracted)
    animation_files = sorted(extracted.rglob("*.glb"))
    if not animation_files:
        raise SystemExit("No GLB files found in the CC0 animation archive")

    print(f"ANIMATION_ARCHIVE: {len(animation_files)} GLB files")
    best_sources = []
    for path in animation_files:
        doc, skins, clips = read_glb(path)
        if not skins:
            continue
        source_joints = set(skins[0])
        best_sources.append((path, source_joints, clips))
    if not best_sources:
        raise SystemExit("No animation GLB with a skin/skeleton found in the archive")

    for model_name, target_joints in models.items():
        if not target_joints:
            continue
        ranked = []
        target_norm = {norm(n) for n in target_joints}
        for path, source_joints, clips in best_sources:
            source_norm = {norm(n) for n in source_joints}
            shared = target_norm & source_norm
            ranked.append((len(shared), path, source_joints, clips, shared))
        ranked.sort(key=lambda x: x[0], reverse=True)
        count, path, source_joints, clips, shared = ranked[0]
        ratio = count / max(1, len(target_norm))
        print(f"BEST_MATCH {model_name}: {path.name}; shared_bones={count}/{len(target_norm)} ({ratio:.1%}); clips={len(clips)}")
        print("  MATCHED:", ", ".join(sorted(shared)))
        print("  SOURCE_JOINTS:", ", ".join(source_joints))
        print("  CLIPS:", ", ".join(clips))

    print("Inspection complete. Bone-name overlap is diagnostic only; rest-pose and hierarchy compatibility still require validation in Godot.")
    return 0


if __name__ == "__main__":
    sys.exit(main())