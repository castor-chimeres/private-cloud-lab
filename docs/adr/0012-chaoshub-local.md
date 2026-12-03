# ADR-0012 : ChaosHub local depuis la copie vendorisée

- Statut : accepté — révisé le 2026-12-03 (ADR-0013)
- Date : 2026-12-03

## Contexte
ChaosCenter clone par défaut `github.com/litmuschaos/chaos-charts` (branche v3.30.x) et ne sait pas lire un sous-dossier d'un dépôt.

## Décision
`lab.ps1 publish` pousse `vendor/chaos-charts` à la racine du dépôt `chaos-charts.git` (commit déterministe) ; le Job PostSync `litmus-chaoshub` de l'application `litmus` (`apps/litmus/chaoshub/`) ajoute le hub « chaos-lab ChaosHub » (`git://git-source...`) ou le resynchronise. Résultat vérifié : 53 fautes, 10 expériences prédéfinies disponibles.

## Conséquences
Le hub par défaut « Litmus ChaosHub » (GitHub, requiert Internet) reste présent : il est créé par ChaosCenter et marqué par défaut, il n'est pas supprimable proprement. Les 10 workflows prédéfinis du catalogue upstream référencent des images `:latest` (contenu upstream conservé tel quel).

Révision 2026-12-03 :
- La copie publiée subit la même réécriture de registre (`litmuschaos.docker.scarf.sh/` → `docker.io/`) que le catalogue `apps/litmus/faults` : une fault ajoutée depuis l'UI installe une définition identique à celle gérée par Argo CD.
- Le serveur ne met à jour son clone qu'en *fast-forward*. Le dépôt `chaos-charts` étant un commit unique déterministe, tout changement de contenu provoque `non-fast-forward update` et le hub restait figé (constaté : clone `9ad689a` avec registre scarf alors que la source était `da6a51b`). Le Job supprime alors le hub et le ré-ajoute (`deleteChaosHub` + `addChaosHub`, API officielle) ; son identifiant change, rien ne le référence. Vérifié : clone à jour, 53 faults, resynchronisation suivante « Successfully synced ».
- Le Job vérifie que ChaosCenter expose exactement `FAULTS_TOTAL` faults (ConfigMap `litmus-fault-catalog`).
