# ADR-0011 : Patch identifié du chart Podtato-head

- Statut : accepté
- Date : 2026-12-03

## Contexte
Le chart upstream 0.2.7 n'expose pas les sondes (commentées) ni d'`affinity` par composant.

## Décision
Un patch unique et versionné (`vendor/patches/podtato-head-probes.patch`) remplace les sondes commentées par un bloc piloté par `.Values.probes` et ajoute la clé `probes: {}`. Appliqué par `lab.ps1 vendor` après le checkout du commit fixé ; checksum de l'arbre dans `versions.lock.yaml`.

## Conséquences
Seule modification des sources upstream, identifiable et rejouable. PDB et NetworkPolicies ne sont pas patchés dans le chart : ils vivent dans un chart local séparé.
