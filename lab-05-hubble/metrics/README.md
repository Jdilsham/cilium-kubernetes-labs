# Optional extension — Hubble metrics in Prometheus

Use this only in the single-node lab. The flow exercise works without it. All commands assume the lab root as the current directory.

## Check the exporter

```bash
kubectl --context=cilium-lab -n kube-system get svc hubble-metrics
```

If the Service exists, skip the Helm section. The example assumes the standard unencrypted metrics endpoint on port 9965. A TLS-enabled exporter needs matching Prometheus TLS settings.

## Optional Helm change if the exporter is absent

This changes the cluster-wide Cilium release and may restart agents. Only use it on the lab if you installed Cilium through Helm as release cilium in kube-system with the static metrics exporter disabled. Skip it for a managed cluster or a dynamic exporter. Record the existing release revision for rollback. Keep the installed chart version and review the current values.

```bash
helm --kube-context cilium-lab -n kube-system history cilium
helm --kube-context cilium-lab -n kube-system get values cilium
helm repo add cilium https://helm.cilium.io/
helm repo update cilium
```

Run this in Bash if you decide to enable the exporter. It stops if it cannot read a supported chart version.

```bash
(
  set -euo pipefail
  version=$(helm --kube-context cilium-lab -n kube-system list -f '^cilium$' -o json |
    python3 -c 'import sys,json,re; print(re.fullmatch(r"cilium-(1[.]20[.][0-9]+)",json.load(sys.stdin)[0]["chart"]).group(1))')
  helm --kube-context cilium-lab -n kube-system upgrade cilium cilium/cilium \
    --version "$version" --reuse-values \
    --set 'hubble.metrics.enabled={dns,drop,flow,httpV2}' --wait --timeout 10m
)
kubectl --context=cilium-lab -n kube-system rollout status ds/cilium
```

This example is scoped to Cilium 1.20.x. For a different release consult the matching chart documentation. If you changed the release and want to undo it, verify there are no intervening releases and replace PREVIOUS_REVISION with the revision you recorded:

```bash
helm --kube-context cilium-lab -n kube-system rollback cilium PREVIOUS_REVISION --wait
```

## Scrape and query

After enabling the exporter, keep this running in one terminal. It forwards to one agent, sufficient for a single-node lab.

```bash
kubectl --context=cilium-lab -n kube-system port-forward svc/hubble-metrics 9965:9965
```

In a second terminal use the locally installed Prometheus binary if available. The private temporary data directory stays outside your repository.

```bash
curl -fsS http://127.0.0.1:9965/metrics | grep '^hubble_' | head
prometheus --config.file=metrics/prometheus.yml \
  --storage.tsdb.path="$(mktemp -d)" --web.listen-address=127.0.0.1:9095
```

Open http://127.0.0.1:9095 and query `up{job="hubble-lab05"}`. A value of 1 means the scrape is working. With the lab policies active, run the traffic test again. After a few scrapes, list the available series using `count by (__name__) ({job="hubble-lab05", __name__=~"hubble_.+"})`. If the drop counter is present, try `sum(increase(hubble_drop_total{job="hubble-lab05"}[2m]))`.

Counters cover the agent, including other namespaces. Retransmissions can produce several events from one failed request. The increase function estimates the change across a time range. Use the flow filters for per-Pod evidence. Stop the local Prometheus process and port forward with Ctrl+C when done.

[Monitoring and metrics](https://docs.cilium.io/en/stable/observability/metrics/) · [Prometheus getting started](https://prometheus.io/docs/prometheus/latest/getting_started/)
