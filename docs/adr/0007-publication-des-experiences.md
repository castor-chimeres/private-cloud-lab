# ADR-0007 : Publication des expériences dans ChaosCenter

- Statut : accepté — révisé le 2026-12-03 par l'ADR-0013 (source déclarative, idempotence, vérifications)
- Date : 2026-12-03

## Contexte
ChaosCenter 3.x stocke les expériences dans MongoDB (pas de CRD) ; Git est la source de vérité souhaitée.
L'introspection GraphQL est désactivée sur le serveur déployé : le schéma a été établi par requêtes réelles
(`listExperiment`, `getExperiment`, `saveChaosExperiment`, `deleteChaosExperiment`, `listProbes`, `addProbe`,
`updateProbe`, `listInfras`, `listChaosHub`, `syncChaosHub`, `listChaosFaults`, `runChaosExperiment`).

## Décision
Les expériences sont des `WorkflowTemplate` générés dans `apps/podtato-head/chaos/experiments/` et synchronisés par
Argo CD. Le Job `PostSync` `podtato-chaos-publisher` (`publisher/publish.py`) les convertit en Workflow ChaosCenter
(probes inline → `probeRef`) et les publie via `saveChaosExperiment` avec un ID stable (= nom). Idempotence : un hash du
manifest, de la description, des tags et de l'infra est stocké en tag `sha-…` **dans ChaosCenter** ; il est comparé à
chaque exécution. Les probes sont créées (`addProbe`) ou mises à jour (`updateProbe`). **Le Job ne déclenche jamais**
(`runChaosExperiment` n'y apparaît pas). Mécanisme GitOps natif de Litmus écarté : il exige un dépôt accessible en
écriture et des identifiants, et ne gère pas les probes ni la vérification ; un contrôleur dédié serait plus complexe
qu'un hook idempotent.

## Conséquences
Contraintes découvertes dans le serveur 3.30.0 : les ChaosEngine d'un workflow doivent utiliser `generateName`, toutes
leurs annotations doivent être des listes JSON `probeRef`, et le texte de l'engine ne doit pas contenir `}}` (YAML, pas
JSON) ; le générateur et le publisher le vérifient. Règles de réconciliation : une expérience en cours d'exécution n'est
ni modifiée ni supprimée (report à la synchronisation suivante) ; seules les expériences portant le tag
`managed-by-gitops` et absentes de Git sont supprimées ; une expérience créée dans l'UI n'est jamais touchée ; une
modification faite dans l'UI sur une expérience gérée est écrasée à la publication suivante (Git fait foi).
