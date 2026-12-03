#!/usr/bin/env python3
"""Catalogue GÉNÉRIQUE des faults -> apps/litmus/faults/<catégorie>/<fault>.yaml (généré, commité).

Source canonique : vendor/chaos-charts/faults/**/fault.yaml (litmuschaos/chaos-charts 3.30.0, vendorisé).
Les 53 définitions ChaosExperiment sont installées dans le namespace de la Chaos Infrastructure (litmus),
où les ChaosEngine les résolvent par leur nom. Ownership : application Argo CD `litmus`.

Transformations, et seulement celles-ci :
  - metadata.namespace = litmus (le chart upstream ne fixe pas de namespace) ;
  - registre d'images litmuschaos.docker.scarf.sh -> docker.io (même politique que la plateforme :
    apps/litmus/values/platform.yaml, pas de proxy de télémétrie) ; la même réécriture est appliquée
    à la copie publiée dans le ChaosHub local, pour que ChaosCenter installe des définitions identiques ;
  - labels/annotations de traçabilité (catégorie, source).
Aucun paramètre métier : la personnalisation appartient aux expériences des applications testées.

Usage : python tools/gen_litmus_catalog.py
"""
import glob, json, os, shutil
import yaml

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "vendor/chaos-charts/faults")
OUT = os.path.join(ROOT, "apps/litmus/faults")
NS = "litmus"
REGISTRY = ("litmuschaos.docker.scarf.sh/", "docker.io/")


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    files = []
    for f in sorted(glob.glob(os.path.join(SRC, "*", "*", "fault.yaml"))):
        cat, name = f.split(os.sep)[-3], f.split(os.sep)[-2]
        text = open(f, encoding="utf-8").read().replace(*REGISTRY)
        d = yaml.safe_load(text)
        md = d["metadata"]
        md["namespace"] = NS
        md["labels"] = {**(md.get("labels") or {}), "app.kubernetes.io/part-of": "litmus",
                        "chaos-lab/catalog": "upstream", "chaos-lab/fault-category": cat}
        md["annotations"] = {**(md.get("annotations") or {}),
                             "chaos-lab/source": f"vendor/chaos-charts/faults/{cat}/{name}/fault.yaml",
                             # CRD installée par le chart litmus-agent dans la même synchronisation
                             "argocd.argoproj.io/sync-options": "SkipDryRunOnMissingResource=true"}
        rel = f"{cat}/{name}.yaml"
        os.makedirs(os.path.join(OUT, cat), exist_ok=True)
        with open(os.path.join(OUT, rel), "w", encoding="utf-8", newline="\n") as fh:
            fh.write(f"# GÉNÉRÉ par tools/gen_litmus_catalog.py depuis vendor/chaos-charts (ne pas modifier à la main).\n")
            yaml.safe_dump(d, fh, sort_keys=False, allow_unicode=True, width=200)
        files.append(rel)
    # Index du catalogue : lu par le Job litmus-chaoshub (contrôle du nombre de faults visibles dans ChaosCenter)
    # et par le publisher Podtato-head (rapport : faults upstream / installées / exploitées).
    by_cat = {}
    for rel in files:
        cat, name = rel[:-5].split("/")
        by_cat.setdefault(cat, []).append(name)
    index = {"apiVersion": "v1", "kind": "ConfigMap",
             "metadata": {"name": "litmus-fault-catalog", "namespace": NS,
                          "labels": {"app.kubernetes.io/part-of": "litmus", "chaos-lab/catalog": "upstream"}},
             "data": {"FAULTS_TOTAL": str(len(files)), "SOURCE": "vendor/chaos-charts (litmuschaos/chaos-charts 3.30.0)",
                      "faults.json": json.dumps(by_cat, indent=1, sort_keys=True)}}
    with open(os.path.join(OUT, "catalog-index.yaml"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("# GÉNÉRÉ par tools/gen_litmus_catalog.py - index du catalogue générique.\n")
        yaml.safe_dump(index, fh, sort_keys=False, allow_unicode=True, width=200)
    with open(os.path.join(OUT, "kustomization.yaml"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("# GÉNÉRÉ par tools/gen_litmus_catalog.py - catalogue générique complet (une définition par fault upstream).\n")
        yaml.safe_dump({"apiVersion": "kustomize.config.k8s.io/v1beta1", "kind": "Kustomization",
                        "resources": ["catalog-index.yaml"] + files}, fh, sort_keys=False, width=200)
    print(f"{len(files)} définitions de faults -> apps/litmus/faults")


if __name__ == "__main__":
    main()
