# Lab 02 — Cilium Network Policies

## Overview

This lab demonstrates identity-based network security using
CiliumNetworkPolicy resources in a Kubernetes cluster.

It covers default network behavior, ingress restrictions,
Layer 3 and Layer 4 filtering, and network observability
using Hubble.

## Learning Objectives

- Understand default allow and default deny behavior.
- Implement label-based ingress policies.
- Restrict traffic using TCP ports.
- Monitor allowed and dropped network flows.
- Understand policy updates and removal.

## Environment

| Component | Configuration |
|-----------|---------------|
| Kubernetes | Minikube |
| Profile | cilium-lab |
| Namespace | cilium-lab-02 |
| CNI | Cilium |
| Backend | NGINX |
| Clients | curl |
| Observability | Hubble |

## Directory Structure

```text
lab-02-network-policies/
├── manifests/
│   ├── backend.yaml
│   ├── client.yaml
│   └── untrusted.yaml
├── policies/
│   ├── default-deny.yaml
│   ├── allow-client.yaml
│   └── allow-client-http.yaml
├── scripts/
│   └── test-connectivity.sh
└── README.md
```

## 1. Start the Cluster

```bash
minikube start -p cilium-lab
kubectl config use-context cilium-lab
```

## 2. Deploy Workloads

```bash
kubectl create namespace cilium-lab-02

kubectl apply -f manifests/

kubectl wait --for=condition=Ready pod \
  --all -n cilium-lab-02 --timeout=180s
```

## 3. Test Default Connectivity

```bash
bash scripts/test-connectivity.sh
```

## 4. Apply Default Deny

```bash
kubectl apply -f policies/default-deny.yaml
bash scripts/test-connectivity.sh
```

## 5. Apply Identity-Based Ingress Policy

```bash
kubectl apply -f policies/allow-client.yaml
bash scripts/test-connectivity.sh
```

## 6. Apply Layer 4 Policy

```bash
kubectl apply -f policies/allow-client-http.yaml
bash scripts/test-connectivity.sh
```

Each policy file represents a different configuration of
the same CiliumNetworkPolicy resource. Apply them individually.

## Expected Test Results

| Policy | Client | Untrusted |
|--------|--------|-----------|
| No policy | Allowed | Allowed |
| Default deny | Denied | Denied |
| Allow client | Allowed | Denied |
| Allow client TCP 80 | Allowed | Denied |
| Allow TCP 8080 while requesting 80 | Denied | Denied |
| Policy removed | Allowed | Allowed |

## 7. Network Observability

```bash
kubectl port-forward \
  -n kube-system svc/hubble-ui 12000:80
```

Open http://localhost:12000 and select cilium-lab-02.

## 8. Verify Policies

```bash
kubectl get cnp -n cilium-lab-02
kubectl get cep -n cilium-lab-02

kubectl describe cnp backend-access \
  -n cilium-lab-02
```

## 9. Remove Policy

```bash
kubectl delete cnp backend-access \
  -n cilium-lab-02
```

## Key Takeaways

- Security identities enable label-based access control.
- Ingress and egress are independently enforced.
- Layer 4 policies restrict ports and protocols.
- Hubble provides visibility into network policy decisions.
- Multiple applicable allow policies can provide additive access.

## Cleanup

```bash
kubectl delete namespace cilium-lab-02
```

## References

- [Cilium Documentation](https://docs.cilium.io/en/stable/)
- [Policy Enforcement](https://docs.cilium.io/en/stable/security/policy/intro/)
- [Layer 3 Policies](https://docs.cilium.io/en/stable/security/policy/layer3/)
- [Layer 4 Policies](https://docs.cilium.io/en/stable/security/policy/layer4/)