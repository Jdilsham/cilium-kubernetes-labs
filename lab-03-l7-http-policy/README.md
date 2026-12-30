# Lab 03 — Layer 7 HTTP Security with Cilium and Envoy

## Overview

This lab demonstrates application-layer network security
using CiliumNetworkPolicy and Envoy Proxy.

It extends Layer 3 and Layer 4 security concepts by
implementing HTTP method, path and header-based
access restrictions.

## Learning Objectives

- Understand Cilium and Envoy integration.
- Implement HTTP method-based filtering.
- Restrict access to specific HTTP paths.
- Implement HTTP header-based access control.
- Observe Layer 7 traffic using Hubble.
- Compare Layer 4 and Layer 7 policy enforcement.

## Architecture

Client → Cilium eBPF → Envoy → NGINX Backend

## Environment

| Component | Configuration |
|-----------|---------------|
| Cluster | Minikube |
| Profile | cilium-lab |
| Namespace | cilium-lab-03 |
| CNI | Cilium |
| L7 Proxy | Envoy |
| Backend | NGINX |
| Client | curl |
| Observability | Hubble |

## Directory Structure

```text
lab-03-l7-http-policy/
├── manifests/
│   ├── backend.yaml
│   └── client.yaml
├── policies/
│   ├── 01-method.yaml
│   ├── 02-path.yaml
│   └── 03-header.yaml
├── scripts/
│   └── test-http.sh
└── README.md
```

## 1. Start Cluster

```bash
minikube start -p cilium-lab
kubectl config use-context cilium-lab
```

## 2. Deploy Application

```bash
kubectl create namespace cilium-lab-03

kubectl apply -f manifests/

kubectl wait --for=condition=Ready pod \
  --all -n cilium-lab-03 --timeout=180s
```

## 3. Baseline Testing

```bash
bash scripts/test-http.sh
```

## 4. HTTP Method-Based Policy

```bash
kubectl apply -f policies/01-method.yaml
bash scripts/test-http.sh
```

## 5. HTTP Path-Based Policy

```bash
kubectl apply -f policies/02-path.yaml
bash scripts/test-http.sh
```

## 6. HTTP Header-Based Policy

```bash
kubectl apply -f policies/03-header.yaml
bash scripts/test-http.sh
```

All three files update the same CiliumNetworkPolicy
resource. Apply them individually in the specified order.

## Expected Test Results

| Request | Baseline | Method | Path | Header |
|---------|----------|--------|------|--------|
| GET /public | 200 | 200 | 200 | 200 |
| POST /public | 200 | 403 | 403 | 403 |
| GET /health | 200 | 200 | 200 | 200 |
| GET /admin | 200 | 200 | 403 | 403 |
| GET /admin with admin header | 200 | 200 | 403 | 200 |
| GET /admin with user header | 200 | 200 | 403 | 403 |

## 7. Hubble Observability

```bash
kubectl port-forward \
  -n kube-system svc/hubble-ui 12000:80
```

Open http://localhost:12000 and select cilium-lab-03.

## 8. Verify Backend Logs

```bash
kubectl logs -n cilium-lab-03 \
  deployment/backend -f
```

## 9. Verify Policy Status

```bash
kubectl get cnp -n cilium-lab-03

kubectl describe cnp backend-l7-policy \
  -n cilium-lab-03
```

## Security Considerations

The X-Role header is used solely to demonstrate HTTP
header matching. Client-controlled headers must not be
trusted as proof of identity in production systems.

Production deployments require appropriate authentication,
authorization and trusted identity propagation.

## Key Takeaways

- Cilium integrates eBPF with Envoy for L7 enforcement.
- HTTP methods, paths and headers can be restricted.
- L7 policy violations can generate HTTP 403 responses.
- Requests rejected by Envoy do not reach the backend.
- Hubble provides application-layer traffic visibility.

## Cleanup

```bash
kubectl delete namespace cilium-lab-03
```

## References

- [Cilium Documentation](https://docs.cilium.io/en/stable/)
- [Layer 7 Policies](https://docs.cilium.io/en/stable/security/policy/layer7/)
- [Hubble](https://docs.cilium.io/en/stable/observability/hubble/)
