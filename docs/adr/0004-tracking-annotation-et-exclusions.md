# ADR-0004 : Resource tracking par annotation et exclusions contrôlées

- Statut : accepté
- Date : 2026-12-03

## Contexte
Litmus et Helm utilisent `app.kubernetes.io/instance` ; le tracking par label d'Argo CD provoquerait des conflits d'ownership.

## Décision
`application.resourceTrackingMethod: annotation`. Exclusions de ressources explicites et minimales (Endpoints, EndpointSlice, Lease). ChaosEngine, ChaosResult, Workflow... ne sont PAS exclus. Pas d'OwnerReferences ni d'annotations de tracking fabriquées.

## Conséquences
Les ressources dynamiques (Workflow, ChaosResult, runners) n'étant pas déclarées dans Git, elles n'appartiennent à aucune Application (cf. docs/architecture/lifecycle.md) ; une vue native Kubernetes est fournie (`kubectl get wf,chaosengine,chaosresult,pods -n litmus`, ChaosCenter).
