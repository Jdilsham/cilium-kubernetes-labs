# Lab 05 — Troubleshoot Kubernetes traffic with Hubble

A small API and two clients let you tell a DNS failure, a denied TCP connection, an Envoy HTTP refusal and an application error apart. All requests stay inside Minikube. Only image pulls, the optional CLI installation and optional chart downloads need external access.

## Requirements

- Linux, Bash, kubectl and the single-node Minikube profile and context `cilium-lab`.
- Cilium with the L7 proxy, Hubble and Relay enabled. Hubble UI is useful but optional.
- CoreDNS in kube-system with label k8s-app=kube-dns, default cluster.local suffix, IPv4 and direct Pod DNS. A NodeLocal DNSCache setup needs a different DNS policy.
- Use a fresh namespace named cilium-lab-05. If it already exists, check that it belongs to this exercise and use the reset section before repeating.
- The manifests are for a local learning environment. The unprotected /admin URL serves only a constant demo string. The Pod images use public registries. No credentials are needed.

## 1. Prepare

Run from the folder containing this README. Keep the same cluster context throughout.

```bash
minikube start -p cilium-lab
kubectl config use-context cilium-lab
kubectl -n kube-system get pods -l k8s-app=kube-dns --show-labels
kubectl -n kube-system get svc hubble-relay hubble-ui
kubectl -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg status
export PATH="$HOME/.local/bin:$PATH"
bash scripts/install-hubble.sh
hubble status -P
```

The installer keeps an existing CLI or downloads the official stable Hubble CLI for Linux amd64/arm64, checks the published SHA-256 checksum and installs it in ~/.local/bin. Add the PATH line in each shell where needed. No sudo required.

The -P flag starts temporary port forwarding to Relay. Expect a healthy connection and one connected node. If you already run a manual forward to 4245, leave off -P and use the existing connection. Use only one -P command at a time.

## 2. Baseline

```bash
kubectl create namespace cilium-lab-05
kubectl apply -f manifests/workloads.yaml
kubectl -n cilium-lab-05 wait --for=condition=Ready pods --all --timeout=180s
kubectl -n cilium-lab-05 get pods,svc,cep
bash scripts/traffic.sh baseline
```

The intentional /error route returns 503 even before policies. The missing Service must fail to resolve. The script prints HTTP status followed by curl exit code. It deliberately leaves curl's fail-on-HTTP-error option off so a 403 or 503 shows as an HTTP response. A CHECK line indicates unexpected behavior. A MATCH line confirms a symptom, not the cause.

## 3. Enable DNS and HTTP visibility

Read the two policies before applying them. The DNS egress policy selects only client. It allows DNS through CoreDNS and plain TCP to api port 80. The API ingress policy allows only client and directs HTTP through Envoy for GET /public and GET /error. Guest has no corresponding allow rule. The policies affect different endpoints and are intended to coexist.

```bash
cat policies/*.yaml
kubectl apply -f policies/
kubectl -n cilium-lab-05 get cnp
kubectl -n cilium-lab-05 get cnp -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.conditions}{"\n"}{end}'
```

If a Valid condition is False, inspect the message and correct the policy first. Give Cilium time to update the endpoints. The API Pod uses a TCP readiness probe to avoid adding HTTP log entries.

## 4. Follow and compare

In terminal A, start a live view.

```bash
hubble observe -P --namespace cilium-lab-05 --follow
```

In terminal B, run the following from this folder. Specify the context explicitly when switching terminals.

```bash
kubectl --context=cilium-lab -n cilium-lab-05 logs -f api --tail=0
```

In terminal C, run the test from this folder.

```bash
bash scripts/traffic.sh policy
```

| Source and path | Baseline | With policies | Evidence to look for |
|---|---|---|---|
| client GET /public | 200/0 | 200/0 | HTTP request and a new API access log |
| client GET /admin | 200/0 | 403/0 | HTTP denial and no new /admin log |
| client GET /error | 503/0 | 503/0 | New API access log showing 503 |
| client to missing-api | 000/6 | 000/6 | Missing DNS name, usually NXDOMAIN |
| guest GET /public | 200/0 | 000/28 or 000/7 | Drop reason on guest to api TCP 80 |

A timeout or failed connection by itself does not prove a policy drop. A 403 can also come from an application. Correlate the source, time, path, flow verdict and the new backend log lines. Only the first request should produce a new /public log after enforcement. Old baseline entries are why the log command uses --tail=0.

## 5. Filter recent events

Stop the live view with Ctrl+C before reusing -P. Hubble retains a finite rolling history. Rerun the traffic script if the events have expired. The DNS filter looks at the client Pod in both directions.

```bash
hubble observe -P --pod cilium-lab-05/client --protocol dns --since 2m
hubble observe -P --namespace cilium-lab-05 --protocol http --since 2m
hubble observe -P --from-pod cilium-lab-05/guest --verdict DROPPED --since 2m
hubble observe -P --namespace cilium-lab-05 --protocol http --last 3 -o json
```

For the map, run the next command in a separate terminal, open http://localhost:12000 and select cilium-lab-05. Repeat the test. The UI and CLI are clients of Relay. The application does not send its traffic through Relay.

```bash
kubectl --context=cilium-lab -n kube-system port-forward svc/hubble-ui 12000:80
```

## 6. Optional Prometheus exercise

See [the metrics guide](metrics/README.md). The core lab does not change the Cilium Helm release.

## Troubleshooting

| Symptom | Check |
|---|---|
| No connected nodes | Inspect Relay and Cilium status, and check port 4245. |
| No L7 events | Confirm both CNPs are valid, L7 is enabled, and generate new requests after applying policies. |
| All client requests fail to resolve | Check CoreDNS Pod labels and the resolver in the client's /etc/resolv.conf. |
| Admin still returns 200 | Inspect the API label, policy status and any additional allow policies. |
| Public returns 503 | Check API readiness, Service EndpointSlices and upstream connectivity. Only /error is meant to return 503. |
| Guest timeout without a policy drop | Check DNS, TCP connectivity and recent flow coverage before assigning a cause. |

```bash
kubectl -n cilium-lab-05 get cnp,networkpolicy,cep,endpointslices
kubectl -n cilium-lab-05 exec client -- cat /etc/resolv.conf
kubectl -n cilium-lab-05 get pods --show-labels
kubectl get ccnp
```

## Reset and cleanup

Stop watches and port forwards with Ctrl+C. Remove only these two policies and confirm that the original results return.

```bash
kubectl --context=cilium-lab delete -f policies/ --ignore-not-found
bash scripts/traffic.sh baseline
```

To keep all remaining resources, stop Minikube with `minikube stop -p cilium-lab`. Optional permanent cleanup of this lab only, after verifying the namespace contents:

```bash
kubectl --context=cilium-lab delete namespace cilium-lab-05
```

## References

- [Hubble CLI and Relay](https://docs.cilium.io/en/stable/observability/hubble/setup/)
- [Inspecting network flows](https://docs.cilium.io/en/stable/observability/hubble/hubble-cli/)
- [Layer 7 policy](https://docs.cilium.io/en/stable/security/policy/layer7/)
- [Monitoring and metrics](https://docs.cilium.io/en/stable/observability/metrics/)
