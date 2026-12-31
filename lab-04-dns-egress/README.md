# Lab 04 — DNS and FQDN-based egress with Cilium

Can a Pod resolve a hostname and still fail to connect? This exercise separates name resolution, TCP connectivity and HTTPS responses. It changes only the lab client in a dedicated namespace.

## Requirements

- Minikube profile and kubectl context `cilium-lab`, Cilium with DNS proxy support and normal policy enforcement, and a healthy CoreDNS with label `k8s-app=kube-dns` in `kube-system`.
- Direct outbound IPv4 HTTPS access to api.github.com and example.com, without a mandatory proxy. These public requests send no credentials. Hubble UI is optional.
- Bash and kubectl on the host. The Pod provides Python and its standard library.

## Prepare

Run these commands from the directory containing this README. Use a fresh lab namespace. If it already exists, review its contents before proceeding. Do not apply the entire policies directory together.

```bash
minikube start -p cilium-lab
kubectl config use-context cilium-lab
kubectl -n kube-system get pods -l k8s-app=kube-dns --show-labels
kubectl create namespace cilium-lab-04
kubectl apply -f manifests/client.yaml
kubectl -n cilium-lab-04 wait --for=condition=Ready pod/client --timeout=180s
kubectl -n cilium-lab-04 get cep
bash scripts/test.sh baseline
```

Both hosts must return an HTTP status before continuing. The test makes a fresh absolute DNS query for each site, connects to the first returned IPv4 address, and uses the original hostname for certificate verification and HTTP. Redirects are not followed. Any HTTP status counts as a reached server.

## Run one stage at a time

Wait for enforcement after each change and repeat the test if results are still converging. The test reports a mismatch with a nonzero exit code. Use `bash scripts/test.sh observe` to see results without scoring.

### 1. Isolate just the client

```bash
kubectl apply -f policies/01-isolate.yaml
bash scripts/test.sh isolate
```

A standard Kubernetes NetworkPolicy selects the client for egress and grants no outbound permissions. DNS fails first, so the test skips HTTPS. Other applicable allow policies can still grant access.

### 2. Allow DNS through CoreDNS

```bash
kubectl apply -f policies/02-dns.yaml
kubectl -n cilium-lab-04 get cnp client-egress -o jsonpath='{.status.conditions}'
bash scripts/test.sh dns
```

The DNS rule permits all query names only through the selected DNS endpoints on port 53. Both lookups should work. The client has no permission to open external TCP connections yet.

### 3. Allow the GitHub API on TCP 443

```bash
diff -u policies/02-dns.yaml policies/03-https.yaml
kubectl apply -f policies/03-https.yaml
bash scripts/test.sh https
```

The diff is intentional. Cilium learns IP addresses from intercepted DNS responses. The FQDN rule permits connections to matching addresses on TCP 443. The probe should reach GitHub, while example.com resolves but fails at TCP.

### 4. Restrict DNS questions as well

```bash
diff -u policies/03-https.yaml policies/04-strict.yaml
kubectl apply -f policies/04-strict.yaml
bash scripts/test.sh strict
```

The exact DNS name rule now excludes example.com, so its test stops before the TCP attempt. Even internal Kubernetes service names are excluded for this client. Files 02–04 replace the same CiliumNetworkPolicy. The isolation policy stays active.

## Expected observations

| Stage | api.github.com | example.com |
|---|---|---|
| baseline | HTTP response | HTTP response |
| isolate | DNS fails | DNS fails |
| dns | TCP fails after DNS | TCP fails after DNS |
| https | HTTP response | TCP fails after DNS |
| strict | HTTP response | DNS fails |

These are expected outcomes for distinct IPs in an isolated lab. FQDN rules select IPs, so shared addresses can produce different results. DNS TTL, minimum cache settings and active connections affect how long old addresses remain usable. This exercise does not filter HTTPS paths, authenticate users or enforce server hostname at the TLS layer.

## Observe and diagnose

```bash
kubectl -n kube-system port-forward svc/hubble-ui 12000:80
```

Open http://localhost:12000, choose cilium-lab-04 and repeat a test in another terminal. Compare DNS requests and responses with TCP flows to port 443. A DNS refusal and a dropped TCP SYN are different observations. An HTTP 403 from an external API still proves the HTTPS exchange completed if the server was reached directly.

```bash
kubectl -n cilium-lab-04 get pod client --show-labels
kubectl -n cilium-lab-04 get networkpolicy,cnp
kubectl -n cilium-lab-04 get cnp client-egress -o yaml
kubectl get ccnp
kubectl -n cilium-lab-04 exec client -- cat /etc/resolv.conf
kubectl -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg fqdn cache list
```

If DNS still fails in stage 2, check CoreDNS labels, readiness and the resolver used by the Pod. A node-local resolver may need a different selector. Cache entries alone cannot prove the client has permission. Follow the flow verdict and policy status. If baseline fails, resolve general DNS, internet or TLS problems before interpreting negative tests.

## Reset or remove

Remove only the two lab policies to rerun the baseline. Stop the port-forward with Ctrl+C.

```bash
kubectl --context=cilium-lab -n cilium-lab-04 delete cnp client-egress --ignore-not-found
kubectl --context=cilium-lab -n cilium-lab-04 delete networkpolicy isolate-client --ignore-not-found
bash scripts/test.sh baseline
```

Optional cleanup deletes the entire lab namespace. Use it only if all its resources belong to this exercise.

```bash
kubectl --context=cilium-lab delete namespace cilium-lab-04
```

## References

- [Cilium DNS-based egress](https://docs.cilium.io/en/stable/security/dns/)
- [Cilium DNS proxy rules](https://docs.cilium.io/en/stable/security/policy/layer7/)
- [Kubernetes NetworkPolicy](https://kubernetes.io/docs/concepts/services-networking/network-policies/)
