# ADR-0013 : Catalogue générique de faults (litmus) et expériences applicatives (podtato-head)

- Statut : accepté
- Date : 2026-12-03
- Remplace en partie : ADR-0007 (source déclarative et idempotence de la publication)

## Contexte
Les 15 définitions de faults utilisées étaient installées par l'application `podtato-head`, à côté de ses scénarios.
Or un `ChaosExperiment` Kubernetes est une **définition générique de fault** (capacité de la plateforme), alors qu'une
« Chaos Experiment » ChaosCenter est un **scénario d'exécution** (Argo Workflow, une ou plusieurs faults, des cibles,
des probes). La répartition doit suivre la fonction des ressources, pas leur Kind.

## Décision
1. **`litmus` possède le catalogue générique** : les 53 faults de `vendor/chaos-charts` (litmuschaos/chaos-charts 3.30.0)
   sont générées en `ChaosExperiment` dans `apps/litmus/faults/<catégorie>/` (`tools/gen_litmus_catalog.py`), sans
   aucun paramètre métier (seules transformations : namespace `litmus`, registre `docker.io` au lieu du proxy scarf).
   Toutes sont installables durablement : une définition ne fait rien tant qu'aucun ChaosEngine ne la référence.
   Le ChaosHub local (même contenu, même réécriture de registre) est configuré par le Job PostSync `litmus-chaoshub`,
   qui vérifie que ChaosCenter expose exactement le nombre de faults de l'index `litmus-fault-catalog`.
2. **`podtato-head` possède ses scénarios**, construits à partir des faits découverts (`tools/discover_env.py` →
   `apps/podtato-head/chaos/environment.yaml` : rendu Helm des deux profils + cluster) :
   - `experiments/{workloads,network,infrastructure,composed}/` : une expérience ChaosCenter = un **`WorkflowTemplate`**
     Argo Workflows natif (le format même d'une expérience ChaosCenter), annoté de tous ses paramètres (`chaos-lab/*`) ;
   - `engines/` : configuration de chaque fault en `ChaosEngine` `engineState: stop` ;
   - `probes/`, `rbac/` (union des permissions déclarées par les faults utilisées, jamais cluster-admin), `publisher/`.
   Aucune définition de fault n'est dupliquée : les engines résolvent les `ChaosExperiment` par nom dans `litmus`.
3. **Publication = réconciliation** (`publisher/publish.py`, Job PostSync de `podtato-head`) : lit les WorkflowTemplate,
   revérifie l'environnement (pods/conteneurs sélectionnés, nœuds workers), crée ou met à jour probes et expériences par
   l'API GraphQL (ID ChaosCenter = nom logique), vérifie présence et paramétrage **relus depuis ChaosCenter**, écrit un
   rapport. L'état comparé est celui de ChaosCenter (tag `sha-…`), pas une ConfigMap locale : une base perdue est
   republiée à la synchronisation suivante.

## Conséquences
- Un `WorkflowTemplate` n'est jamais exécuté par le workflow-controller sans soumission explicite : la synchronisation
  n'injecte rien (prouvé : 0 workflow/engine actif/ChaosResult/runner avant et après une synchronisation).
- Frontière documentée : la définition stockée dans ChaosCenter (MongoDB) n'est pas une ressource Kubernetes ; sa source
  déclarative identifiable est le WorkflowTemplate de même nom (`podtato-<id>`) et le rapport
  `podtato-chaos-publish-report` (rattaché au Job, visible dans Argo CD).
- Une expérience créée dans l'UI depuis le ChaosHub installe une définition de fault identique à celle gérée par Argo CD
  (même source, même réécriture de registre) : pas de dérive ni de boucle de réconciliation.
- Expériences d'infrastructure : générées seulement si un worker existe ; garde `confirmNodeChaos=yes` obligatoire.
- Faults Kubernetes non exploitées et raisons : `docs/inventory/podtato-experiments.md` (exhaustivité vérifiée par le
  générateur, qui échoue si une fault native n'est ni utilisée ni justifiée).
