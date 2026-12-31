#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
kubectl --context=cilium-lab -n cilium-lab-04 exec -i client -- \
  python -u - "${1:-observe}" < scripts/probe.py
