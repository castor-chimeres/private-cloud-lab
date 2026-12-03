# Statut de validation (preuves réelles uniquement)

Environnement de validation : **Linux** (Ubuntu, noyau 6.8, Docker 29.9, minikube 1.39, 3 nœuds containerd, Calico 3.31.7), 2026-12-03. **Pas Windows.**

## Validé par exécution réelle
| Élément | Preuve |
|---|---|
| Minikube + Calico, NetworkPolicy deny/allow inter-nœuds | allowed=OK, denied=BLOCKED (`tests/fixtures`) |
| Argo CD App of Apps ; argocd, litmus, podtato-head Synced/Healthy | `kubectl -n argocd get app` |
| 10 CRD Litmus/Argo Workflows dans l'app `litmus` | `status.resources` |
| ChaosCenter, infra active+confirmée, ChaosHub local (53 fautes) | API GraphQL |
| 21 workflows Podtato-head publiés | `listExperiment` = 21 |
| Profils fragile/résilient par commit Git | pods 6→12, PDB, NetworkPolicy |
| pod-delete : fragile **Fail 66 %**, résilient **Pass 100 %** | `reports/evidence/` |
| pod-cpu-hog (Pass 100 %), pod-network-latency (Fail 66 %, hypothèse réfutée), workflow composé `chain-delete-then-cpu` (Pass) | `reports/evidence/*.json`, `*.lifecycle.log` (apparition/disparition de workflow, engine, runner, helper) |
| Nettoyage après injection | aucun runner/helper résiduel (`leftover=[]`) |
| Sync sans injection ; self-heal recrée un ChaosEngine en `stop` sans runner | wf/engines actifs/résultats inchangés (6/0/7) |
| Persistance après `minikube stop/start` | 21 expériences, 6 runs, infra active |
| UI : Argo CD 8443, ChaosCenter 9091, Podtato-head 8080 | HTTP 200 |

## NON validé / limites
- **`lab.ps1`, `tests/verify.ps1` : jamais exécutés** (PowerShell absent de la machine de dev, installation refusée). Ils reproduisent des commandes exécutées à la main ; attendez-vous à des corrections au premier lancement sous Windows. Exécutez `.\lab.ps1 doctor` puis `.\lab.ps1 verify`.
- Windows/WSL2/Docker Desktop/Hyper-V : non audités ; `tc netem` sous noyau WSL2 à valider.
- Non exécutées : fautes réseau corruption/duplication/perte/DNS/partition, I/O, memory, container-kill, et toutes les fautes **nœud** (confirmation explicite requise) → statut « compatible-non-testé » dans l'inventaire.
- Un workflow composé a été exécuté (chain) ; progressive/cascade/parallel/multi-service non exécutés.
- Observabilité : seul le générateur de trafic (`loadgen`, logs) est fourni ; **pas de Prometheus/Grafana**, pas d'application `observability` ni `chaos-targets` (non nécessaires).
- Les ChaosEngine en `stop` : health Lua personnalisé écrit dans `apps/argocd/values.yaml` mais **non encore déployé** (commit non signé en attente).
- Un seul run par profil : les comparaisons fragile/résilient ne sont pas statistiques. Le workflow « Failed » d'un run vient du verdict, le ChaosResult fait foi.
- Installation « from scratch » reproductible non rejouée (pas de `destroy`/`install` complet).
- Images OCI non vendorisées ; images MongoDB `bitnamilegacy` non maintenues.
- Hub par défaut « Litmus ChaosHub » (GitHub) toujours présent.
