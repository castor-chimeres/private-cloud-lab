# Troubleshooting & Known Limitations

## 1. Common Issues & Diagnostics

| Symptom | Cause | Resolution |
|---|---|---|
| `doctor` or `install` refuses pre-existing Minikube profile | A Minikube profile with the same name exists without `.work/instances/<id>/instance.json` (e.g., legacy `chaos-lab`). | Choose a distinct instance name (`-Instance <name>`) or migrate/remove the legacy profile manually. |
| Port collision error (`127.0.0.1:<port> is already bound`) | Another Private Cloud Lab instance or host service owns the loopback port. | Pass `-PortOffset <N>` (e.g., `-PortOffset 100`) or change `Ports` in `lab.config.json`. |
| `Secret safety check failed` (drift or orphan PVC) | Local `.work/instances/<id>/secrets/*.secrets.json` is missing or differs from the live Kubernetes Secret / PVCs. | Restore the local secret backup or inspect the cluster secret; Private Cloud Lab refuses to overwrite persistent credentials automatically. |
| Dependency download or SHA-256 verification error | Offline environment, transient network failure, or upstream mismatch. | Check network connectivity to GitHub / `raw.githubusercontent.com` and re-run `pwsh ./lab.ps1 deps`. |
| `kubectl` +/-3 minor skew warning in `doctor` | Host `kubectl` version differs from cluster `v1.34.0` by >1 minor release. | Functional in L01 tests with `kubectl v1.37.1`, though matching `v1.34.x` is recommended. |
| `Docker daemon unreachable` (Ubuntu / Linux) | `dockerd` is stopped or current user cannot access `/var/run/docker.sock`. | Run `sudo systemctl start docker` and add your user to the `docker` group (then open a new login shell). |
| `MISSING prerequisite 'ss'` (`doctor`) or `Listener ownership ... cannot be verified` (`Start-PortForward`, Linux) | `ss` (`iproute2`) is not installed on the host; port-forwards fail closed and terminate the spawned process when listener ownership cannot be proven. | Install `iproute2` (`sudo apt-get install iproute2`) so `doctor` passes and `Get-ListeningProcessIds` can prove loopback listener ownership. |

## 2. Known Limitations (L01 / LINUX-01)

1. **Linux Execution & Port-Forward Qualification**: Cross-platform PowerShell 7 guards and the LINUX-01 portability fixes (POSIX `Start-PortForward` branch launching `kubectl` via `/bin/sh` with `exec`, log-file redirection, and `trap "" HUP` to prevent `SIGPIPE`/`EPIPE` when `pwsh` exits; fail-closed refusal and termination of the spawned process when listener ownership cannot be verified; `ss` enforced by `doctor` on Linux/POSIX; strict fail-closed Minikube profile inventory; `Get-ProcessTreeIds` HashSet return) are implemented while leaving the Windows branch unchanged. The Linux POSIX port-forward fix has been **qualified with a real `kubectl` on a dedicated disposable Minikube instance (reduced fixture, not a full Calico/Argo CD stack)**; full end-to-end Calico/Argo CD stack execution on Ubuntu/Linux and **post-LINUX-01 re-execution on native Windows** remain unverified. The unit persistence test in `tests/regression.tests.ps1` uses a fake `kubectl` fixture written in `python3` and is skipped if `python3` (or `sh`) is absent.
2. **Internet Prerequisite**: Initial dependency resolution (`dependencies.lock.json`), local `git-source` image build, and container image pulls require internet access; air-gapped installation is out of scope.
3. **`git-source` Dedicated Local Image**: `install` builds `pcl/git-source` locally from `bootstrap/git-source/image/` (pinned base digest + `packages.sha256` lock) and loads it into Minikube (`imagePullPolicy: Never`), eliminating runtime `apk` installs; initial build still requires Docker network access.
4. **Optional J1 Modules & Core Image Pinning**: Local OCI registry (`registry`), shared Traefik Gateway (`gateway`), and isolated PostgreSQL (`postgres`) are available as disabled-by-default J1 modules (`docs/j1/platform.md`); core platform charts still reference upstream tags rather than digests.
5. **No Automated Secret Rotation**: Manual procedure is documented in `docs/architecture/lifecycle.md`.
6. **Optional Litmus Module Uses Legacy Bitnami Image**: `litmus` chart `3.30.0` subchart references `bitnamilegacy/mongodb:8.0.13-debian-12-r0` (SSPL-1.0); disabled by default.
