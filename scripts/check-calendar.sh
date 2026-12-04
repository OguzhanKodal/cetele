#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${HAFTALIK_PLAN_DATA:-}" || ! -f "$HAFTALIK_PLAN_DATA" ]]; then
    echo "HAFTALIK_PLAN_DATA, eski bir data.json dosyasının test kopyasını göstermeli." >&2
    exit 1
fi

scratch=$(mktemp -d)
trap 'rm -r "$scratch"' EXIT
swiftc -parse-as-library Sources/HaftalikPlan/{Models,Store,CalendarProvider}.swift \
    scripts/check-calendar.swift -o "$scratch/check-calendar"
"$scratch/check-calendar"
