# ADR-0009 : Profils fragile / résilient

- Statut : accepté
- Date : 2026-12-03

## Contexte
Mêmes expériences, deux configurations, bascule déclarative.

## Décision
Un fichier de valeurs par profil (`apps/podtato-head/profiles/*.yaml`) est consommé par le chart podtato vendorisé ET par un petit chart `resilience` (PDB, NetworkPolicies). Le profil actif est la ligne `valueFiles` de `gitops/applications/podtato-head.yaml` : `lab.ps1 profile X` modifie Git puis laisse Argo CD réconcilier.

## Conséquences
Bascule = commit Git. Une synchronisation en cours bloquée sur l'ancien profil doit être interrompue (géré par `Set-Profile`). Les sondes ciblent `/metrics` pour les parties (le chart upstream n'a pas de route `/`) ; l'accès réseau de l'entry est ouvert au namespace `litmus` car les probes HTTP s'exécutent depuis les runners Litmus.
