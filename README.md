# Laboratoire GitOps de Chaos Engineering

Minikube (containerd) + Calico + Argo CD (App of Apps) + LitmusChaos (ChaosCenter open source) + Podtato-head, pilotés par `lab.ps1`.
Rien n'est SaaS : aucune dépendance à Harness Cloud ni licence commerciale.

> **État de validation (honnête)** : le laboratoire a été construit et **validé sur un cluster réel sous Linux** (Ubuntu 6.8, Docker 29, minikube 1.39).
> `lab.ps1` (PowerShell) est écrit pour Windows mais **n'a pas pu être exécuté** depuis la machine de développement (pas de PowerShell/Windows) : voir [docs/validation-status.md](docs/validation-status.md).

## Démarrage rapide
```powershell
.\lab.ps1 doctor
.\lab.ps1 install          # cluster, Calico, Argo CD, App of Apps
.\lab.ps1 verify
.\lab.ps1 argocd           # https://localhost:8443
.\lab.ps1 portal           # http://localhost:9091
.\lab.ps1 app              # http://localhost:8080
.\lab.ps1 profile resilient
.\lab.ps1 run podtato-pod-delete-hat
```
Toutes les commandes : `.\lab.ps1 help`. Topologie (1 ou 3 nœuds), CPU, mémoire, disque : `lab.config.json` ou variables `CHAOSLAB_*`.

## Contenu
| Dossier | Rôle |
|---|---|
| `bootstrap/` | Source Git locale (`git-source`) ; minikube/Calico pilotés par `lab.ps1` |
| `gitops/` | AppProjects, application racine `chaos-lab`, Applications `argocd`, `litmus`, `podtato-head` |
| `apps/litmus/` | capacités génériques : values plateforme/agent (`values/`), namespace et Job d'enregistrement idempotent (`manifests/`), **catalogue complet des 53 faults** en `ChaosExperiment` (`faults/<catégorie>/`, généré), configuration du ChaosHub local (`chaoshub/`) |
| `apps/podtato-head/` | values + profils (fragile/résilient), chart `resilience` (PDB/NetworkPolicy), trafic, `chaos/` : scénarios propres à l'application — `environment.yaml` (paramètres découverts), `experiments/{workloads,network,infrastructure,composed}` (42 `WorkflowTemplate`), `engines/`, `probes/`, `rbac/`, `publisher/` (réconciliation vers ChaosCenter) |
| `vendor/` | charts, catalogue `chaos-charts` 3.30.0, Calico, patch identifié — **ne pas éditer** |
| `tools/` | découverte (`discover_env.py`), générateurs (`gen_litmus_catalog.py`, `gen_podtato_chaos.py`, `gen_inventory.py`, `gen_lock.py`), exécution avec preuves (`e2e_run.py`, `record_validation.py`) |
| `docs/` | architecture, ADR, inventaire des fautes, runbooks, dépannage |
| `reports/` | rapports `verify`, preuves d'exécution (`evidence/`), `validation.json` |

## Documents clés
[Architecture](docs/architecture/overview.md) · [Cycle de vie Argo CD / Litmus](docs/architecture/lifecycle.md) · [Matrice de compatibilité](docs/architecture/compatibility-matrix.md) · [ADR](docs/adr/README.md) · [Inventaire des fautes](docs/inventory/fault-catalogue.md) · [Expériences Podtato-head](docs/inventory/podtato-experiments.md) · [Runbook](docs/runbooks/operations.md) · [Dépannage](docs/troubleshooting/windows.md) · [Statut de validation et limites](docs/validation-status.md)

## Vendorisation (et ce qu'elle ne couvre pas)
Charts (Argo CD, Litmus, Agent, MongoDB, Podtato-head), catalogue de fautes et manifest Calico sont dans Git, versions fixées, checksums dans `versions.lock.yaml`, mise à jour par `lab.ps1 vendor`.
**Les images OCI ne sont pas vendorisées** (Docker Hub, GHCR, Quay) : le laboratoire n'est pas air-gapped.
