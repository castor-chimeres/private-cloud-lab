#!/usr/bin/env python3
"""Inventaire exhaustif du catalogue vendorisé vendor/chaos-charts/faults/** -> docs/inventory/fault-catalogue.{md,json}.
Le statut de validation vient de reports/validation.json (résultats RÉELS d'exécutions) : rien n'est marqué « testé » sans preuve.
Usage : python3 tools/gen_inventory.py
"""
import glob, json, os, yaml
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FAULTS = os.path.join(ROOT, "vendor/chaos-charts/faults")
VAL = os.path.join(ROOT, "reports/validation.json")
validated = json.load(open(VAL)) if os.path.exists(VAL) else {}

# Matrice de compatibilité avec CE laboratoire (minikube docker, 3 nœuds, containerd, Calico)
CAT_RULES = {
 "kubernetes": ("compatible", "Cluster Kubernetes local"),
 "aws": ("non-applicable", "Nécessite un compte AWS (EC2/EBS/RDS/SSM) : absent du labo"),
 "azure": ("non-applicable", "Nécessite un abonnement Azure : absent du labo"),
 "gcp": ("non-applicable", "Nécessite un projet GCP : absent du labo"),
 "vmware": ("non-applicable", "Nécessite un vCenter : absent du labo"),
 "load": ("conditionnel", "Nécessite une application cible et un outil de charge (k6/locust) : non fournis"),
 "spring-boot": ("conditionnel", "Nécessite une application Spring Boot avec Chaos Monkey : absente du labo"),
}
# surcharges par faute (limitation technique réelle, justifiée)
OVERRIDES = {
 "node-restart": ("conditionnel", "Nécessite un accès SSH au nœud (secret) ; nœuds minikube = conteneurs Docker"),
 "node-poweroff": ("conditionnel", "Nécessite un accès SSH au nœud ; destructif pour un nœud minikube"),
 "kubelet-service-kill": ("conditionnel", "Agit sur le service systemd kubelet via nsenter dans un nœud conteneurisé ; risque pour le cluster"),
 "docker-service-kill": ("non-applicable", "Runtime = containerd (le service docker n'existe pas dans les nœuds)"),
 "disk-fill": ("conditionnel", "Nécessite un pod avec ephemeral-storage ; le kubelet doit évincer : à valider"),
 "pod-autoscaler": ("compatible", "Cluster Kubernetes local"),
}
HIGH = {"node-drain","node-poweroff","node-restart","node-taint","kubelet-service-kill","docker-service-kill","disk-fill","node-io-stress","node-cpu-hog","node-memory-hog","pod-network-partition"}
MEDIUM_PREFIX = ("pod-network","pod-dns","pod-http","container-kill","pod-cpu","pod-memory","pod-io")

def risk(name, d):
    if name in HIGH: return "élevé"
    if name.startswith(MEDIUM_PREFIX): return "moyen"
    if d.get("scope") == "Cluster": return "élevé"
    return "faible" if name.startswith("pod-delete") else "moyen"

rows = []
for f in sorted(glob.glob(os.path.join(FAULTS, "*", "*", "fault.yaml"))):
    cat = f.split(os.sep)[-3]; name = f.split(os.sep)[-2]
    d = yaml.safe_load(open(f))
    sd = d["spec"]["definition"]
    perms = sorted({f"{'/'.join(r['resources'])}:{','.join(r['verbs'])}" for r in sd.get("permissions", [])})
    privileged = bool((sd.get("securityContext") or {}).get("containerSecurityContext", {}).get("privileged")) or bool(sd.get("hostPID"))
    env = {e["name"]: e.get("value", "") for e in sd.get("env", [])}
    needs_sock = "SOCKET_PATH" in env
    compat, why = OVERRIDES.get(name) or CAT_RULES.get(cat, ("inconnu", "Catégorie non classée"))
    v = validated.get(name)
    if v: status = v["status"]
    else: status = {"compatible": "compatible-non-testé", "conditionnel": "conditionnel", "non-applicable": "non-applicable"}.get(compat, compat)
    prereq = []
    if needs_sock: prereq.append("socket runtime containerd (/run/containerd/containerd.sock)")
    if cat == "kubernetes" and sd.get("scope") == "Cluster": prereq.append("accès aux nœuds (ClusterRole)")
    if cat != "kubernetes": prereq.append(why)
    target = ("nœud" if sd.get("scope") == "Cluster" else "pod/workload") if cat == "kubernetes" else {"aws":"AWS","azure":"Azure","gcp":"GCP","vmware":"VMware","load":"application HTTP","spring-boot":"Spring Boot"}[cat]
    desc = (d.get("description") or {}).get("message", "").strip().replace("\n", " ")
    rows.append(dict(name=name, category=cat, description=desc[:160], scope=sd.get("scope"), target=target,
                     prerequisites=prereq, permissions=perms, privileged=privileged, risk=risk(name, sd),
                     compatibility=compat, compatibility_note=why, validation=status,
                     evidence=(v or {}).get("evidence"), image=sd.get("image"),
                     env=sorted(env)))

os.makedirs(os.path.join(ROOT, "docs/inventory"), exist_ok=True)
json.dump(rows, open(os.path.join(ROOT, "docs/inventory/fault-catalogue.json"), "w"), indent=1, ensure_ascii=False)
from collections import Counter
c = Counter(r["validation"] for r in rows)
out = ["# Inventaire des fautes natives (chaos-charts 3.30.0)", "",
       "Généré par `tools/gen_inventory.py` (`lab.ps1 inventory`) depuis `vendor/chaos-charts`. Statuts de validation issus de `reports/validation.json` (exécutions réelles uniquement).", "",
       "Légende : **testé** = exécuté avec succès dans le labo ; **testé-échec** = exécuté, hypothèse réfutée ou erreur (voir preuve) ; **compatible-non-testé** ; **conditionnel** = infrastructure/accès supplémentaire requis ; **non-applicable** = cible absente du labo (la faute reste dans le catalogue et visible dans ChaosCenter).", "",
       "Synthèse : " + ", ".join(f"{k} = {v}" for k, v in sorted(c.items())) + f" — total {len(rows)} fautes.", "",
       "| Faute | Catégorie | Cible | Risque | Privilèges | Compatibilité labo | Validation | Prérequis / note |", "|---|---|---|---|---|---|---|---|"]
for r in rows:
    out.append(f"| {r['name']} | {r['category']} | {r['target']} | {r['risk']} | {'privilégié/hostPID' if r['privileged'] else ('cluster-scope' if r['scope']=='Cluster' else 'namespace')} | {r['compatibility']} | {r['validation']} | {'; '.join(r['prerequisites']) or '-'} |")
open(os.path.join(ROOT, "docs/inventory/fault-catalogue.md"), "w").write("\n".join(out) + "\n")
print(f"{len(rows)} fautes ; " + ", ".join(f"{k}={v}" for k, v in sorted(c.items())))
