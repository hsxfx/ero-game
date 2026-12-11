extends "res://tests/pack_walk.gd"
## Kept so existing commands keep working: the pack-agnostic walker now lives in
## runtime/tests/pack_walk.gd and CI runs it on every pack. Copy this file into runtime/ and run
## godot --headless --path . -s res://ch01_walk.gd -- --pack=<dir> [--walks=N] [--ending-flag=<flag>]
