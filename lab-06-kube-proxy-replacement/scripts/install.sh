#!/usr/bin/env bash
# Fresh cilium-kpr profile only. Does not remove or replace anything.
set -euo pipefail
cd "$(dirname "$0")/.."
profile=cilium-kpr
k=(kubectl --context="$profile")
h=(helm --kube-context "$profile")
version=1.20.6
die() { echo "STOP: $*" >&2; exit 1; }
[[ "$("${k[@]}" get nodes -o name)" == "node/$profile" ]] || die "Expected a single Minikube node named $profile."
ds=$("${k[@]}" -n kube-system get daemonsets -o name)
[[ -z "$ds" ]] || die "Not an empty kube-system DaemonSet list. Inspect the cluster before installation: $ds"
pods=$("${k[@]}" -n kube-system get pods -l k8s-app=kube-proxy -o name)
[[ -z "$pods" ]] || die "kube-proxy is present."
release=$("${h[@]}" list -n kube-system --all --filter '^cilium$' -q)
[[ -z "$release" ]] || die "Cilium Helm release exists. Use verify.sh or inspect helm status."
# Use the internal endpoint published for the Kubernetes service, never the host's Docker port.
api_host=$("${k[@]}" -n default get endpointslices -l kubernetes.io/service-name=kubernetes -o jsonpath='{.items[0].endpoints[0].addresses[0]}')
api_port=$("${k[@]}" -n default get endpointslices -l kubernetes.io/service-name=kubernetes -o jsonpath='{.items[0].ports[0].port}')
node_ip=$(minikube ip -p "$profile")
[[ "$api_host" == "$node_ip" && "$api_port" == 8443 ]] || die "API endpoint $api_host:$api_port differs from $node_ip:8443. Check the profile and API settings."
echo "Using direct API endpoint $api_host:$api_port and Cilium $version"
chart="oci://quay.io/cilium/charts/cilium"
if [[ "${1:-}" == repo ]]; then chart=cilium/cilium; elif [[ -n "${1:-}" ]]; then die "Usage: bash scripts/install.sh [repo]"; fi
"${h[@]}" install cilium "$chart" --version "$version" -n kube-system \
  -f values.yaml --set-string "k8sServiceHost=$api_host" --set "k8sServicePort=$api_port" \
  --wait --timeout 10m
"${k[@]}" wait --for=condition=Ready nodes --all --timeout=180s
"${k[@]}" -n kube-system rollout status deploy/coredns --timeout=180s
