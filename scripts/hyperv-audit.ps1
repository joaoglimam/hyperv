<#
Nome / Name..............: hyperv-audit.ps1
Domínio / Domain.........: Hyper-V
Classificação / Level....: Nível 0 (Read Only)
Impacto / Impact.........: Nenhuma alteração / No changes
Descrição / Description..: Inventário geral combinado de um ambiente Hyper-V: se o host informado fizer parte
                            de um Failover Cluster, detecta isso automaticamente e traz uma linha separada por
                            nó (hardware, CPU, memória, razão vCPU:core lógico), além de discos locais por nó,
                            Cluster Shared Volumes (CSV), VMs e virtual switches. Em host standalone, cobre
                            apenas esse host.
                            Combined general inventory of a Hyper-V environment: if the given host is part of
                            a Failover Cluster, automatically detects it and brings a separate row per node
                            (hardware, CPU, memory, vCPU:logical-core ratio), plus per-node local disks,
                            Cluster Shared Volumes (CSV), VMs and virtual switches. On a standalone host, only
                            that host is covered.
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
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$ScriptName = 'hyperv-audit'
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
    $Data | ConvertTo-Json -Depth 8 | Set-Content -Path $Path -Encoding UTF8
}

function Export-ReportCsvLongFormat {
    param([Parameter(Mandatory)][object[]]$FlatRows, [Parameter(Mandatory)][string]$Path)
    $FlatRows | Export-Csv -Path $Path -NoTypeInformation -Encoding UTF8
}

function Export-ReportHtmlSections {
    param(
        [Parameter(Mandatory)][System.Collections.Specialized.OrderedDictionary]$Sections,
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Title
    )
    $style = @'
<style>
body{font-family:"Segoe UI",Arial,sans-serif;margin:2rem;color:#1a1a1a;background:#fff}
h1{font-size:1.4rem}
h2{font-size:1.1rem;margin-top:2rem;border-bottom:2px solid #2d2d2d;padding-bottom:.25rem}
table{border-collapse:collapse;width:100%;margin-top:.5rem}
th,td{border:1px solid #ccc;padding:6px 10px;text-align:left;font-size:.9rem}
th{background:#2d2d2d;color:#fff}
tr:nth-child(even){background:#f5f5f5}
.meta{color:#555;font-size:.85rem;margin-bottom:1rem}
</style>
'@
    $sectionsHtml = foreach ($sectionTitle in $Sections.Keys) {
        $rows = $Sections[$sectionTitle]
        $fragment = $rows | ConvertTo-Html -Fragment | Out-String
        "<h2>$sectionTitle</h2>`n$fragment"
    }
    $html = @"
<!DOCTYPE html>
<html lang="pt-br">
<head><meta charset="UTF-8"><title>$Title</title>$style</head>
<body>
<h1>$Title</h1>
<div class="meta">Host: $ComputerName | Gerado em / Generated at: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')</div>
$($sectionsHtml -join "`n")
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
    # Ausencia do modulo FailoverClusters ou do host nao estar em cluster NAO e um erro — e um estado valido (standalone).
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

    # --- Coleta por host (separado por no) / per-host collection (separated by node) ---
    $hostSection   = New-Object System.Collections.Generic.List[object]
    $vmSection     = New-Object System.Collections.Generic.List[object]
    $switchSection = New-Object System.Collections.Generic.List[object]
    $diskSection   = New-Object System.Collections.Generic.List[object]

    foreach ($h in $hostNames) {
        $hostCimParams = @{}
        if ($h -ne $env:COMPUTERNAME -and $h -ne 'localhost') { $hostCimParams['ComputerName'] = $h }

        $vmHost = Get-VMHost @hostCimParams
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem @hostCimParams
        $cpu = Get-CimInstance -ClassName Win32_Processor @hostCimParams | Select-Object -First 1
        $vmsOnHost = @(Get-VM @hostCimParams)

        # Razao vCPU:core logico — apenas verificacao/relato, nao bloqueia nada (Nivel 0).
        $vCpuTotal = ($vmsOnHost | Measure-Object -Property ProcessorCount -Sum).Sum
        $vCpuRatio = if ($vmHost.LogicalProcessorCount -gt 0) { [math]::Round($vCpuTotal / $vmHost.LogicalProcessorCount, 2) } else { 0 }

        $memCapacityGB = [math]::Round($vmHost.MemoryCapacity / 1GB, 2)
        $memAssignedGB = [math]::Round((($vmsOnHost | Measure-Object -Property MemoryAssigned -Sum).Sum) / 1GB, 2)
        $memFreePercent = if ($memCapacityGB -gt 0) { [math]::Round((($memCapacityGB - $memAssignedGB) / $memCapacityGB) * 100, 1) } else { 0 }

        $hostSection.Add([PSCustomObject]@{
            HostName              = $h
            ClusterName           = if ($isClustered) { $clusterName } else { 'Standalone' }
            Manufacturer          = $cs.Manufacturer
            Model                 = $cs.Model
            CpuModel              = $cpu.Name
            LogicalProcessorCount = $vmHost.LogicalProcessorCount
            MemoryCapacityGB      = $memCapacityGB
            MemoryAssignedGB      = $memAssignedGB
            MemoryFreePercent     = $memFreePercent
            VMCount               = @($vmsOnHost).Count
            RunningVMCount        = @($vmsOnHost | Where-Object State -eq 'Running').Count
            VCpuAssignedTotal     = $vCpuTotal
            VCpuToLogicalRatio    = $vCpuRatio
        })

        foreach ($vm in $vmsOnHost) {
            $vmSection.Add([PSCustomObject]@{
                HostName         = $h
                Name             = $vm.Name
                State            = $vm.State
                Status           = $vm.Status
                Generation       = $vm.Generation
                Version          = $vm.Version
                ProcessorCount   = $vm.ProcessorCount
                MemoryAssignedGB = [math]::Round($vm.MemoryAssigned / 1GB, 2)
                Uptime           = $vm.Uptime.ToString()
                ReplicationState = $vm.ReplicationState
            })
        }

        $switchesOnHost = @(Get-VMSwitch @hostCimParams)
        foreach ($sw in $switchesOnHost) {
            $switchSection.Add([PSCustomObject]@{
                HostName                        = $h
                Name                            = $sw.Name
                SwitchType                      = $sw.SwitchType
                NetAdapterInterfaceDescription  = $sw.NetAdapterInterfaceDescription
            })
        }

        # Discos locais do no (volumes onde VHDs/CSVs locais podem residir) / node's local disks
        $disksOnHost = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' @hostCimParams)
        foreach ($disk in $disksOnHost) {
            $diskSection.Add([PSCustomObject]@{
                HostName    = $h
                DriveLetter = $disk.DeviceID
                VolumeName  = $disk.VolumeName
                SizeGB      = [math]::Round($disk.Size / 1GB, 2)
                FreeSpaceGB = [math]::Round($disk.FreeSpace / 1GB, 2)
                FreePercent = if ($disk.Size) { [math]::Round(($disk.FreeSpace / $disk.Size) * 100, 1) } else { 0 }
            })
        }
    }

    # --- Cluster Shared Volumes (apenas quando clusterizado) / CSVs (only when clustered) ---
    $csvSection = New-Object System.Collections.Generic.List[object]
    if ($isClustered) {
        $csvs = @(Get-ClusterSharedVolume -Cluster $clusterName -ErrorAction SilentlyContinue)
        foreach ($csv in $csvs) {
            $csvInfo = $csv.SharedVolumeInfo
            $csvSection.Add([PSCustomObject]@{
                Name        = $csv.Name
                OwnerNode   = $csv.OwnerNode.Name
                State       = $csv.State
                SizeGB      = if ($csvInfo) { [math]::Round($csvInfo.Partition.Size / 1GB, 2) } else { $null }
                FreeSpaceGB = if ($csvInfo) { [math]::Round($csvInfo.Partition.FreeSpace / 1GB, 2) } else { $null }
                FreePercent = if ($csvInfo -and $csvInfo.Partition.Size) { [math]::Round(($csvInfo.Partition.FreeSpace / $csvInfo.Partition.Size) * 100, 1) } else { $null }
            })
        }
    }

    # --- Resumo do cluster (apenas quando clusterizado) / cluster summary (only when clustered) ---
    $clusterSection = New-Object System.Collections.Generic.List[object]
    if ($isClustered) {
        $totalMemCapacity = ($hostSection | Measure-Object -Property MemoryCapacityGB -Sum).Sum
        $totalMemAssigned = ($hostSection | Measure-Object -Property MemoryAssignedGB -Sum).Sum
        $clusterMemFreePercent = if ($totalMemCapacity -gt 0) { [math]::Round((($totalMemCapacity - $totalMemAssigned) / $totalMemCapacity) * 100, 1) } else { 0 }
        $clusterSection.Add([PSCustomObject]@{
            ClusterName              = $clusterName
            NodeCount                = $hostSection.Count
            TotalLogicalProcessors   = ($hostSection | Measure-Object -Property LogicalProcessorCount -Sum).Sum
            TotalMemoryCapacityGB    = $totalMemCapacity
            TotalMemoryAssignedGB    = $totalMemAssigned
            ClusterMemoryFreePercent = $clusterMemFreePercent
            TotalVMCount             = ($hostSection | Measure-Object -Property VMCount -Sum).Sum
        })
    }

    $structuredData = [PSCustomObject]@{
        IsClustered          = $isClustered
        ClusterSummary       = $clusterSection
        Hosts                = $hostSection
        VirtualMachines      = $vmSection
        VirtualSwitches      = $switchSection
        LocalDisks           = $diskSection
        ClusterSharedVolumes = $csvSection
    }

    $flatRows = New-Object System.Collections.Generic.List[object]
    if ($isClustered) {
        foreach ($prop in $clusterSection[0].PSObject.Properties) {
            $flatRows.Add([PSCustomObject]@{ Category = 'Cluster'; Item = $prop.Name; Value = $prop.Value })
        }
    }
    foreach ($hostRow in $hostSection) {
        foreach ($prop in $hostRow.PSObject.Properties) {
            $flatRows.Add([PSCustomObject]@{ Category = "Host:$($hostRow.HostName)"; Item = $prop.Name; Value = $prop.Value })
        }
    }
    foreach ($vm in $vmSection) {
        foreach ($prop in $vm.PSObject.Properties) {
            $flatRows.Add([PSCustomObject]@{ Category = "VM:$($vm.HostName)/$($vm.Name)"; Item = $prop.Name; Value = $prop.Value })
        }
    }
    foreach ($sw in $switchSection) {
        foreach ($prop in $sw.PSObject.Properties) {
            $flatRows.Add([PSCustomObject]@{ Category = "VMSwitch:$($sw.HostName)/$($sw.Name)"; Item = $prop.Name; Value = $prop.Value })
        }
    }
    foreach ($disk in $diskSection) {
        foreach ($prop in $disk.PSObject.Properties) {
            $flatRows.Add([PSCustomObject]@{ Category = "Disk:$($disk.HostName)/$($disk.DriveLetter)"; Item = $prop.Name; Value = $prop.Value })
        }
    }
    foreach ($csvRow in $csvSection) {
        foreach ($prop in $csvRow.PSObject.Properties) {
            $flatRows.Add([PSCustomObject]@{ Category = "CSV:$($csvRow.Name)"; Item = $prop.Name; Value = $prop.Value })
        }
    }

    $jsonPath = Join-Path $ReportDir "$ReportName.json"
    $csvPath  = Join-Path $ReportDir "$ReportName.csv"
    $htmlPath = Join-Path $ReportDir "$ReportName.html"
    $pdfPath  = Join-Path $ReportDir "$ReportName.pdf"

    Export-ReportJson -Data $structuredData -Path $jsonPath
    Export-ReportCsvLongFormat -FlatRows $flatRows -Path $csvPath

    $htmlSections = [ordered]@{}
    if ($isClustered) { $htmlSections['Resumo do Cluster / Cluster Summary'] = $clusterSection }
    $htmlSections['Hosts'] = $hostSection
    $htmlSections['Discos Locais / Local Disks'] = $diskSection
    if ($isClustered) { $htmlSections['Cluster Shared Volumes'] = $csvSection }
    $htmlSections['Maquinas Virtuais / VMs'] = $vmSection
    $htmlSections['Virtual Switches'] = $switchSection

    $titleTarget = if ($isClustered) { $clusterName } else { $ComputerName }
    Export-ReportHtmlSections -Sections $htmlSections -Path $htmlPath -Title "Inventario Hyper-V / Hyper-V Inventory - $titleTarget"
    Export-ReportPdf -HtmlPath $htmlPath -PdfPath $pdfPath | Out-Null

    Write-Log -Level INFO -Message "Concluido com sucesso. Relatorios em '$ReportDir'."
    exit 0
}
catch {
    Write-Log -Level ERROR -Message "Falha na execucao: $($_.Exception.Message)"
    exit 1
}
