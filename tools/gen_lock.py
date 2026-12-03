#!/usr/bin/env python3
"""Génère versions.lock.yaml : versions épinglées, origines, licences, checksums (sha256 déterministe de chaque arbre vendorisé)
et inventaire des images OCI rendues par Helm. Usage : python3 tools/gen_lock.py"""
import hashlib, os, subprocess, re, yaml
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def tree_sha(path):
    h = hashlib.sha256()
    for dp, dn, fn in sorted(os.walk(path)):
        dn.sort()
        for f in sorted(fn):
            p = os.path.join(dp, f); h.update(os.path.relpath(p, path).encode()); h.update(hashlib.sha256(open(p, "rb").read()).digest())
    return h.hexdigest()
def file_sha(p): return hashlib.sha256(open(p, "rb").read()).hexdigest()
def images(cmd):
    out = subprocess.run(cmd, capture_output=True, text=True, cwd=ROOT).stdout
    return sorted(set(re.findall(r"image:\s*[\"']?([^\s\"']+)", out)))
V = "vendor"
lock = {
 "generated_by": "tools/gen_lock.py", "note": "Charts et manifests vendorisés (copiés tels quels, hors patch identifié). Les IMAGES OCI ne sont PAS vendorisées : elles sont tirées de registres externes (le labo n'est pas air-gapped).",
 "platform": {"kubernetes": "v1.34.0", "minikube": ">=1.39 (testé 1.39.0)", "container_runtime": "containerd", "cni": "calico v3.31.7", "helm": ">=3.16"},
 "vendored": [
  {"name": "argo-cd", "kind": "helm-chart", "path": f"{V}/charts/argo-cd", "chart_version": "10.20.4", "app_version": "v3.6.4",
   "origin": "https://argoproj.github.io/argo-helm (helm pull argo/argo-cd --version 10.20.4 --untar)", "license": "Apache-2.0",
   "transitive": ["redis-ha (sous-chart inclus dans charts/)"], "sha256_tree": tree_sha(f"{ROOT}/{V}/charts/argo-cd")},
  {"name": "litmus (ChaosCenter)", "kind": "helm-chart", "path": f"{V}/charts/litmus", "chart_version": "3.30.0", "app_version": "3.30.0",
   "origin": "https://github.com/litmuschaos/litmus-helm @ b8135ef09e9c033182f331cd40028d71dd7f54b0 (tag kubernetes-chaos-3.33.0), charts/litmus", "license": "Apache-2.0",
   "transitive": ["mongodb 12.1.11 (bitnami, tgz inclus dans charts/, images bitnamilegacy)"], "sha256_tree": tree_sha(f"{ROOT}/{V}/charts/litmus")},
  {"name": "litmus-agent (Chaos Infrastructure)", "kind": "helm-chart", "path": f"{V}/charts/litmus-agent", "chart_version": "3.30.1", "app_version": "3.30.0",
   "origin": "https://github.com/litmuschaos/litmus-helm @ b8135ef09e9c033182f331cd40028d71dd7f54b0, charts/litmus-agent", "license": "Apache-2.0",
   "transitive": ["chaos-operator, chaos-exporter, event-tracker, subscriber, workflow-controller (sous-charts inclus)"], "sha256_tree": tree_sha(f"{ROOT}/{V}/charts/litmus-agent")},
  {"name": "podtato-head", "kind": "helm-chart", "path": f"{V}/charts/podtato-head", "chart_version": "0.2.7", "app_version": "0.2.7",
   "origin": "https://github.com/podtato-head/podtato-head @ 300ef723d49b950b21ddfc9f523bf547d9424c6c, delivery/chart", "license": "Apache-2.0",
   "patch": f"{V}/patches/podtato-head-probes.patch (sondes pilotées par values ; seule modification des sources upstream)", "sha256_tree": tree_sha(f"{ROOT}/{V}/charts/podtato-head")},
  {"name": "chaos-charts (catalogue ChaosHub)", "kind": "catalogue", "path": f"{V}/chaos-charts", "version": "3.30.0",
   "origin": "https://github.com/litmuschaos/chaos-charts @ 3d485c7854aeabcf136118ff54b78434a1a14099 (git archive du tag 3.30.0)", "license": "Apache-2.0", "sha256_tree": tree_sha(f"{ROOT}/{V}/chaos-charts")},
  {"name": "calico", "kind": "manifest", "path": f"{V}/manifests/calico/calico-v3.31.7.yaml", "version": "v3.31.7",
   "origin": "https://raw.githubusercontent.com/projectcalico/calico/v3.31.7/manifests/calico.yaml", "license": "Apache-2.0", "sha256": file_sha(f"{ROOT}/{V}/manifests/calico/calico-v3.31.7.yaml")},
 ],
 "images": {
  "argocd": images(["helm", "template", "argocd", f"{V}/charts/argo-cd", "-f", "apps/argocd/values.yaml"]),
  "litmus-platform": images(["helm", "template", "litmus", f"{V}/charts/litmus", "-f", "apps/litmus/values/platform.yaml"]),
  "litmus-agent": images(["helm", "template", "litmus-agent", f"{V}/charts/litmus-agent", "-f", "apps/litmus/values/agent.yaml"]),
  "podtato-head": images(["helm", "template", "podtato-head", f"{V}/charts/podtato-head", "-f", "apps/podtato-head/values/common.yaml"]),
  "bootstrap-and-jobs": ["alpine/git:2.47.2 (+ apk add git-daemon au démarrage)", "alpine/k8s:1.34.1", "curlimages/curl:8.11.1", "litmuschaos/litmus-checker:3.30.0", "litmuschaos/k8s:3.30.0", "litmuschaos/go-runner:3.30.0", "litmuschaos/chaos-runner:3.30.0"],
 },
 "known_unpinned_upstream": ["litmuschaos/mongo:6 (miroir, seul tag publié)", "images LIB/TC/STRESS des fautes tc (gaiadocker/iproute2) : voir docs/inventory", "workflows prédéfinis du ChaosHub upstream utilisent litmuschaos/*:latest (contenu upstream non modifié)"],
}
yaml.safe_dump(lock, open(os.path.join(ROOT, "versions.lock.yaml"), "w"), sort_keys=False, allow_unicode=True, width=160)
print("versions.lock.yaml écrit")
