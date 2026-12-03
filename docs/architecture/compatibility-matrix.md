# Matrice de compatibilité

Versions **réellement déployées et testées** dans ce dépôt (source : `versions.lock.yaml`). Date de l'audit : 2026-12-03.

| Composant | Version | Source / vérification | Compatibilité vérifiée |
|---|---|---|---|
| Kubernetes | v1.34.0 | `minikube start --kubernetes-version` | Argo CD 10.20.4 exige >= 1.25 ; Calico 3.31 ; chart Litmus >= 1.16 |
| Minikube | 1.39.0 (testé) | `minikube version` | driver docker, runtime containerd 2.x |
| Runtime | containerd (socket `/run/containerd/containerd.sock`) | `kubectl get nodes -o wide` | requis par container-kill / stress / tc (cf. ADR-0010) |
| CNI | Calico v3.31.7 (manifest vendorisé) | `vendor/manifests/calico` | test NetworkPolicy deny/allow inter-nœuds : PASS |
| Helm | 3.16.4 (testé) | `helm version` | charts vendorisés rendus en local et par Argo CD |
| Argo CD | chart 10.20.4 / app v3.6.4 | `vendor/charts/argo-cd` | auto-gestion + App of Apps + multi-sources (`$ref`) fonctionnels |
| LitmusChaos ChaosCenter | chart 3.30.0 / app 3.30.0 | `vendor/charts/litmus` | chart aligné sur ses images 3.30.0 (cf. ADR-0003) |
| Litmus Agent (Chaos Infrastructure) | chart 3.30.1 / app 3.30.0 | `vendor/charts/litmus-agent` | infra `isActive=true`, `isInfraConfirmed=true` |
| Chaos Operator / Runner / go-runner | 3.30.0 | images `litmuschaos/*:3.30.0` (manifest vérifié) | idem plateforme |
| Argo Workflows (workflow-controller litmus) | v3.3.1 (fork litmus) | chart litmus-agent | CRD Argo Workflows fournies par le chart agent, **pas** de second Argo Workflows installé |
| MongoDB | chart bitnami 12.1.11, image bitnamilegacy 8.0.13 | cf. ADR-0005 | réplicaset 1 membre |
| ChaosHub (chaos-charts) | 3.30.0 (commit 3d485c7) | `vendor/chaos-charts` | 53 fautes, 10 expériences prédéfinies chargées |
| Podtato-head | 0.2.7 (commit 300ef72) + patch sondes | `vendor/charts/podtato-head` | images `ghcr.io/podtato-head/*:0.2.7` |

## Compatibilité CRD Litmus / Argo Workflows / Argo CD
- Les CRD Argo Workflows (`workflows`, `workflowtemplates`, `cronworkflows`, `clusterworkflowtemplates`, `workflowtasksets`, `workflowtaskresults`) et Litmus (`chaosengines`, `chaosexperiments`, `chaosresults`, `eventtrackerpolicies`) viennent **uniquement** du chart `litmus-agent` : 10 CRD visibles dans l'application Argo CD `litmus`. Argo CD v3 utilise ses propres CRD (`applications`, `appprojects`, `applicationsets`) : aucun chevauchement de groupes d'API (`argoproj.io` est partagé mais les kinds sont distincts).
- Server-Side Apply est activé sur les applications (`ServerSideApply=true`) : les CRD Argo Workflows dépassent la limite d'annotation du client-side apply.

## Contraintes d'environnement (à valider sur le laptop Windows)
| Sujet | Constat | Impact |
|---|---|---|
| cgroups | testé ici : cgroup v2 + systemd. Docker Desktop/WSL2 : cgroup v2 par défaut | stress CPU/mémoire via cgroup du pod cible : validé sous cgroup v2 |
| Socket runtime | les nœuds minikube sont des conteneurs Docker avec containerd | les helpers montent `/run/containerd/containerd.sock` du **nœud minikube**, pas de l'hôte |
| Fautes réseau (`tc netem`) | nécessitent les modules noyau `sch_netem` côté hôte (noyau WSL2 sous Windows) | **à valider sous Windows** ; validé ici sur noyau Ubuntu 6.8 |
| Namespaces Linux / privilèges | helpers privilégiés avec `nsenter` dans le netns/pidns des pods cibles | fonctionnent car les nœuds sont des conteneurs privilégiés minikube |
| Hyper-V / WSL2 | non auditables depuis la machine de développement (Linux) | `lab.ps1 doctor` les vérifie sous Windows |
| Pas de LoadBalancer | pas de `minikube tunnel` | accès via port-forward (127.0.0.1) uniquement |
