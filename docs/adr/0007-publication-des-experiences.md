# ADR-0007 : Publication des expériences dans ChaosCenter

- Statut : accepté
- Date : 2026-12-03

## Contexte
ChaosCenter 3.x stocke les expériences dans MongoDB (pas de CRD) ; Git est la source de vérité souhaitée.

## Décision
Les workflows (Argo Workflow YAML + annotations d'hypothèse) sont générés dans `apps/podtato-head/chaos/workflows/`, regroupés dans le ConfigMap `podtato-chaos-workflows` et publiés par un Job `PostSync` (`podtato-chaos-publisher`) via `saveChaosExperiment`. Idempotence par hash (ConfigMap `chaos-publish-state`). Les probes sont créées une fois (`addProbe`) et référencées par `probeRef`. **Le Job ne déclenche jamais** (`runChaosExperiment` n'y apparaît pas).

## Conséquences
Contraintes découvertes dans le code serveur 3.30.0 : les ChaosEngine d'un workflow doivent utiliser `generateName`, toutes leurs annotations doivent être des listes JSON `probeRef` (les métadonnées d'hypothèse sont donc portées par le Workflow), et le texte de l'engine ne doit pas contenir `}}` (donc YAML et non JSON). Une modification faite dans l'UI sur une expérience `podtato-*` est écrasée à la prochaine republication d'une définition modifiée dans Git ; une expérience créée dans l'UI sous un autre nom n'est jamais touchée (« expérimentale »).
