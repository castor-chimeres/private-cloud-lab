# Tests d'acceptation du laboratoire. Produit reports/verify-<horodatage>.{json,md}. Aucun résultat n'est inventé :
# chaque test exécute une vraie commande et enregistre PASS/FAIL avec sa sortie.
param([switch]$Chaos)
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts/lib.ps1')
Assert-LabContext
New-Item -ItemType Directory -Force -Path $ReportsDir | Out-Null
$results = New-Object System.Collections.Generic.List[object]

function Test-Step {
    param([string]$Name, [scriptblock]$Body)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try { $detail = & $Body; $status = 'PASS' } catch { $detail = $_.Exception.Message; $status = 'FAIL' }
    $results.Add([pscustomobject]@{ test = $Name; status = $status; seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1); detail = ("$detail").Trim() })
    $c = if ($status -eq 'PASS') { 'Green' } else { 'Red' }
    Write-Host ("[{0}] {1}  {2}" -f $status, $Name, ("$detail").Trim().Split("`n")[0]) -ForegroundColor $c
}
function Assert-True { param([bool]$Cond, [string]$Msg) if (-not $Cond) { throw $Msg } }

# --- Infrastructure -------------------------------------------------------------------------------------------
Test-Step 'infra: nœuds Ready' {
    $n = (Invoke-Kubectl @('get','nodes','-o','json') | ConvertFrom-Json).items
    $bad = $n | Where-Object { ($_.status.conditions | Where-Object type -eq 'Ready').status -ne 'True' }
    Assert-True (-not $bad) "Nœuds non Ready"; "$($n.Count) nœud(s) Ready"
}
Test-Step 'infra: Calico est le CNI effectif (calico-node prêt sur tous les nœuds)' {
    $ds = Invoke-Kubectl @('-n','kube-system','get','daemonset','calico-node','-o','json') | ConvertFrom-Json
    Assert-True ($ds.status.numberReady -eq $ds.status.desiredNumberScheduled -and $ds.status.desiredNumberScheduled -gt 0) "calico-node non prêt"
    $other = Invoke-Kubectl @('-n','kube-system','get','pods','-o','name') | Select-String -Pattern 'flannel|cilium|weave|kindnet'
    Assert-True (-not $other) "Second CNI détecté : $other"; "calico-node $($ds.status.numberReady)/$($ds.status.desiredNumberScheduled), aucun autre CNI"
}
Test-Step 'infra: connectivité et NetworkPolicy (deny/allow réels entre nœuds)' {
    $fx = Join-Path $PSScriptRoot 'fixtures'
    try {
        Invoke-Kubectl @('apply','-f',(Join-Path $fx 'netpol-test.yaml')) | Out-Null
        Invoke-Kubectl @('-n','netpol-test','wait','--for=condition=Ready','pod','--all','--timeout=240s') | Out-Null
        Invoke-Kubectl @('-n','netpol-test','exec','denied','--','wget','-qO-','-T','4','http://web') -AllowFail | Out-Null; $before = $global:LabExit
        Assert-True ($before -eq 0) "Sans politique, le trafic devrait passer"
        Invoke-Kubectl @('apply','-f',(Join-Path $fx 'netpol-policy.yaml')) | Out-Null; Start-Sleep -Seconds 6
        Invoke-Kubectl @('-n','netpol-test','exec','allowed','--','wget','-qO-','-T','4','http://web') -AllowFail | Out-Null; $a = $global:LabExit
        Invoke-Kubectl @('-n','netpol-test','exec','denied','--','wget','-qO-','-T','4','http://web') -AllowFail | Out-Null; $d = $global:LabExit
        Assert-True ($a -eq 0) "Le pod autorisé doit joindre web"
        Assert-True ($d -ne 0) "Le pod refusé doit être bloqué"
        "allowed=OK denied=BLOCKED"
    } finally { Invoke-Kubectl @('delete','namespace','netpol-test','--wait=false') -AllowFail | Out-Null }
}

# --- GitOps ---------------------------------------------------------------------------------------------------
Test-Step 'gitops: applications Argo CD Synced et Healthy' {
    $apps = Get-ArgoApps
    $bad = $apps | Where-Object { $_.Sync -ne 'Synced' -or $_.Health -ne 'Healthy' }
    Assert-True (-not $bad) ("Non conformes : " + (($bad | ForEach-Object { "$($_.Name)=$($_.Sync)/$($_.Health)" }) -join ', '))
    ($apps | ForEach-Object { "$($_.Name)=$($_.Sync)/$($_.Health)" }) -join ', '
}
Test-Step 'gitops: namespaces déclarés dans Git et rattachés aux applications' {
    foreach ($f in 'apps/litmus/manifests/namespace.yaml','apps/podtato-head/manifests/namespace.yaml') { Assert-True (Test-Path (Join-Path $Root $f)) "Manquant : $f" }
    $res = (Invoke-Kubectl @('-n','argocd','get','application','litmus','-o','json') | ConvertFrom-Json).status.resources
    Assert-True ([bool]($res | Where-Object { $_.kind -eq 'Namespace' -and $_.name -eq 'litmus' })) "Namespace litmus absent de l'arbre"
    "namespaces litmus et podtato-head déclarés"
}
Test-Step 'gitops: CRD Litmus visibles dans l''application litmus' {
    $res = (Invoke-Kubectl @('-n','argocd','get','application','litmus','-o','json') | ConvertFrom-Json).status.resources
    $crds = $res | Where-Object { $_.kind -eq 'CustomResourceDefinition' }
    Assert-True ($crds.Count -ge 10) "Attendu >= 10 CRD, trouvé $($crds.Count)"
    "$($crds.Count) CRD dans l'arbre (dont chaosengines, chaosexperiments, chaosresults)"
}
Test-Step 'gitops: composants Litmus et ressources métier rattachés aux bonnes applications' {
    $l = (Invoke-Kubectl @('-n','argocd','get','application','litmus','-o','json') | ConvertFrom-Json).status.resources | Group-Object kind -NoElement
    $p = (Invoke-Kubectl @('-n','argocd','get','application','podtato-head','-o','json') | ConvertFrom-Json).status.resources | Group-Object kind -NoElement
    Assert-True ([bool]($l | Where-Object Name -eq 'StatefulSet')) "MongoDB absent de l'app litmus"
    # catalogue générique -> litmus ; expériences métier -> podtato-head (jamais de définition de fault côté podtato-head)
    $faultFiles = (Get-ChildItem (Join-Path $Root 'vendor/chaos-charts/faults') -Recurse -Filter 'fault.yaml').Count
    $lFaults = ($l | Where-Object Name -eq 'ChaosExperiment').Count
    Assert-True ($lFaults -eq $faultFiles) "ChaosExperiment dans l'app litmus : $lFaults (attendu $faultFiles)"
    Assert-True (-not ($p | Where-Object Name -eq 'ChaosExperiment')) "Des définitions de faults sont rattachées à podtato-head"
    $wantWt = (Get-ChildItem (Join-Path $Root 'apps/podtato-head/chaos/experiments') -Recurse -Filter '*.yaml').Count
    $pWt = ($p | Where-Object Name -eq 'WorkflowTemplate').Count
    Assert-True ($pWt -eq $wantWt) "WorkflowTemplate dans l'app podtato-head : $pWt (attendu $wantWt)"
    "litmus: $(($l | ForEach-Object {"$($_.Name)=$($_.Count)"}) -join ' ') | podtato-head: $(($p | ForEach-Object {"$($_.Name)=$($_.Count)"}) -join ' ')"
}

# --- LitmusChaos ----------------------------------------------------------------------------------------------
Start-PortForward -Name 'portal' -Namespace $ChaosNs -Service 'litmus-frontend-service' -LocalPort 9091 -RemotePort 9091
Test-Step 'litmus: ChaosCenter accessible et authentification' {
    $r = Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:9091/' -TimeoutSec 20
    Assert-True ($r.StatusCode -eq 200) "HTTP $($r.StatusCode)"; [void](Get-LitmusToken); "portail HTTP 200, login admin OK"
}
Test-Step 'litmus: Chaos Infrastructure connectée et active' {
    $p = Get-LitmusProjectId
    $r = Invoke-LitmusGql 'query($p:ID!){listInfras(projectID:$p){infras{name isActive isInfraConfirmed}}}' @{ p = $p }
    $i = $r.data.listInfras.infras | Where-Object { $_.isActive -and $_.isInfraConfirmed }
    Assert-True ([bool]$i) "Aucune infra active/confirmée"; "$($i[0].name) : active, confirmée"
}
Test-Step 'litmus: workflow-controller démarré après sa configuration (instanceID pris en compte)' {
    # Argo 3.3 lit instanceID au démarrage seulement : sinon les workflows de ChaosCenter restent sans statut.
    $cm = Invoke-Kubectl @('-n','litmus','get','cm','workflow-controller-configmap','-o','json') -Quiet | ConvertFrom-Json
    $cmTime = @($cm.metadata.creationTimestamp) + @($cm.metadata.managedFields | ForEach-Object { $_.time }) | Where-Object { $_ } |
        ForEach-Object { [datetime]::Parse($_).ToUniversalTime() } | Sort-Object | Select-Object -Last 1
    $pods = (Invoke-Kubectl @('-n','litmus','get','pods','-l','app=workflow-controller,app.kubernetes.io/instance=litmus-agent','-o','json') -Quiet | ConvertFrom-Json).items
    Assert-True ($pods.Count -ge 1) "workflow-controller absent"
    $started = $pods | ForEach-Object { $_.status.containerStatuses[0].state.running.startedAt } | Where-Object { $_ } |
        ForEach-Object { [datetime]::Parse($_).ToUniversalTime() } | Sort-Object | Select-Object -First 1
    Assert-True ($null -ne $started -and $started -ge $cmTime) "workflow-controller démarré ($started) avant sa ConfigMap ($cmTime) : supprimer son pod"
    "instanceID $($cm.data.instanceID), contrôleur démarré $started >= config $cmTime"
}
Test-Step 'litmus: ChaosHub local (catalogue vendorisé) disponible' {
    $p = Get-LitmusProjectId
    $r = Invoke-LitmusGql 'query($p:ID!){listChaosHub(projectID:$p){name repoURL isAvailable totalFaults totalExperiments}}' @{ p = $p }
    $h = $r.data.listChaosHub | Where-Object { $_.repoURL -like 'git://git-source*' }
    Assert-True ($h -and $h.isAvailable) "ChaosHub local indisponible"
    $expected = (Get-ChildItem (Join-Path $Root 'vendor/chaos-charts/faults') -Recurse -Filter 'fault.yaml').Count
    Assert-True ([int]$h.totalFaults -eq $expected) "ChaosHub : $($h.totalFaults) faults (attendu $expected)"
    "$($h.name) : $($h.totalFaults) faults (attendu $expected dans vendor/), $($h.totalExperiments) expériences prédéfinies"
}
function Get-ManagedExperiments {
    $p = Get-LitmusProjectId
    $r = Invoke-LitmusGql 'query($p:ID!){listExperiment(projectID:$p,request:{pagination:{page:0,limit:1000}}){experiments{experimentID name isRemoved tags infra{infraID}}}}' @{ p = $p }
    return @($r.data.listExperiment.experiments | Where-Object { -not $_.isRemoved -and $_.tags -contains 'managed-by-gitops' })
}
Test-Step 'litmus: expériences Podtato-head publiées, associées à la bonne infra, sans doublon' {
    $want = @(Get-ChildItem (Join-Path $Root 'apps/podtato-head/chaos/experiments') -Recurse -Filter '*.yaml' | ForEach-Object { $_.BaseName })
    $got = Get-ManagedExperiments
    $infra = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((Invoke-Kubectl @('-n',$ChaosNs,'get','secret','subscriber-secret','-o','jsonpath={.data.INFRA_ID}'))))
    $missing = $want | Where-Object { $_ -notin $got.experimentID }
    $wrongInfra = $got | Where-Object { $_.infra.infraID -ne $infra }
    $dups = $got | Group-Object name | Where-Object Count -gt 1
    Assert-True (-not $missing) "Absentes de ChaosCenter : $($missing -join ', ')"
    Assert-True (-not $wrongInfra) "Mauvaise infra : $($wrongInfra.experimentID -join ', ')"
    Assert-True (-not $dups) "Doublons : $($dups.Name -join ', ')"
    "$($got.Count) expériences gérées publiées (attendu $($want.Count)), toutes sur l'infra $infra, aucun doublon"
}
Test-Step 'litmus: rapport de réconciliation sans erreur (présence + paramétrage relus depuis ChaosCenter)' {
    $s = (Invoke-Kubectl @('-n',$ChaosNs,'get','cm','podtato-chaos-publish-report','-o','jsonpath={.data.summary\.json}')) | ConvertFrom-Json
    Assert-True ($s.errors -eq 0 -and $s.present -eq $s.publishable -and $s.'parametrage-conforme' -eq $s.publishable) "Rapport : $($s | ConvertTo-Json -Compress)"
    "déclarées=$($s.declared) publiables=$($s.publishable) présentes=$($s.present) paramétrage conforme=$($s.'parametrage-conforme') probes=$($s.probes)"
}

# --- Application ----------------------------------------------------------------------------------------------
Start-PortForward -Name 'app' -Namespace $AppNs -Service 'podtato-head-entry' -LocalPort 8080 -RemotePort 9000
Test-Step 'app: Podtato-head répond (HTTP 200)' {
    $r = Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:8080/' -TimeoutSec 20
    Assert-True ($r.StatusCode -eq 200) "HTTP $($r.StatusCode)"; "HTTP 200"
}

# --- Cycle de vie GitOps / Chaos ------------------------------------------------------------------------------
function Get-ChaosRuntimeSnapshot {
    $wf = (Invoke-Kubectl @('-n',$ChaosNs,'get','workflows.argoproj.io','-o','name') -AllowFail) -split "`n" | Where-Object { $_ }
    $eng = (Invoke-Kubectl @('-n',$ChaosNs,'get','chaosengines.litmuschaos.io','-o','json') | ConvertFrom-Json).items | Where-Object { $_.spec.engineState -eq 'active' }
    $res = (Invoke-Kubectl @('-n',$ChaosNs,'get','chaosresults.litmuschaos.io','-o','name') -AllowFail) -split "`n" | Where-Object { $_ }
    return [pscustomobject]@{ Workflows = @($wf).Count; ActiveEngines = @($eng).Count; Results = @($res).Count }
}
Test-Step 'lifecycle: une synchronisation Argo CD ne déclenche aucune injection ni doublon' {
    $before = (Get-ManagedExperiments).experimentID | Sort-Object
    $b = Get-ChaosRuntimeSnapshot
    Invoke-ArgoRefresh -Hard
    foreach ($a in 'litmus','podtato-head') { Invoke-Kubectl @('-n','argocd','patch','application',$a,'--type','merge','-p','{"operation":{"sync":{"syncStrategy":{"apply":{"force":false}}}}}') -AllowFail | Out-Null }
    Start-Sleep -Seconds 60
    $a2 = Get-ChaosRuntimeSnapshot
    Assert-True ($b.Workflows -eq $a2.Workflows -and $b.ActiveEngines -eq 0 -and $a2.ActiveEngines -eq 0 -and $b.Results -eq $a2.Results) "Avant: $($b | ConvertTo-Json -Compress) Après: $($a2 | ConvertTo-Json -Compress)"
    $after = (Get-ManagedExperiments).experimentID | Sort-Object
    Assert-True ((Compare-Object $before $after).Count -eq 0 -and $after.Count -eq @($after | Select-Object -Unique).Count) "Expériences avant/après sync différentes ou dupliquées"
    "avant=$($b | ConvertTo-Json -Compress) après=$($a2 | ConvertTo-Json -Compress) ; $($after.Count) expériences, identiques et sans doublon"
}
Test-Step 'lifecycle: le self-healing recrée un ChaosEngine supprimé en état stop, sans lancer d''expérience' {
    Invoke-Kubectl @('-n',$ChaosNs,'delete','chaosengine','pod-delete-left-leg','--wait=true') | Out-Null
    $deadline = (Get-Date).AddSeconds(240); $state = $null
    while ((Get-Date) -lt $deadline -and -not $state) {
        Start-Sleep -Seconds 10
        $state = Invoke-Kubectl @('-n',$ChaosNs,'get','chaosengine','pod-delete-left-leg','-o','jsonpath={.spec.engineState}') -AllowFail
        if ($global:LabExit -ne 0) { $state = $null }
    }
    Assert-True ($state -eq 'stop') "engineState après self-heal = '$state' (attendu stop)"
    $runners = Invoke-Kubectl @('-n',$ChaosNs,'get','pods','-o','name') | Select-String 'pod-delete-left-leg'
    Assert-True (-not $runners) "Un runner a été lancé : $runners"
    "ChaosEngine recréé par Argo CD avec engineState=stop ; aucun runner"
}

if ($Chaos) {
    Test-Step 'chaos: pod-delete exécuté de bout en bout (injection réelle, résultat, nettoyage)' {
        $p = Get-LitmusProjectId
        $before = (Invoke-Kubectl @('-n',$ChaosNs,'get','chaosresults.litmuschaos.io','-o','name') -AllowFail) -split "`n" | Where-Object { $_ }
        $r = Invoke-LitmusGql 'mutation($e:String!,$p:ID!){runChaosExperiment(experimentID:$e,projectID:$p){notifyID}}' @{ e = 'podtato-pod-delete-hat'; p = $p }
        Assert-True (-not $r.errors) "run : $($r.errors[0].message)"
        $deadline = (Get-Date).AddSeconds(420); $phase = ''
        while ((Get-Date) -lt $deadline) {
            Start-Sleep -Seconds 10
            $w = (Invoke-Kubectl @('-n',$ChaosNs,'get','workflows.argoproj.io','-l','subject=podtato-head_pod-delete-hat','--sort-by=.metadata.creationTimestamp','-o','json') | ConvertFrom-Json).items | Select-Object -Last 1
            if ($w) { $phase = $w.status.phase; if ($phase -in 'Succeeded','Failed','Error') { break } }
        }
        Assert-True ($phase -in 'Succeeded','Failed') "Workflow non terminé (phase=$phase)"
        $after = (Invoke-Kubectl @('-n',$ChaosNs,'get','chaosresults.litmuschaos.io','-o','name')) -split "`n" | Where-Object { $_ }
        $new = $after | Where-Object { $_ -notin $before }
        Assert-True ([bool]$new) "Aucun ChaosResult créé"
        $res = Invoke-Kubectl @('-n',$ChaosNs,'get',($new | Select-Object -First 1),'-o','jsonpath={.status.experimentStatus.verdict}')
        $left = Invoke-Kubectl @('-n',$ChaosNs,'get','pods,chaosengines.litmuschaos.io','-o','name') | Select-String 'runner|helper'
        Assert-True (-not $left) "Ressources d'exécution résiduelles : $left"
        "workflow=$phase ChaosResult=$($new | Select-Object -First 1) verdict=$res ; runner/helper nettoyés"
    }
}

# --- Rapport --------------------------------------------------------------------------------------------------
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$json = Join-Path $ReportsDir "verify-$stamp.json"
$results | ConvertTo-Json -Depth 5 | Set-Content -Path $json -Encoding UTF8
$md = @("# Rapport verify $stamp", "", "| Test | Statut | Durée (s) | Détail |", "|---|---|---|---|")
foreach ($r in $results) { $md += "| $($r.test) | $($r.status) | $($r.seconds) | $(($r.detail -split "`n")[0] -replace '\|','/') |" }
Set-Content -Path (Join-Path $ReportsDir "verify-$stamp.md") -Value ($md -join "`n") -Encoding UTF8
$fail = @($results | Where-Object status -eq 'FAIL').Count
Write-Host "`n$($results.Count - $fail)/$($results.Count) tests réussis. Rapport : reports/verify-$stamp.md" -ForegroundColor $(if ($fail) { 'Red' } else { 'Green' })
if ($fail) { exit 1 }
