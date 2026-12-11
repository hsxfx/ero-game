#!/usr/bin/env python3
"""Structural validation of content-pack JSON files against content-pack.schema.json.

Usage: python3 packs/schema/validate_pack.py <pack_dir_or_json> [...]
A pack directory also validates art/art_slots.json and audio/audio_slots.json.
Semantic checks (cross-references, adult/consent/PC constraints) run in the Godot
runtime validator; see runtime/scripts/pack/pack_validator.gd and runtime tests.
"""
import glob
import json
import os
import sys

import jsonschema

HERE = os.path.dirname(os.path.abspath(__file__))
SCHEMA = os.path.join(HERE, "content-pack.schema.json")
ART_SCHEMA = os.path.join(HERE, "art-slots.schema.json")
AUDIO_SCHEMA = os.path.join(HERE, "audio-slots.schema.json")


def files_for(target):
    if os.path.isdir(target):
        return sorted(glob.glob(os.path.join(target, "*.json"))) + sorted(glob.glob(os.path.join(target, "art", "art_slots.json"))) + sorted(glob.glob(os.path.join(target, "audio", "audio_slots.json")))
    return [target]


def validator_for(path, pack_v, art_v, audio_v):
    name = os.path.basename(path)
    return art_v if name == "art_slots.json" else audio_v if name == "audio_slots.json" else pack_v


def main(argv):
    schema = json.load(open(SCHEMA, encoding="utf-8"))
    jsonschema.Draft202012Validator.check_schema(schema)
    validator = jsonschema.Draft202012Validator(schema)
    art_schema = json.load(open(ART_SCHEMA, encoding="utf-8"))
    jsonschema.Draft202012Validator.check_schema(art_schema)
    art_validator = jsonschema.Draft202012Validator(art_schema)
    audio_schema = json.load(open(AUDIO_SCHEMA, encoding="utf-8"))
    jsonschema.Draft202012Validator.check_schema(audio_schema)
    audio_validator = jsonschema.Draft202012Validator(audio_schema)
    bad = 0
    for target in argv or ["runtime/packs"]:
        targets = [target]
        if os.path.isdir(target) and not os.path.exists(os.path.join(target, "manifest.json")) and not os.path.isdir(os.path.join(target, "art")):
            targets = sorted(d for d in glob.glob(os.path.join(target, "*")) if os.path.isdir(d) and os.path.basename(d) != "schema")
        for t in targets:
            for f in files_for(t):
                v = validator_for(f, validator, art_validator, audio_validator)
                errors = list(v.iter_errors(json.load(open(f, encoding="utf-8"))))
                for e in errors[:20]:
                    print(f"{f}: {e.json_path}: {e.message[:200]}")
                bad += len(errors)
                print(f"{'ok  ' if not errors else 'FAIL'} {f}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
