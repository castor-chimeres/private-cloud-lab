# ADR-0008 : Cycle de vie des ressources de chaos

- Statut : accepté
- Date : 2026-12-03

## Contexte
Argo CD ne doit ni déclencher, ni relancer, ni supprimer d'injection.

## Décision
ChaosExperiment, RBAC, probes, ChaosEngine **statiques en `engineState: stop`** sont déclaratifs (application podtato-head, sync-wave 10). `ignoreDifferences` sur `/spec/engineState`, `/status`, finalizers des ChaosEngine : démarrer/arrêter un engine à la main ou via Litmus ne crée pas de dérive. Les Workflow, ChaosEngine dynamiques, ChaosResult, runners/helpers sont créés par Litmus/Argo Workflows : jamais dans Git, donc jamais recréés ni élagués. Chaque workflow a un `onExit` qui supprime ses engines (nettoyage garanti même sur échec) et une `activeDeadlineSeconds`.

## Conséquences
Le self-healing recrée un ChaosEngine supprimé mais toujours en `stop` (testé). Prune ne touche que ce qui est dans Git. Les ChaosResult restent après nettoyage (historique aussi dans ChaosCenter).
