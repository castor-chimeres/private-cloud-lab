# AGENTS.md — conventions pour les agents (et humains) qui modifient ce dépôt

## Règles non négociables
- **Cluster** : minikube profil `chaos-lab` uniquement. Toujours `--kubeconfig .kube/config --context chaos-lab` (ou `lab.ps1`). Ne jamais utiliser `~/.kube/config`.
- **GitOps** : les applications sont déployées par Argo CD. Ne pas `kubectl apply` des ressources applicatives à la main ; modifier Git puis `lab.ps1 publish`. Exceptions de bootstrap : minikube, Calico, `git-source`, Argo CD initial, secrets, application racine.
- **Aucun secret dans Git** : `.work/secrets.json` (ignoré) alimente des Secrets Kubernetes créés par `lab.ps1 install`.
- **Vendor** : ne jamais éditer `vendor/` à la main. Mise à jour = `lab.ps1 vendor` ; seule modification tolérée : `vendor/patches/*.patch`. Pas de tag `latest`.
- **Fichiers générés** : `apps/podtato-head/chaos/{faults,engines,workflows,rbac,kustomization.yaml,probes}`, `docs/inventory/*`, `versions.lock.yaml` → modifier `tools/gen_*.py` puis régénérer.
- **Chaos** : ne jamais committer un ChaosEngine en `engineState: active`. Pas d'injection sans demande explicite ; confirmation pour nœuds/stockage/système. Ne jamais cibler `argocd`, `litmus`, `git-source`, `kube-system`.
- **Preuves** : ne jamais inscrire un statut « testé » sans exécution réelle (`reports/validation.json`, `reports/evidence/`).

## Contraintes ChaosCenter 3.30.0 découvertes (voir ADR-0007)
- ChaosEngine d'un workflow : `generateName` obligatoire ; annotations = uniquement `probeRef` (JSON) ; pas de `}}` dans le texte (YAML, pas JSON).
- Mot de passe admin : 8–16 caractères, majuscule, minuscule, chiffre, spécial.
- Une sync Argo CD bloquée (pods jamais Healthy) empêche de prendre la révision suivante : `kubectl -n argocd patch app <nom> --type merge -p '{"operation":null}'`.

## Commandes utiles
`lab.ps1 doctor|install|status|verify [-Chaos]|profile <p>|run <exp>|abort|reset`, `python tools/gen_podtato_chaos.py`, `python tools/gen_inventory.py`, `python tools/gen_lock.py`.
