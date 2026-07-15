@{
    RootModule        = 'DevAutomation.Common.psm1'
    ModuleVersion     = '0.1.0'
    GUID              = '5f6b1a2e-7c3d-4a1b-9e2f-1a2b3c4d5e6f'
    Author            = 'Infra Automation Framework'
    Description       = 'Funcoes compartilhadas de logging e geracao de relatorios (HTML/CSV/JSON) usadas por todos os dominios do Framework. / Shared logging and report generation (HTML/CSV/JSON) functions used by all Framework domains.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @(
        'Write-AutomationLog',
        'Export-ReportHtml',
        'Export-ReportCsv',
        'Export-ReportJson'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
