# Cycle de vie des ressources et articulation Argo CD / Litmus / ChaosCenter

## Qui possède quoi

| Ressource | Cycle de vie | Propriétaire | Visible dans Argo CD ? |
|---|---|---|---|
| Namespace (`litmus`, `podtato-head`, `argocd`) | Permanent (`Prune=false,Delete=false`) | Argo CD | oui |
| CRD Litmus + Argo Workflows | Permanent | Argo CD (app `litmus`) | oui (10) |
| ClusterRole/Binding, Role, ServiceAccount, Deployments de l'agent, ChaosCenter, MongoDB | Permanent | Argo CD (app `litmus`) | oui |
| PVC MongoDB | Permanent | StatefulSet (volumeClaimTemplate) | non : un PVC n'a pas d'OwnerReference vers le StatefulSet (limite d'affichage, cf. vue complémentaire) |
| `subscriber-secret`, `subscriber-config`, `workflow-controller-configmap` | Permanent, identité dynamique de l'infra | Job `litmus-registration` (label `chaos-lab/owner`) ; il redémarre le workflow-controller si celui-ci a démarré avant sa configuration (instanceID lu au démarrage seulement) | non (par construction : contenu dynamique, secret) |
| Secrets `litmus-admin-secret`, `litmus-lab-credentials`, `litmus-mongodb-auth` | Permanent | `lab.ps1 install` (hors Git) | non |
| ChaosExperiment : catalogue générique des 53 faults (`apps/litmus/faults`) | Permanent, inerte sans ChaosEngine | Argo CD (app `litmus`) | oui |
| Index du catalogue (`litmus-fault-catalog`) et ChaosHub local (Job PostSync `litmus-chaoshub`) | Déclaratif ; le hub est stocké dans ChaosCenter | Argo CD (app `litmus`) | le Job et la ConfigMap oui, l'objet hub en base non |
| ChaosEngine **statique** (`engineState: stop`) | Déclaratif, déclenchement contrôlé | Argo CD pour la définition ; l'état (`stop`/`active`) appartient à l'opérateur (ignoreDifferences) | oui |
| WorkflowTemplate `podtato-<id>` (définition d'expérience, `chaos/experiments/`) | Déclaratif, jamais exécuté sans soumission explicite | Argo CD (app `podtato-head`) | oui |
| Probes ChaosCenter (`chaos/probes/`), RBAC spécifique (`chaos/rbac/`) | Déclaratif | Argo CD (app `podtato-head`) ; les probes sont publiées en base par le publisher | oui |
| Définition d'expérience (ChaosCenter) | Publiée depuis les WorkflowTemplate (ID = nom) | Job `podtato-chaos-publisher` (PostSync) | le Job et le rapport `podtato-chaos-publish-report` oui, l'objet en base non |
| Workflow (instance d'exécution) | Éphémère | Argo Workflows (créé par ChaosCenter) | non (jamais dans Git) |
| ChaosEngine **dynamique**, runner, helper, Job d'injection | Éphémère | Litmus (supprimés par `onExit`) | non |
| ChaosResult | Résultat, conservé | Litmus | non |

## Garanties et leur vérification
| Garantie | Mécanisme | Test |
|---|---|---|
| Une synchronisation ne déclenche aucune injection | aucune ressource Git n'est `active` ; le publisher n'appelle jamais `runChaosExperiment` | `verify` : « lifecycle: une synchronisation... » |
| Le self-healing ne relance aucune expérience | un ChaosEngine supprimé est recréé en `stop` ; Workflow/ChaosResult hors Git | `verify` : « lifecycle: le self-healing... » |
| Le pruning ne supprime pas une expérience en cours | l'élagage ne concerne que les ressources suivies ; les ressources d'exécution ne portent pas l'annotation de tracking | prouvé par construction (annotation tracking absente des objets dynamiques) + `verify -Chaos` (aucune ressource perdue en cours de run) |
| Une modification depuis ChaosCenter ne boucle pas | ChaosCenter écrit en base, pas dans des ressources suivies ; seules `engineState`/`status` des engines sont ignorées | aucune boucle observée sur les runs réalisés |
| Expérience interrompue nettoyable | `lab.ps1 abort` + `onExit` du workflow | `reports/evidence/` |
| Résultats consultables après nettoyage | ChaosResult conservés + historique ChaosCenter | `reports/evidence/` |

## Opérations distinctes
1. **Déployer l'application** : Argo CD (`podtato-head`).
2. **Déployer une définition de faute** : Argo CD, app `litmus` (catalogue complet, `tools/gen_litmus_catalog.py`).
2 bis. **Déclarer une expérience** : WorkflowTemplate généré par `tools/gen_podtato_chaos.py` dans l'app `podtato-head`.
3. **Publier une expérience dans ChaosCenter** : Job PostSync `podtato-chaos-publisher` (idempotent, ADR-0007/0013).
4. **Déclencher** : action humaine uniquement (UI ChaosCenter, `lab.ps1 run`, `python tools/e2e_run.py`, ou `kubectl patch` d'un engine statique).
5. **Arrêter** : UI ChaosCenter ou `lab.ps1 abort`.
6. **Consulter les résultats** : ChaosCenter (historique, score de résilience), `kubectl get chaosresult -n litmus`.

## Vue complémentaire des ressources dynamiques
```powershell
kubectl --kubeconfig .kube/config -n litmus get workflows,chaosengines,chaosresults,pods -w
```
et, dans ChaosCenter, la page de l'exécution (graphe du workflow, probes, résultats). Aucune OwnerReference ni annotation de tracking n'est fabriquée pour les rattacher artificiellement à Argo CD.

## Conflits d'ownership
Un seul contrôleur écrit chaque ressource : Argo CD (Git), le Job d'enregistrement (3 objets d'identité), le publisher (expériences et probes en base, rapport), Litmus (ressources d'exécution), `lab.ps1 install` (secrets). Le tracking par annotation évite tout conflit avec les labels Helm/Litmus (ADR-0004).
