#!/usr/bin/env bash
set -euo pipefail
k=(kubectl --context=cilium-kpr -n kube-system)
ds=$("${k[@]}" get ds kube-proxy --ignore-not-found -o name)
pods=$("${k[@]}" get pods -l k8s-app=kube-proxy -o name)
if [[ -n "$ds$pods" ]]; then echo "Unexpected kube-proxy resource: $ds $pods" >&2; exit 1; fi
echo 'PASS: no kube-proxy DaemonSet or standard kube-proxy Pods.'
"${k[@]}" rollout status ds/cilium --timeout=180s
agent=("${k[@]}" exec ds/cilium -c cilium-agent -- cilium-dbg)
brief=$("${agent[@]}" status)
detail=$("${agent[@]}" status --verbose)
echo "$brief"
echo "$detail" | grep -E 'Socket LB:|NodePort:|ClusterIP:|Backend Selection:|Devices:' || true
grep -Eiq 'KubeProxyReplacement:[[:space:]]+True' <<< "$brief" || { echo 'Check kubeProxyReplacement and agent logs.' >&2; exit 1; }
echo 'PASS: agent reports KubeProxyReplacement True.'
if ! grep -Eiq 'Socket LB:[[:space:]]+Enabled' <<< "$detail"; then
  echo 'Inspect cilium-dbg status --verbose before assuming socket LB is active.' >&2
fi
