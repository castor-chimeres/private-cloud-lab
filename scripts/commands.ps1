# Commandes de lab.ps1. Chaque fonction est idempotente et vérifie le contexte avant toute action sur le cluster.

function Invoke-Doctor {
    Write-Log "=== doctor : vérification des prérequis ==="
    $ok = $true
    $ram = Get-RamGb; $cpu = Get-CpuCount
    Write-Log "Matériel : $cpu CPU logiques, $ram Go de RAM"
    $cfg = Get-LabConfig
    $rec = if ($ram -ge 16 -and $cpu -ge 8) { 'multinode' } else { 'standard' }
    Write-Log "Topologie recommandée : $rec (configurée : $($cfg.Topology))"
    foreach ($t in @('docker','minikube','kubectl','helm','git')) {
        if (Test-Tool $t) {
            $v = switch ($t) {
                'docker'   { (& docker --version) }
                'minikube' { (& minikube version --short) }
                'kubectl'  { (& kubectl version --client 2>&1 | Select-Object -First 1) }
                'helm'     { (& helm version --short) }
                'git'      { (& git --version) }
            }
            Write-Log "OK  $t : $v" 'OK'
        } else { Write-Log "MANQUANT : $t" 'ERROR'; $ok = $false }
    }
    if (-not (Test-Tool 'python3') -and -not (Test-Tool 'python')) { Write-Log "python absent : requis seulement pour 'inventory' et pour régénérer les ressources (tools/*.py)." 'WARN' }
    if (Test-Tool 'docker') {
        $info = & docker info --format '{{.ServerVersion}} cgroup={{.CgroupVersion}} os={{.OperatingSystem}}' 2>&1
        if ($LASTEXITCODE -eq 0) { Write-Log "Docker daemon : $info" 'OK' } else { Write-Log "Docker daemon injoignable (Docker Desktop démarré ?)" 'ERROR'; $ok = $false }
    }
    if ($env:OS -eq 'Windows_NT') {
        $wsl = & wsl.exe --status 2>&1
        Write-Log "WSL2 : $(($wsl | Select-Object -First 2) -join ' ')"
        try { $hv = (Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V-All -ErrorAction Stop).State; Write-Log "Hyper-V : $hv" } catch { Write-Log "Hyper-V : indéterminé (droits administrateur requis)" 'WARN' }
    }
    foreach ($port in 8443, 9091, 8080, 19418) {
        $busy = $false
        try { $l = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Parse('127.0.0.1'), $port); $l.Start(); $l.Stop() } catch { $busy = $true }
        if ($busy) { Write-Log "Port $port déjà utilisé (un port-forward du labo ? sinon conflit)" 'WARN' } else { Write-Log "Port $port libre" }
    }
    $ctxs = (& kubectl config get-contexts -o name 2>$null) -join ', '
    Write-Log "Contextes kubectl existants (ne seront PAS modifiés) : $ctxs"
    Write-Log "Limites Minikube/Windows : voir docs/troubleshooting/windows.md (cgroups, sockets runtime, tc dans le noyau WSL2)."
    if ($ok) { Write-Log "doctor : prérequis OK" 'OK' } else { Stop-Lab "doctor : prérequis manquants" }
}

function Invoke-Vendor {
    Write-Log "=== vendor : récupération et verrouillage des dépendances ==="
    $tmp = Join-Path $WorkDir 'vendor-dl'
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    $v = Join-Path $Root 'vendor'
    # Argo CD (chart + dépendances transitives, version fixée)
    Invoke-Native 'helm' @('repo','add','argo','https://argoproj.github.io/argo-helm','--force-update') | Out-Null
    Remove-Item (Join-Path $v 'charts/argo-cd') -Recurse -Force -ErrorAction SilentlyContinue
    Invoke-Native 'helm' @('pull','argo/argo-cd','--version','10.20.4','--untar','--untardir',(Join-Path $v 'charts')) | Out-Null
    # litmus-helm @ commit fixé (litmus 3.30.0 + litmus-agent 3.30.1 ; mongodb 12.1.11 est déjà dans charts/)
    Invoke-Native 'git' @('clone','-q','https://github.com/litmuschaos/litmus-helm.git',(Join-Path $tmp 'litmus-helm')) | Out-Null
    Invoke-Native 'git' @('-C',(Join-Path $tmp 'litmus-helm'),'checkout','-q','b8135ef09e9c033182f331cd40028d71dd7f54b0') | Out-Null
    foreach ($c in 'litmus','litmus-agent') {
        Remove-Item (Join-Path $v "charts/$c") -Recurse -Force -ErrorAction SilentlyContinue
        Copy-Item (Join-Path $tmp "litmus-helm/charts/$c") (Join-Path $v "charts/$c") -Recurse
    }
    # podtato-head @ commit fixé + patch identifié (sondes)
    Invoke-Native 'git' @('clone','-q','https://github.com/podtato-head/podtato-head.git',(Join-Path $tmp 'pth')) | Out-Null
    Invoke-Native 'git' @('-C',(Join-Path $tmp 'pth'),'checkout','-q','300ef723d49b950b21ddfc9f523bf547d9424c6c') | Out-Null
    Remove-Item (Join-Path $v 'charts/podtato-head') -Recurse -Force -ErrorAction SilentlyContinue
    Copy-Item (Join-Path $tmp 'pth/delivery/chart') (Join-Path $v 'charts/podtato-head') -Recurse
    Push-Location $v
    try { Invoke-Native 'git' @('apply','--whitespace=nowarn',(Join-Path $v 'patches/podtato-head-probes.patch')) | Out-Null } finally { Pop-Location }
    # catalogue chaos-charts 3.30.0 (tag)
    Invoke-Native 'git' @('clone','-q','--branch','3.30.0','--depth','1','https://github.com/litmuschaos/chaos-charts.git',(Join-Path $tmp 'cc')) | Out-Null
    Remove-Item (Join-Path $v 'chaos-charts') -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path (Join-Path $v 'chaos-charts') | Out-Null
    Get-ChildItem (Join-Path $tmp 'cc') -Force | Where-Object { $_.Name -ne '.git' } | Copy-Item -Destination (Join-Path $v 'chaos-charts') -Recurse -Force
    # Calico
    Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/projectcalico/calico/v3.31.7/manifests/calico.yaml' -OutFile $CalicoFile
    Remove-Item $tmp -Recurse -Force
    Write-Log "Sources vendorisées. Régénération du verrou et de l'inventaire..."
    $py = if (Test-Tool 'python3') { 'python3' } elseif (Test-Tool 'python') { 'python' } else { $null }
    if ($py) {
        Invoke-Native $py @((Join-Path $Root 'tools/gen_lock.py')) | Out-Null
        Invoke-Native $py @((Join-Path $Root 'tools/gen_podtato_chaos.py')) | Out-Null
        Invoke-Native $py @((Join-Path $Root 'tools/gen_inventory.py')) | Out-Null
    } else { Write-Log "python absent : versions.lock.yaml et ressources générées NON régénérés." 'WARN' }
    Write-Log "vendor terminé : vérifiez 'git diff --stat vendor/' (toute dérive upstream doit être explicite)." 'OK'
}

function Start-LabCluster {
    $cfg = Get-LabConfig
    $topo = $cfg.Topology
    if ($topo -eq 'auto') { $topo = if ((Get-RamGb) -ge 16 -and (Get-CpuCount) -ge 8) { 'multinode' } else { 'standard' } }
    $nodes = if ($topo -eq 'multinode') { 3 } else { 1 }
    New-Item -ItemType Directory -Force -Path (Split-Path $Kubeconfig) | Out-Null
    $env:KUBECONFIG = $Kubeconfig
    # minikube status écrit sur stderr (ex. kubeconfig "Misconfigured") et sort en code non nul : sous PS 5.1 + 'Stop'
    # cela deviendrait une erreur terminante. On lit le statut via Invoke-Native (-AllowFail -Quiet).
    $status = ((Invoke-Native 'minikube' @('status','-p',$ProfileName,'--format','{{.Host}}') -AllowFail -Quiet) -split "`n" |
        Where-Object { $_ -match '^\s*(Running|Stopped|Nonexistent)' } | Select-Object -First 1)
    if ($status) { $status = $status.Trim() }
    if ($status -eq 'Running') {
        # Driver Docker : le port publié de l'API server change à chaque redémarrage du conteneur.
        # On resynchronise le kubeconfig DÉDIÉ ($env:KUBECONFIG est positionné sur .kube/config par Invoke-Native).
        Invoke-Native 'minikube' @('update-context','-p',$ProfileName) | Out-Null
        Assert-LabContext
        Write-Log "Profil minikube '$ProfileName' déjà démarré (kubeconfig dédié resynchronisé)." ; return
    }
    Write-Log "Démarrage minikube '$ProfileName' : topologie=$topo ($nodes nœud(s)), cpus=$($cfg.Cpus), mémoire=$($cfg.MemoryMb)Mo, disque=$($cfg.DiskSize), CNI=Calico vendorisé"
    $mkArgs = @('start','-p',$ProfileName,"--driver=$($cfg.Driver)","--container-runtime=$($cfg.Runtime)","--kubernetes-version=$($cfg.KubernetesVersion)","--nodes=$nodes","--cpus=$($cfg.Cpus)","--memory=$($cfg.MemoryMb)","--disk-size=$($cfg.DiskSize)","--cni=$CalicoFile",'--extra-config=kubelet.max-pods=110')
    Invoke-Native 'minikube' $mkArgs | Out-Null
    Assert-LabContext
    Invoke-Kubectl @('-n','kube-system','wait','--for=condition=Ready','pod','-l','k8s-app=calico-node','--timeout=300s') | Out-Null
    Write-Log "Cluster prêt (Calico opérationnel)." 'OK'
}

function Install-GitSource {
    Invoke-Kubectl @('apply','-f',(Join-Path $Root 'bootstrap/git-source/git-source.yaml')) | Out-Null
    Invoke-Kubectl @('-n','git-source','rollout','status','deploy/git-source','--timeout=180s') | Out-Null
}

function Invoke-Install {
    Write-Log "=== install : bootstrap + installation GitOps complète ==="
    Invoke-Doctor
    Start-LabCluster
    Assert-LabContext
    Install-GitSource
    Apply-Secrets
    Publish-Source -Message 'chore: état initial du laboratoire'
    # Prérequis de bootstrap (seule exception à GitOps) : installation initiale d'Argo CD puis application racine.
    Invoke-Kubectl @('create','namespace','argocd','--dry-run=client','-o','yaml') | & kubectl --kubeconfig $Kubeconfig --context $ProfileName apply -f - | Out-Null
    Invoke-Native 'helm' @('upgrade','--install','argocd',(Join-Path $Root 'vendor/charts/argo-cd'),'-n','argocd','-f',(Join-Path $Root 'apps/argocd/values.yaml'),'--wait','--timeout','8m') | Out-Null
    Invoke-Kubectl @('apply','-f',(Join-Path $Root 'gitops/projects/projects.yaml'),'-f',(Join-Path $Root 'gitops/root-application.yaml')) | Out-Null
    Write-Log "Application racine enregistrée ; Argo CD déploie argocd, litmus, podtato-head (patience : téléchargement d'images)."
    if (-not (Wait-ArgoApps -TimeoutSec 1500)) { Write-Log "Toutes les applications ne sont pas Synced/Healthy : voir 'lab.ps1 status'." 'WARN' } else { Write-Log "Applications Argo CD Synced/Healthy." 'OK' }
    Invoke-Status
}

function Invoke-Start {
    Start-LabCluster
    Assert-LabContext
    Invoke-Kubectl @('-n','argocd','wait','--for=condition=Available','deploy','--all','--timeout=300s') -AllowFail | Out-Null
    Write-Log "Laboratoire démarré. Les données (MongoDB, dépôt Git local) sont sur des PVC minikube." 'OK'
    Invoke-Status
}

function Invoke-Stop {
    Stop-PortForwards
    $env:KUBECONFIG = $Kubeconfig
    Invoke-Native 'minikube' @('stop','-p',$ProfileName) | Out-Null
    Write-Log "Cluster arrêté sans perte de données (PVC conservés ; 'destroy' pour tout supprimer)." 'OK'
}

function Invoke-Status {
    Assert-LabContext
    Write-Host "`n== Nœuds"; Invoke-Kubectl @('get','nodes','-o','wide')
    Write-Host "`n== Applications Argo CD"; Get-ArgoApps | Format-Table -AutoSize | Out-String | Write-Host
    Write-Host "== Pods non Running (hors Completed)"; Invoke-Kubectl @('get','pods','-A','--field-selector=status.phase!=Running,status.phase!=Succeeded') -AllowFail
    $prof = (Select-String -Path (Join-Path $Root 'gitops/applications/podtato-head.yaml') -Pattern 'profiles/(\w+)\.yaml' | Select-Object -First 1).Matches.Groups[1].Value
    Write-Host "`n== Profil Podtato-head actif (Git) : $prof"
}

function Invoke-Sync {
    param([switch]$Publish)
    Assert-LabContext
    if ($Publish) { Publish-Source -Message 'chore: synchronisation' }
    Invoke-ArgoRefresh -Hard
    Write-Log "Refresh Argo CD demandé (hard). Un sync ne déclenche AUCUNE injection (cf. docs/architecture/lifecycle.md)."
    [void](Wait-ArgoApps -TimeoutSec 600)
    Get-ArgoApps | Format-Table -AutoSize | Out-String | Write-Host
}

function Invoke-Publish {
    param([string]$Message = 'chore: publication')
    Assert-LabContext
    Publish-Source -Message $Message
    Invoke-ArgoRefresh -Hard
}

function Show-Access {
    param([string]$What)
    Assert-LabContext
    switch ($What) {
        'argocd' {
            Start-PortForward -Name 'argocd' -Namespace 'argocd' -Service 'argocd-server' -LocalPort 8443 -RemotePort 443
            $pw = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((Invoke-Kubectl @('-n','argocd','get','secret','argocd-initial-admin-secret','-o','jsonpath={.data.password}'))))
            Write-Host "Argo CD : https://localhost:8443  (certificat auto-signé)  utilisateur: admin  mot de passe: $pw"
        }
        'portal' {
            Start-PortForward -Name 'portal' -Namespace $ChaosNs -Service 'litmus-frontend-service' -LocalPort 9091 -RemotePort 9091
            $s = Get-Secrets
            Write-Host "ChaosCenter : http://localhost:9091  utilisateur: admin  mot de passe: $($s.LITMUS_FINAL_PASSWORD)  (projet 'chaos-lab')"
        }
        'app' {
            Start-PortForward -Name 'app' -Namespace $AppNs -Service 'podtato-head-entry' -LocalPort 8080 -RemotePort 9000
            Write-Host "Podtato-head : http://localhost:8080"
        }
    }
}

function Set-Profile {
    param([ValidateSet('fragile','resilient')][string]$Name)
    Assert-LabContext
    $f = Join-Path $Root 'gitops/applications/podtato-head.yaml'
    $t = Get-Content $f -Raw
    $new = [regex]::Replace($t, 'profiles/(fragile|resilient)\.yaml', "profiles/$Name.yaml")
    if ($new -eq $t) { Write-Log "Le profil '$Name' est déjà actif dans Git." }
    Set-Content -Path $f -Value $new -NoNewline
    Publish-Source -Message "feat(podtato): profil $Name"
    Invoke-ArgoRefresh -Hard
    # une synchronisation bloquée sur l'ancien profil (pods jamais Healthy) doit être interrompue pour reprendre la nouvelle révision
    Start-Sleep -Seconds 20
    $op = Invoke-Kubectl @('-n','argocd','get','application','podtato-head','-o','jsonpath={.status.operationState.phase}') -AllowFail
    if ($op -eq 'Running') { Write-Log "Sync en cours : attente (120 s max) avant interruption éventuelle..."; Start-Sleep -Seconds 120
        $op = Invoke-Kubectl @('-n','argocd','get','application','podtato-head','-o','jsonpath={.status.operationState.phase}') -AllowFail
        if ($op -eq 'Running') { Invoke-Kubectl @('-n','argocd','patch','application','podtato-head','--type','merge','-p','{"operation":null}') | Out-Null; Invoke-ArgoRefresh -Hard } }
    if (Wait-ArgoApps -TimeoutSec 600 -Names @('podtato-head')) { Write-Log "Profil '$Name' actif et réconcilié par Argo CD." 'OK' } else { Write-Log "podtato-head n'est pas encore Healthy." 'WARN' }
}

function Invoke-Abort {
    Assert-LabContext
    Write-Log "=== abort : arrêt et nettoyage des injections ==="
    # 1. terminer les Workflows en cours (Argo Workflows), puis supprimer les instances
    $wfs = Invoke-Kubectl @('-n',$ChaosNs,'get','workflows.argoproj.io','-o','name') -AllowFail
    foreach ($w in ($wfs -split "`n" | Where-Object { $_ })) {
        Invoke-Kubectl @('-n',$ChaosNs,'patch',$w,'--type','merge','-p','{"spec":{"shutdown":"Terminate"}}') -AllowFail | Out-Null
    }
    # 2. engines dynamiques (créés par ChaosCenter : nom avec suffixe aléatoire, engineState active) -> stop puis suppression
    $eng = Invoke-Kubectl @('-n',$ChaosNs,'get','chaosengines.litmuschaos.io','-o','json') | ConvertFrom-Json
    foreach ($e in $eng.items) {
        if ($e.spec.engineState -eq 'active') {
            Invoke-Kubectl @('-n',$ChaosNs,'patch','chaosengine',$e.metadata.name,'--type','merge','-p','{"spec":{"engineState":"stop"}}') -AllowFail | Out-Null
        }
        if ($e.metadata.name -notin (Get-StaticEngineNames)) { Invoke-Kubectl @('-n',$ChaosNs,'delete','chaosengine',$e.metadata.name,'--wait=false') -AllowFail | Out-Null }
    }
    # 3. pods runner/helper résiduels, jobs d'injection
    Invoke-Kubectl @('-n',$ChaosNs,'delete','pods,jobs','-l','app.kubernetes.io/managed-by=litmus','--wait=false') -AllowFail | Out-Null
    Invoke-Kubectl @('-n',$ChaosNs,'delete','pods','-l','app=chaos-runner','--wait=false') -AllowFail | Out-Null
    # 4. remise en état des nœuds (drain/taint) et suppression des NetworkPolicy de partition
    $nodes = (Invoke-Kubectl @('get','nodes','-o','name')) -split "`n" | Where-Object { $_ }
    foreach ($n in $nodes) {
        Invoke-Kubectl @('uncordon',($n -replace '^node/','')) -AllowFail | Out-Null
        Invoke-Kubectl @('taint','node',($n -replace '^node/',''),'chaos-lab/unavailable-') -AllowFail | Out-Null   # node-taint-worker
    }
    Invoke-Kubectl @('-n',$AppNs,'delete','networkpolicy','-l','name=pod-network-partition','--ignore-not-found') -AllowFail | Out-Null
    Write-Log "abort terminé. Les ChaosResult et l'historique ChaosCenter sont conservés." 'OK'
}

function Get-StaticEngineNames {
    return (Get-ChildItem (Join-Path $Root 'apps/podtato-head/chaos/engines') -Filter '*.yaml' | ForEach-Object { $_.BaseName })
}

function Invoke-Reset {
    Assert-LabContext
    Invoke-Abort
    Write-Log "=== reset : restauration de l'environnement expérimental ==="
    Invoke-Kubectl @('-n',$ChaosNs,'delete','workflows.argoproj.io','--all','--wait=false') -AllowFail | Out-Null
    Invoke-ArgoRefresh -Hard
    Invoke-Kubectl @('-n','argocd','patch','application','podtato-head','--type','merge','-p','{"operation":{"sync":{"prune":true}}}') -AllowFail | Out-Null
    [void](Wait-ArgoApps -TimeoutSec 600)
    Write-Log "reset terminé : workloads réconciliés par Argo CD, instances d'exécution supprimées (résultats ChaosCenter conservés)." 'OK'
}

function Invoke-Destroy {
    Write-Host "Cette opération SUPPRIME le cluster minikube '$ProfileName' (données MongoDB, dépôt Git local, résultats d'expériences)." -ForegroundColor Red
    $c = Read-Host "Tapez exactement '$ProfileName' pour confirmer"
    if ($c -ne $ProfileName) { Write-Log "Destruction annulée." 'WARN'; return }
    Stop-PortForwards
    $env:KUBECONFIG = $Kubeconfig
    Invoke-Native 'minikube' @('delete','-p',$ProfileName) | Out-Null
    Remove-Item $Kubeconfig -Force -ErrorAction SilentlyContinue
    Write-Log "Cluster supprimé. Le dépôt, les sources vendorisées et .work/secrets.json sont conservés." 'OK'
}

function Invoke-Inventory {
    $py = if (Test-Tool 'python3') { 'python3' } elseif (Test-Tool 'python') { 'python' } else { Stop-Lab "python requis pour l'inventaire (tools/gen_inventory.py)." }
    Invoke-Native $py @((Join-Path $Root 'tools/gen_inventory.py')) | Write-Host
    Write-Log "Inventaire : docs/inventory/fault-catalogue.md / .json" 'OK'
}

function Invoke-ChaosRun {
    param([string]$Name)
    Assert-LabContext
    Start-PortForward -Name 'portal' -Namespace $ChaosNs -Service 'litmus-frontend-service' -LocalPort 9091 -RemotePort 9091
    if ($Name -match '^(node-)|(-worker)$|^podtato-node-') {
        $c = Read-Host "Expérience touchant un NŒUD ($Name) : elle peut évincer des pods y compris de la plateforme. Tapez 'yes' pour confirmer"
        if ($c -ne 'yes') { Write-Log "Annulé." 'WARN'; return }
    }
    $pid_ = Get-LitmusProjectId
    $r = Invoke-LitmusGql 'mutation($e:String!,$p:ID!){runChaosExperiment(experimentID:$e,projectID:$p){notifyID}}' @{ e = $Name; p = $pid_ }
    if ($r.errors) { Stop-Lab "runChaosExperiment : $($r.errors[0].message)" }
    Write-Log "Expérience '$Name' déclenchée (notifyID $($r.data.runChaosExperiment.notifyID)). Suivi : kubectl -n litmus get wf,chaosengine,chaosresult,pods -w" 'OK'
}

function Invoke-Verify {
    param([switch]$Chaos)
    $script = Join-Path $Root 'tests/verify.ps1'
    & $script -Chaos:$Chaos
}
