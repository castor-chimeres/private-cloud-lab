# ADR-0012 : ChaosHub local depuis la copie vendorisée

- Statut : accepté
- Date : 2026-12-03

## Contexte
ChaosCenter clone par défaut `github.com/litmuschaos/chaos-charts` (branche v3.30.x) et ne sait pas lire un sous-dossier d'un dépôt.

## Décision
`lab.ps1 publish` pousse `vendor/chaos-charts` à la racine du dépôt `chaos-charts.git` (commit déterministe) ; le Job d'enregistrement ajoute le hub « chaos-lab ChaosHub » (`git://git-source...`). Résultat vérifié : 53 fautes, 10 expériences prédéfinies disponibles.

## Conséquences
Le hub par défaut « Litmus ChaosHub » (GitHub, requiert Internet) reste présent : il est créé par ChaosCenter et marqué par défaut, il n'est pas supprimable proprement. Les 10 workflows prédéfinis du catalogue upstream référencent des images `:latest` (contenu upstream conservé tel quel).
