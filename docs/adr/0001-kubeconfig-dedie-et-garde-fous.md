# ADR-0001 : Kubeconfig dédié et garde-fous de contexte

- Statut : accepté
- Date : 2026-12-03

## Contexte
Le laptop héberge d'autres clusters (ex. contexte `opsboard-lab` constaté lors de l'audit). minikube modifie par défaut `~/.kube/config` et change le contexte courant.

## Décision
`KUBECONFIG` pointe sur `.kube/config` du dépôt (ignoré par Git) pour minikube, kubectl et helm. Chaque commande kubectl de `lab.ps1` passe `--kubeconfig` ET `--context chaos-lab`, et `Assert-LabContext` refuse d'agir si le contexte ou les noms de nœuds ne correspondent pas. Les ports-forwards sont liés à 127.0.0.1.

## Conséquences
Aucun risque de toucher un autre cluster ; en contrepartie, `kubectl` nu dans un terminal ne voit pas le labo (utiliser `$env:KUBECONFIG="$PWD\.kube\config"`). Vérifié : `~/.kube/config` inchangé après installation.
