<#
Nome / Name..............: hyperv-healthcheck.ps1
Domínio / Domain.........: Hyper-V
Classificação / Level....: Nível 0 (Read Only)
Impacto / Impact.........: Nenhuma alteração / No changes
Descrição / Description..: Avaliação de saúde do ambiente Hyper-V: se clusterizado, detecta e avalia cada nó
                            separadamente. Por host: VMs em estado crítico, heartbeat de integration services,
                            memória livre (mínimo de 10%), razão vCPU:core lógico (>=4:1 vira alerta) e espaço
                            em disco local (com listagem dos maiores arquivos quando o disco entra em alerta).
                            No cluster: espaço em Cluster Shared Volumes e memória livre agregada do cluster
                            (mínimo de 10%). Não corrige nada, apenas avalia e reporta.
                            Hyper-V environment health assessment: if clustered, detects and evaluates each
                            node separately. Per host: VMs in a critical state, integration services
                            heartbeat, free memory (10% minimum), vCPU:logical-core ratio (>=4:1 raises an
                            alert) and local disk space (with a largest-files listing once the disk alerts).
                            Cluster-wide: Cluster Shared Volume space and aggregate cluster free memory (10%
                            minimum). Read-only — reports only, fixes nothing.
Requisitos / Requirements: Módulo Hyper-V do PowerShell (RSAT Hyper-V Tools ou role instalada), acesso de leitura.
                            Módulo FailoverClusters é opcional — usado só para detectar/enumerar cluster
                            quando presente; sua ausência não é um erro (host pode ser standalone).
Dry-run..................: N/A (Nível 0)

Script 100% autocontido — sem Import-Module de qualquer outro arquivo do repositório
(a única dependência de módulo é o módulo Hyper-V, tecnologia do próprio escopo do Framework).
Self-contained script — no Import-Module of any other repository file (the only module
dependency is the Hyper-V module itself, an in-scope Framework technology).
Ver / see: ../../CLAUDE.md

NOTA DE TESTE / TESTING NOTE: este script não pôde ser executado ponta a ponta contra um host
Hyper-V real durante o desenvolvimento (módulo Hyper-V não disponível no ambiente de
desenvolvimento). Validado apenas via parser estático do PowerShell. Testar em ambiente real
antes do primeiro uso em produção.
This script could not be executed end-to-end against a real Hyper-V host during development
(Hyper-V module not available in the dev environment). Validated via PowerShell static parser
only. Test against a real environment before first production use.
#>

[CmdletBinding()]
param(
    [string]$ComputerName = $env:COMPUTERNAME,
    [string]$OutputPath,
    [int]$HostMemoryFreeWarnPercent = 10,
    [int]$CheckpointAgeWarnDays = 7,
    [double]$VCpuToLogicalWarnRatio = 4,
    [int]$DiskWarnPercent = 15,
    [int]$DiskCriticalPercent = 10,
    [int]$DiskUrgentPercent = 5,
    [int]$TopLargestFilesCount = 10
)

$ErrorActionPreference = 'Stop'
$ScriptName = 'hyperv-healthcheck'
$DomainRoot = Split-Path -Parent $PSScriptRoot
# --- Nome + data (dd-mon-yyyy_HHmmss, mes em ingles abreviado) / name + date stamp ---
$MonthAbbreviations = @('jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec')
$Now = Get-Date
$DateStamp = "{0:D2}-{1}-{2}_{3:D2}{4:D2}{5:D2}" -f $Now.Day, $MonthAbbreviations[$Now.Month - 1], $Now.Year, $Now.Hour, $Now.Minute, $Now.Second
$ReportName = "${ScriptName}_$DateStamp"

$LogDir     = Join-Path $DomainRoot 'logs'
$ReportRoot = if ($OutputPath) { $OutputPath } else { Join-Path $DomainRoot 'reports' }
$ReportDir  = Join-Path $ReportRoot $ReportName
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
New-Item -ItemType Directory -Path $ReportDir -Force | Out-Null
$LogFile = Join-Path $LogDir "$ReportName.log"

# --- Logging (inline, duplicado por design em cada script — ver CLAUDE.md) ---
function Write-Log {
    param(
        [Parameter(Mandatory)][ValidateSet('INFO', 'WARN', 'ERROR', 'DEBUG')][string]$Level,
        [Parameter(Mandatory)][string]$Message
    )
    if ($Level -eq 'DEBUG' -and $VerbosePreference -ne 'Continue') { return }
    $line = "[{0}] [{1}] [hyperv/{2}] {3}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $ScriptName, $Message
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
    switch ($Level) {
        'ERROR' { Write-Host $line -ForegroundColor Red }
        'WARN'  { Write-Host $line -ForegroundColor Yellow }
        default { Write-Host $line }
    }
}

# --- Exportação de relatórios (inline, duplicado por design em cada script — ver CLAUDE.md) ---
function Export-ReportJson {
    param([Parameter(Mandatory)][object]$Data, [Parameter(Mandatory)][string]$Path)
    $Data | ConvertTo-Json -Depth 6 | Set-Content -Path $Path -Encoding UTF8
}

function Export-ReportCsv {
    param([Parameter(Mandatory)][object[]]$Data, [Parameter(Mandatory)][string]$Path)
    $Data | Export-Csv -Path $Path -NoTypeInformation -Encoding UTF8
}

function Export-ReportHtml {
    param(
        [Parameter(Mandatory)][object[]]$Data,
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Title,
        [string]$OverallStatus = ''
    )
    $style = @'
<style>
body{font-family:"Segoe UI",Arial,sans-serif;margin:2rem;color:#1a1a1a;background:#fff}
h1{font-size:1.4rem}
table{border-collapse:collapse;width:100%;margin-top:1rem}
th,td{border:1px solid #ccc;padding:6px 10px;text-align:left;font-size:.9rem}
th{background:#2d2d2d;color:#fff}
tr:nth-child(even){background:#f5f5f5}
.meta{color:#555;font-size:.85rem;margin-bottom:1rem}
.status-OK{color:#1a7f37;font-weight:600}
.status-WARNING{color:#9a6700;font-weight:600}
.status-CRITICAL{color:#cf222e;font-weight:600}
.status-URGENT{color:#fff;background:#8b0000;font-weight:700;padding:2px 6px;border-radius:3px}
.banner{display:inline-block;padding:.4rem .8rem;border-radius:4px;font-weight:700;margin-bottom:1rem}
.banner-OK{background:#dafbe1;color:#1a7f37}
.banner-WARNING{background:#fff8c5;color:#9a6700}
.banner-CRITICAL{background:#ffebe9;color:#cf222e}
.banner-URGENT{background:#8b0000;color:#fff}
</style>
'@
    $bodyRows = $Data | ConvertTo-Html -Fragment | Out-String
    foreach ($s in @('OK', 'WARNING', 'CRITICAL', 'URGENT')) {
        $bodyRows = $bodyRows -replace "<td>$s</td>", "<td class='status-$s'>$s</td>"
    }
    $bannerHtml = if ($OverallStatus) { "<div class='banner banner-$OverallStatus'>Status geral / Overall status: $OverallStatus</div>" } else { '' }
    $html = @"
<!DOCTYPE html>
<html lang="pt-br">
<head><meta charset="UTF-8"><title>$Title</title>$style</head>
<body>
<h1>$Title</h1>
<div class="meta">Host: $ComputerName | Gerado em / Generated at: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')</div>
$bannerHtml
$bodyRows
</body>
</html>
"@
    Set-Content -Path $Path -Value $html -Encoding UTF8
}

function Export-ReportPdf {
    param([Parameter(Mandatory)][string]$HtmlPath, [Parameter(Mandatory)][string]$PdfPath)
    $candidates = @(
        "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
        "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
        "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe"
    )
    $exe = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if (-not $exe) {
        Write-Log -Level WARN -Message 'Nenhum conversor de PDF encontrado (msedge/chrome). PDF nao gerado; HTML/CSV/JSON seguem normalmente.'
        return $false
    }
    $uri = ([uri]$HtmlPath).AbsoluteUri
    & $exe --headless --disable-gpu "--print-to-pdf=$PdfPath" $uri *> $null

    $waited = 0
    while (-not (Test-Path $PdfPath) -and $waited -lt 10) {
        Start-Sleep -Seconds 1
        $waited++
    }

    if (Test-Path $PdfPath) {
        return $true
    }
    Write-Log -Level WARN -Message "Falha ao gerar PDF via '$exe'. HTML/CSV/JSON seguem normalmente."
    return $false
}

# --- Arquivos que mais gastam espaço (só roda quando o disco/CSV já está WARNING ou pior) ---
# --- Largest space-consuming files (only runs once the disk/CSV is already WARNING or worse) ---
function Get-TopLargestFilesSummary {
    param(
        [Parameter(Mandatory)][string]$DriveRoot,
        [int]$Top = 10
    )
    $files = Get-ChildItem -Path $DriveRoot -Recurse -File -Force -ErrorAction SilentlyContinue |
        Sort-Object -Property Length -Descending |
        Select-Object -First $Top
    if (@($files).Count -eq 0) {
        return 'Nao foi possivel enumerar arquivos (permissao negada ou caminho vazio) / could not enumerate files (access denied or empty path)'
    }
    ($files | ForEach-Object { "$($_.FullName) ($([math]::Round($_.Length/1GB,2)) GB)" }) -join '; '
}

# --- Execução principal / Main execution ---
try {
    Write-Log -Level INFO -Message "Iniciando $ScriptName em $ComputerName"

    if (-not (Get-Module -ListAvailable -Name Hyper-V)) {
        Write-Log -Level ERROR -Message 'Modulo Hyper-V nao encontrado. Instale a feature/RSAT correspondente antes de rodar este script.'
        exit 3
    }
    Import-Module Hyper-V -ErrorAction Stop

    $cimParams = @{}
    if ($ComputerName -and $ComputerName -ne $env:COMPUTERNAME -and $ComputerName -ne 'localhost') {
        $cimParams['ComputerName'] = $ComputerName
    }

    # --- Deteccao de cluster (opcional) / cluster detection (optional) ---
    $isClustered = $false
    $clusterName = $null
    $hostNames = @($ComputerName)
    if (Get-Module -ListAvailable -Name FailoverClusters) {
        Import-Module FailoverClusters -ErrorAction SilentlyContinue
        try {
            $cluster = Get-Cluster @cimParams -ErrorAction Stop
            $isClustered = $true
            $clusterName = $cluster.Name
            $hostNames = @(Get-ClusterNode -Cluster $clusterName | Select-Object -ExpandProperty Name)
            Write-Log -Level INFO -Message "Host faz parte do cluster '$clusterName' com $($hostNames.Count) no(s): $($hostNames -join ', ')"
        }
        catch {
            Write-Log -Level INFO -Message 'Host nao esta em um Failover Cluster (ou cluster nao acessivel) - tratando como standalone.'
        }
    }
    else {
        Write-Log -Level INFO -Message 'Modulo FailoverClusters nao disponivel - tratando como standalone (normal em hosts nao clusterizados).'
    }

    $checks = New-Object System.Collections.Generic.List[object]
    $allVms = New-Object System.Collections.Generic.List[object]
    $hostMemoryTotals = New-Object System.Collections.Generic.List[object]

    # --- Checagens por host / per-host checks ---
    foreach ($h in $hostNames) {
        $hostCimParams = @{}
        if ($h -ne $env:COMPUTERNAME -and $h -ne 'localhost') { $hostCimParams['ComputerName'] = $h }

        $vmHost = Get-VMHost @hostCimParams
        $vmsOnHost = @(Get-VM @hostCimParams)
        foreach ($vm in $vmsOnHost) { $allVms.Add([PSCustomObject]@{ HostName = $h; VM = $vm }) }

        # --- Razao vCPU:core logico (apenas verificacao) / vCPU:logical-core ratio (verification only) ---
        $vCpuTotal = ($vmsOnHost | Measure-Object -Property ProcessorCount -Sum).Sum
        $vCpuRatio = if ($vmHost.LogicalProcessorCount -gt 0) { [math]::Round($vCpuTotal / $vmHost.LogicalProcessorCount, 2) } else { 0 }
        $ratioStatus = if ($vCpuRatio -ge $VCpuToLogicalWarnRatio) { 'WARNING' } else { 'OK' }
        $ratioDetails = if ($ratioStatus -eq 'WARNING') {
            "Razao $vCpuRatio`:1 (vCPU:core logico) esta em ou acima do limite de $VCpuToLogicalWarnRatio`:1 ($vCpuTotal vCPU em $($vmHost.LogicalProcessorCount) cores logicos) / ratio $vCpuRatio`:1 (vCPU:logical core) is at or above the $VCpuToLogicalWarnRatio`:1 threshold ($vCpuTotal vCPU on $($vmHost.LogicalProcessorCount) logical cores)"
        } else {
            "Razao $vCpuRatio`:1 (vCPU:core logico) ($vCpuTotal vCPU em $($vmHost.LogicalProcessorCount) cores logicos) / ratio $vCpuRatio`:1 (vCPU:logical core) ($vCpuTotal vCPU on $($vmHost.LogicalProcessorCount) logical cores)"
        }
        $checks.Add([PSCustomObject]@{ Check = "Razao vCPU:core logico / vCPU-to-logical-core ratio ($h)"; Status = $ratioStatus; Details = $ratioDetails })

        # --- Memoria livre do host (minimo de HostMemoryFreeWarnPercent%) / host free memory (min HostMemoryFreeWarnPercent%) ---
        $memCapacityGB = [math]::Round($vmHost.MemoryCapacity / 1GB, 2)
        $memAssignedGB = [math]::Round((($vmsOnHost | Measure-Object -Property MemoryAssigned -Sum).Sum) / 1GB, 2)
        $memFreePercent = if ($memCapacityGB -gt 0) { [math]::Round((($memCapacityGB - $memAssignedGB) / $memCapacityGB) * 100, 1) } else { 0 }
        $hostMemoryTotals.Add([PSCustomObject]@{ HostName = $h; CapacityGB = $memCapacityGB; AssignedGB = $memAssignedGB })
        $memStatus = if ($memFreePercent -lt $HostMemoryFreeWarnPercent) { 'WARNING' } else { 'OK' }
        $memDetails = if ($memStatus -eq 'WARNING') {
            "$memFreePercent% livre esta abaixo do limite de seguranca de $HostMemoryFreeWarnPercent% ($([math]::Round($memCapacityGB-$memAssignedGB,2)) GB livres de $memCapacityGB GB) / $memFreePercent% free is below the $HostMemoryFreeWarnPercent% safety threshold ($([math]::Round($memCapacityGB-$memAssignedGB,2)) GB free of $memCapacityGB GB)"
        } else {
            "$memFreePercent% livre ($([math]::Round($memCapacityGB-$memAssignedGB,2)) GB livres de $memCapacityGB GB) / $memFreePercent% free ($([math]::Round($memCapacityGB-$memAssignedGB,2)) GB free of $memCapacityGB GB)"
        }
        $checks.Add([PSCustomObject]@{ Check = "Memoria livre do host / Host free memory ($h)"; Status = $memStatus; Details = $memDetails })

        # --- Espaco em disco local (mesmos limiares do dominio Windows) / local disk space (same thresholds as the Windows domain) ---
        $disksOnHost = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' @hostCimParams)
        foreach ($disk in $disksOnHost) {
            $freePercent = if ($disk.Size) { [math]::Round(($disk.FreeSpace / $disk.Size) * 100, 1) } else { 0 }
            $freeGB = [math]::Round($disk.FreeSpace / 1GB, 2)
            $sizeGB = [math]::Round($disk.Size / 1GB, 2)

            $diskStatus = if ($freePercent -lt $DiskUrgentPercent) { 'URGENT' }
                      elseif ($freePercent -lt $DiskCriticalPercent) { 'CRITICAL' }
                      elseif ($freePercent -lt $DiskWarnPercent) { 'WARNING' }
                      else { 'OK' }

            $diskMotivo = switch ($diskStatus) {
                'URGENT'   { "ACAO IMEDIATA / IMMEDIATE ACTION: $freePercent% livre esta abaixo do limite urgente de $DiskUrgentPercent% / $freePercent% free is below the urgent threshold of $DiskUrgentPercent%" }
                'CRITICAL' { "$freePercent% livre esta abaixo do limite critico de $DiskCriticalPercent% / $freePercent% free is below the critical threshold of $DiskCriticalPercent%" }
                'WARNING'  { "$freePercent% livre esta abaixo do limite de warning de $DiskWarnPercent% / $freePercent% free is below the warning threshold of $DiskWarnPercent%" }
                default    { "$freePercent% livre, acima de todos os limites configurados (warning $DiskWarnPercent%) / $freePercent% free, above all configured thresholds (warning $DiskWarnPercent%)" }
            }
            $checks.Add([PSCustomObject]@{
                Check   = "Espaco em disco local / Local disk space ($h, $($disk.DeviceID))"
                Status  = $diskStatus
                Details = "$diskMotivo ($freeGB GB livres de $sizeGB GB / $freeGB GB free of $sizeGB GB)"
            })

            if ($diskStatus -ne 'OK') {
                Write-Log -Level INFO -Message "Disco $($disk.DeviceID) em $h esta $diskStatus - buscando os $TopLargestFilesCount maiores arquivos (pode demorar) / disk $($disk.DeviceID) on $h is $diskStatus - looking up the $TopLargestFilesCount largest files (may take a while)"
                $topFiles = Get-TopLargestFilesSummary -DriveRoot "$($disk.DeviceID)\" -Top $TopLargestFilesCount
                $checks.Add([PSCustomObject]@{
                    Check   = "Maiores arquivos / Largest files ($h, $($disk.DeviceID))"
                    Status  = $diskStatus
                    Details = $topFiles
                })
            }
        }
    }

    $vms = @($allVms | ForEach-Object { $_.VM })

    # --- Checagem 1: VMs em estado critico / VMs in a critical state ---
    $criticalVms = @($vms | Where-Object { $_.State -like '*Critical*' })
    $stateStatus = if (@($criticalVms).Count -gt 0) { 'CRITICAL' } else { 'OK' }
    $stateDetails = if (@($criticalVms).Count -gt 0) {
        $names = ($criticalVms | ForEach-Object { "$($_.Name) ($($_.State))" }) -join ', '
        "VM(s) com estado contendo 'Critical' (indica falha de integridade da VM): $names / VM(s) with a state containing 'Critical' (indicates a VM integrity failure): $names"
    } else {
        'Nenhuma VM em estado critico / no VM in a critical state'
    }
    $checks.Add([PSCustomObject]@{ Check = 'Estado das VMs / VM state'; Status = $stateStatus; Details = $stateDetails })

    # --- Checagem 2: heartbeat / integration services ---
    $runningVms = @($vms | Where-Object { $_.State -eq 'Running' })
    $noHeartbeat = New-Object System.Collections.Generic.List[string]
    foreach ($vm in $runningVms) {
        $heartbeat = Get-VMIntegrationService -VM $vm -Name 'Heartbeat' -ErrorAction SilentlyContinue
        if ($heartbeat -and $heartbeat.PrimaryStatusDescription -ne 'OK') {
            $noHeartbeat.Add("$($vm.Name) ($($heartbeat.PrimaryStatusDescription))")
        }
    }
    $heartbeatStatus = if ($noHeartbeat.Count -gt 0) { 'WARNING' } else { 'OK' }
    $heartbeatDetails = if ($noHeartbeat.Count -gt 0) {
        $names = $noHeartbeat -join ', '
        "VM(s) ligada(s) sem heartbeat OK do Integration Services (indica guest travado/sem resposta ou Integration Services desatualizado): $names / running VM(s) without an OK heartbeat from Integration Services (indicates a stuck/unresponsive guest or outdated Integration Services): $names"
    } else {
        'Heartbeat OK em todas as VMs ligadas / heartbeat OK on all running VMs'
    }
    $checks.Add([PSCustomObject]@{ Check = 'Heartbeat (Integration Services)'; Status = $heartbeatStatus; Details = $heartbeatDetails })

    # --- Checagem: checkpoints antigos / old checkpoints ---
    $oldCheckpoints = @($vms | ForEach-Object { Get-VMSnapshot -VM $_ -ErrorAction SilentlyContinue } | Where-Object { $_.CreationTime -lt (Get-Date).AddDays(-$CheckpointAgeWarnDays) })
    $checkpointStatus = if (@($oldCheckpoints).Count -gt 0) { 'WARNING' } else { 'OK' }
    $checkpointDetails = if (@($oldCheckpoints).Count -gt 0) {
        $list = ($oldCheckpoints | Select-Object -First 10 | ForEach-Object { "$($_.VMName)/$($_.Name) ($($_.CreationTime.ToString('yyyy-MM-dd')))" }) -join '; '
        "Checkpoint(s) com mais de $CheckpointAgeWarnDays dias (consomem espaco e degradam performance de escrita se esquecidos): $list / checkpoint(s) older than $CheckpointAgeWarnDays days (consume space and degrade write performance if forgotten): $list"
    } else {
        "Nenhum checkpoint com mais de $CheckpointAgeWarnDays dias / no checkpoint older than $CheckpointAgeWarnDays days"
    }
    $checks.Add([PSCustomObject]@{
        Check   = "Checkpoints antigos (> $CheckpointAgeWarnDays dias) / Old checkpoints"
        Status  = $checkpointStatus
        Details = $checkpointDetails
    })

    # --- Checagem 5: saude de replicacao / replication health ---
    $replicatedVms = @($vms | Where-Object { $_.ReplicationState -and $_.ReplicationState -ne 'Disabled' })
    $unhealthyReplication = @($replicatedVms | Where-Object { $_.ReplicationHealth -ne 'Normal' })
    $replicationStatus = if (@($unhealthyReplication).Count -gt 0) { 'WARNING' } else { 'OK' }
    $replicationDetails = if (@($replicatedVms).Count -eq 0) {
        'Nenhuma VM com replicacao configurada / no VM with replication configured'
    }
    elseif (@($unhealthyReplication).Count -gt 0) {
        $names = ($unhealthyReplication | ForEach-Object { "$($_.Name) ($($_.ReplicationHealth))" }) -join ', '
        "VM(s) replicada(s) com ReplicationHealth diferente de 'Normal': $names / replicated VM(s) with ReplicationHealth other than 'Normal': $names"
    }
    else {
        'Replicacao normal em todas as VMs replicadas / replication normal on all replicated VMs'
    }
    $checks.Add([PSCustomObject]@{ Check = 'Saude de replicacao / Replication health'; Status = $replicationStatus; Details = $replicationDetails })

    # --- Checagens de cluster (apenas quando clusterizado) / cluster-wide checks (only when clustered) ---
    if ($isClustered) {
        # Cluster Shared Volumes — mesmos limiares de disco / same disk thresholds
        $csvs = @(Get-ClusterSharedVolume -Cluster $clusterName -ErrorAction SilentlyContinue)
        foreach ($csvVol in $csvs) {
            $csvInfo = $csvVol.SharedVolumeInfo
            if (-not $csvInfo -or -not $csvInfo.Partition.Size) {
                $checks.Add([PSCustomObject]@{ Check = "Espaco em CSV / CSV space ($($csvVol.Name))"; Status = 'OK'; Details = 'Nao foi possivel obter informacao de capacidade / could not obtain capacity information' })
                continue
            }
            $csvFreePercent = [math]::Round(($csvInfo.Partition.FreeSpace / $csvInfo.Partition.Size) * 100, 1)
            $csvFreeGB = [math]::Round($csvInfo.Partition.FreeSpace / 1GB, 2)
            $csvSizeGB = [math]::Round($csvInfo.Partition.Size / 1GB, 2)

            $csvStatus = if ($csvFreePercent -lt $DiskUrgentPercent) { 'URGENT' }
                     elseif ($csvFreePercent -lt $DiskCriticalPercent) { 'CRITICAL' }
                     elseif ($csvFreePercent -lt $DiskWarnPercent) { 'WARNING' }
                     else { 'OK' }

            $csvMotivo = switch ($csvStatus) {
                'URGENT'   { "ACAO IMEDIATA / IMMEDIATE ACTION: $csvFreePercent% livre esta abaixo do limite urgente de $DiskUrgentPercent% / $csvFreePercent% free is below the urgent threshold of $DiskUrgentPercent%" }
                'CRITICAL' { "$csvFreePercent% livre esta abaixo do limite critico de $DiskCriticalPercent% / $csvFreePercent% free is below the critical threshold of $DiskCriticalPercent%" }
                'WARNING'  { "$csvFreePercent% livre esta abaixo do limite de warning de $DiskWarnPercent% / $csvFreePercent% free is below the warning threshold of $DiskWarnPercent%" }
                default    { "$csvFreePercent% livre, acima de todos os limites configurados (warning $DiskWarnPercent%) / $csvFreePercent% free, above all configured thresholds (warning $DiskWarnPercent%)" }
            }
            $checks.Add([PSCustomObject]@{
                Check   = "Espaco em CSV / CSV space ($($csvVol.Name))"
                Status  = $csvStatus
                Details = "$csvMotivo ($csvFreeGB GB livres de $csvSizeGB GB / $csvFreeGB GB free of $csvSizeGB GB)"
            })

            if ($csvStatus -ne 'OK') {
                $csvPath2 = $csvInfo.FriendlyVolumeName
                if ($csvPath2) {
                    Write-Log -Level INFO -Message "CSV $($csvVol.Name) esta $csvStatus - buscando os $TopLargestFilesCount maiores arquivos (pode demorar) / CSV $($csvVol.Name) is $csvStatus - looking up the $TopLargestFilesCount largest files (may take a while)"
                    $topCsvFiles = Get-TopLargestFilesSummary -DriveRoot $csvPath2 -Top $TopLargestFilesCount
                    $checks.Add([PSCustomObject]@{
                        Check   = "Maiores arquivos / Largest files (CSV $($csvVol.Name))"
                        Status  = $csvStatus
                        Details = $topCsvFiles
                    })
                }
            }
        }

        # Memoria livre agregada do cluster (minimo de HostMemoryFreeWarnPercent%) / aggregate cluster free memory
        $totalClusterCapacityGB = ($hostMemoryTotals | Measure-Object -Property CapacityGB -Sum).Sum
        $totalClusterAssignedGB = ($hostMemoryTotals | Measure-Object -Property AssignedGB -Sum).Sum
        $clusterMemFreePercent = if ($totalClusterCapacityGB -gt 0) { [math]::Round((($totalClusterCapacityGB - $totalClusterAssignedGB) / $totalClusterCapacityGB) * 100, 1) } else { 0 }
        $clusterMemStatus = if ($clusterMemFreePercent -lt $HostMemoryFreeWarnPercent) { 'WARNING' } else { 'OK' }
        $clusterMemDetails = if ($clusterMemStatus -eq 'WARNING') {
            "$clusterMemFreePercent% livre no cluster esta abaixo do limite de seguranca de $HostMemoryFreeWarnPercent% (importante para capacidade de failover) / $clusterMemFreePercent% free across the cluster is below the $HostMemoryFreeWarnPercent% safety threshold (relevant for failover capacity)"
        } else {
            "$clusterMemFreePercent% livre no cluster ($([math]::Round($totalClusterCapacityGB-$totalClusterAssignedGB,2)) GB livres de $totalClusterCapacityGB GB) / $clusterMemFreePercent% free across the cluster ($([math]::Round($totalClusterCapacityGB-$totalClusterAssignedGB,2)) GB free of $totalClusterCapacityGB GB)"
        }
        $checks.Add([PSCustomObject]@{ Check = "Memoria livre do cluster / Cluster free memory ($clusterName)"; Status = $clusterMemStatus; Details = $clusterMemDetails })
    }

    # --- Status geral / overall status (URGENT > CRITICAL > WARNING > OK) ---
    $overallStatus = 'OK'
    if ($checks.Status -contains 'URGENT') { $overallStatus = 'URGENT' }
    elseif ($checks.Status -contains 'CRITICAL') { $overallStatus = 'CRITICAL' }
    elseif ($checks.Status -contains 'WARNING') { $overallStatus = 'WARNING' }

    Write-Log -Level INFO -Message "Status geral / overall status: $overallStatus"
    foreach ($c in $checks) {
        $level = switch ($c.Status) { 'URGENT' { 'ERROR' } 'CRITICAL' { 'ERROR' } 'WARNING' { 'WARN' } default { 'INFO' } }
        Write-Log -Level $level -Message "$($c.Check): $($c.Status) - $($c.Details)"
    }

    $jsonPath = Join-Path $ReportDir "$ReportName.json"
    $csvPath  = Join-Path $ReportDir "$ReportName.csv"
    $htmlPath = Join-Path $ReportDir "$ReportName.html"
    $pdfPath  = Join-Path $ReportDir "$ReportName.pdf"

    $titleTarget = if ($isClustered) { $clusterName } else { $ComputerName }
    $jsonData = [PSCustomObject]@{
        ComputerName  = $ComputerName
        IsClustered   = $isClustered
        ClusterName   = $clusterName
        OverallStatus = $overallStatus
        GeneratedAt   = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
        Checks        = $checks
    }

    Export-ReportJson -Data $jsonData -Path $jsonPath
    Export-ReportCsv  -Data $checks -Path $csvPath
    Export-ReportHtml -Data $checks -Path $htmlPath -Title "Health Check Hyper-V - $titleTarget" -OverallStatus $overallStatus
    Export-ReportPdf  -HtmlPath $htmlPath -PdfPath $pdfPath | Out-Null

    Write-Log -Level INFO -Message "Concluido com sucesso. Relatorios em '$ReportDir'."
    exit 0
}
catch {
    Write-Log -Level ERROR -Message "Falha na execucao: $($_.Exception.Message)"
    exit 1
}
