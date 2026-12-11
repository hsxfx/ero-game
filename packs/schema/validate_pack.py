#!/usr/bin/env python3
"""Structural validation of content-pack JSON files against content-pack.schema.json.

Usage: python3 packs/schema/validate_pack.py <pack_dir_or_json> [...]
Semantic checks (cross-references, adult/consent/PC constraints) run in the Godot
runtime validator; see runtime/scripts/pack/pack_validator.gd and runtime tests.
"""
import glob
import json
import os
import sys

import jsonschema

SCHEMA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "content-pack.schema.json")


def files_for(target):
    if os.path.isdir(target):
        return sorted(glob.glob(os.path.join(target, "*.json")))
    return [target]


def main(argv):
    schema = json.load(open(SCHEMA, encoding="utf-8"))
    jsonschema.Draft202012Validator.check_schema(schema)
    validator = jsonschema.Draft202012Validator(schema)
    bad = 0
    for target in argv or ["runtime/packs"]:
        targets = [target]
        if os.path.isdir(target) and not os.path.exists(os.path.join(target, "manifest.json")):
            targets = sorted(d for d in glob.glob(os.path.join(target, "*")) if os.path.isdir(d))
        for t in targets:
            for f in files_for(t):
                errors = list(validator.iter_errors(json.load(open(f, encoding="utf-8"))))
                for e in errors[:20]:
                    print(f"{f}: {e.json_path}: {e.message[:200]}")
                bad += len(errors)
                print(f"{'ok  ' if not errors else 'FAIL'} {f}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
