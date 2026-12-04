#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

scratch=$(mktemp -d)
trap 'rm -r "$scratch"' EXIT
swiftc -parse-as-library Sources/HaftalikPlan/{Models,Statistics}.swift \
    scripts/check-stats.swift -o "$scratch/check-stats"
"$scratch/check-stats"
