#!/usr/bin/env bash
set -euo pipefail
k=(kubectl --context=cilium-kpr)
lab=("${k[@]}" -n cilium-lab-06)
agent=("${k[@]}" -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg)
vip=$("${lab[@]}" get svc web -o jsonpath='{.spec.clusterIP}')
port=$("${lab[@]}" get svc web -o jsonpath='{.spec.ports[0].nodePort}')
"${lab[@]}" get svc web
"${lab[@]}" get pods -l app=web -o wide
"${lab[@]}" get endpointslices -l kubernetes.io/service-name=web -o wide
echo "Find $vip:80, :$port and backend addresses on :8080 in the following two views."
echo 'Cilium service list'
"${agent[@]}" service list
echo 'BPF load balancer maps'
"${agent[@]}" bpf lb list
