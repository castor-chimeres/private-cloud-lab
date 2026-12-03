# Inventaire des fautes natives (chaos-charts 3.30.0)

Généré par `tools/gen_inventory.py` (`lab.ps1 inventory`) depuis `vendor/chaos-charts`. Statuts de validation issus de `reports/validation.json` (exécutions réelles uniquement).

Légende : **testé** = injection exécutée jusqu'à un ChaosResult terminé (voir preuve) ; **applicable-non-testé** = au moins une expérience Podtato-head prête, jamais exécutée ; **non-applicable** = infrastructure ou accès absent du labo (la fault reste installée dans Kubernetes et consultable dans ChaosCenter).

Synthèse : applicable-non-testé = 23, non-applicable = 27, testé = 3 — total 53 faults ; 53 définitions installées dans Kubernetes (app Argo CD `litmus`) ; 26 applicables au labo.

| Fault | Catégorie | Cible | Risque | Privilèges | Installée (app litmus) | Applicabilité | Expériences Podtato-head | Validation | Prérequis / note |
|---|---|---|---|---|---|---|---|---|---|
| aws-az-chaos | aws | AWS | moyen | namespace | oui | non-applicable | - | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| aws-ssm-chaos-by-id | aws | AWS | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| aws-ssm-chaos-by-tag | aws | AWS | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| ebs-loss-by-id | aws | AWS | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| ebs-loss-by-tag | aws | AWS | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| ec2-stop-by-id | aws | AWS | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| ec2-stop-by-tag | aws | AWS | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| rds-instance-stop | aws | AWS | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo |
| azure-disk-loss | azure | Azure | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un abonnement Azure : absent du labo |
| azure-instance-stop | azure | Azure | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un abonnement Azure : absent du labo |
| gcp-vm-disk-loss-by-label | gcp | GCP | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un projet GCP : absent du labo |
| gcp-vm-disk-loss | gcp | GCP | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un projet GCP : absent du labo |
| gcp-vm-instance-stop-by-label | gcp | GCP | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un projet GCP : absent du labo |
| gcp-vm-instance-stop | gcp | GCP | élevé | cluster-scope | oui | non-applicable | - | non-applicable | Nécessite un projet GCP : absent du labo |
| container-kill | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-container-kill-hat, podtato-cascade-failure, podtato-recovery-validation | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| disk-fill | kubernetes | pod/workload | élevé | namespace | oui | applicable | podtato-disk-fill-right-leg | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| docker-service-kill | kubernetes | nœud | élevé | cluster-scope | oui | non-applicable | - | non-applicable | accès aux nœuds (ClusterRole); runtime containerd : le service docker n'existe pas dans les nœuds |
| kubelet-service-kill | kubernetes | nœud | élevé | cluster-scope | oui | applicable | podtato-kubelet-service-kill-worker | applicable-non-testé | accès aux nœuds (ClusterRole) |
| node-cpu-hog | kubernetes | nœud | élevé | cluster-scope | oui | applicable | podtato-node-cpu-hog-worker | applicable-non-testé | accès aux nœuds (ClusterRole) |
| node-drain | kubernetes | nœud | élevé | cluster-scope | oui | applicable | podtato-node-drain-worker | applicable-non-testé | accès aux nœuds (ClusterRole) |
| node-io-stress | kubernetes | nœud | élevé | cluster-scope | oui | applicable | podtato-node-io-stress-worker | applicable-non-testé | accès aux nœuds (ClusterRole) |
| node-memory-hog | kubernetes | nœud | élevé | cluster-scope | oui | applicable | podtato-node-memory-hog-worker | applicable-non-testé | accès aux nœuds (ClusterRole) |
| node-poweroff | kubernetes | nœud | élevé | cluster-scope | oui | non-applicable | - | non-applicable | accès aux nœuds (ClusterRole); nécessite un accès SSH ; éteindrait définitivement un conteneur-nœud minikube (non récupérable sans `minikube start`) |
| node-restart | kubernetes | nœud | élevé | cluster-scope | oui | non-applicable | - | non-applicable | accès aux nœuds (ClusterRole); nécessite un accès SSH au nœud (clé privée en Secret) : aucun credential dans le labo ; redémarrerait le conteneur-nœud minikube |
| node-taint | kubernetes | nœud | élevé | cluster-scope | oui | applicable | podtato-node-taint-worker | applicable-non-testé | accès aux nœuds (ClusterRole) |
| pod-autoscaler | kubernetes | nœud | élevé | cluster-scope | oui | applicable | podtato-pod-autoscaler-hat | applicable-non-testé | accès aux nœuds (ClusterRole) |
| pod-cpu-hog-exec | kubernetes | pod/workload | moyen | namespace | oui | non-applicable | - | non-applicable | exécute md5sum dans le conteneur cible : images Podtato-head sans shell (vérifié : exec sh -> not found) |
| pod-cpu-hog | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-cpu-hog-hat, podtato-chain-delete-then-cpu, podtato-cpu-memory-simultaneous, podtato-cascade-failure | testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-delete | kubernetes | pod/workload | faible | namespace | oui | applicable | podtato-pod-delete-hat, podtato-pod-delete-left-leg, podtato-pod-delete-multi, podtato-microservice-failure-right-arm, podtato-entry-failure, podtato-chain-delete-then-cpu, podtato-sequential-microservice-deletion, podtato-network-then-pod-delete, podtato-parallel-delete-and-latency, podtato-multi-service-failure, podtato-cascade-failure, podtato-recovery-validation, podtato-resilience-benchmark | testé | - |
| pod-dns-error | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-dns-error-entry | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-dns-spoof | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-dns-spoof-entry | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-http-latency | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-http-latency-hat | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-http-modify-body | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-http-modify-body-hat | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-http-modify-header | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-http-modify-header-hat | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-http-reset-peer | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-http-reset-peer-hat | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-http-status-code | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-http-status-code-hat | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-io-stress | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-io-stress-right-leg | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-memory-hog-exec | kubernetes | pod/workload | moyen | namespace | oui | non-applicable | - | non-applicable | exécute dd dans le conteneur cible : images Podtato-head sans shell |
| pod-memory-hog | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-memory-hog-left-arm, podtato-cpu-memory-simultaneous, podtato-cascade-failure | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-network-corruption | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-network-corruption-hat | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-network-duplication | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-network-duplication-hat | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-network-latency | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-network-latency-hat, podtato-dns-latency-entry, podtato-inter-service-latency-entry-hat, podtato-network-then-pod-delete, podtato-parallel-delete-and-latency, podtato-progressive-degradation, podtato-resilience-benchmark | testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-network-loss | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-network-loss-hat, podtato-progressive-degradation, podtato-recovery-validation | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| pod-network-partition | kubernetes | pod/workload | élevé | namespace | oui | applicable | podtato-pod-network-partition-hat, podtato-progressive-degradation | applicable-non-testé | - |
| pod-network-rate-limit | kubernetes | pod/workload | moyen | namespace | oui | applicable | podtato-pod-network-rate-limit-hat, podtato-progressive-degradation | applicable-non-testé | socket runtime containerd (/run/containerd/containerd.sock) |
| k6-loadgen | load | application HTTP | moyen | namespace | oui | non-applicable | - | non-applicable | image upstream ghcr.io/grafana/k6-operator:latest-runner (tag latest interdit par la politique de vendorisation) + script k6 en Secret à fournir ; utilisable après épinglage d'une image runner |
| spring-boot-app-kill | spring-boot | Spring Boot | moyen | namespace | oui | non-applicable | - | non-applicable | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| spring-boot-cpu-stress | spring-boot | Spring Boot | moyen | namespace | oui | non-applicable | - | non-applicable | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| spring-boot-exceptions | spring-boot | Spring Boot | moyen | namespace | oui | non-applicable | - | non-applicable | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| spring-boot-faults | spring-boot | Spring Boot | moyen | namespace | oui | non-applicable | - | non-applicable | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| spring-boot-latency | spring-boot | Spring Boot | moyen | namespace | oui | non-applicable | - | non-applicable | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| spring-boot-memory-stress | spring-boot | Spring Boot | moyen | namespace | oui | non-applicable | - | non-applicable | Nécessite une application Spring Boot avec Chaos Monkey : absente du labo |
| vm-poweroff | vmware | VMware | moyen | namespace | oui | non-applicable | - | non-applicable | Nécessite un vCenter : absent du labo |
