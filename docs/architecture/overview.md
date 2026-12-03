# Architecture

```
 Windows (PowerShell)                          Minikube profil « chaos-lab » (1 ou 3 nœuds, containerd, Calico)
 ┌─────────────┐  bootstrap seulement        ┌────────────────────────────────────────────────────────────────┐
 │  lab.ps1    │ ─────────────────────────▶  │ ns git-source   : git daemon (chaos-lab.git, chaos-charts.git)  │◀─ lab.ps1 publish
 │ (pilotage,  │  minikube+Calico, secrets,  │ ns argocd       : Argo CD v3.6 (auto-géré par l'app `argocd`)   │      (git push)
 │  verify)    │  helm install argocd,       │      │ App of Apps `chaos-lab` (gitops/applications)            │
 └─────────────┘  application racine         │      ├─ argocd        (chart vendorisé, values partagées)       │
        │ port-forwards 127.0.0.1             │      ├─ litmus        ns litmus : ChaosCenter, MongoDB, agent   │
        ▼                                     │      │               (CRD, RBAC, operator, subscriber,          │
  :8443 Argo CD  :9091 ChaosCenter :8080 app  │      │                workflow-controller), Job d'enregistrement│
                                              │      └─ podtato-head  ns podtato-head : app + PDB/NetPol +     │
                                              │                      générateur de trafic ; ns litmus : fautes, │
                                              │                      engines (stop), RBAC, probes, workflows,   │
                                              │                      Job de publication ChaosCenter             │
                                              └────────────────────────────────────────────────────────────────┘
```

## Ordre de déploiement (garanti et vérifié, pas supposé)
1. Namespaces (wave -5, `Prune=false`) → 2. CRD (chart agent) → 3. RBAC/ServiceAccounts → 4. contrôleurs (operator, workflow-controller, subscriber) → 5. plateforme (MongoDB, auth, server, frontend) → 6. enregistrement de l'infra (Job `litmus-registration`, convergence : l'agent attend `subscriber-secret`) → 7. application métier (Application `podtato-head` wave 10, après `litmus` Healthy) → 8. fautes/engines/workflows (wave 10 dans l'app) puis publication (hook PostSync).
Les sync-waves d'une App of Apps ne garantissent pas la readiness fonctionnelle : `verify` contrôle explicitement infra active, hub disponible, expériences publiées.

## Trois niveaux de résilience à ne pas confondre
- **Workload** (Podtato-head) : profils fragile/résilient, objet des expériences.
- **Cluster** : nœuds, Calico ; touché par les expériences « nœud » (confirmation obligatoire).
- **Plateforme de chaos** (Argo CD, Litmus, MongoDB à 1 réplique) : volontairement non ciblée ; les engines ne visent que `podtato-head`.

## Garde-fous implémentés
Contexte vérifié, kubeconfig dédié, ports 127.0.0.1, aucun secret dans Git, ChaosEngine en `stop`, RBAC des injections = union des permissions des fautes utilisées (moindre privilège), namespaces/CRD en `Prune=false,Delete=false`, garde `confirmNodeChaos` sur les workflows nœud, `lab.ps1 destroy` avec confirmation explicite.
