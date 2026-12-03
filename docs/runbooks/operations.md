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
1. **Argo CD** → `chaos-lab` (racine) → `litmus` : namespace, CRD, ClusterRoles, ChaosCenter, MongoDB, agent, **catalogue des 53 `ChaosExperiment`** (`apps/litmus/faults`, labels `chaos-lab/fault-category`), index `litmus-fault-catalog`, Job `litmus-chaoshub`. → `podtato-head` : Deployments, PDB/NetworkPolicy (profil résilient), puis les **42 `WorkflowTemplate` `podtato-*`** (définitions d'expériences, annotées `chaos-lab/*` : hypothèse, risque, durée, prérequis…), ChaosEngine (stop), RBAC spécifique, probes, Job de publication et son rapport.
2. **ChaosCenter** → *Chaos Experiments* : 42 expériences `podtato-*` (tags catégorie/risque/`managed-by-gitops`) ; ouvrir, visualiser le graphe, *Run*. *ChaosHubs* : « chaos-lab ChaosHub » (53 faults). *Chaos Infrastructures* : `chaos-lab-infra` active. *Resilience Probes* : `podtato-*`.
3. Pendant une injection : `kubectl --kubeconfig .kube/config -n litmus get workflows,chaosengines,chaosresults,pods -w`.
4. Comparer : lancer `podtato-pod-delete-hat` en profil `fragile` puis `resilient` (`.\lab.ps1 profile resilient`).

## Déclenchement / arrêt
```powershell
.\lab.ps1 run podtato-pod-delete-hat     # via l'API ChaosCenter (nœuds : confirmation demandée)
.\lab.ps1 abort                          # arrête et nettoie (workflows, engines, runners, uncordon)
.\lab.ps1 reset                          # abort + réconciliation
```
Les expériences « nœud » (`experiments/infrastructure/`, cible : dernier worker) exigent en plus le paramètre de workflow `confirmNodeChaos=yes` (garde-fou dans le workflow : sans lui, l'étape de garde échoue avant toute injection).

Exécution avec collecte de preuves (faible impact uniquement ; refuse les expériences nœud) :
```powershell
.\lab.ps1 portal
python tools/e2e_run.py podtato-pod-delete-hat          # écrit reports/evidence/<profil>-<exp>-<horodatage>.json
python tools/record_validation.py; python tools/gen_inventory.py
```

## Publication des expériences : lire le rapport
```powershell
kubectl --kubeconfig .kube/config --context chaos-lab -n litmus get cm podtato-chaos-publish-report -o jsonpath='{.data.report\.json}'
kubectl --kubeconfig .kube/config --context chaos-lab -n litmus logs job/podtato-chaos-publisher
```
Le rapport donne, par expérience : `créée` / `mise-à-jour` / `inchangée` / `ignorée-en-cours-d-execution` / `incompatible-environnement`, les écarts de paramétrage relus depuis ChaosCenter et les doublons. Ajouter ou modifier une expérience : éditer `tools/gen_podtato_chaos.py`, `python tools/gen_podtato_chaos.py`, `.\lab.ps1 publish`. Une expérience créée à la main dans l'UI n'est jamais modifiée ni supprimée.

## Dépannage : workflow sans statut
Un workflow créé par ChaosCenter qui reste sans phase signifie que le workflow-controller a démarré avant `workflow-controller-configmap` (il lit `instanceID` au démarrage seulement ; log : `Get configmaps 404`). Le Job `litmus-registration` le corrige à l'installation ; à la main : `kubectl ... -n litmus delete pod -l app=workflow-controller,app.kubernetes.io/instance=litmus-agent`.

## Arrêt / redémarrage sans perte
`.\lab.ps1 stop` puis `.\lab.ps1 start` (PVC minikube : MongoDB, dépôt Git local). Au redémarrage, relancer les port-forwards (`argocd`, `portal`, `app`).

## Récupération indépendante du control plane
Si l'API Kubernetes est indisponible : `minikube status -p chaos-lab`, `minikube ssh -p chaos-lab`, puis `sudo crictl ps` / `sudo systemctl restart kubelet` ; en dernier recours `.\lab.ps1 stop; .\lab.ps1 start`. Les données persistantes sont sous `/var/lib/docker/volumes` (hôte) via le driver docker ; `destroy` est la seule opération qui les supprime.

## Mise à jour des dépendances
`.\lab.ps1 vendor` (versions épinglées dans le script), relire `git diff --stat vendor/`, `python tools/gen_lock.py`, `.\lab.ps1 publish`.
