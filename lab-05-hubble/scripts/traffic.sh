#!/usr/bin/env bash
set -euo pipefail
stage=${1:-policy}
case "$stage" in
  baseline) admin=200; guest=200 ;;
  policy) admin=403; guest=blocked ;;
  *) echo "Usage: bash scripts/traffic.sh baseline|policy" >&2; exit 2 ;;
esac
ns=cilium-lab-05
k=(kubectl --context=cilium-lab -n "$ns")
failed=0
check() {
  local pod="$1" url="$2" expected="$3" result rc=0
  # Run curl inside the Pod. Keep kubectl errors distinct from curl failures.
  result=$("${k[@]}" exec "$pod" -- sh -c '
    code=$(curl --noproxy "*" -4 -s -o /dev/null -w "%{http_code}" --connect-timeout 3 --max-time 6 "$1")
    rc=$?
    printf "%s/%s" "$code" "$rc"
  ' sh "$url") || rc=$?
  if ((rc)); then echo "kubectl failed for $pod" >&2; return 2; fi
  local mark=CHECK
  case "$expected:$result" in
    200:200/0|403:403/0|503:503/0|missing:000/6|blocked:000/28|blocked:000/7) mark=MATCH ;;
    *) failed=1 ;;
  esac
  printf "%-6s %-7s %-26s %s (HTTP/curl)\n" "$mark" "$pod" "$url" "$result"
}
check client http://api/public 200
check client http://api/admin "$admin"
check client http://api/error 503
check client http://missing-api.cilium-lab-05.svc.cluster.local./public missing
check guest http://api/public "$guest"
echo 'A match describes the symptom. Check Hubble and NGINX logs to identify its cause.'
exit "$failed"
