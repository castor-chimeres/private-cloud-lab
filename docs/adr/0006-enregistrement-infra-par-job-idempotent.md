# ADR-0006 : Enregistrement de la Chaos Infrastructure par Job idempotent

- Statut : accepté
- Date : 2026-12-03

## Contexte
Le chart litmus-agent enregistre l'infra via des hooks Helm `pre-install` (Role, ServiceAccount et Secret supprimés après succès) : incompatible avec une vision GitOps stable et non rejouable.

## Décision
`enablePreInstallJob=false` et `useExisting*=true` : le chart n'installe que les composants (opérateur, subscriber, workflow-controller, event-tracker, exporter, CRD, RBAC), visibles dans Argo CD. Un Job `litmus-registration` (dans l'application litmus) utilise l'API officielle (login, `create_project`, `createEnvironment`, `registerInfra`) puis n'écrit que l'identité dynamique : Secret `subscriber-secret`, ConfigMaps `subscriber-config` et `workflow-controller-configmap`. Il pivote aussi le mot de passe admin initial et ajoute le ChaosHub local. Rejouable : il détecte l'infra existante ou la ré-enregistre.

## Conséquences
Ownership documenté : ces 3 objets appartiennent au Job (label `chaos-lab/owner=litmus-registration-job`), pas à Argo CD ; les Deployments de l'agent démarrent en `CreateContainerConfigError` jusqu'à leur création (convergence automatique, pas d'ordre de sync-waves possible sur des ressources de chart non annotables). Le mot de passe de ChaosCenter doit respecter 8-16 caractères avec majuscule, minuscule, chiffre et spécial.
