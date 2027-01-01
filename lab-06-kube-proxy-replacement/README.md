# Lab 06 — Kubernetes Services without kube-proxy

**Question:** Can a Service keep the same ClusterIP, select new backends and serve NodePort traffic when kube-proxy was never installed? This experiment checks Kubernetes state, Cilium's service table, kernel load-balancer maps and actual HTTP responses.

## Scope and prerequisites

Use a fresh, disposable single-node Minikube profile named `cilium-kpr`. Leave the original `cilium-lab` intact. The scripts always address the new profile explicitly. They never remove kube-proxy from an existing cluster.

- Ubuntu with a modern Linux kernel supporting eBPF cgroup hooks, local Docker Engine, Minikube with kubeadm, kubectl, Bash and Helm 3.8+ or Helm 4.
- Suggested lab resources are 2 CPUs and 4096 MiB RAM. Run one profile at a time on a small host.
- Kubernetes v1.34.0 matches the earlier labs. Cilium chart 1.20.6 is pinned for this exercise. Use isolated local clusters for this training setup. The chart, Cilium images and busybox:1.36.1 need to be reachable or cached.
- The example Pod pool is 10.244.0.0/16. If that overlaps a network reachable from your host, choose an unused private pool in values.yaml **before** installation.
- Run commands from the folder containing this README. Only the first section refers to the older profile.

## 1. Optional comparison with the original cluster

If cilium-lab is already running, inspect it before stopping. If stopped, skip this section.

```bash
minikube profile list
kubectl --context=cilium-lab -n kube-system get ds kube-proxy
kubectl --context=cilium-lab -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg status
minikube -p cilium-lab ssh -- 'sudo iptables-save -t nat | grep KUBE-SVC | head'
minikube stop -p cilium-lab
```

The iptables command is read-only. kube-proxy in iptables mode watches Services and EndpointSlices and programs kernel rules. It does not proxy every payload in user space. Empty output is inconclusive because the mode or iptables backend can differ. Cilium can already handle some ClusterIP traffic with full replacement disabled.

## 2. Create the isolated profile once

Check `minikube profile list`. If cilium-kpr is an existing successful Lab 06 profile, use the resume instructions. If the name belongs to another cluster, do not modify it. The startup flags below are for fresh profiles only.

```bash
docker info >/dev/null
minikube start -p cilium-kpr \
  --driver=docker --cpus=2 --memory=4096 \
  --kubernetes-version=v1.34.0 --apiserver-port=8443 \
  --network-plugin=cni --cni=false \
  --extra-config=kubeadm.skip-phases=addon/kube-proxy \
  --wait=apiserver
kubectl config use-context cilium-kpr
kubectl --context=cilium-kpr -n kube-system get ds
kubectl --context=cilium-kpr -n default get endpointslices -l kubernetes.io/service-name=kubernetes -o wide
minikube ip -p cilium-kpr
```

No kube-proxy DaemonSet should exist. A NotReady node or pending CoreDNS can occur until Cilium sets up networking. The API server must respond. The API EndpointSlice address should equal the Minikube node IP and the port should be 8443. If your Minikube build reports an unknown legacy --network-plugin flag, omit just that flag while retaining --cni=false and the kubeadm skip phase.

## 3. Bootstrap Cilium and verify

```bash
cat values.yaml
bash scripts/install.sh
bash scripts/verify.sh
```

The installer checks the profile, existing DaemonSets and release state. It reads the internal API address and port from the default Kubernetes EndpointSlice. A Docker host's loopback API port can differ from the endpoint a node can reach. The installer passes k8sServiceHost and k8sServicePort to Helm to avoid needing the Kubernetes virtual IP during bootstrap. No separate Hubble Relay or UI is required.

For the traditional Helm repository instead of OCI, use this only before any release has been created:

```bash
helm repo add cilium https://helm.cilium.io/
helm repo update cilium
bash scripts/install.sh repo
```

Verify no kube-proxy DaemonSet or standard Pods, KubeProxyReplacement True, a healthy node, CoreDNS readiness and the Socket LB line. TCP socket load balancing can select a backend at connect time. It is distinct from an HTTP reverse proxy choosing a backend for each request.

## 4. Deploy a web server and a client

```bash
kubectl --context=cilium-kpr create namespace cilium-lab-06
kubectl --context=cilium-kpr apply -f manifests/demo.yaml
bash scripts/test.sh 12
bash scripts/maps.sh
```

Both roles use the same BusyBox image. Each server writes its own hostname to index.html. The NodePort Service also has a ClusterIP. Kubernetes allocates a free NodePort automatically. The script checks a direct ClusterIP, the Service DNS name and NodeIP:NodePort from the client Pod. Each response must match a web Pod name. Each sample creates a fresh wget process and TCP connection. Counts are illustrative. Random selection does not guarantee equal counts or every backend appearing in a short sample.

| Observation | Evidence |
|---|---|
| Desired Service | web port 80, targetPort 8080 and an allocated nodePort |
| Kubernetes backends | Ready Pod addresses from the web EndpointSlice |
| Cilium service table | ClusterIP:80 and NodePort frontends with Pod IPs on 8080 |
| Kernel maps | Corresponding frontend and backend entries from cilium-dbg bpf lb list |
| Runtime | HTTP response body contains the serving Pod name |

Inspect Socket LB, protocol support and device selection directly:

```bash
kubectl --context=cilium-kpr -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg status --verbose
```

### Independent host-side NodePort test

On native Linux with a routable Minikube Docker bridge:

```bash
NODE_IP=$(minikube ip -p cilium-kpr)
NODE_PORT=$(kubectl --context=cilium-kpr -n cilium-lab-06 get svc web -o jsonpath='{.spec.ports[0].nodePort}')
curl --noproxy '*' -fsS --max-time 5 "http://$NODE_IP:$NODE_PORT/"
```

Docker Desktop or a VM may hide the node IP. If only the host test fails, compare host routing, firewall and Cilium's selected devices. The Pod-side test and a kubectl port-forward do not prove inbound reachability from the host.

## 5. Change the backends, keep the Service

Record the ClusterIP and ready endpoint addresses first. Scale from two to three.

```bash
kubectl --context=cilium-kpr -n cilium-lab-06 scale deployment/web --replicas=3
kubectl --context=cilium-kpr -n cilium-lab-06 rollout status deployment/web --timeout=180s
bash scripts/maps.sh
bash scripts/test.sh 30
```

Expect the same ClusterIP and NodePort, and a third ready backend. EndpointSlice and Cilium updates are asynchronous. If necessary, wait a few seconds and inspect again. Count distinct ready backends, not all BPF table rows. Restore the original replica count:

```bash
kubectl --context=cilium-kpr -n cilium-lab-06 scale deployment/web --replicas=2
```

## 6. Troubleshooting

| Symptom | Next check |
|---|---|
| Docker context warning | Check docker context ls and docker info. Confirm you are using the same Docker Engine as your profiles. |
| Existing kube-proxy | Stop the experiment on that profile. Check profile name and startup flags. Never delete the original profile's DaemonSet. |
| Installer stops on another DaemonSet | Inspect it. This script is meant for the fresh, standard lab profile. |
| API endpoint mismatch | Inspect default/kubernetes EndpointSlice, minikube ip and the API server port. Do not copy a host loopback port into Helm. |
| Agent startup fails | Read the agent logs for API access, missing kernel support or cgroup mount errors. |
| Numeric ClusterIP works but web fails | Check CoreDNS and the client's resolver. |
| No backends in the Service | Check app=web, the readiness probe and port 8080. |
| ImagePullBackOff | Inspect Pod events. If the host can pull the image, load it into the new profile explicitly. |

```bash
helm --kube-context cilium-kpr status cilium -n kube-system
kubectl --context=cilium-kpr -n kube-system get pods -o wide
kubectl --context=cilium-kpr -n kube-system logs ds/cilium -c cilium-agent --tail=60
kubectl --context=cilium-kpr -n cilium-lab-06 get pods -o wide --show-labels
kubectl --context=cilium-kpr get events -A --sort-by=.metadata.creationTimestamp | tail -20
```

For a missing demo image only:

```bash
docker pull busybox:1.36.1
minikube -p cilium-kpr image load busybox:1.36.1
```

## 7. Pause or resume

Stop the profile to release running resources. Switch kubectl back if desired.

```bash
minikube stop -p cilium-kpr
kubectl config use-context cilium-lab
```

A context switch does not start a stopped cluster. To resume Lab 06:

```bash
minikube start -p cilium-kpr
kubectl config use-context cilium-kpr
bash scripts/verify.sh
bash scripts/test.sh 12
```

For optional cleanup on the running lab profile, remove only the workloads and Service defined here. The namespace and Cilium installation remain.

```bash
kubectl --context=cilium-kpr delete -f manifests/demo.yaml
```

## References

- [Cilium kube-proxy replacement](https://docs.cilium.io/en/stable/network/kubernetes/kubeproxy-free/)
- [Kubernetes virtual IPs](https://kubernetes.io/docs/reference/networking/virtual-ips/)
- [Kubernetes Services](https://kubernetes.io/docs/concepts/services-networking/service/)
- [Cilium BPF load-balancer maps](https://docs.cilium.io/en/stable/cmdref/cilium-dbg_bpf_lb_list/)
- [Minikube start flags](https://minikube.sigs.k8s.io/docs/commands/start/)
