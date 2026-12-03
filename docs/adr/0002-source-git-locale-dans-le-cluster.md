# ADR-0002 : Source Git locale dans le cluster

- Statut : accepté
- Date : 2026-12-03

## Contexte
Argo CD doit lire un dépôt joignable depuis le cluster, sans dépendance circulaire ni secret ; GitHub (`sebastien-ribiere/chaos-lab`) exigerait un accès réseau/identifiants dans le cluster.

## Décision
Un pod `git-source` (namespace `git-source`, hors Argo CD, PVC) sert `git://` via `git daemon` avec deux dépôts nus : `chaos-lab.git` (source des Applications) et `chaos-charts.git` (copie du catalogue pour ChaosCenter). `lab.ps1 publish` publie le dépôt de travail dans ce pod puis vers `origin` (GitHub) s'il existe. Le namespace git-source fait partie du bootstrap : Argo CD ne le gère pas, d'où l'absence de cycle.

## Conséquences
Fonctionne hors ligne pour la partie Git, `git://` non authentifié (acceptable : ClusterIP, lab local ; aucune écriture n'est exposée hors du cluster). Les charts sont tous dans le dépôt : Argo CD ne récupère jamais de chart externe.

Révision 2026-12-03 (constatée sous Windows) :
- **Transport de publication** : `git push` via `kubectl port-forward` restait pendu (le port-forward ne propage pas la fermeture des connexions ; push abouti côté serveur mais client bloqué, ou push jamais appliqué). La publication envoie désormais un *bundle* Git sur l'entrée standard de `kubectl exec`, puis `git fetch` dans le pod ; bornée dans le temps, réessayée, et vérifiée (référence distante == HEAD local). Mesuré : 8 s au lieu de blocages de 2 à 13 min.
- **git-daemon** : n'est plus téléchargé à chaque démarrage (échec réseau juste après un redémarrage de nœud → CrashLoop) ; il est récupéré une fois, avec retries, dans un cache sur le PVC puis installé hors ligne.
