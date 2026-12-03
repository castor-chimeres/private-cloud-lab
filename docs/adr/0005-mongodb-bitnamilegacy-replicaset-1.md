# ADR-0005 : MongoDB : images bitnamilegacy, réplicaset à 1 membre

- Statut : accepté
- Date : 2026-12-03

## Contexte
Le chart litmus dépend de MongoDB Bitnami (dépôt d'index archivé) ; les images ont quitté `docker.io/bitnami` (le chart upstream référence déjà `bitnamilegacy/*`). Le Job `wait-for-mongodb` exécute `rs.status()`, donc exige un réplicaset.

## Décision
Sous-chart `mongodb 12.1.11` vendorisé (tgz fourni par upstream dans `charts/`), images `bitnamilegacy/mongodb:8.0.13-debian-12-r0`, architecture `replicaset` avec **1** réplique, sans arbitre, PVC 4 Gi, mots de passe fournis par un Secret hors Git.

## Conséquences
Images legacy non maintenues (risque sécurité accepté pour un labo local, à remplacer pour toute autre utilisation) ; 1 seul membre = pas de haute disponibilité de la base (résilience de la plateforme ≠ résilience du workload).
