# Catalogue des expériences Podtato-head (généré)

Généré par `tools/gen_podtato_chaos.py` depuis `apps/podtato-head/chaos/environment.yaml` (faits découverts par `tools/discover_env.py`). Détail complet (tous les paramètres) : `podtato-experiments.json` et annotations `chaos-lab/*` des WorkflowTemplate.

42 expériences : workloads = 11, network = 15, infrastructure = 6, composed = 10.

| Expérience | Catégorie | Fault(s) | Cible | Intensité | Durée | Risque | Confirmation |
|---|---|---|---|---|---|---|---|
| podtato-pod-delete-hat | workloads | pod-delete | deployment/podtato-head-hat | suppression gracieuse (FORCE=false) | 30s | faible | non |
| podtato-pod-delete-left-leg | workloads | pod-delete | deployment/podtato-head-left-leg | suppression gracieuse | 30s | faible | non |
| podtato-pod-delete-multi | workloads | pod-delete | deployments app.kubernetes.io/name=podtato-head | suppression gracieuse | 30s | moyen | non |
| podtato-microservice-failure-right-arm | workloads | pod-delete | deployment/podtato-head-right-arm | tous les réplicas supprimés | 30s | moyen | non |
| podtato-entry-failure | workloads | pod-delete | deployment/podtato-head-entry | tous les réplicas de l'entrée supprimés | 30s | moyen | non |
| podtato-container-kill-hat | workloads | container-kill | deployment/podtato-head-hat | SIGKILL | 30s | moyen | non |
| podtato-pod-cpu-hog-hat | workloads | pod-cpu-hog | deployment/podtato-head-hat | 1 cœur à 100 % (borné par limits.cpu=200m en résilient) | 60s | moyen | non |
| podtato-pod-memory-hog-left-arm | workloads | pod-memory-hog | deployment/podtato-head-left-arm | 64 Mi (50 % de limits.memory=128Mi) | 60s | moyen | non |
| podtato-pod-io-stress-right-leg | workloads | pod-io-stress | deployment/podtato-head-right-leg | 1 Go écrit, 1 worker stress-ng | 30s | moyen | non |
| podtato-disk-fill-right-leg | workloads | disk-fill | deployment/podtato-head-right-leg | 256 Mi écrits dans le stockage éphémère | 30s | moyen | non |
| podtato-pod-autoscaler-hat | workloads | pod-autoscaler | deployment/podtato-head-hat | 4 réplicas demandés | 30s | faible | non |
| podtato-pod-network-latency-hat | network | pod-network-latency | deployment/podtato-head-hat | 200 ms, gigue 0 | 60s | moyen | non |
| podtato-pod-network-loss-hat | network | pod-network-loss | deployment/podtato-head-hat | 10 % de perte | 60s | moyen | non |
| podtato-pod-network-duplication-hat | network | pod-network-duplication | deployment/podtato-head-hat | 10 % de duplication | 60s | faible | non |
| podtato-pod-network-corruption-hat | network | pod-network-corruption | deployment/podtato-head-hat | 5 % de corruption | 60s | moyen | non |
| podtato-pod-network-rate-limit-hat | network | pod-network-rate-limit | deployment/podtato-head-hat | 1 mbit/s (burst 32kb, file 2mb) | 60s | faible | non |
| podtato-pod-network-partition-hat | network | pod-network-partition | deployment/podtato-head-hat | tout le trafic entrant/sortant de hat bloqué | 30s | moyen | non |
| podtato-pod-dns-error-entry | network | pod-dns-error | deployment/podtato-head-entry | NXDOMAIN pour podtato-head-hat | 30s | moyen | non |
| podtato-pod-dns-spoof-entry | network | pod-dns-spoof | deployment/podtato-head-entry | podtato-head-hat -> podtato-head-right-arm | 30s | moyen | non |
| podtato-dns-latency-entry | network | pod-network-latency | deployment/podtato-head-entry | 200 ms vers 10.96.0.10 (kube-dns) uniquement | 30s | moyen | non |
| podtato-inter-service-latency-entry-hat | network | pod-network-latency | deployment/podtato-head-entry | 200 ms sur le flux entry -> hat | 60s | moyen | non |
| podtato-pod-http-latency-hat | network | pod-http-latency | deployment/podtato-head-hat | +200 ms par réponse HTTP | 60s | faible | non |
| podtato-pod-http-status-code-hat | network | pod-http-status-code | deployment/podtato-head-hat | 100 % des réponses en 500 | 30s | moyen | non |
| podtato-pod-http-modify-header-hat | network | pod-http-modify-header | deployment/podtato-head-hat | en-tête X-Chaos-Lab ajouté aux réponses | 30s | faible | non |
| podtato-pod-http-modify-body-hat | network | pod-http-modify-body | deployment/podtato-head-hat | corps remplacé par un SVG vide | 30s | faible | non |
| podtato-pod-http-reset-peer-hat | network | pod-http-reset-peer | deployment/podtato-head-hat | RST immédiat sur 100 % des connexions | 30s | moyen | non |
| podtato-node-drain-worker | infrastructure | node-drain | node/chaos-lab-m03 | cordon + éviction de tous les pods | 60s | élevé | oui |
| podtato-node-taint-worker | infrastructure | node-taint | node/chaos-lab-m03 | taint NoExecute | 60s | élevé | oui |
| podtato-kubelet-service-kill-worker | infrastructure | kubelet-service-kill | node/chaos-lab-m03 | systemctl stop kubelet (helper privilégié) | 60s | élevé | oui |
| podtato-node-cpu-hog-worker | infrastructure | node-cpu-hog | node/chaos-lab-m03 | 2 cœurs à 100 % | 60s | élevé | oui |
| podtato-node-memory-hog-worker | infrastructure | node-memory-hog | node/chaos-lab-m03 | 2048 Mi | 60s | élevé | oui |
| podtato-node-io-stress-worker | infrastructure | node-io-stress | node/chaos-lab-m03 | 2 Go écrits, 1 worker | 60s | élevé | oui |
| podtato-chain-delete-then-cpu | composed | pod-cpu-hog, pod-delete | deployment/podtato-head-hat | voir chaque étape (valeurs des expériences unitaires) | 90s d'injection cumulée | moyen | non |
| podtato-sequential-microservice-deletion | composed | pod-delete | deployment/podtato-head-hat, deployment/podtato-head-left-leg, deployment/podtato-head-right-arm | voir chaque étape (valeurs des expériences unitaires) | 90s d'injection cumulée | moyen | non |
| podtato-network-then-pod-delete | composed | pod-delete, pod-network-latency | deployment/podtato-head-hat | voir chaque étape (valeurs des expériences unitaires) | 90s d'injection cumulée | moyen | non |
| podtato-cpu-memory-simultaneous | composed | pod-cpu-hog, pod-memory-hog | deployment/podtato-head-hat | voir chaque étape (valeurs des expériences unitaires) | 60s d'injection cumulée | moyen | non |
| podtato-parallel-delete-and-latency | composed | pod-delete, pod-network-latency | deployment/podtato-head-hat, deployment/podtato-head-left-leg | voir chaque étape (valeurs des expériences unitaires) | 60s d'injection cumulée | moyen | non |
| podtato-multi-service-failure | composed | pod-delete | deployment/podtato-head-hat, deployment/podtato-head-left-leg | voir chaque étape (valeurs des expériences unitaires) | 30s d'injection cumulée | faible | non |
| podtato-cascade-failure | composed | container-kill, pod-cpu-hog, pod-delete, pod-memory-hog | deployment/podtato-head-hat, deployment/podtato-head-left-arm, deployment/podtato-head-left-leg | voir chaque étape (valeurs des expériences unitaires) | 120s d'injection cumulée | moyen | non |
| podtato-progressive-degradation | composed | pod-network-latency, pod-network-loss, pod-network-partition, pod-network-rate-limit | deployment/podtato-head-hat | voir chaque étape (valeurs des expériences unitaires) | 210s d'injection cumulée | moyen | non |
| podtato-recovery-validation | composed | container-kill, pod-delete, pod-network-loss | deployment/podtato-head-hat | voir chaque étape (valeurs des expériences unitaires) | 120s d'injection cumulée | moyen | non |
| podtato-resilience-benchmark | composed | pod-delete, pod-network-latency | deployment/podtato-head-hat, deployment/podtato-head-right-arm, deployments app.kubernetes.io/name=podtato-head | voir chaque étape (valeurs des expériences unitaires) | 120s d'injection cumulée | moyen | non |

## Faults Kubernetes natives non exploitées

| Fault | Raison |
|---|---|
| docker-service-kill | runtime containerd : le service docker n'existe pas dans les nœuds |
| node-poweroff | nécessite un accès SSH ; éteindrait définitivement un conteneur-nœud minikube (non récupérable sans `minikube start`) |
| node-restart | nécessite un accès SSH au nœud (clé privée en Secret) : aucun credential dans le labo ; redémarrerait le conteneur-nœud minikube |
| pod-cpu-hog-exec | exécute md5sum dans le conteneur cible : images Podtato-head sans shell (vérifié : exec sh -> not found) |
| pod-memory-hog-exec | exécute dd dans le conteneur cible : images Podtato-head sans shell |
