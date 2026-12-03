# Bibliothèque commune de lab.ps1 (dot-sourcée). PowerShell 5.1+ / 7+. Aucun secret n'est écrit dans Git :
# les secrets générés vivent dans .work/secrets.json (ignoré par Git).
# (pas de Set-StrictMode : l'accès à des propriétés absentes du JSON de kubectl doit rester tolérant)

$script:Root        = Split-Path -Parent $PSScriptRoot
$script:WorkDir     = Join-Path $Root '.work'
$script:ReportsDir  = Join-Path $Root 'reports'
$script:LogDir      = Join-Path $ReportsDir 'logs'
$script:Kubeconfig  = Join-Path $Root '.kube/config'     # kubeconfig DÉDIÉ : ~/.kube/config n'est jamais modifié
$script:ProfileName = 'chaos-lab'
$script:CalicoFile  = Join-Path $Root 'vendor/manifests/calico/calico-v3.31.7.yaml'
$script:GitSourceUrl = 'git://git-source.git-source.svc.cluster.local:9418/chaos-lab.git'
$script:ChaosNs     = 'litmus'
$script:AppNs       = 'podtato-head'

function Get-LabConfig {
    $cfg = @{ Topology = 'auto'; Cpus = 4; MemoryMb = 6144; DiskSize = '30g'; KubernetesVersion = 'v1.34.0'; Driver = 'docker'; Runtime = 'containerd' }
    $f = Join-Path $Root 'lab.config.json'
    if (Test-Path $f) {
        $j = Get-Content $f -Raw | ConvertFrom-Json
        foreach ($p in $j.PSObject.Properties) { $cfg[$p.Name] = $p.Value }
    }
    foreach ($k in @('Topology','Cpus','MemoryMb','DiskSize','KubernetesVersion','Driver')) {
        $e = [Environment]::GetEnvironmentVariable("CHAOSLAB_$($k.ToUpper())")
        if ($e) { $cfg[$k] = $e }
    }
    return $cfg
}

function Write-Log {
    param([string]$Message, [ValidateSet('INFO','WARN','ERROR','OK')][string]$Level = 'INFO')
    New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'), $Level, $Message
    Add-Content -Path (Join-Path $LogDir ("lab-{0}.log" -f (Get-Date -Format 'yyyyMMdd'))) -Value $line
    $color = @{ INFO = 'Gray'; WARN = 'Yellow'; ERROR = 'Red'; OK = 'Green' }[$Level]
    Write-Host $line -ForegroundColor $color
}

function Stop-Lab { param([string]$Message) Write-Log $Message 'ERROR'; throw $Message }

function Test-Tool { param([string]$Name) return [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

# Exécute une commande native, journalise, lève une erreur si le code retour est non nul (sauf -AllowFail).
function Invoke-Native {
    param([string]$File, [string[]]$Arguments = @(), [switch]$AllowFail, [switch]$Quiet)
    $env:KUBECONFIG = $Kubeconfig
    # PowerShell 5.1 transforme stderr natif en erreur terminante sous 'Stop' : on neutralise localement.
    $prevEap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = & $File @Arguments 2>&1 | ForEach-Object { "$_" } } finally { $ErrorActionPreference = $prevEap }
    $code = $LASTEXITCODE
    $global:LabExit = $code
    if (-not $Quiet) { Add-Content -Path (Join-Path $LogDir ("lab-{0}.log" -f (Get-Date -Format 'yyyyMMdd'))) -Value ("`$ $File $($Arguments -join ' ')`n$($out -join "`n")") -ErrorAction SilentlyContinue }
    if ($code -ne 0 -and -not $AllowFail) {
        $safe = ($Arguments -join ' ') -replace '--from-literal=([^=\s]+)=\S+', '--from-literal=$1=***'   # jamais de secret dans les logs
        Stop-Lab "Échec ($code) : $File $safe`n$($out -join "`n")"
    }
    return ($out -join "`n")
}

# kubectl TOUJOURS avec le kubeconfig dédié et un contexte explicite (garde-fou : jamais un autre cluster).
function Invoke-Kubectl {
    param([string[]]$Arguments, [switch]$AllowFail)
    return Invoke-Native 'kubectl' (@('--kubeconfig', $Kubeconfig, '--context', $ProfileName) + $Arguments) -AllowFail:$AllowFail
}

function Assert-LabContext {
    if (-not (Test-Path $Kubeconfig)) { Stop-Lab "Kubeconfig dédié introuvable ($Kubeconfig) : lancez 'lab.ps1 install' (ou start)." }
    $ctx = (& kubectl --kubeconfig $Kubeconfig config current-context 2>$null)
    if ($ctx -ne $ProfileName) { Stop-Lab "Contexte Kubernetes inattendu '$ctx' (attendu '$ProfileName') : abandon pour protéger les autres clusters." }
    $nodes = (& kubectl --kubeconfig $Kubeconfig --context $ProfileName get nodes -o name 2>$null)
    if (-not $nodes -or ($nodes -notmatch 'chaos-lab')) { Stop-Lab "Le cluster ne ressemble pas à chaos-lab (nœuds: $nodes)." }
}

function Get-Secrets {
    $f = Join-Path $WorkDir 'secrets.json'
    if (Test-Path $f) { return (Get-Content $f -Raw | ConvertFrom-Json) }
    return $null
}

function New-RandomSecret {
    param([int]$Length = 20, [switch]$LitmusPolicy)
    $chars = (48..57) + (65..90) + (97..122) | ForEach-Object { [char]$_ }
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $b = New-Object byte[] $Length; $rng.GetBytes($b)
    $s = -join ($b | ForEach-Object { $chars[$_ % $chars.Count] })
    # ChaosCenter : 8-16 caractères, 1 chiffre, 1 minuscule, 1 majuscule, 1 spécial
    if ($LitmusPolicy) { $s = 'Lb' + $s.Substring(0, 9) + '!7' }
    return $s
}

function Initialize-Secrets {
    New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
    $f = Join-Path $WorkDir 'secrets.json'
    if (Test-Path $f) { return (Get-Content $f -Raw | ConvertFrom-Json) }
    $s = [ordered]@{
        LITMUS_ADMIN_PASSWORD = (New-RandomSecret 20) + 'Aa1'   # mot de passe initial (sera pivoté par le Job d'enregistrement)
        LITMUS_FINAL_PASSWORD = (New-RandomSecret 12 -LitmusPolicy)
        MONGO_ROOT_PASSWORD   = (New-RandomSecret 24)
        MONGO_RS_KEY          = (New-RandomSecret 40)
    }
    $s | ConvertTo-Json | Set-Content -Path $f -Encoding UTF8
    Write-Log "Secrets générés dans .work/secrets.json (ignoré par Git)." 'OK'
    return (Get-Content $f -Raw | ConvertFrom-Json)
}

function Apply-Secrets {
    $s = Initialize-Secrets
    Invoke-Kubectl @('create','namespace',$ChaosNs,'--dry-run=client','-o','yaml') | & kubectl --kubeconfig $Kubeconfig --context $ProfileName apply -f - | Out-Null
    $defs = @(
        @{ Name = 'litmus-admin-secret';    Args = @("--from-literal=ADMIN_USERNAME=admin", "--from-literal=ADMIN_PASSWORD=$($s.LITMUS_ADMIN_PASSWORD)") },
        @{ Name = 'litmus-lab-credentials'; Args = @("--from-literal=LITMUS_USERNAME=admin", "--from-literal=LITMUS_PASSWORD=$($s.LITMUS_FINAL_PASSWORD)") },
        @{ Name = 'litmus-mongodb-auth';    Args = @("--from-literal=mongodb-root-password=$($s.MONGO_ROOT_PASSWORD)", "--from-literal=mongodb-passwords=$($s.MONGO_ROOT_PASSWORD)", "--from-literal=mongodb-metrics-password=$($s.MONGO_ROOT_PASSWORD)", "--from-literal=mongodb-replica-set-key=$($s.MONGO_RS_KEY)") }
    )
    foreach ($d in $defs) {
        $yaml = Invoke-Native 'kubectl' (@('--kubeconfig',$Kubeconfig,'--context',$ProfileName,'-n',$ChaosNs,'create','secret','generic',$d.Name) + $d.Args + @('--dry-run=client','-o','yaml')) -Quiet
        $yaml | & kubectl --kubeconfig $Kubeconfig --context $ProfileName apply -f - | Out-Null
    }
    Write-Log "Secrets Kubernetes appliqués (hors Git, hors arbre Argo CD)." 'OK'
}

# ---------- port-forwards (processus en arrière-plan, pid dans .work/pf-*.pid) ----------
function Start-PortForward {
    param([string]$Name, [string]$Namespace, [string]$Service, [int]$LocalPort, [int]$RemotePort)
    New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
    $pidFile = Join-Path $WorkDir "pf-$Name.pid"
    if (Test-Path $pidFile) {
        $old = Get-Content $pidFile
        if ($old -and (Get-Process -Id $old -ErrorAction SilentlyContinue)) {
            if (Test-LocalPort $LocalPort) { Write-Log "Port-forward $Name déjà actif (pid $old) sur localhost:$LocalPort"; return }
            Stop-Process -Id $old -Force -ErrorAction SilentlyContinue   # processus vivant mais port muet (ex. cluster redémarré)
        }
        Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
    }
    $pfArgs = @('--kubeconfig', $Kubeconfig, '--context', $ProfileName, '-n', $Namespace, 'port-forward', "svc/$Service", "${LocalPort}:${RemotePort}", '--address', '127.0.0.1')
    $p = Start-Process -FilePath 'kubectl' -ArgumentList $pfArgs -PassThru -WindowStyle Hidden
    $p.Id | Set-Content $pidFile
    $deadline = (Get-Date).AddSeconds(20)
    while (-not (Test-LocalPort $LocalPort)) {
        if ($p.HasExited -or (Get-Date) -gt $deadline) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; Stop-Lab "Port-forward $Name : localhost:$LocalPort ne répond pas." }
        Start-Sleep -Milliseconds 500
    }
    Write-Log "Port-forward $Name : localhost:$LocalPort -> $Namespace/${Service}:$RemotePort (pid $($p.Id)), lié à 127.0.0.1 uniquement." 'OK'
}

function Test-LocalPort {
    param([int]$Port)
    $c = New-Object System.Net.Sockets.TcpClient
    try { return ($c.ConnectAsync('127.0.0.1', $Port).Wait(1000) -and $c.Connected) } catch { return $false } finally { $c.Dispose() }
}

function Stop-PortForward {
    param([string]$Name)
    $pidFile = Join-Path $WorkDir "pf-$Name.pid"
    if (Test-Path $pidFile) {
        $procId = Get-Content $pidFile
        if ($procId) { Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue }
        Remove-Item $pidFile -Force
    }
}

function Stop-PortForwards {
    Get-ChildItem -Path $WorkDir -Filter 'pf-*.pid' -ErrorAction SilentlyContinue | ForEach-Object {
        $procId = Get-Content $_.FullName
        if ($procId) { Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue }
        Remove-Item $_.FullName -Force
    }
}

# ---------- ChaosCenter (API via le port-forward du portail) ----------
function Get-LitmusToken {
    $s = Get-Secrets
    if (-not $s) { Stop-Lab "Secrets absents (.work/secrets.json)." }
    $body = @{ username = 'admin'; password = $s.LITMUS_FINAL_PASSWORD } | ConvertTo-Json
    $r = Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:9091/auth/login' -ContentType 'application/json' -Body $body
    return $r.accessToken
}

function Invoke-LitmusGql {
    param([string]$Query, [hashtable]$Variables = @{})
    $token = Get-LitmusToken
    $body = @{ query = $Query; variables = $Variables } | ConvertTo-Json -Depth 20
    $h = @{ Authorization = "Bearer $token"; Referer = 'http://litmus-frontend-service.litmus.svc.cluster.local:9091/' }
    return Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:9091/api/query' -Headers $h -ContentType 'application/json' -Body $body
}

function Get-LitmusProjectId {
    return (Invoke-Kubectl @('-n',$ChaosNs,'get','configmap','litmus-chaos-lab-ids','-o','jsonpath={.data.PROJECT_ID}'))
}

# ---------- Argo CD ----------
function Get-ArgoApps {
    $j = Invoke-Kubectl @('-n','argocd','get','applications.argoproj.io','-o','json') | ConvertFrom-Json
    return $j.items | ForEach-Object {
        [pscustomobject]@{ Name = $_.metadata.name; Sync = $_.status.sync.status; Health = $_.status.health.status; Revision = ($_.status.sync.revision -as [string]) }
    }
}

function Wait-ArgoApps {
    param([int]$TimeoutSec = 900, [string[]]$Names)
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        $apps = Get-ArgoApps
        if ($Names) { $apps = $apps | Where-Object { $Names -contains $_.Name } }
        if ($apps -and -not ($apps | Where-Object { $_.Sync -ne 'Synced' -or $_.Health -ne 'Healthy' })) { return $true }
        Start-Sleep -Seconds 10
    }
    return $false
}

function Invoke-ArgoRefresh {
    param([switch]$Hard)
    foreach ($a in (Get-ArgoApps)) {
        Invoke-Kubectl @('-n','argocd','annotate','application',$a.Name,"argocd.argoproj.io/refresh=$(if ($Hard) {'hard'} else {'normal'})",'--overwrite') -AllowFail | Out-Null
    }
}

# ---------- Git (source locale dans le cluster + remote optionnel) ----------
# git push vers git-source via port-forward, borné dans le temps : un pod qui redémarre pendant le push
# laissait git pendu indéfiniment. On attend le pod Ready, puis timeout + nouvel essai avec un port-forward neuf.
function Invoke-GitPush {
    param([string]$Url, [int]$TimeoutSec = 120, [int]$Attempts = 3)
    $logFile = Join-Path $LogDir ("lab-{0}.log" -f (Get-Date -Format 'yyyyMMdd'))
    for ($i = 1; $i -le $Attempts; $i++) {
        Invoke-Kubectl @('-n','git-source','wait','--for=condition=Ready','pod','-l','app=git-source','--timeout=180s') | Out-Null
        Start-PortForward -Name 'git' -Namespace 'git-source' -Service 'git-source' -LocalPort 19418 -RemotePort 9418
        $out = Join-Path $WorkDir 'git-push.out'; $err = Join-Path $WorkDir 'git-push.err'
        $p = Start-Process -FilePath 'git' -ArgumentList @('push','--force',$Url,'HEAD:refs/heads/main') -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        $null = $p.Handle   # PS 5.1 : sans handle, ExitCode est vide après la sortie
        # kubectl port-forward (Windows) ne propage pas la fermeture côté serveur : après un push qui transfère
        # des objets, le client git reste pendu alors que la référence distante est déjà à jour. On le détecte.
        $local = (& git rev-parse HEAD).Trim()
        $deadline = (Get-Date).AddSeconds($TimeoutSec); $done = $false; $landed = $false
        while (-not $done -and (Get-Date) -lt $deadline) {
            $done = $p.WaitForExit(3000)
            if (-not $done) { $landed = ((Get-GitRemoteRef $Url) -eq $local); if ($landed) { break } }
        }
        if (-not $done) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
        $text = ((Get-Content $out, $err -ErrorAction SilentlyContinue) -join "`n")
        if ($landed) { $text += "`n(référence distante = $local : push abouti, client git bloqué par le port-forward arrêté)" }
        Add-Content -Path $logFile -Value "`$ git push --force $Url HEAD:refs/heads/main (tentative $i/$Attempts)`n$text" -ErrorAction SilentlyContinue
        if ($landed -or ($done -and $p.ExitCode -eq 0)) { return }
        $why = if ($done) { "code $($p.ExitCode)" } else { "timeout ${TimeoutSec}s" }
        Write-Log "git push $Url : échec ($why), tentative $i/$Attempts ; port-forward relancé." 'WARN'
        Stop-PortForward -Name 'git'
    }
    Stop-Lab "git push $Url : échec après $Attempts tentatives (voir le journal ; 'kubectl -n git-source logs deploy/git-source')."
}

# SHA de refs/heads/main sur le dépôt distant ('' si injoignable) ; borné à 10 s.
function Get-GitRemoteRef {
    param([string]$Url)
    $o = Join-Path $WorkDir 'git-ls-remote.out'
    $p = Start-Process -FilePath 'git' -ArgumentList @('ls-remote',$Url,'refs/heads/main') -NoNewWindow -PassThru -RedirectStandardOutput $o -RedirectStandardError "$o.err"
    if (-not $p.WaitForExit(10000)) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; return '' }
    $line = Get-Content $o -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($line) { return ($line -split '\s+')[0] } else { return '' }
}

function Publish-Source {
    param([string]$Message = 'chore: publication du laboratoire', [switch]$NoOrigin)
    Push-Location $Root
    try {
        if (-not (Test-Path (Join-Path $Root '.git'))) { Invoke-Native 'git' @('init','-b','main') | Out-Null }
        Invoke-Native 'git' @('add','-A') | Out-Null
        # Décision sur l'INDEX : le journal du labo est modifié par la journalisation même de `git add`,
        # `git status` le verrait toujours « modifié » alors que rien n'est indexé (commit vide -> échec).
        Invoke-Native 'git' @('diff','--cached','--quiet') -AllowFail -Quiet | Out-Null
        if ($global:LabExit -ne 0) { Invoke-Native 'git' @('-c','user.name=chaos-lab','-c','user.email=chaos-lab@localhost','commit','-m',$Message) | Out-Null }
        Invoke-GitPush 'git://127.0.0.1:19418/chaos-lab.git'
        # catalogue ChaosHub : copie vendorisée -> dépôt chaos-charts.git (commit déterministe : pas de resync inutile)
        $tmp = Join-Path $WorkDir 'hub-push'
        if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        Copy-Item -Path (Join-Path $Root 'vendor/chaos-charts/*') -Destination $tmp -Recurse -Force
        # Même réécriture de registre que apps/litmus/faults (tools/gen_litmus_catalog.py) : une expérience créée
        # depuis l'UI installe ainsi une définition identique à celle gérée par Argo CD (pas de dérive).
        Get-ChildItem $tmp -Recurse -File -Include '*.yaml','*.yml' | ForEach-Object {
            $t = [IO.File]::ReadAllText($_.FullName)
            if ($t.Contains('litmuschaos.docker.scarf.sh/')) { [IO.File]::WriteAllText($_.FullName, $t.Replace('litmuschaos.docker.scarf.sh/', 'docker.io/')) }
        }
        Push-Location $tmp
        try {
            $env:GIT_AUTHOR_DATE = '2020-01-01T00:00:00Z'; $env:GIT_COMMITTER_DATE = '2020-01-01T00:00:00Z'
            Invoke-Native 'git' @('init','-q','-b','main') | Out-Null
            Invoke-Native 'git' @('add','-A') | Out-Null
            Invoke-Native 'git' @('-c','user.name=chaos-lab','-c','user.email=chaos-lab@localhost','commit','-q','-m','chaos-charts vendored copy') | Out-Null
            Invoke-GitPush 'git://127.0.0.1:19418/chaos-charts.git'
        } finally { Pop-Location; Remove-Item Env:GIT_AUTHOR_DATE, Env:GIT_COMMITTER_DATE -ErrorAction SilentlyContinue }
        if (-not $NoOrigin) {
            $remote = Invoke-Native 'git' @('remote') -Quiet
            if ($remote -match 'origin') { Invoke-Native 'git' @('push','origin','HEAD:main') -AllowFail | Out-Null }
        }
        Write-Log "Source Git publiée dans le cluster (git-source) : $(Invoke-Native 'git' @('rev-parse','--short','HEAD') -Quiet)" 'OK'
    } finally { Pop-Location }
}

function Get-RamGb {
    if ($env:OS -eq 'Windows_NT') { return [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1) }
    $m = (Get-Content /proc/meminfo | Select-String 'MemTotal').ToString() -replace '[^0-9]', ''
    return [math]::Round([double]$m / 1MB, 1)
}
function Get-CpuCount { return [Environment]::ProcessorCount }
