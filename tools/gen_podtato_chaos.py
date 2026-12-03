#!/usr/bin/env python3
"""Génère apps/podtato-head/chaos/** à partir de la description unique des expériences ci-dessous
et du catalogue vendorisé vendor/chaos-charts (3.30.0). Outil de développement (les fichiers générés sont commités).
Usage : python3 tools/gen_podtato_chaos.py
"""
import copy, json, os, re, shutil, sys
import yaml

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CH = os.path.join(ROOT, "apps/podtato-head/chaos")
HUB = os.path.join(ROOT, "vendor/chaos-charts/faults/kubernetes")
NS_APP, NS_INFRA = "podtato-head", "litmus"
ENTRY = "http://podtato-head-entry.podtato-head.svc.cluster.local:9000/"
RUNTIME = {"CONTAINER_RUNTIME": "containerd", "SOCKET_PATH": "/run/containerd/containerd.sock"}
CHECKER, K8S = "litmuschaos/litmus-checker:3.30.0", "litmuschaos/k8s:3.30.0"

def lbl(c): return f"app.kubernetes.io/component=podtato-head-{c}"

def http_probe(name, mode, **rp):
    props = {"probeTimeout": "5s", "interval": "2s", "retry": 2, "attempt": 1, "stopOnFailure": False}
    props.update(rp)
    return {"name": name, "type": "httpProbe", "mode": mode, "runProperties": props,
            "httpProbe/inputs": {"url": ENTRY, "insecureSkipVerify": False,
                                 "method": {"get": {"criteria": "==", "responseCode": "200"}}}}

PROBES = {
  "podtato-entry-sot":        lambda: http_probe("podtato-entry-sot", "SOT"),
  "podtato-entry-continuous": lambda: http_probe("podtato-entry-continuous", "Continuous", interval="3s"),
  "podtato-entry-eot":        lambda: http_probe("podtato-entry-eot", "EOT", retry=10, interval="3s", probeTimeout="5s"),
}
STD = ["podtato-entry-sot", "podtato-entry-continuous", "podtato-entry-eot"]
EOT_ONLY = ["podtato-entry-sot", "podtato-entry-eot"]   # pour les fautes dont l'indisponibilité transitoire est attendue

# id, fault, catégorie, cible(s), env, probes, durée max (s), hypothèse, blast radius, arrêt, restauration, confirmation
E = []
def exp(id, fault, cat, targets, env, probes, dur, hyp, blast, stop, restore, confirm=False, title=None):
    E.append(dict(id=id, fault=fault, cat=cat, targets=targets, env=env, probes=probes, dur=dur, hyp=hyp,
                  blast=blast, stop=stop, restore=restore, confirm=confirm, title=title or id))

T = lambda s: str(s)
exp("pod-delete-hat", "pod-delete", "workload", ["hat"],
    {"TOTAL_CHAOS_DURATION": "30", "CHAOS_INTERVAL": "10", "FORCE": "false", "PODS_AFFECTED_PERC": "100"}, STD, 120,
    "Si le pod `hat` est supprimé, l'application reste disponible (profil résilient) ou se rétablit seule (profil fragile).",
    "1 composant (hat), namespace podtato-head", "Abandon du workflow ChaosCenter (Stop) ou `lab.ps1 abort`", "Probe EOT entry == 200 ; pods hat Ready")
exp("container-kill-hat", "container-kill", "workload", ["hat"],
    {"TOTAL_CHAOS_DURATION": "30", "CHAOS_INTERVAL": "10", "SIGNAL": "SIGKILL", "TARGET_CONTAINER": "podtato-head-hat", **RUNTIME}, STD, 120,
    "Le kill du conteneur `hat` est absorbé par le redémarrage kubelet ; le service reste disponible.",
    "1 conteneur (hat)", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT entry == 200 ; restartCount incrémenté")
exp("pod-cpu-hog-hat", "pod-cpu-hog", "workload", ["hat"],
    {"TOTAL_CHAOS_DURATION": "60", "CPU_CORES": "1", "CPU_LOAD": "100", "TARGET_CONTAINER": "podtato-head-hat", **RUNTIME}, STD, 150,
    "Une saturation CPU du `hat` n'empêche pas l'application de répondre (limites CPU du profil résilient).",
    "1 conteneur (hat), 1 coeur", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT entry == 200 ; CPU retombée")
exp("pod-memory-hog-left-arm", "pod-memory-hog", "workload", ["left-arm"],
    {"TOTAL_CHAOS_DURATION": "60", "MEMORY_CONSUMPTION": "100", "NUMBER_OF_WORKERS": "1", "TARGET_CONTAINER": "podtato-head-left-arm", **RUNTIME}, STD, 150,
    "Une pression mémoire sur `left-arm` (limite 128Mi en résilient) provoque au pire un OOMKill récupéré par kubelet.",
    "1 conteneur (left-arm)", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT entry == 200 ; pod Ready")
exp("pod-io-stress-right-leg", "pod-io-stress", "workload", ["right-leg"],
    {"TOTAL_CHAOS_DURATION": "45", "FILESYSTEM_UTILIZATION_PERCENTAGE": "10", "NUMBER_OF_WORKERS": "1", "TARGET_CONTAINER": "podtato-head-right-leg", **RUNTIME}, STD, 150,
    "Un stress I/O sur `right-leg` ne dégrade pas la disponibilité (application sans état disque).",
    "1 conteneur (right-leg)", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT entry == 200")
exp("pod-delete-left-leg", "pod-delete", "workload", ["left-leg"],
    {"TOTAL_CHAOS_DURATION": "30", "CHAOS_INTERVAL": "10", "FORCE": "false", "PODS_AFFECTED_PERC": "100"}, STD, 120,
    "Si le pod `left-leg` est supprimé, l'application reste disponible ou se rétablit seule.",
    "1 composant (left-leg)", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT entry == 200 ; pods left-leg Ready")
exp("pod-network-latency-hat", "pod-network-latency", "network", ["hat"],
    {"TOTAL_CHAOS_DURATION": "45", "NETWORK_LATENCY": "2000", "JITTER": "0", "TARGET_CONTAINER": "podtato-head-hat", "NETWORK_INTERFACE": "eth0", **RUNTIME}, STD, 150,
    "Une latence de 2 s vers `hat` dégrade le temps de réponse sans rendre l'application indisponible.",
    "1 pod (hat) ; interface eth0", "Stop ChaosCenter / `lab.ps1 abort` (tc nettoyé par le helper)", "Probe EOT entry == 200 ; latence revenue à la normale")
exp("pod-network-loss-hat", "pod-network-loss", "network", ["hat"],
    {"TOTAL_CHAOS_DURATION": "45", "NETWORK_PACKET_LOSS_PERCENTAGE": "100", "TARGET_CONTAINER": "podtato-head-hat", "NETWORK_INTERFACE": "eth0", **RUNTIME}, STD, 150,
    "Une perte de paquets totale vers `hat` est détectée ; l'application se rétablit après l'injection.",
    "1 pod (hat)", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT entry == 200")
exp("pod-network-corruption-hat", "pod-network-corruption", "network", ["hat"],
    {"TOTAL_CHAOS_DURATION": "45", "NETWORK_PACKET_CORRUPTION_PERCENTAGE": "50", "TARGET_CONTAINER": "podtato-head-hat", "NETWORK_INTERFACE": "eth0", **RUNTIME}, STD, 150,
    "50 % de paquets corrompus vers `hat` sont absorbés par les retransmissions TCP.",
    "1 pod (hat)", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT entry == 200")
exp("pod-network-duplication-hat", "pod-network-duplication", "network", ["hat"],
    {"TOTAL_CHAOS_DURATION": "45", "NETWORK_PACKET_DUPLICATION_PERCENTAGE": "50", "TARGET_CONTAINER": "podtato-head-hat", "NETWORK_INTERFACE": "eth0", **RUNTIME}, STD, 150,
    "La duplication de paquets vers `hat` n'a pas d'impact fonctionnel.",
    "1 pod (hat)", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT entry == 200")
exp("pod-dns-error-entry", "pod-dns-error", "network", ["entry"],
    {"TOTAL_CHAOS_DURATION": "45", "TARGET_HOSTNAMES": '["podtato-head-hat"]', "MATCH_SCHEME": "substring", "TARGET_CONTAINER": "podtato-head-entry", **RUNTIME}, EOT_ONLY, 150,
    "Une panne DNS pour `hat` côté `entry` rend l'assemblage incomplet pendant l'injection ; retour à la normale ensuite.",
    "1 pod (entry), résolution de podtato-head-hat", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT entry == 200")
exp("pod-network-partition-hat", "pod-network-partition", "network", ["hat"],
    {"TOTAL_CHAOS_DURATION": "45", "POLICY_TYPES": "all", "POD_SELECTOR": "{'app.kubernetes.io/component':'podtato-head-hat'}", "NAMESPACE_SELECTOR": "{'kubernetes.io/metadata.name':'podtato-head'}"}, EOT_ONLY, 150,
    "Une partition réseau isolant `hat` (NetworkPolicy temporaire, appliquée par Calico) est détectée puis levée.",
    "1 composant (hat) isolé via NetworkPolicy", "Stop ChaosCenter / `lab.ps1 abort` (la NetworkPolicy est supprimée à l'arrêt)", "Probe EOT entry == 200 ; NetworkPolicy temporaire supprimée", title="pod-network-partition (isolation d'un microservice)")
NODE = "chaos-lab-m03"
exp("node-drain-worker", "node-drain", "node", [],
    {"TOTAL_CHAOS_DURATION": "60", "TARGET_NODE": NODE}, EOT_ONLY, 240,
    f"Le drain du worker {NODE} (indisponibilité d'un worker) laisse l'application disponible en profil résilient.",
    f"1 nœud ({NODE}) : TOUS les pods qui y tournent, y compris la plateforme éventuellement", "Stop ChaosCenter / `lab.ps1 abort` (uncordon)", "Nœud Ready/schedulable ; probe EOT == 200", True)
exp("node-cpu-hog-worker", "node-cpu-hog", "node", [],
    {"TOTAL_CHAOS_DURATION": "60", "NODE_CPU_CORE": "1", "CPU_LOAD": "100", "TARGET_NODES": NODE}, STD, 180,
    "La saturation CPU du worker n'interrompt pas l'application.", f"1 nœud ({NODE})", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT == 200", True)
exp("node-memory-hog-worker", "node-memory-hog", "node", [],
    {"TOTAL_CHAOS_DURATION": "60", "MEMORY_CONSUMPTION_PERCENTAGE": "30", "NUMBER_OF_WORKERS": "1", "TARGET_NODES": NODE}, STD, 180,
    "30 % de mémoire consommée sur le worker n'interrompt pas l'application.", f"1 nœud ({NODE})", "Stop ChaosCenter / `lab.ps1 abort`", "Probe EOT == 200", True)
exp("node-io-stress-worker", "node-io-stress", "node", [],
    {"TOTAL_CHAOS_DURATION": "60", "FILESYSTEM_UTILIZATION_PERCENTAGE": "10", "NUMBER_OF_WORKERS": "1", "TARGET_NODES": NODE}, STD, 180,
    "Une pression disque (10 %) sur le worker n'interrompt pas l'application.", f"1 nœud ({NODE}), stockage", "Stop ChaosCenter / `lab.ps1 abort` (fichiers temporaires supprimés)", "Probe EOT == 200", True)

# Workflows composés : (id, titre, hypothèse, étapes = liste de groupes parallèles de ids d'expériences, stop, restore)
COMPOSED = [
 ("chain-delete-then-cpu", "Enchaînement de fautes (pod-delete puis CPU stress)",
  "Deux fautes successives sur `hat` ne cumulent pas leurs effets : l'application se rétablit entre les deux.",
  [["pod-delete-hat"], ["pod-cpu-hog-hat"]]),
 ("parallel-delete-and-latency", "Exécution parallèle (pod-delete left-leg + latence hat)",
  "Une suppression de pod et une latence réseau simultanées restent absorbées par le profil résilient.",
  [["pod-delete-left-leg", "pod-network-latency-hat"]]),
 ("progressive-degradation", "Dégradation progressive (latence, perte, puis partition)",
  "L'application se dégrade graduellement et se rétablit totalement à la fin.",
  [["pod-network-latency-hat"], ["pod-network-loss-hat"], ["pod-network-partition-hat"]]),
 ("multi-service-failure", "Défaillance simultanée de plusieurs microservices (hat + left-leg)",
  "Défaillance simultanée de `hat` et `left-leg` : le profil résilient (2 réplicas + PDB) reste disponible, le fragile non.",
  [["pod-delete-hat", "pod-delete-left-leg"]]),
 ("cascade-failure", "Défaillance en cascade (container-kill hat, puis CPU hog hat + memory hog left-arm, puis pod-delete left-leg) avec validation de récupération",
  "Une cascade de défaillances sur plusieurs composants est récupérée ; les probes EOT valident le rétablissement.",
  [["container-kill-hat"], ["pod-cpu-hog-hat", "pod-memory-hog-left-arm"], ["pod-delete-left-leg"]]),
]
EXP = {e["id"]: e for e in E}

def engine_spec(e, state):
    node = e["cat"] == "node"
    env = [{"name": k, "value": v} for k, v in e["env"].items()]
    spec = {"engineState": state, "chaosServiceAccount": "podtato-chaos-node" if node else "podtato-chaos",
            "jobCleanUpPolicy": "retain", "monitoring": False,
            "experiments": [{"name": e["fault"], "spec": {"components": {"env": env},
                             "probe": [PROBES[p]() for p in e["probes"]]}}]}
    if node:
        spec["appinfo"] = {"appns": "", "applabel": "", "appkind": ""}
    elif e["fault"] == "pod-network-partition":
        spec["appinfo"] = {"appns": NS_APP, "applabel": "app.kubernetes.io/name=podtato-head", "appkind": "deployment"}
    else:
        spec["appinfo"] = {"appns": NS_APP, "applabel": lbl(e["targets"][0]), "appkind": "deployment"}
    return spec

def engine_cr(e, workflow=False, ctx=None):
    spec = engine_spec(e, "active" if workflow else "stop")
    md = {"namespace": NS_INFRA, "labels": {"context": f"{NS_APP}_{ctx or e['id']}", "app.kubernetes.io/part-of": "podtato-head", "chaos-lab/experiment": e["id"]},
          "annotations": {"chaos-lab/hypothesis": e["hyp"], "chaos-lab/blast-radius": e["blast"], "chaos-lab/max-duration": f"{e['dur']}s"}}
    if workflow:   # ChaosCenter exige que TOUTES les annotations d'un engine de workflow soient des listes JSON probeRef
        md.pop("annotations"); md["generateName"] = f"{e['id']}-"
    else: md["name"] = e["id"]
    return {"apiVersion": "litmuschaos.io/v1alpha1", "kind": "ChaosEngine", "metadata": md, "spec": spec}

class Lit(str): pass
yaml.add_representer(Lit, lambda d, v: d.represent_scalar("tag:yaml.org,2002:str", v, style="|"))

def wf_step_templates(e, idx, ctx):
    tname = f"run-chaos-{idx}"
    eng = engine_cr(e, workflow=True, ctx=ctx)
    tpl = {"name": tname, "inputs": {"artifacts": [{"name": tname, "path": "/tmp/chaosengine.yaml", "raw": {"data": Lit(yaml.safe_dump(eng, sort_keys=False))}}]},
           "metadata": {"labels": {"weight": "10"}},
           "container": {"image": CHECKER, "args": ["-file=/tmp/chaosengine.yaml", "-saveName=/tmp/engine-name"]}}
    return tname, tpl

def workflow(wid, title, hyp, groups, confirm, dur, blast, stop, restore):
    templates, steps = [], []
    if confirm:
        steps.append([{"name": "guard-confirmation", "template": "guard", "arguments": {}}])
        templates.append({"name": "guard", "container": {"image": "busybox:1.37", "command": ["sh", "-c"],
            "args": ["if [ \"{{workflow.parameters.confirmNodeChaos}}\" != \"yes\" ]; then echo 'Expérience NODE : définir le paramètre confirmNodeChaos=yes pour confirmer'; exit 1; fi"]}})
    i = 0
    for g in groups:
        step = []
        for eid in g:
            i += 1
            tname, tpl = wf_step_templates(EXP[eid], i, wid)
            templates.append(tpl); step.append({"name": tname, "template": tname})
        steps.append(step)
    templates.insert(0, {"name": "argowf-chaos", "steps": steps})
    templates.append({"name": "cleanup-chaos-resources", "container": {"image": K8S, "command": ["sh", "-c"],
        "args": [f"kubectl delete chaosengine -l context={NS_APP}_{wid} -n {{{{workflow.parameters.adminModeNamespace}}}} --ignore-not-found"]}})
    steps.append([{"name": "cleanup-chaos-resources", "template": "cleanup-chaos-resources"}])
    all_eng = [EXP[x] for g in groups for x in g]
    for e in all_eng:   # le contexte des engines du workflow = id du workflow
        pass
    node = any(EXP[x]["cat"] == "node" for g in groups for x in g)
    params = [{"name": "adminModeNamespace", "value": NS_INFRA}, {"name": "appNamespace", "value": NS_APP}]
    if confirm: params.append({"name": "confirmNodeChaos", "value": "no"})
    return {"apiVersion": "argoproj.io/v1alpha1", "kind": "Workflow",
        "metadata": {"name": f"podtato-{wid}", "namespace": NS_INFRA, "labels": {"subject": f"{NS_APP}_{wid}", "app.kubernetes.io/part-of": "podtato-head"},
            "annotations": {"chaos-lab/hypothesis": hyp, "chaos-lab/blast-radius": blast, "chaos-lab/max-duration": f"{dur}s",
                            "chaos-lab/stop-condition": stop, "chaos-lab/restoration-check": restore,
                            "chaos-lab/requires-confirmation": str(bool(confirm)).lower()}},
        "spec": {"entrypoint": "argowf-chaos", "serviceAccountName": "argo-chaos",
                 "securityContext": {"runAsUser": 1000, "runAsNonRoot": True},
                 "activeDeadlineSeconds": dur, "arguments": {"parameters": params}, "templates": templates}}

def write(path, obj_or_text, multi=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write("# GÉNÉRÉ par tools/gen_podtato_chaos.py - ne pas modifier à la main.\n")
        if isinstance(obj_or_text, str): f.write(obj_or_text)
        else: yaml.dump(obj_or_text, f, sort_keys=False, width=200, allow_unicode=True)

def main():
    for d in ("faults", "engines", "workflows"):
        shutil.rmtree(os.path.join(CH, d), ignore_errors=True)
    manifest = {"workflows": [], "engines": [], "faults": []}
    # --- ChaosExperiment (fautes) depuis le catalogue vendorisé ; seules modifications : namespace + registre d'images direct
    for fault in sorted({e["fault"] for e in E}):
        src = open(os.path.join(HUB, fault, "fault.yaml")).read()
        src = src.replace("litmuschaos.docker.scarf.sh/", "docker.io/")
        d = yaml.safe_load(src)
        d["metadata"]["namespace"] = NS_INFRA
        d["metadata"].setdefault("annotations", {})["chaos-lab/source"] = f"vendor/chaos-charts/faults/kubernetes/{fault}/fault.yaml @3.30.0"
        d["metadata"]["labels"] = {**(d["metadata"].get("labels") or {}), "app.kubernetes.io/part-of": "podtato-head"}
        # runtime containerd par défaut
        for ev in d["spec"]["definition"]["env"]:
            if ev["name"] in RUNTIME: ev["value"] = RUNTIME[ev["name"]]
        write(f"{CH}/faults/{fault}.yaml", d); manifest["faults"].append(f"faults/{fault}.yaml")
    # --- ChaosEngine statiques (engineState: stop) + workflows unitaires
    for e in E:
        write(f"{CH}/engines/{e['id']}.yaml", engine_cr(e)); manifest["engines"].append(f"engines/{e['id']}.yaml")
        w = workflow(e["id"], e["title"], e["hyp"], [[e["id"]]], e["confirm"], e["dur"], e["blast"], e["stop"], e["restore"])
        # le contexte des engines du workflow doit correspondre au workflow
        write(f"{CH}/workflows/podtato-{e['id']}.yaml", w); manifest["workflows"].append(f"workflows/podtato-{e['id']}.yaml")
    for wid, title, hyp, groups in COMPOSED:
        dur = sum(max(EXP[x]["dur"] for x in g) for g in groups)
        w = workflow(wid, title, hyp, groups, False, dur, "Composants podtato-head visés par les fautes enchaînées", "Stop ChaosCenter / `lab.ps1 abort`", "Probes EOT entry == 200 sur chaque étape")
        write(f"{CH}/workflows/podtato-{wid}.yaml", w); manifest["workflows"].append(f"workflows/podtato-{wid}.yaml")
    # --- inventaire des expériences (docs)
    rows = ["# Expériences Podtato-head (générées)\n", "| Workflow | Faute(s) | Catégorie | Hypothèse | Blast radius | Durée max | Confirmation |", "|---|---|---|---|---|---|---|"]
    for e in E:
        rows.append(f"| podtato-{e['id']} | {e['fault']} | {e['cat']} | {e['hyp']} | {e['blast']} | {e['dur']}s | {'oui' if e['confirm'] else 'non'} |")
    for wid, title, hyp, groups in COMPOSED:
        faults = " → ".join("+".join(EXP[x]["fault"] for x in g) for g in groups)
        rows.append(f"| podtato-{wid} | {faults} | composé | {hyp} | multi-composants | {sum(max(EXP[x]['dur'] for x in g) for g in groups)}s | non |")
    os.makedirs(os.path.join(ROOT, "docs/inventory"), exist_ok=True)
    open(os.path.join(ROOT, "docs/inventory/podtato-experiments.md"), "w").write("\n".join(rows) + "\n")
    # --- RBAC : union des permissions déclarées par les fautes (spec.definition.permissions)
    def perms(cat_node):
        acc = {}
        for e in E:
            if (e["cat"] == "node") != cat_node: continue
            d = yaml.safe_load(open(os.path.join(HUB, e["fault"], "fault.yaml")))
            for r in d["spec"]["definition"]["permissions"]:
                for g in r["apiGroups"]:
                    for res in r["resources"]:
                        acc.setdefault((g, res), set()).update(r["verbs"])
        return [{"apiGroups": [g], "resources": [res], "verbs": sorted(v)} for (g, res), v in sorted(acc.items())]
    pod_rules, node_rules = perms(False), perms(True)
    rbac = []
    for sa, rules, cluster in (("podtato-chaos", pod_rules, False), ("podtato-chaos-node", node_rules, True)):
        rbac.append({"apiVersion": "v1", "kind": "ServiceAccount", "metadata": {"name": sa, "namespace": NS_INFRA, "labels": {"app.kubernetes.io/part-of": "podtato-head"}}})
        if cluster:
            rbac.append({"apiVersion": "rbac.authorization.k8s.io/v1", "kind": "ClusterRole", "metadata": {"name": sa}, "rules": rules})
            rbac.append({"apiVersion": "rbac.authorization.k8s.io/v1", "kind": "ClusterRoleBinding", "metadata": {"name": sa},
                         "roleRef": {"apiGroup": "rbac.authorization.k8s.io", "kind": "ClusterRole", "name": sa}, "subjects": [{"kind": "ServiceAccount", "name": sa, "namespace": NS_INFRA}]})
        else:
            for ns in (NS_INFRA, NS_APP):
                rbac.append({"apiVersion": "rbac.authorization.k8s.io/v1", "kind": "Role", "metadata": {"name": sa, "namespace": ns}, "rules": rules})
                rbac.append({"apiVersion": "rbac.authorization.k8s.io/v1", "kind": "RoleBinding", "metadata": {"name": sa, "namespace": ns},
                             "roleRef": {"apiGroup": "rbac.authorization.k8s.io", "kind": "Role", "name": sa}, "subjects": [{"kind": "ServiceAccount", "name": sa, "namespace": NS_INFRA}]})
    os.makedirs(f"{CH}/rbac", exist_ok=True)
    with open(f"{CH}/rbac/rbac.yaml", "w") as f:
        f.write("# GÉNÉRÉ par tools/gen_podtato_chaos.py : union des permissions déclarées par les fautes utilisées (moindre privilège).\n")
        yaml.dump_all(rbac, f, sort_keys=False, width=200)
    # --- probes (catalogue lisible dans Argo CD)
    write(f"{CH}/probes/podtato-probes.yaml", {"apiVersion": "v1", "kind": "ConfigMap",
        "metadata": {"name": "podtato-probes", "namespace": NS_INFRA, "labels": {"app.kubernetes.io/part-of": "podtato-head"}},
        "data": {k: yaml.safe_dump(v(), sort_keys=False) for k, v in PROBES.items()}})
    # --- kustomization
    kust = {"apiVersion": "kustomize.config.k8s.io/v1beta1", "kind": "Kustomization",
            "resources": ["rbac/rbac.yaml", "probes/podtato-probes.yaml", "publisher/publisher.yaml"] + manifest["faults"] + manifest["engines"],
            "commonAnnotations": {"argocd.argoproj.io/sync-wave": "10"},   # après l'application métier (wave 0)
            "generatorOptions": {"disableNameSuffixHash": True},
            "configMapGenerator": [{"name": "podtato-chaos-workflows", "namespace": NS_INFRA, "files": manifest["workflows"],
                                    "options": {"labels": {"app.kubernetes.io/part-of": "podtato-head", "chaos-lab/role": "workflow-definitions"}}}]}
    write(f"{CH}/kustomization.yaml", kust)
    print(f"{len(E)} expériences, {len(COMPOSED)} workflows composés, {len(manifest['faults'])} fautes")

if __name__ == "__main__":
    main()
