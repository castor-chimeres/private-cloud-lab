# Validation Status (Observed Evidence Only)

## Windows 11 + PowerShell 7.7.1 + Docker Desktop (WSL2) — L01 Qualification

- **Host**: Windows 11 Famille (`10.0.26300`), 13th Gen Intel Core i7-13700H (14 cores / 20 logical), 63.7 GB RAM, Docker Desktop `29.8.2` (cgroup v2), Minikube `v1.39.0`, Helm `v3.17.4`, kubectl `v1.37.1`, PowerShell `7.7.1`.
- **Target Profile**: `minimal` (1 node, `4` vCPUs, `4096 MB` RAM, `20g` disk, Kubernetes `v1.34.0`, Calico `v3.31.7`).
- **Automated Regression Suite (`tests/regression.tests.ps1`)**: Executed after final code edits; **all unit, isolation, Git preservation, secret lifecycle, dependency resolution, and doctor checks passed**.
- **Disposable Cluster Qualification (`pcl-l01-test`, `-PortOffset 100`)**: Executed end-to-end (`doctor`, cold `install`, `verify`, repeated idempotent `install`, `stop`, `start`, PVC persistence check, pod interruption recovery, post-start `verify`, safe `destroy`), verifying:
  - Pre-existing `chaos-lab` Minikube profile remained completely untouched.
  - Repository Git `HEAD`, working tree status, `.git/index`, and `origin` remote remained bit-for-bit untouched.
  - Multi-node inter-node test and disabled optional modules (`litmus`, `podtato-head`) were explicitly reported as `SKIP` (never counted as `PASS`).

## Unverified / Out of Scope in L01

- **Native Linux / Ubuntu `pwsh` Execution & LINUX-01 Port-Forward Fix**: Cross-platform code paths and the LINUX-01 POSIX `Start-PortForward` fix (`/bin/sh` wrapper with `exec`, file redirection, `HUP` trap, mandatory `ss` check in `doctor`, and fail-closed refusal/kill when listener ownership cannot be verified; Windows branch unchanged) are implemented. The POSIX port-forward fix has been **qualified with a real `kubectl` on a dedicated disposable Minikube instance (reduced fixture, not a full Calico/Argo CD stack)**; full end-to-end Calico/Argo CD stack qualification on Ubuntu/Linux and **post-LINUX-01 re-execution on native Windows** remain pending. The unit persistence regression test relies on a `python3` fake `kubectl` fixture (`SKIP`ped if `python3` or `sh` is absent).
- **Multi-Node (`multinode`) Profile & Live `litmus` / `podtato-head` Cluster Deployment**: Upstream charts, Kustomize catalog (53 faults), and Podtato-head patch renders were verified offline; live multi-node cluster deployment was not executed in L01.
- **Future Capabilities (`D01`, `D04`)**: Local OCI registry, Traefik Gateway API, CloudNativePG PostgreSQL, observability stack, messaging, IAM, service mesh, and FaaS are intentionally out of scope for L01.
