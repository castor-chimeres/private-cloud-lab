#Requires -Version 7.0
# Private Cloud Lab — Platform Qualification & Acceptance Suite (L01.4, L01.8)
# Reports PASS, FAIL, and SKIP as strictly separate counters (skipped tests are NEVER counted as passed).
# Writes JSON and Markdown reports into the instance's untracked reports directory (.work/instances/<id>/reports/).

[CmdletBinding()]
param(
    [string]$Instance,
    [int]$PortOffset = 0,
    [string]$OutputDir,
    [switch]$Chaos
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'scripts/lib.ps1')
. (Join-Path $repoRoot 'scripts/runtime/minikube.ps1')
. (Join-Path $repoRoot 'scripts/secrets.ps1')
. (Join-Path $repoRoot 'scripts/dependencies.ps1')

$cfg = Initialize-LabContext -Instance $Instance -PortOffset $PortOffset
Assert-LabContext

$targetReportsDir = if ($OutputDir) { $OutputDir } else { $script:ReportsDir }
New-Item -ItemType Directory -Force -Path $targetReportsDir | Out-Null

$results = [System.Collections.Generic.List[object]]::new()

# Evidence binding: exact source fingerprint at start; re-checked at the end (run fails if sources changed meanwhile)
$sourceFingerprintStart = Get-SourceFingerprint -SourceRoot $repoRoot

# Per-run test namespaces: unique names, ownership labels, create-only (fails if the name exists), and deletion only
# when the namespace carries THIS run's label. Pre-existing or foreign namespaces are never deleted.
$verifyRunId = '{0}-{1}' -f (Get-Date -Format 'yyyyMMddHHmmss'), ([guid]::NewGuid().ToString('N').Substring(0, 6))

function New-VerifyNamespaceName {
    param([Parameter(Mandatory)][string]$Purpose)
    return (Get-TestNamespaceName -Purpose $Purpose -RunId $verifyRunId)
}

function New-VerifyNamespace {
    param([Parameter(Mandatory)][string]$Name)
    New-OwnedTestNamespace -Name $Name -RunId $verifyRunId
}

function Remove-VerifyNamespace {
    param([Parameter(Mandatory)][string]$Name)
    [void](Remove-OwnedTestNamespace -Name $Name -RunId $verifyRunId)
}

function Invoke-VerifyStep {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][scriptblock]$Body,
        [string]$SkipReason
    )
    if (-not [string]::IsNullOrWhiteSpace($SkipReason)) {
        $results.Add([pscustomobject]@{
            test    = $Name
            status  = 'SKIP'
            seconds = 0.0
            detail  = $SkipReason
        })
        Write-Host ("[SKIP] {0}  ({1})" -f $Name, $SkipReason) -ForegroundColor Yellow
        return
    }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $detail = & $Body
        $status = 'PASS'
    } catch {
        $detail = $_.Exception.Message
        $status = 'FAIL'
    }
    $sw.Stop()
    $cleanDetail = Remove-SensitiveText -Text (("$detail").Trim())
    $results.Add([pscustomobject]@{
        test    = $Name
        status  = $status
        seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1)
        detail  = $cleanDetail
    })
    $color = if ($status -eq 'PASS') { 'Green' } else { 'Red' }
    $firstLine = ($cleanDetail -split "`r?`n")[0]
    Write-Host ("[{0}] {1}  {2}" -f $status, $Name, $firstLine) -ForegroundColor $color
}

function Assert-Condition {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

$state = Get-ActivationState
$nodesList = @((Invoke-Kubectl -Arguments @('get', 'nodes', '-o', 'json') -Quiet | ConvertFrom-Json).items)

# --- 1. Ownership & Infrastructure ---------------------------------------------------------------------------
Invoke-VerifyStep -Name 'isolation: dedicated kubeconfig and verified cluster ownership UID' -Body {
    $meta = Get-InstanceMetadata
    Assert-Condition ($null -ne $meta) 'Missing local instance.json ownership record'
    $cm = Invoke-Kubectl -Arguments @('-n', 'kube-system', 'get', 'configmap', 'pcl-instance-ownership', '-o', 'json') -Quiet | ConvertFrom-Json
    Assert-Condition ($cm.data.instanceUid -ceq $meta.instanceUid) "UID mismatch: cluster=$($cm.data.instanceUid) local=$($meta.instanceUid)"
    Assert-Condition ($cm.data.instanceName -ceq $script:InstanceName) "Instance mismatch: $($cm.data.instanceName)"
    "instance='$($script:InstanceName)' uid=$($meta.instanceUid.Substring(0,8))... verified"
}

Invoke-VerifyStep -Name 'infra: cluster nodes Ready and match profile topology' -Body {
    $notReady = $nodesList | Where-Object { ($_.status.conditions | Where-Object { $_.type -eq 'Ready' }).status -ne 'True' }
    Assert-Condition (-not $notReady) 'One or more Kubernetes nodes are not Ready'
    Assert-Condition ($nodesList.Count -eq [int]$cfg.Nodes) "Expected $($cfg.Nodes) node(s) for profile '$($cfg.Profile)', found $($nodesList.Count)"
    $names = ($nodesList | ForEach-Object { $_.metadata.name }) -join ', '
    "$($nodesList.Count) node(s) Ready ($names) on profile '$($cfg.Profile)'"
}

Invoke-VerifyStep -Name 'infra: Calico CNI active with zero competing CNI daemons' -Body {
    $ds = Invoke-Kubectl -Arguments @('-n', 'kube-system', 'get', 'daemonset', 'calico-node', '-o', 'json') -Quiet | ConvertFrom-Json
    Assert-Condition ($ds.status.numberReady -eq $ds.status.desiredNumberScheduled -and $ds.status.desiredNumberScheduled -gt 0) "calico-node ready=$($ds.status.numberReady)/$($ds.status.desiredNumberScheduled)"
    $otherCni = Invoke-Kubectl -Arguments @('-n', 'kube-system', 'get', 'pods', '-o', 'name') -Quiet | Select-String -Pattern 'flannel|cilium|weave|kindnet'
    Assert-Condition (-not $otherCni) "Competing CNI detected: $otherCni"
    "calico-node $($ds.status.numberReady)/$($ds.status.desiredNumberScheduled) Ready"
}

Invoke-VerifyStep -Name 'infra: Calico NetworkPolicy ingress allow/deny enforcement (pod-level)' -Body {
    $fx = Join-Path $PSScriptRoot 'fixtures'
    $nsName = New-VerifyNamespaceName -Purpose 'np'
    try {
        New-VerifyNamespace -Name $nsName
        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'apply', '-f', (Join-Path $fx 'netpol-test.yaml')) -Quiet)
        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'wait', '--for=condition=Ready', 'pod', '--all', '--timeout=240s') -Quiet)
        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'exec', 'denied', '--', 'wget', '-qO-', '-T', '4', 'http://web') -AllowFail -Quiet)
        $beforePolicy = $global:LabExit
        Assert-Condition ($beforePolicy -eq 0) 'Traffic from denied->web should succeed prior to NetworkPolicy application'

        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'apply', '-f', (Join-Path $fx 'netpol-policy.yaml')) -Quiet)
        Start-Sleep -Seconds 5

        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'exec', 'allowed', '--', 'wget', '-qO-', '-T', '4', 'http://web') -AllowFail -Quiet)
        $allowExit = $global:LabExit
        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'exec', 'denied', '--', 'wget', '-qO-', '-T', '4', 'http://web') -AllowFail -Quiet)
        $denyExit = $global:LabExit

        Assert-Condition ($allowExit -eq 0) 'Allowed pod failed to reach web service'
        Assert-Condition ($denyExit -ne 0) 'Denied pod was NOT blocked by NetworkPolicy'
        "baseline=OPEN, post-policy: allowed=OK, denied=BLOCKED (namespace $nsName)"
    } finally {
        Remove-VerifyNamespace -Name $nsName
    }
}

$multiNodeSkip = if ($nodesList.Count -lt 2) {
    "Requires >= 2 nodes (multinode profile); active profile '$($cfg.Profile)' has $($nodesList.Count) node"
} else { $null }

Invoke-VerifyStep -Name 'infra: Calico NetworkPolicy inter-node enforcement (multi-node)' -SkipReason $multiNodeSkip -Body {
    $nodeA = $nodesList[0].metadata.name
    $nodeB = $nodesList[1].metadata.name
    $nsName = New-VerifyNamespaceName -Purpose 'npmn'
    try {
        New-VerifyNamespace -Name $nsName
        $manifest = @"
apiVersion: v1
kind: Pod
metadata: {name: web, namespace: $nsName, labels: {app: web}}
spec:
  nodeSelector: {kubernetes.io/hostname: $nodeA}
  containers: [{name: web, image: nginx:1.27-alpine, imagePullPolicy: IfNotPresent, ports: [{containerPort: 80}]}]
---
apiVersion: v1
kind: Service
metadata: {name: web, namespace: $nsName}
spec: {selector: {app: web}, ports: [{port: 80}]}
---
apiVersion: v1
kind: Pod
metadata: {name: allowed, namespace: $nsName, labels: {role: allowed}}
spec:
  nodeSelector: {kubernetes.io/hostname: $nodeB}
  containers: [{name: c, image: busybox:1.37, imagePullPolicy: IfNotPresent, command: [sleep, "3600"]}]
---
apiVersion: v1
kind: Pod
metadata: {name: denied, namespace: $nsName, labels: {role: denied}}
spec:
  nodeSelector: {kubernetes.io/hostname: $nodeB}
  containers: [{name: c, image: busybox:1.37, imagePullPolicy: IfNotPresent, command: [sleep, "3600"]}]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: web-allow-only-allowed, namespace: $nsName}
spec:
  podSelector: {matchLabels: {app: web}}
  policyTypes: [Ingress]
  ingress:
    - from: [{podSelector: {matchLabels: {role: allowed}}}]
      ports: [{port: 80}]
"@
        [void](Invoke-Kubectl -Arguments @('apply', '-f', '-') -StandardInput $manifest -Quiet)
        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'wait', '--for=condition=Ready', 'pod', '--all', '--timeout=240s') -Quiet)
        Start-Sleep -Seconds 5
        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'exec', 'allowed', '--', 'wget', '-qO-', '-T', '4', 'http://web') -AllowFail -Quiet)
        $aExit = $global:LabExit
        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'exec', 'denied', '--', 'wget', '-qO-', '-T', '4', 'http://web') -AllowFail -Quiet)
        $dExit = $global:LabExit
        Assert-Condition ($aExit -eq 0) "Inter-node allowed pod ($nodeB -> $nodeA) failed"
        Assert-Condition ($dExit -ne 0) "Inter-node denied pod ($nodeB -> $nodeA) was not blocked"
        "nodes=$nodeB->$nodeA allowed=OK denied=BLOCKED (namespace $nsName)"
    } finally {
        Remove-VerifyNamespace -Name $nsName
    }
}

# --- 2. GitOps Core & Hardening ------------------------------------------------------------------------------
Invoke-VerifyStep -Name 'gitops: internal git-source hardened (read-only daemon + NetworkPolicy)' -Body {
    $dep = Invoke-Kubectl -Arguments @('-n', 'git-source', 'get', 'deploy', 'git-source', '-o', 'json') -Quiet | ConvertFrom-Json
    Assert-Condition ($dep.status.readyReplicas -eq 1) 'git-source Deployment is not Ready'
    $argsJoined = ($dep.spec.template.spec.containers[0].args -join ' ')
    Assert-Condition ($argsJoined -notmatch 'receive-pack') 'git daemon still enables unauthenticated --enable=receive-pack'
    $c0 = $dep.spec.template.spec.containers[0]
    Assert-Condition ($c0.image -like 'pcl/git-source:*' -and $c0.imagePullPolicy -eq 'Never') "git-source must run the locally built dedicated image with imagePullPolicy Never (found '$($c0.image)' / '$($c0.imagePullPolicy)')"
    Assert-Condition ($argsJoined -notmatch '(?i)\bapk\b|allow-untrusted') 'git-source must not install packages at startup'
    $repos = Invoke-Kubectl -Arguments @('-n', 'git-source', 'exec', 'deploy/git-source', '--', 'sh', '-c', 'ls -d /data/*.git') -Quiet
    Assert-Condition ($repos -match 'platform\.git' -and $repos -match 'upstream-charts\.git') "Expected bare Git repos missing: $repos"
    'git-source Ready, receive-pack disabled, bare repos present'
}

Invoke-VerifyStep -Name 'gitops: git-source NetworkPolicy enforced (allowed from argocd, denied from other namespace)' -Body {
    $np = Invoke-Kubectl -Arguments @('-n', 'git-source', 'get', 'networkpolicy', 'git-source-ingress', '--ignore-not-found', '-o', 'name') -Quiet
    Assert-Condition (-not [string]::IsNullOrWhiteSpace($np)) 'git-source-ingress NetworkPolicy is missing'
    $url = 'git://git-source.git-source.svc.cluster.local:9418/platform.git'

    # Allowed path: Argo CD repo-server (namespace argocd) must read the published ref
    [void](Invoke-Kubectl -Arguments @('-n', 'argocd', 'exec', 'deploy/argocd-repo-server', '-c', 'repo-server', '--', 'git', 'ls-remote', $url, 'refs/heads/main') -AllowFail -Quiet)
    $allowedExit = $global:LabExit
    Assert-Condition ($allowedExit -eq 0) 'argocd-repo-server could not reach git-source:9418 (allowed path broken)'

    # Denied path: identical Git client in a per-run namespace (not argocd/litmus) must be blocked
    $image = (Invoke-Kubectl -Arguments @('-n', 'argocd', 'get', 'deploy', 'argocd-repo-server', '-o', 'jsonpath={.spec.template.spec.containers[?(@.name=="repo-server")].image}') -Quiet).Trim()
    Assert-Condition (-not [string]::IsNullOrWhiteSpace($image)) 'Cannot determine argocd-repo-server image for the denied-path client'
    $nsName = New-VerifyNamespaceName -Purpose 'gitnp'
    try {
        New-VerifyNamespace -Name $nsName
        $pod = [ordered]@{
            apiVersion = 'v1'; kind = 'Pod'
            metadata   = [ordered]@{ name = 'git-client' }
            spec       = [ordered]@{
                restartPolicy = 'Never'
                containers    = @([ordered]@{
                    name = 'c'; image = $image; imagePullPolicy = 'IfNotPresent'
                    command = @('sleep', '300')
                    resources = [ordered]@{ requests = [ordered]@{ cpu = '5m'; memory = '16Mi' }; limits = [ordered]@{ memory = '128Mi' } }
                })
            }
        }
        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'create', '-f', '-') -StandardInput ($pod | ConvertTo-Json -Depth 8) -Quiet)
        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'wait', '--for=condition=Ready', 'pod/git-client', '--timeout=180s') -Quiet)
        [void](Invoke-Kubectl -Arguments @('-n', $nsName, 'exec', 'git-client', '--', 'timeout', '8', 'git', 'ls-remote', $url) -AllowFail -Quiet)
        $deniedExit = $global:LabExit
        Assert-Condition ($deniedExit -ne 0) "Client in namespace '$nsName' reached git-source:9418 (NetworkPolicy not enforced)"
    } finally {
        Remove-VerifyNamespace -Name $nsName
    }
    "allowed: argocd-repo-server ls-remote OK; denied: $nsName blocked (exit $deniedExit)"
}

Invoke-VerifyStep -Name 'gitops: Argo CD Applications Synced, Healthy, and reconciled at the published revisions' -Body {
    $apps = Get-ArgoApps
    Assert-Condition ($apps.Count -ge 2) "Expected at least 2 core Argo CD Applications (private-cloud-lab, argocd), found $($apps.Count)"
    $unhealthy = $apps | Where-Object { $_.Sync -ne 'Synced' -or $_.Health -ne 'Healthy' }
    Assert-Condition (-not $unhealthy) ('Degraded applications: ' + (($unhealthy | ForEach-Object { "$($_.Name)=$($_.Sync)/$($_.Health)" }) -join ', '))
    $pub = Get-PublicationRecord
    Assert-Condition ($null -ne $pub) 'No publication record for this instance: reconciled revisions cannot be verified (run publish/sync -Publish)'
    $remoteMain = (Invoke-Kubectl -Arguments @('-n', 'git-source', 'exec', 'deploy/git-source', '--', 'git', '-C', '/data/platform.git', 'rev-parse', 'refs/heads/main') -Quiet).Trim()
    Assert-Condition ($remoteMain -ceq [string]$pub.snapshotSha) "git-source platform main '$remoteMain' != recorded published snapshot '$($pub.snapshotSha)'"
    $expected = ConvertTo-ExpectedRepoRevisions -Publication $pub
    $problems = @()
    foreach ($a in $apps) {
        $check = if ($a.Name -eq 'private-cloud-lab') {
            Test-ArgoAppRevisions -App $a -ExpectedRepoRevisions @{ platform = @([string]$pub.snapshotSha) }
        } else {
            Test-ArgoAppRevisions -App $a -ExpectedRepoRevisions $expected
        }
        $problems += @($check.Problems | ForEach-Object { "$($a.Name): $_" })
    }
    Assert-Condition ($problems.Count -eq 0) ('Revision drift: ' + ($problems -join '; '))
    "snapshot=$($pub.snapshotSha.Substring(0,12)) content=$($pub.contentSha.Substring(0,12)) source=$($pub.source); " + (($apps | ForEach-Object { "$($_.Name)=$($_.Sync)/$($_.Health)" }) -join ', ')
}

Invoke-VerifyStep -Name 'foundation: disabled optional modules and historical workloads are absent' -Body {
    $namespaces = @((Invoke-Kubectl -Arguments @('get', 'namespaces', '-o', 'jsonpath={.items[*].metadata.name}') -Quiet) -split '\s+')
    Assert-Condition ($namespaces -notcontains 'n8n') "Excluded historical workload namespace 'n8n' must not be deployed"
    Assert-Condition ($namespaces -notcontains 'guildops') "Application namespace 'guildops' must not be deployed by platform"

    if ($state.enabledModules -notcontains 'litmus') {
        Assert-Condition ($namespaces -notcontains 'litmus') "Disabled optional module 'litmus' namespace is unexpectedly present"
        $litmusCrds = Invoke-Kubectl -Arguments @('get', 'crd', '-o', 'name') -Quiet | Select-String 'litmuschaos\.io'
        Assert-Condition (-not $litmusCrds) "Disabled optional module 'litmus' CRDs are unexpectedly present"
    }
    if ($state.enabledExamples -notcontains 'podtato-head') {
        Assert-Condition ($namespaces -notcontains 'podtato-head') "Disabled example pack 'podtato-head' namespace is unexpectedly present"
    }
    "Verified clean foundation boundary (enabledModules=[$($state.enabledModules -join ',')], enabledExamples=[$($state.enabledExamples -join ',')])"
}

Invoke-VerifyStep -Name 'security: Argo CD UI loopback endpoint and local secret ACL restriction' -Body {
    $argoPort = [int]$cfg.Ports.ArgoCd
    Start-PortForward -Name 'argocd' -Namespace 'argocd' -Service 'argocd-server' -LocalPort $argoPort -RemotePort 443
    try {
        $resp = Invoke-WebRequest -Uri "https://127.0.0.1:$argoPort/" -SkipCertificateCheck -TimeoutSec 20
        Assert-Condition ($resp.StatusCode -eq 200) "Argo CD HTTPS returned $($resp.StatusCode)"
        $secretFile = Sync-ArgoAdminSecretReference
        Assert-Condition (-not [string]::IsNullOrWhiteSpace($secretFile) -and (Test-Path -LiteralPath $secretFile)) 'Local Argo CD credential store missing'
        Assert-Condition (Test-SecretFileRestricted -LiteralPath $secretFile) "Secret store '$secretFile' does not have restricted user-only permissions"
        "Argo CD HTTPS 200 on 127.0.0.1:$argoPort; local credential ACL restricted"
    } finally {
        Stop-PortForward -Name 'argocd'
    }
}

# --- 3. Optional Modules & Example Packs (Skipped explicitly when disabled) ----------------------------------
$litmusSkip = if ($state.enabledModules -notcontains 'litmus') {
    "Optional capability module 'litmus' is disabled on instance '$($script:InstanceName)'"
} else { $null }

Invoke-VerifyStep -Name 'module(litmus): ChaosCenter reachable and Chaos Infrastructure active' -SkipReason $litmusSkip -Body {
    $litPort = [int]$cfg.Ports.Litmus
    Start-PortForward -Name 'portal' -Namespace 'litmus' -Service 'litmus-frontend-service' -LocalPort $litPort -RemotePort 9091
    try {
        $resp = Invoke-WebRequest -Uri "http://127.0.0.1:$litPort/" -TimeoutSec 20
        Assert-Condition ($resp.StatusCode -eq 200) "ChaosCenter HTTP $($resp.StatusCode)"
        $secStore = Read-LocalSecretStore -Scope 'litmus'
        $pw = [string]$secStore['litmus-lab-credentials']['LITMUS_PASSWORD']
        $login = Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$litPort/auth/login" -ContentType 'application/json' -Body (@{ username = 'admin'; password = $pw } | ConvertTo-Json)
        Assert-Condition (-not [string]::IsNullOrWhiteSpace($login.accessToken)) 'ChaosCenter login returned empty token'
        $projId = (Invoke-Kubectl -Arguments @('-n', 'litmus', 'get', 'cm', 'litmus-chaos-lab-ids', '-o', 'jsonpath={.data.PROJECT_ID}') -Quiet).Trim()
        $headers = @{ Authorization = "Bearer $($login.accessToken)"; Referer = 'http://litmus-frontend-service.litmus.svc.cluster.local:9091/' }
        $gqlBody = @{ query = 'query($p:ID!){listInfras(projectID:$p){infras{name isActive isInfraConfirmed}}}'; variables = @{ p = $projId } } | ConvertTo-Json -Depth 5
        $infras = Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$litPort/api/query" -Headers $headers -ContentType 'application/json' -Body $gqlBody
        $active = $infras.data.listInfras.infras | Where-Object { $_.isActive -and $_.isInfraConfirmed }
        Assert-Condition ([bool]$active) 'No active/confirmed Litmus Chaos Infrastructure found'
        "ChaosCenter HTTP 200, login OK, infra '$($active[0].name)' active & confirmed"
    } finally {
        Stop-PortForward -Name 'portal'
    }
}

$podtatoSkip = if ($state.enabledExamples -notcontains 'podtato-head') {
    "Optional example pack 'podtato-head' is disabled on instance '$($script:InstanceName)'"
} else { $null }

Invoke-VerifyStep -Name 'example(podtato-head): HTTP endpoint reachable' -SkipReason $podtatoSkip -Body {
    $appPort = [int]$cfg.Ports.ExampleApp
    Start-PortForward -Name 'app' -Namespace 'podtato-head' -Service 'podtato-head-entry' -LocalPort $appPort -RemotePort 9000
    try {
        $resp = Invoke-WebRequest -Uri "http://127.0.0.1:$appPort/" -TimeoutSec 20
        Assert-Condition ($resp.StatusCode -eq 200) "Podtato-head HTTP $($resp.StatusCode)"
        "Podtato-head HTTP 200 on 127.0.0.1:$appPort"
    } finally {
        Stop-PortForward -Name 'app'
    }
}

# --- 4. Structured Report Output (Separate PASS / FAIL / SKIP counts) ----------------------------------------
$sourceFingerprintEnd = Get-SourceFingerprint -SourceRoot $repoRoot
if (-not (Test-SourceFingerprintEqual -A $sourceFingerprintStart -B $sourceFingerprintEnd)) {
    $results.Add([pscustomobject]@{
        test    = 'evidence: source fingerprint unchanged during the run'
        status  = 'FAIL'
        seconds = 0.0
        detail  = "Sources changed during verification (start manifest $($sourceFingerprintStart.manifestSha256), end $($sourceFingerprintEnd.manifestSha256)); results are not attributable."
    })
}
$passCount = @($results | Where-Object { $_.status -eq 'PASS' }).Count
$failCount = @($results | Where-Object { $_.status -eq 'FAIL' }).Count
$skipCount = @($results | Where-Object { $_.status -eq 'SKIP' }).Count
$totalCount = $results.Count

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$reportObj = [ordered]@{
    timestampUtc    = (Get-Date).ToUniversalTime().ToString('o')
    instanceName    = $script:InstanceName
    profile         = $cfg.Profile
    nodes           = $nodesList.Count
    enabledModules  = @($state.enabledModules)
    enabledExamples = @($state.enabledExamples)
    verifyRunId     = $verifyRunId
    sourceFingerprint = $sourceFingerprintStart
    publication     = (Get-PublicationRecord)
    summary         = [ordered]@{
        total   = $totalCount
        passed  = $passCount
        failed  = $failCount
        skipped = $skipCount
    }
    results         = $results.ToArray()
}

$jsonPath = Join-Path $targetReportsDir "verify-$stamp.json"
$mdPath   = Join-Path $targetReportsDir "verify-$stamp.md"
$reportObj | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $jsonPath -Encoding utf8NoBOM

$modText = if ($state.enabledModules.Count -gt 0) { $state.enabledModules -join ', ' } else { 'none' }
$exText  = if ($state.enabledExamples.Count -gt 0) { $state.enabledExamples -join ', ' } else { 'none' }
$mdLines = @(
    "# Private Cloud Lab Verification Report ($stamp)",
    "",
    "- **Instance**: ``$($script:InstanceName)``",
    "- **Profile**: ``$($cfg.Profile)`` ($($nodesList.Count) node(s))",
    "- **Enabled Modules**: ``$modText``",
    "- **Enabled Examples**: ``$exText``",
    "- **Source fingerprint**: head ``$($sourceFingerprintStart.head)`` / status ``$($sourceFingerprintStart.statusSha256)`` / manifest ``$($sourceFingerprintStart.manifestSha256)``",
    "- **Summary**: **Passed**: $passCount | **Failed**: $failCount | **Skipped**: $skipCount | **Total**: $totalCount",
    "",
    "| Test | Status | Seconds | Detail / Skip Reason |",
    "|---|---|---|---|"
)
foreach ($r in $results) {
    $safeCell = (($r.detail -split "`r?`n")[0]) -replace '\|', '/'
    $mdLines += "| $($r.test) | **$($r.status)** | $($r.seconds) | $safeCell |"
}
($mdLines -join "`n") + "`n" | Set-Content -LiteralPath $mdPath -Encoding utf8NoBOM -NoNewline

$summaryColor = if ($failCount -gt 0) { 'Red' } else { 'Green' }
Write-Host ("`nSummary — Passed: {0} | Failed: {1} | Skipped: {2} | Total: {3}" -f $passCount, $failCount, $skipCount, $totalCount) -ForegroundColor $summaryColor
Write-Host "Report written to untracked instance directory: $mdPath"
if ($failCount -gt 0) {
    exit 1
}
