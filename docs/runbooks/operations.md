# Operations Runbook

## 1. Initial Installation & Distribution (Windows & Ubuntu)

Clone the repository (`git clone <url>`) on Windows or Ubuntu (no submodules, no `vendor/` directory). Upstream artifacts are fetched and SHA-256 verified on demand against `dependencies.lock.json` into `.work/cache/dependencies/`.

- **Windows**: ensure PowerShell 7+ (`pwsh`), Docker Desktop (WSL2 Linux engine running), `minikube >= 1.39.0`, `kubectl ~v1.34.x`, `helm >= 3.16.0`, `git`, and Windows `tar.exe` are on `PATH`.
- **Ubuntu**: ensure PowerShell 7+ (`pwsh`), Docker Engine (`sudo systemctl start docker`, user able to reach `/var/run/docker.sock` without `sudo`), `minikube >= 1.39.0`, `kubectl ~v1.34.x`, `helm >= 3.16.0`, `git`, `tar`, `/bin/sh`, and `ss` (`iproute2`, mandatory and enforced by `doctor` and `Start-PortForward`) are installed.

```powershell
pwsh ./lab.ps1 doctor
pwsh ./lab.ps1 deps            # Optional: pre-cache core upstream charts/manifests (add -All for modules/examples)
pwsh ./lab.ps1 install
pwsh ./lab.ps1 verify
```

For manual `kubectl` inspection, always target the dedicated instance kubeconfig without touching `~/.kube/config`:
- Windows (`pwsh`): `$env:KUBECONFIG="$PWD\.work\instances\pcl\kubeconfig"` (or `--kubeconfig .work/instances/pcl/kubeconfig --context pcl`)
- Ubuntu (`bash`/`zsh`): `export KUBECONFIG="$PWD/.work/instances/pcl/kubeconfig"` (or `--kubeconfig .work/instances/pcl/kubeconfig --context pcl`)

If you are testing uncommitted local repository edits during development, explicitly pass `-IncludeWorkingTree`:

```powershell
pwsh ./lab.ps1 install -IncludeWorkingTree
```

## 2. Accessing Services (Loopback Only)

```powershell
pwsh ./lab.ps1 argocd
```

Argo CD admin credentials are saved in `.work/instances/<instance>/secrets/argocd.secrets.json` (protected by user-only filesystem permissions: Windows ACL via `icacls`, `chmod 600` on Linux).
When J1 optional modules are enabled, `pwsh ./lab.ps1 registry` and `pwsh ./lab.ps1 gateway` expose their loopback endpoints (`docs/j1/platform.md`).
On Linux/POSIX, background port-forwards (`Start-PortForward`) launch `kubectl` through a `/bin/sh` wrapper (`exec`, redirection to per-instance log files, `SIGHUP` ignored) so they survive `pwsh` exit without `SIGPIPE`/`EPIPE`; the Windows branch uses `Start-Process -WindowStyle Hidden`. On both OSes, `Start-PortForward` is fail-closed: if listener ownership on `127.0.0.1:<port>` cannot be verified (e.g., `ss` missing on Linux or `Get-NetTCPConnection` unavailable on Windows), the spawned process is terminated and the port-forward is refused. See `docs/troubleshooting/windows.md` for current Linux/Windows qualification boundaries.

## 3. Stop / Start Persistence

```powershell
pwsh ./lab.ps1 stop
pwsh ./lab.ps1 start
```

Persistent volumes (`git-source/git-data`, plus any enabled module PVCs) are retained across `stop` and `start`.

## 4. Enabling Optional Capabilities (Litmus / Podtato-head)

```powershell
pwsh ./lab.ps1 module enable litmus
pwsh ./lab.ps1 example enable podtato-head
pwsh ./lab.ps1 sync -Publish
pwsh ./lab.ps1 verify
```

> [!WARNING]
> Enabling `litmus` and `podtato-head` adds MongoDB, ChaosCenter, 5 Litmus controllers, and 6 Podtato-head microservices. Increase `MemoryMb` (e.g. `PCL_MEMORY_MB=6144`) if running all optional stacks simultaneously.

## 5. Multi-Instance Parallel Execution

Run a second isolated instance without colliding with the default `pcl` instance or any pre-existing `chaos-lab` cluster:

```powershell
pwsh ./lab.ps1 install -Instance test2 -PortOffset 200
pwsh ./lab.ps1 verify  -Instance test2 -PortOffset 200
pwsh ./lab.ps1 destroy -Instance test2 -ConfirmInstance test2
```

## 6. Automated Regression Suite

```powershell
pwsh ./tests/regression.tests.ps1
```

On Linux/POSIX, the port-forward persistence regression test uses a fake `kubectl` fixture written in `python3` (no cluster required) and is automatically reported as `SKIP` when `python3` or `sh` is absent.
