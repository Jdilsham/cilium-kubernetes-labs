#!/usr/bin/env bash

set -uo pipefail

NS="cilium-lab-03"
URL="http://backend-service"

if [[ "$(kubectl config current-context)" != "cilium-lab" ]]; then
    echo "Incorrect Kubernetes context"
    exit 1
fi

test_request() {

    local method="$1"
    local path="$2"

    shift 2

    echo "Testing $method $path $*"

    kubectl exec -n "$NS" client -- \
        curl -sS \
        --max-time 5 \
        -X "$method" \
        "$@" \
        -w "\nHTTP Status: %{http_code}\n" \
        "$URL$path"

    echo "--------------------------"
}

test_request GET /public
test_request POST /public
test_request GET /admin
test_request GET /health
test_request GET /admin -H "X-Role: admin"
test_request GET /admin -H "X-Role: user"
