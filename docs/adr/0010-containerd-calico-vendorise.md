# ADR-0010 : containerd et Calico vendorisé

- Statut : accepté
- Date : 2026-12-03

## Contexte
Les fautes pod-level (stress, réseau, container-kill) nécessitent l'accès au socket du runtime ; le CNI doit appliquer réellement les NetworkPolicy.

## Décision
`--container-runtime=containerd`, `SOCKET_PATH=/run/containerd/containerd.sock` et `CONTAINER_RUNTIME=containerd` dans les ChaosExperiment ; Calico v3.31.7 vendorisé et passé à `minikube start --cni=<fichier>` (un seul CNI). Validé par un test deny/allow inter-nœuds (`tests/verify.ps1`).

## Conséquences
Sous Windows/WSL2, les fautes réseau (`tc`) dépendent des modules noyau du noyau WSL2 : à valider sur le laptop cible (docs/troubleshooting/windows.md).
