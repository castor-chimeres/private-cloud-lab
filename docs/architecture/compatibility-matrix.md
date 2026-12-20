# Compatibility Matrix

Versions recorded in [`dependencies.lock.json`](../../dependencies.lock.json) as of Mission L01.

| Component | Locked Version | Origin | License | L01 Verification Status |
|---|---|---|---|---|
| **PowerShell** | `>= 7.0` (`7.7.1` tested on Windows 11) | Microsoft PowerShell | MIT | **Verified on Windows 11 (L01)**; Linux/Ubuntu `pwsh` POSIX port-forward qualified with real `kubectl` on a reduced disposable Minikube fixture; **full Linux stack and post-LINUX-01 native Windows not yet executed** |
| **Kubernetes** | `v1.34.0` | Minikube preload | Apache-2.0 | **Verified** on 1-node `minimal` profile |
| **Minikube** | `>= 1.39.0` (`v1.39.0` tested) | `kubernetes/minikube` | Apache-2.0 | **Verified** (`docker` driver, `containerd 2.3.4`) |
| **Calico CNI** | `v3.31.7` | `projectcalico/calico` | Apache-2.0 | **Verified** (SHA-256 checked, pod-level `NetworkPolicy` allow/deny PASS) |
| **Argo CD** | Chart `10.20.4` / App `v3.6.4` | `argoproj/argo-helm` | Apache-2.0 | **Verified** (SHA-256 checked, self-managed `Synced/Healthy`) |
| **Redis (Argo CD)** | `8.6.4-alpine` | `ecr-public.aws.com/docker/library/redis` | RSALv2 / SSPLv1 / AGPL-3.0-only | **Verified** in minimal core |
| **Alpine Git (`git-source`)** | `2.47.2` | `docker.io/alpine/git` | MIT / GPL-2.0-only | **Verified** (`--enable=receive-pack` removed, `NetworkPolicy` enforced) |
| **LitmusChaos (Optional)** | `3.30.0` (Agent `3.30.1`) | `litmuschaos/litmus-helm` & `chaos-charts` | Apache-2.0 (+ MongoDB SSPL-1.0) | **Staging & Kustomize render verified** (53 `ChaosExperiment`s); disabled by default |
| **Podtato-head (Optional)** | `0.2.7` + probes patch | `podtato-head/podtato-head` | Apache-2.0 | **Patch + Helm render verified** (6 deployments); disabled by default |

## Host OS Status

- **Windows 11 + Docker Desktop (WSL2) + PowerShell 7.7.1**: Fully executed and qualified on minimal single-node profile (`pcl-l01-test`).
- **Ubuntu / Linux + PowerShell 7+**: Cross-platform guards (`$IsWindows`, `$IsLinux`, `/proc/meminfo`, `chmod 600`, `/proc/<pid>/cmdline`, `/proc/<pid>/task/<pid>/children`, mandatory `ss` checked by `doctor` with fail-closed `Start-PortForward` refusal/kill when listener ownership cannot be verified, and POSIX `Start-PortForward` via `/bin/sh` + `exec` + log-file redirection + `HUP` trap to avoid `EPIPE` on `pwsh` exit) are implemented. The POSIX port-forward path has been qualified with a real `kubectl` on a dedicated disposable Minikube instance (reduced fixture, not a full Calico/Argo CD stack); **full Calico/Argo CD Linux stack execution and post-LINUX-01 native Windows re-execution remain unverified**. The unit port-forward persistence test in `tests/regression.tests.ps1` uses a `python3` fake `kubectl` fixture (`SKIP`ped if `python3` or `sh` is absent).
- **Windows PowerShell 5.1**: Explicitly discontinued (`#Requires -Version 7.0`).
