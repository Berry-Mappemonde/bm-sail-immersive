#!/usr/bin/env bash
# Copy baked data into the Godot project (res://data). Run after bake_weather.py.
# Flat schema-v1 files stay at godot/data/weather-*.json. Schema v2 files stay at
# godot/data/<leg-id>/weather-*.json, matching data/baked/<leg-id>/.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p godot/data
cp data/baked/weather-*.json godot/data/
shopt -s nullglob
for dir in data/baked/*/; do
  name=$(basename "$dir")
  files=("$dir"weather-*.json)
  if [ ${#files[@]} -gt 0 ]; then
    mkdir -p "godot/data/$name"
    cp "${files[@]}" "godot/data/$name/"
  fi
done
cp data/polar/cruising-cat-46-estimate.csv godot/data/cruising-cat-46-estimate.txt; cp data/leg-larochelle-60nm.json godot/data/
# PICO-43 route and stop catalogue (tools/make_routes.py).
cp data/routes-naviguide.json godot/data/
ls -la godot/data
