#!/usr/bin/env bash
set -euo pipefail
n=${1:-12}
[[ "$n" =~ ^([1-9]|[1-9][0-9]|100)$ ]] || { echo 'Use 1 to 100 connections.' >&2; exit 2; }
k=(kubectl --context=cilium-kpr -n cilium-lab-06)
"${k[@]}" rollout status deployment/web --timeout=180s
"${k[@]}" wait --for=condition=Ready pod/client --timeout=180s
vip=$("${k[@]}" get svc web -o jsonpath='{.spec.clusterIP}')
port=$("${k[@]}" get svc web -o jsonpath='{.spec.ports[0].nodePort}')
node=$(minikube ip -p cilium-kpr)
[[ -n "$vip" && -n "$port" && -n "$node" ]] || exit 1
names=$("${k[@]}" get pods -l app=web -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}')
echo "ClusterIP $vip:80 | NodePort $node:$port | targetPort 8080"
for addr in "$vip:80" "web:80" "$node:$port"; do
  reply=$("${k[@]}" exec client -- wget -T 5 -qO- "http://$addr/")
  grep -Fxq "$reply" <<<"$names" || { echo "Unexpected backend: $reply" >&2; exit 1; }
  echo "PASS: $addr -> $reply"
done
echo "Backend counts from $n fresh TCP connections via $vip:80"
results=$("${k[@]}" exec client -- sh -ec '
  i=0
  while [ "$i" -lt "$1" ]; do
    wget -T 5 -qO- "http://$2:80/"
    i=$((i+1))
  done
' sh "$n" "$vip")
[[ $(wc -l <<<"$results") -eq "$n" ]] || { echo 'Unexpected reply count' >&2; exit 1; }
while IFS= read -r reply; do
  grep -Fxq "$reply" <<<"$names" || { echo "Unknown backend: $reply" >&2; exit 1; }
done <<< "$results"
sort <<< "$results" | uniq -c
echo 'No exact split required. The NodePort check above originates inside the cluster.'
