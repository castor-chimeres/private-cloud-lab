# Runbook d'exploitation

## Premier démarrage
```powershell
.\lab.ps1 doctor        # prérequis
.\lab.ps1 install       # cluster + Calico + Argo CD + App of Apps (10-20 min, téléchargement d'images)
.\lab.ps1 verify        # tests d'acceptation
```
## Accès aux interfaces (127.0.0.1 uniquement)
```powershell
.\lab.ps1 argocd   # https://localhost:8443   (admin / mot de passe affiché)
.\lab.ps1 portal   # http://localhost:9091    (admin / mot de passe affiché, projet chaos-lab)
.\lab.ps1 app      # http://localhost:8080
```
## Parcours pédagogique
1. **Argo CD** → `chaos-lab` (racine) → `litmus` : namespace, CRD, ClusterRoles, ChaosCenter, MongoDB, agent. → `podtato-head` : Deployments, PDB/NetworkPolicy (profil résilient), puis ChaosExperiment, ChaosEngine (stop), RBAC, probes, ConfigMap des workflows, Job de publication.
2. **ChaosCenter** → *Chaos Experiments* : 21 workflows `podtato-*` ; ouvrir, visualiser le graphe, *Run*. *ChaosHubs* : « chaos-lab ChaosHub » (53 fautes). *Chaos Infrastructures* : `chaos-lab-infra` active. *Probes* : `podtato-entry-*`.
3. Pendant une injection : `kubectl --kubeconfig .kube/config -n litmus get workflows,chaosengines,chaosresults,pods -w`.
4. Comparer : lancer `podtato-pod-delete-hat` en profil `fragile` puis `resilient` (`.\lab.ps1 profile resilient`).

## Déclenchement / arrêt
```powershell
.\lab.ps1 run podtato-pod-delete-hat     # via l'API ChaosCenter (nœuds : confirmation demandée)
.\lab.ps1 abort                          # arrête et nettoie (workflows, engines, runners, uncordon)
.\lab.ps1 reset                          # abort + réconciliation
```
Les expériences « nœud » exigent en plus le paramètre de workflow `confirmNodeChaos=yes` (garde-fou dans le workflow).

## Arrêt / redémarrage sans perte
`.\lab.ps1 stop` puis `.\lab.ps1 start` (PVC minikube : MongoDB, dépôt Git local). Au redémarrage, relancer les port-forwards (`argocd`, `portal`, `app`).

## Récupération indépendante du control plane
Si l'API Kubernetes est indisponible : `minikube status -p chaos-lab`, `minikube ssh -p chaos-lab`, puis `sudo crictl ps` / `sudo systemctl restart kubelet` ; en dernier recours `.\lab.ps1 stop; .\lab.ps1 start`. Les données persistantes sont sous `/var/lib/docker/volumes` (hôte) via le driver docker ; `destroy` est la seule opération qui les supprime.

## Mise à jour des dépendances
`.\lab.ps1 vendor` (versions épinglées dans le script), relire `git diff --stat vendor/`, `python tools/gen_lock.py`, `.\lab.ps1 publish`.
