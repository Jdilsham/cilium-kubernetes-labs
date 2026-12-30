# Lab 01 — Cilium Endpoints and Security Identities

## Overview

This lab explores Cilium architecture, endpoint management,
identity-based security, and Pod-to-Pod communication
in a Kubernetes environment.

## Learning Objectives

- Understand Cilium Agent and Operator responsibilities.
- Explore Cilium Endpoints.
- Understand security identity allocation.
- Investigate label-based workload identification.
- Test Pod-to-Pod connectivity.
- Observe security identity behavior during Pod recreation.

## Prerequisites

- Docker
- Minikube
- kubectl
- Helm
- Kubernetes cluster with Cilium installed

## Directory Structure

```text
lab-01-endpoints/
├── backend.yaml
├── client.yaml
└── README.md
```

## Environment

| Component | Configuration |
|-----------|---------------|
| Cluster | cilium-lab |
| Namespace | cilium-lab-01 |
| CNI | Cilium |
| Backend | NGINX |
| Client | curl |
| Backend replicas | 2 |

## 1. Start the Cluster

```bash
minikube start -p cilium-lab
kubectl config use-context cilium-lab
```

## 2. Create Namespace

```bash
kubectl create namespace cilium-lab-01
```

## 3. Deploy Workloads

```bash
kubectl apply -f backend.yaml
kubectl apply -f client.yaml
```

## 4. Verify Resources

```bash
kubectl get pods -n cilium-lab-01 -o wide
kubectl get cep -n cilium-lab-01
kubectl get ciliumidentities
```

## 5. Test Connectivity

```bash
BACKEND_IP=$(kubectl get pod \
  -n cilium-lab-01 \
  -l app=backend \
  -o jsonpath='{.items[0].status.podIP}')

kubectl exec -n cilium-lab-01 client -- \
  curl -i "http://$BACKEND_IP"
```

Expected response: HTTP 200 OK.

## 6. Test Security Identity Persistence

Record the existing endpoint identities.

```bash
kubectl get cep -n cilium-lab-01
```

Delete one backend Pod.

```bash
POD=$(kubectl get pods \
  -n cilium-lab-01 \
  -l app=backend \
  -o jsonpath='{.items[0].metadata.name}')

kubectl delete pod "$POD" -n cilium-lab-01
```

Verify the replacement Pod.

```bash
kubectl rollout status deployment/backend \
  -n cilium-lab-01

kubectl get pods -n cilium-lab-01 -o wide
kubectl get cep -n cilium-lab-01
```

## Expected Observations

| Property | After Pod Recreation |
|----------|----------------------|
| Pod name | Changes |
| Pod IP | May change |
| Endpoint ID | May change |
| Security labels | Unchanged |
| Security identity | Normally unchanged |

## Key Takeaways

- Cilium uses security-relevant labels to identify workloads.
- Multiple endpoints can share the same security identity.
- Endpoint IDs identify individual endpoints locally.
- Identity-based security supports dynamic Kubernetes workloads.
- Network policies can remain effective across Pod recreation.

## Stop the Cluster

```bash
minikube stop -p cilium-lab
```

## References

- [Cilium Documentation](https://docs.cilium.io/en/stable/)
- [Cilium Architecture](https://docs.cilium.io/en/stable/overview/component-overview/)
- [Cilium Security](https://docs.cilium.io/en/stable/security/)