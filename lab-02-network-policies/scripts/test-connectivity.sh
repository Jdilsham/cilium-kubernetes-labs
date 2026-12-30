#!/usr/bin/env bash

set -uo pipefail

NAMESPACE="cilium-lab-02"

if [[ "$(kubectl config current-context)" != "cilium-lab" ]]; then
    echo "Incorrect Kubernetes context"
    exit 1
fi

for POD in client untrusted
do
    echo "Testing: $POD -> backend-service"

    if kubectl exec -n "$NAMESPACE" "$POD" -- \
        curl -fsS \
        --connect-timeout 3 \
        --max-time 5 \
        -o /dev/null \
        -w "HTTP Status: %{http_code}\n" \
        http://backend-service
    then
        echo "RESULT: SUCCESS"
    else
        echo "RESULT: FAILED"
    fi

    echo
done
