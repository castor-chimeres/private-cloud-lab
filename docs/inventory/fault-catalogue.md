# Inventaire des fautes natives (chaos-charts 3.30.0)

Généré par `tools/gen_inventory.py` (`lab.ps1 inventory`) depuis `vendor/chaos-charts`. Statuts de validation issus de `reports/validation.json` (exécutions réelles uniquement).

Légende : **testé** = exécuté avec succès dans le labo ; **testé-échec** = exécuté, hypothèse réfutée ou erreur (voir preuve) ; **compatible-non-testé** ; **conditionnel** = infrastructure/accès supplémentaire requis ; **non-applicable** = cible absente du labo (la faute reste dans le catalogue et visible dans ChaosCenter).

Synthèse : compatible-non-testé = 26, conditionnel = 11, non-applicable = 16 — total 53 fautes.

| Faute | Catégorie | Cible | Risque | Privilèges | Compatibilité labo | Validation | Prérequis / note |
|---|---|---|---|---|---|---|---|
| aws-az-chaos | aws | AWS | moyen | namespace | non-applicable | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| aws-ssm-chaos-by-id | aws | AWS | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| aws-ssm-chaos-by-tag | aws | AWS | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| ebs-loss-by-id | aws | AWS | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| ebs-loss-by-tag | aws | AWS | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| ec2-stop-by-id | aws | AWS | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| ec2-stop-by-tag | aws | AWS | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| rds-instance-stop | aws | AWS | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| azure-disk-loss | azure | Azure | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un abonnement Azure : absent du labo |
| azure-instance-stop | azure | Azure | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un abonnement Azure : absent du labo |
| gcp-vm-disk-loss-by-label | gcp | GCP | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un projet GCP : absent du labo |
| gcp-vm-disk-loss | gcp | GCP | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un projet GCP : absent du labo |
| gcp-vm-instance-stop-by-label | gcp | GCP | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un projet GCP : absent du labo |
| gcp-vm-instance-stop | gcp | GCP | élevé | cluster-scope | non-applicable | non-applicable | Nécessite un projet GCP : absent du labo |
| container-kill | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| disk-fill | kubernetes | pod/workload | élevé | namespace | conditionnel | conditionnel | socket runtime containerd (/run/containerd/containerd.sock) |
| docker-service-kill | kubernetes | nœud | élevé | cluster-scope | non-applicable | non-applicable | accès aux nœuds (ClusterRole) |
| kubelet-service-kill | kubernetes | nœud | élevé | cluster-scope | conditionnel | conditionnel | accès aux nœuds (ClusterRole) |
| node-cpu-hog | kubernetes | nœud | élevé | cluster-scope | compatible | compatible-non-testé | accès aux nœuds (ClusterRole) |
| node-drain | kubernetes | nœud | élevé | cluster-scope | compatible | compatible-non-testé | accès aux nœuds (ClusterRole) |
| node-io-stress | kubernetes | nœud | élevé | cluster-scope | compatible | compatible-non-testé | accès aux nœuds (ClusterRole) |
| node-memory-hog | kubernetes | nœud | élevé | cluster-scope | compatible | compatible-non-testé | accès aux nœuds (ClusterRole) |
| node-poweroff | kubernetes | nœud | élevé | cluster-scope | conditionnel | conditionnel | accès aux nœuds (ClusterRole) |
| node-restart | kubernetes | nœud | élevé | cluster-scope | conditionnel | conditionnel | accès aux nœuds (ClusterRole) |
| node-taint | kubernetes | nœud | élevé | cluster-scope | compatible | compatible-non-testé | accès aux nœuds (ClusterRole) |
| pod-autoscaler | kubernetes | nœud | élevé | cluster-scope | compatible | compatible-non-testé | accès aux nœuds (ClusterRole) |
| pod-cpu-hog-exec | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | - |
| pod-cpu-hog | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-delete | kubernetes | pod/workload | faible | namespace | compatible | compatible-non-testé | - |
| pod-dns-error | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-dns-spoof | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-http-latency | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-http-modify-body | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-http-modify-header | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-http-reset-peer | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-http-status-code | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-io-stress | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-memory-hog-exec | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | - |
| pod-memory-hog | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-network-corruption | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-network-duplication | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-network-latency | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-network-loss | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-network-partition | kubernetes | pod/workload | élevé | namespace | compatible | compatible-non-testé | - |
| pod-network-rate-limit | kubernetes | pod/workload | moyen | namespace | compatible | compatible-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| k6-loadgen | load | application HTTP | moyen | namespace | conditionnel | conditionnel | Nécessite une application cible et un outil de charge (k6/locust) : non fournis |
| spring-boot-app-kill | spring-boot | Spring Boot | moyen | namespace | conditionnel | conditionnel | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| spring-boot-cpu-stress | spring-boot | Spring Boot | moyen | namespace | conditionnel | conditionnel | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| spring-boot-exceptions | spring-boot | Spring Boot | moyen | namespace | conditionnel | conditionnel | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| spring-boot-faults | spring-boot | Spring Boot | moyen | namespace | conditionnel | conditionnel | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| spring-boot-latency | spring-boot | Spring Boot | moyen | namespace | conditionnel | conditionnel | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| spring-boot-memory-stress | spring-boot | Spring Boot | moyen | namespace | conditionnel | conditionnel | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| vm-poweroff | vmware | VMware | moyen | namespace | non-applicable | non-applicable | Nécessite un vCenter : absent du labo |
