# ADR-0002 : Source Git locale dans le cluster

- Statut : accepté
- Date : 2026-12-03

## Contexte
Argo CD doit lire un dépôt joignable depuis le cluster, sans dépendance circulaire ni secret ; GitHub (`sebastien-ribiere/chaos-lab`) exigerait un accès réseau/identifiants dans le cluster.

## Décision
Un pod `git-source` (namespace `git-source`, hors Argo CD, PVC) sert `git://` via `git daemon` avec deux dépôts nus : `chaos-lab.git` (source des Applications) et `chaos-charts.git` (copie du catalogue pour ChaosCenter). `lab.ps1 publish` pousse le dépôt de travail dans ce pod (port-forward 19418) puis vers `origin` (GitHub). Le namespace git-source fait partie du bootstrap : Argo CD ne le gère pas, d'où l'absence de cycle.

## Conséquences
Fonctionne hors ligne pour la partie Git, `git://` non authentifié (acceptable : ClusterIP, lab local ; le push n'est accessible que par port-forward). Le paquet Alpine `git-daemon` est installé au démarrage du pod (dépendance réseau documentée). Les charts sont tous dans le dépôt : Argo CD ne récupère jamais de chart externe.
