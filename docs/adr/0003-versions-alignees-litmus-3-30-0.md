# ADR-0003 : Alignement sur Litmus 3.30.0

- Statut : accepté
- Date : 2026-12-03

## Contexte
À la date du labo, la dernière release est 3.33.0, mais le dépôt `litmus-helm` publie au tag `kubernetes-chaos-3.33.0` un chart `litmus` (ChaosCenter) en **3.30.0** et un `litmus-agent` en 3.30.1 (appVersion 3.30.0). Le chart ne suit pas la release applicative.

## Décision
Plateforme, agent et catalogue `chaos-charts` sont tous épinglés en **3.30.0** (images `litmusportal-*:3.30.0`, `go-runner:3.30.0`...). Les charts `litmus-core`/`kubernetes-chaos` (3.33.0) ne sont pas vendorisés : redondants avec les CRD du chart agent et source de désalignement.

## Conséquences
Combinaison testée par upstream plutôt que mélange 3.30/3.33. Mise à jour = changer ensemble versions du chart, des images et du catalogue (`lab.ps1 vendor` + `versions.lock.yaml`).
