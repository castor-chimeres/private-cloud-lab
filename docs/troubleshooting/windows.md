# Dépannage et limites connues

| Symptôme | Cause racine | Résolution |
|---|---|---|
| Application `podtato-head` bloquée *Progressing/OutOfSync* après un changement de profil | l'opération de sync en cours attend des pods qui ne seront jamais Healthy et empêche de prendre la révision suivante | `kubectl -n argocd patch app podtato-head --type merge -p '{"operation":null}'` (fait par `lab.ps1 profile`) |
| Agent Litmus `CreateContainerConfigError` au premier démarrage | `subscriber-secret` pas encore créé par le Job d'enregistrement | attendre la fin de `litmus-registration` (convergence automatique) |
| `registerInfra` : « unable to parse referer header » | l'API déduit l'adresse du serveur de l'en-tête Referer | le Job envoie `Referer: http://litmus-frontend-service.litmus.svc.cluster.local:9091/` |
| « default password not updated » | ChaosCenter impose la rotation du mot de passe initial | géré par le Job (politique : 8-16 car., maj, min, chiffre, spécial) |
| `saveChaosExperiment` : « failed to unmarshal chaosengine » | ChaosCenter retire les `}}` du texte des engines | engine en YAML dans le workflow (ADR-0007) |
| `runChaosExperiment` : « failed to unmarshal experiment annotation object » | toutes les annotations d'un engine de workflow doivent être des listes JSON `probeRef` | pas d'annotations d'hypothèse sur l'engine |
| Probes à 0 % en profil résilient | NetworkPolicy bloquant les runners du namespace `litmus` | politique `entry-from-namespace` autorise le namespace `litmus` |
| Sondes des parties en 404 | les parties n'exposent pas `/` | sondes sur `/metrics` |
| Workflow « Failed » alors que l'injection a eu lieu | `activeDeadlineSeconds` trop court ou verdict de probe en échec | durée = faute + 240 s ; le verdict est dans le ChaosResult |

## Windows / WSL2 / Docker Desktop (non validé depuis la machine de développement)
- Les nœuds minikube sont des conteneurs Docker : Docker Desktop doit disposer d'au moins 12 Go (multinode 3×6 Go) ; sinon `Topology=standard` dans `lab.config.json`.
- Fautes réseau (`tc netem`) : dépendent du noyau WSL2 (modules `sch_netem`). Si `pod-network-*` échoue, vérifier `lsmod | grep netem` dans WSL2 et la version du noyau.
- `lab.ps1` utilise PowerShell 5.1 ou 7+ ; `python` est requis uniquement pour `inventory`/régénération.
- Les ports 8443/9091/8080/19418 doivent être libres (`lab.ps1 doctor`).
