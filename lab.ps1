<#
.SYNOPSIS
  Point d'entrée unique du laboratoire GitOps de Chaos Engineering (Minikube + Calico + Argo CD + LitmusChaos + Podtato-head).
.DESCRIPTION
  Commandes : doctor | vendor | install | start | stop | status | sync | publish | verify [-Chaos] | argocd | portal | app |
              inventory | profile fragile|resilient | run <experience> | abort | reset | destroy | help
  Les scripts ne font que le bootstrap, le pilotage et les vérifications : Argo CD déploie les applications.
  Garde-fous : kubeconfig dédié (.kube/config), contexte 'chaos-lab' vérifié avant chaque action, ports liés à 127.0.0.1.
.EXAMPLE
  .\lab.ps1 doctor ; .\lab.ps1 install ; .\lab.ps1 portal ; .\lab.ps1 profile resilient
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$Command = 'help',
    [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Rest,
    [switch]$Chaos,
    [switch]$Publish
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'scripts/lib.ps1')
. (Join-Path $PSScriptRoot 'scripts/commands.ps1')

function Show-Help {
@"
lab.ps1 <commande>
  doctor              vérifie les prérequis (matériel, outils, Docker, WSL2/Hyper-V, ports)
  vendor              récupère et verrouille les dépendances (charts, catalogue, Calico) + régénère verrou/inventaire
  install             bootstrap complet : minikube+Calico, source Git locale, Argo CD, App of Apps (tout le reste = GitOps)
  start | stop        démarre / arrête le cluster sans perte de données
  status              nœuds, applications Argo CD, profil actif
  sync [-Publish]     refresh Argo CD (et publication Git avec -Publish) ; ne déclenche aucune injection
  publish             commit + push vers la source Git du cluster (et origin) puis refresh
  verify [-Chaos]     tests d'acceptation (-Chaos : exécute aussi de vraies injections)
  argocd | portal | app    port-forwards : https://localhost:8443 | http://localhost:9091 | http://localhost:8080
  inventory           inventaire exhaustif des fautes (docs/inventory)
  profile fragile|resilient   change le profil de Podtato-head (commit Git réconcilié par Argo CD)
  run <experience>    déclenche une expérience publiée dans ChaosCenter (ex: podtato-pod-delete-hat)
  abort               arrête et nettoie toutes les injections
  reset               abort + restauration de l'environnement expérimental
  destroy             supprime le cluster (confirmation explicite)
"@ | Write-Host
}

try {
    switch ($Command.ToLower()) {
        'doctor'    { Invoke-Doctor }
        'vendor'    { Invoke-Vendor }
        'install'   { Invoke-Install }
        'start'     { Invoke-Start }
        'stop'      { Invoke-Stop }
        'status'    { Invoke-Status }
        'sync'      { Invoke-Sync -Publish:$Publish }
        'publish'   { Invoke-Publish }
        'verify'    { Invoke-Verify -Chaos:$Chaos }
        'argocd'    { Show-Access 'argocd' }
        'portal'    { Show-Access 'portal' }
        'app'       { Show-Access 'app' }
        'inventory' { Invoke-Inventory }
        'profile'   { if (-not $Rest) { Stop-Lab "Usage : lab.ps1 profile fragile|resilient" }; Set-Profile -Name $Rest[0] }
        'run'       { if (-not $Rest) { Stop-Lab "Usage : lab.ps1 run <experience>" }; Invoke-ChaosRun -Name $Rest[0] }
        'abort'     { Invoke-Abort }
        'reset'     { Invoke-Reset }
        'destroy'   { Invoke-Destroy }
        default     { Show-Help }
    }
} catch {
    Write-Log $_.Exception.Message 'ERROR'
    exit 1
}
