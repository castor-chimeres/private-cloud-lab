# Expériences Podtato-head (générées)

| Workflow | Faute(s) | Catégorie | Hypothèse | Blast radius | Durée max | Confirmation |
|---|---|---|---|---|---|---|
| podtato-pod-delete-hat | pod-delete | workload | Si le pod `hat` est supprimé, l'application reste disponible (profil résilient) ou se rétablit seule (profil fragile). | 1 composant (hat), namespace podtato-head | 120s | non |
| podtato-container-kill-hat | container-kill | workload | Le kill du conteneur `hat` est absorbé par le redémarrage kubelet ; le service reste disponible. | 1 conteneur (hat) | 120s | non |
| podtato-pod-cpu-hog-hat | pod-cpu-hog | workload | Une saturation CPU du `hat` n'empêche pas l'application de répondre (limites CPU du profil résilient). | 1 conteneur (hat), 1 coeur | 150s | non |
| podtato-pod-memory-hog-left-arm | pod-memory-hog | workload | Une pression mémoire sur `left-arm` (limite 128Mi en résilient) provoque au pire un OOMKill récupéré par kubelet. | 1 conteneur (left-arm) | 150s | non |
| podtato-pod-io-stress-right-leg | pod-io-stress | workload | Un stress I/O sur `right-leg` ne dégrade pas la disponibilité (application sans état disque). | 1 conteneur (right-leg) | 150s | non |
| podtato-pod-delete-left-leg | pod-delete | workload | Si le pod `left-leg` est supprimé, l'application reste disponible ou se rétablit seule. | 1 composant (left-leg) | 120s | non |
| podtato-pod-network-latency-hat | pod-network-latency | network | Une latence de 2 s vers `hat` dégrade le temps de réponse sans rendre l'application indisponible. | 1 pod (hat) ; interface eth0 | 150s | non |
| podtato-pod-network-loss-hat | pod-network-loss | network | Une perte de paquets totale vers `hat` est détectée ; l'application se rétablit après l'injection. | 1 pod (hat) | 150s | non |
| podtato-pod-network-corruption-hat | pod-network-corruption | network | 50 % de paquets corrompus vers `hat` sont absorbés par les retransmissions TCP. | 1 pod (hat) | 150s | non |
| podtato-pod-network-duplication-hat | pod-network-duplication | network | La duplication de paquets vers `hat` n'a pas d'impact fonctionnel. | 1 pod (hat) | 150s | non |
| podtato-pod-dns-error-entry | pod-dns-error | network | Une panne DNS pour `hat` côté `entry` rend l'assemblage incomplet pendant l'injection ; retour à la normale ensuite. | 1 pod (entry), résolution de podtato-head-hat | 150s | non |
| podtato-pod-network-partition-hat | pod-network-partition | network | Une partition réseau isolant `hat` (NetworkPolicy temporaire, appliquée par Calico) est détectée puis levée. | 1 composant (hat) isolé via NetworkPolicy | 150s | non |
| podtato-node-drain-worker | node-drain | node | Le drain du worker chaos-lab-m03 (indisponibilité d'un worker) laisse l'application disponible en profil résilient. | 1 nœud (chaos-lab-m03) : TOUS les pods qui y tournent, y compris la plateforme éventuellement | 240s | oui |
| podtato-node-cpu-hog-worker | node-cpu-hog | node | La saturation CPU du worker n'interrompt pas l'application. | 1 nœud (chaos-lab-m03) | 180s | oui |
| podtato-node-memory-hog-worker | node-memory-hog | node | 30 % de mémoire consommée sur le worker n'interrompt pas l'application. | 1 nœud (chaos-lab-m03) | 180s | oui |
| podtato-node-io-stress-worker | node-io-stress | node | Une pression disque (10 %) sur le worker n'interrompt pas l'application. | 1 nœud (chaos-lab-m03), stockage | 180s | oui |
| podtato-chain-delete-then-cpu | pod-delete → pod-cpu-hog | composé | Deux fautes successives sur `hat` ne cumulent pas leurs effets : l'application se rétablit entre les deux. | multi-composants | 270s | non |
| podtato-parallel-delete-and-latency | pod-delete+pod-network-latency | composé | Une suppression de pod et une latence réseau simultanées restent absorbées par le profil résilient. | multi-composants | 150s | non |
| podtato-progressive-degradation | pod-network-latency → pod-network-loss → pod-network-partition | composé | L'application se dégrade graduellement et se rétablit totalement à la fin. | multi-composants | 450s | non |
| podtato-multi-service-failure | pod-delete+pod-delete | composé | Défaillance simultanée de `hat` et `left-leg` : le profil résilient (2 réplicas + PDB) reste disponible, le fragile non. | multi-composants | 120s | non |
| podtato-cascade-failure | container-kill → pod-cpu-hog+pod-memory-hog → pod-delete | composé | Une cascade de défaillances sur plusieurs composants est récupérée ; les probes EOT valident le rétablissement. | multi-composants | 390s | non |
