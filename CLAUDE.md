# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Status

Este repositório (`hyperv`) é um dos repositórios independentes do **Infra Automation Framework**, um conjunto de automações para ambientes On-Premises dividido por domínio (`windows`, `linux`, `vmware`, `hyperv`, `active-directory`) mais um repositório guarda-chuva, `infra-automation-framework`, que concentra a visão geral (Partes 1 e 2), o catálogo completo de automações e o roadmap. Este CLAUDE.md replica as convenções universais do Framework que se aplicam a todo script deste repositório — para o contexto completo (por que o Framework existe, fases futuras, backlog de outros domínios), ver o repositório guarda-chuva.

**Decisão importante**: todo script é 100% autocontido — zero dependência de arquivo entre scripts (nem `Import-Module`/`source` de nada do repositório, nem de `shared/`). Ver "Regra de dependência: zero dependência de arquivo" abaixo. `shared/` existe só como modelo de referência, não é importado em runtime.

## Visão Geral

O **Infra Automation Framework** é um conjunto de automações independentes por domínio, destinadas à automação, auditoria, inventário e operação de ambientes **On-Premises**. Este repositório cobre o domínio **Hyper-V** (PowerShell (módulo Hyper-V)).

O projeto é **modular**: cada ambiente deve poder usar apenas os componentes compatíveis com sua realidade operacional. O Framework prioriza automações executáveis com tecnologias amplamente disponíveis em ambientes corporativos — não assuma que o ambiente-alvo terá ferramentas de terceiros instaladas.

### Escopo da Fase 1

Tecnologias contempladas em todo o Framework:
- PowerShell
- PowerCLI
- Bash

Fora do escopo nesta fase (não introduzir sem confirmação explícita do usuário):
- Terraform
- Ansible
- Kubernetes
- Docker
- CI/CD
- APIs REST

Terraform, Ansible, Puppet e Chef serão incorporados futuramente como módulos independentes — não antecipar essa integração agora. Ver o roadmap no repositório guarda-chuva.

## Filosofia

Todo script deve responder à pergunta: **"Qual problema este script resolve?"**

Scripts com responsabilidades distintas devem ser separados — não combine automações de domínios diferentes num único script "utilitário".

## Princípios (aplicar a todo código gerado neste projeto)

- **Responsabilidade única** — um script, um problema.
- **Leitura antes da escrita** — preferir operações de leitura/diagnóstico antes de qualquer alteração; scripts que alteram estado devem primeiro validar/checar o ambiente.
- **Menor impacto possível** — automações devem minimizar efeitos colaterais e blast radius.
- **Transparência** — toda automação deve deixar claro, em execução, quando está realizando alterações no ambiente. Isso é obrigatório (ver "Dry-run" abaixo), não apenas uma boa prática.
- **Reprodutibilidade** — scripts devem produzir o mesmo resultado de forma consistente entre execuções.
- **Simplicidade** — evitar abstrações e dependências desnecessárias; preferir soluções diretas em PowerShell/PowerCLI/Bash puro.

## Idioma e Convenções de Código

- **Nomes de scripts, funções, variáveis e parâmetros**: em inglês (ex.: `windows-healthcheck.ps1`, `Get-DiskUsageReport`).
- **Comentários e documentação (cabeçalho do script, README)**: bilíngues — português e inglês.
- Mensagens de log/saída voltadas ao operador podem ser em português (público-alvo é majoritariamente brasileiro), mas nomes de código permanecem em inglês.

## Este Repositório no Framework

Este é um repositório de domínio único (`hyperv`), separado dos demais domínios do Framework (`windows`, `linux`, `vmware`, `hyperv`, `active-directory`) e do repositório guarda-chuva (`infra-automation-framework`). Cada repositório é independente — clonar só este é suficiente para usar os scripts daqui.

Novos scripts devem ser adicionados aqui só quando pertencerem ao domínio Hyper-V; um novo domínio de infraestrutura vira um novo repositório próprio, não uma pasta aqui dentro.

### Regra de dependência: zero dependência de arquivo (obrigatório)

**Todo script deve ser 100% autocontido.** Nenhum script importa/referencia outro arquivo do repositório em tempo de execução — nem de `shared/`. Um script individual deve poder ser copiado sozinho para qualquer máquina (Windows, Linux, air-gapped, sem o resto do repositório) e funcionar sem alterações.

Consequências práticas:

- **Nada de `Import-Module` de um caminho relativo do repo, nada de `source` de outro arquivo `.sh` do repo.** As únicas dependências permitidas são módulos/ferramentas nativas da plataforma-alvo (ex.: módulos PowerShell built-in, módulo Hyper-V, módulo FailoverClusters (opcional), utilitários padrão do Bash).
- Toda a lógica de logging e exportação de relatório (HTML/CSV/JSON/PDF) fica **inline, duplicada, dentro de cada script**. Isso é uma troca deliberada: aceita-se duplicação de código em favor de portabilidade e independência total.
- `shared/` deixou de ser uma dependência real. Ele existe só como **modelo de referência**: quando for escrever um novo script, copie e adapte o padrão de log/relatório de lá para dentro do novo script — não aponte para ele via import.

Isso é uma regra forte: nem entre scripts deste mesmo repositório deve haver dependência de arquivo.

## Estrutura Interna deste Repositório

```
hyperv/
  scripts/     # os scripts em si, nível declarado no cabeçalho de cada um
  reports/     # saída de relatórios gerados na execução (git-ignorado, ver .gitignore)
  logs/        # saída de logs de execução (git-ignorado, ver .gitignore)
  shared/      # modelo de referência de log/relatório — NÃO é importado em runtime
  README.md    # descrição do domínio + tabela de scripts disponíveis
```

- `scripts/` é **plano** (sem subpastas por nível) — o nível já está no cabeçalho do script e na tabela do README.
- `reports/` e `logs/` são sempre git-ignorados (conteúdo gerado em tempo de execução, não versionado). Cada um contém um `.gitkeep` para o diretório existir no repo.
- Dentro de `reports/`, cada execução cria sua **própria subpasta** nomeada `<nome-do-script>_<dd-mon-yyyy_HHmmss>` (ver "Nome + Data" na Engine de Relatórios), contendo todos os formatos daquela execução juntos.

## Classificação das Automações por Nível de Alteração

Toda automação **deve** possuir uma classificação de impacto operacional, declarada no cabeçalho do script. Isso permite que administradores saibam o risco de execução antes mesmo de ler o código.

### Nível 0 — Read Only (Informativo)

Scripts que **não realizam qualquer alteração** no ambiente: sem mudanças de configuração, sem reinicializações, sem criação/remoção de objetos — apenas leitura e geração de relatórios.

Uso: auditorias, documentação, due diligence, diagnóstico inicial.

### Nível 1 — Manutenção

Tarefas de manutenção controladas, sem alterar a arquitetura do ambiente. Características: baixo risco, alterações reversíveis, execução normalmente em janelas de manutenção.

### Nível 2 — Operação

Operações administrativas sobre infraestrutura existente. Características: impacto moderado, requer privilégios administrativos, **deve** possuir logs detalhados.

### Nível 3 — Alterações Estruturais

Modifica a infraestrutura do ambiente. **Scripts deste nível não serão desenvolvidos nesta primeira fase do Framework.** Não implementar sem confirmação explícita do usuário de que a fase mudou.

## Convenção de Cabeçalho do Script (obrigatória)

Todo script deve declarar seu nível logo no cabeçalho, em formato bilíngue. Template mínimo:

**PowerShell:**
```powershell
<#
Nome / Name..............: hyperv-healthcheck.ps1
Domínio / Domain.........: Hyper-V
Classificação / Level....: Nível 0 (Read Only)
Impacto / Impact.........: Nenhuma alteração / No changes
Descrição / Description..: <o que o script faz / what the script does>
Requisitos / Requirements: <módulos, permissões>
Dry-run..................: N/A (Nível 0) | Suporta -WhatIf / Supports -WhatIf
#>
```

**Bash:**
```bash
#!/usr/bin/env bash
# Nome / Name..............: linux-healthcheck.sh
# Domínio / Domain.........: Linux
# Classificação / Level....: Nível 0 (Read Only)
# Impacto / Impact.........: Nenhuma alteração / No changes
# Descrição / Description..: <o que o script faz / what the script does>
# Requisitos / Requirements: <pacotes, permissões>
# Dry-run..................: N/A (Nível 0) | Suporta --dry-run / Supports --dry-run
```

## Dry-run obrigatório (Nível 1, 2 e 3)

Todo script classificado como Nível 1 ou superior **deve** suportar um modo de simulação que mostra o que seria feito sem executar a alteração:

- **PowerShell**: usar `[CmdletBinding(SupportsShouldProcess = $true)]` e `$PSCmdlet.ShouldProcess(...)` em torno de toda operação que altera estado, honrando `-WhatIf`/`-Confirm` nativamente.
- **Bash**: implementar uma flag `--dry-run` explícita que imprime as ações que seriam executadas sem executá-las.

Scripts Nível 0 não precisam disso (não alteram nada), mas o cabeçalho deve indicar `N/A (Nível 0)` explicitamente em vez de omitir o campo.

## Padrão de Desenvolvimento

### PowerShell (geral, inclui PowerCLI)

- `[CmdletBinding()]` em toda função/script; `SupportsShouldProcess` obrigatório a partir do Nível 1 (ver acima).
- Nomes de função em `Verb-Noun` usando apenas verbos aprovados (`Get-Verb`); nunca inventar verbos.
- Parâmetros: `[Parameter(Mandatory)]` quando obrigatório, `[ValidateNotNullOrEmpty]`/`[ValidateSet]` para validar entrada. Evitar depender de posição para mais de 1–2 parâmetros.
- Tratamento de erros: `$ErrorActionPreference = 'Stop'` no escopo do script; envolver chamadas externas/remotas em `try/catch`; todo `catch` deve logar o erro (via função `Write-Log` definida no início do próprio script) e então `throw` novamente ou sair com código de saída não-zero — nunca um `catch` vazio.
- Funções internas retornam objetos (`[PSCustomObject]`); a formatação/exportação (HTML/CSV/JSON/PDF) é feita pelas funções de exportação definidas no próprio script (ver "Engine de Relatórios").
- `Write-Host` é só para mensagens de status ao operador, nunca para dados que serão processados ou exportados.
- **Nenhum `Import-Module` de caminho relativo do repositório.** Toda função usada pelo script (log, exportação) é definida no próprio arquivo.

### PowerCLI (específico)

- Conexão sempre explícita via `Connect-VIServer`, credencial via `Get-Credential` ou cofre de segredos — nunca senha em texto plano no script.
- `Disconnect-VIServer -Confirm:$false` sempre dentro de um bloco `finally`, para nunca deixar sessão órfã mesmo em caso de erro.
- Operações de Nível 2 seguem exatamente a mesma regra de `ShouldProcess`/dry-run do PowerShell comum.

### Bash

- `set -euo pipefail` obrigatório no topo de todo script.
- Scripts devem passar limpo no ShellCheck antes de serem considerados prontos.
- `-h`/`--help` obrigatório, além do `--dry-run` (Nível 1+). Preferir flags nomeadas (`getopts`/`getopt`) a depender de posição para mais de 1–2 argumentos.
- **Nenhum `source` de outro arquivo do repositório.** Funções de log/relatório (`log_info`, `export_report_*`) são definidas no próprio script.

## Padrão de Logging e Tratamento de Erros

- **Localização**: `logs/`, um arquivo por execução: `<nome-do-script>_<dd-mon-yyyy_HHmmss>.log` (ver "Nome + Data" na Engine de Relatórios).
- **Formato**: texto estruturado e legível: `[YYYY-MM-DD HH:mm:ss] [LEVEL] [hyperv/script] mensagem`.
- **Níveis**: `INFO`, `WARN`, `ERROR`, `DEBUG` (este último só é emitido com `-Verbose`/`--verbose`).
- Todo script Nível 1+ deve logar, no mínimo: início da execução, cada ação que altera estado (marcando `[DRY-RUN]` quando aplicável), fim/resultado da execução, e qualquer erro com detalhe completo da exceção.
- **Contrato de erro**:
  - PowerShell: `$ErrorActionPreference = 'Stop'`; `try/catch` ao redor de operações arriscadas; `catch` sempre loga via `Write-Log` (função local do script) e depois relança (`throw`) ou termina com código de saída não-zero.
  - Bash: `trap 'log_error ...' ERR` para capturar falhas inesperadas além do que `set -e` cobre; toda falha crítica é logada em stderr **e** no arquivo de log antes de sair.
- **Códigos de saída padronizados**:
  - `0` — sucesso
  - `1` — falha genérica
  - `2` — parâmetros/uso inválido
  - `3` — pré-condição de ambiente não satisfeita (módulo ausente, host inacessível, credencial inválida, etc.)

Em respeito à regra de zero dependência de arquivo, a função de log é **definida dentro de cada script**, não importada de `shared/`.

## Engine de Relatórios

Formatos suportados: **HTML, CSV, JSON e PDF**, desde os primeiros scripts.

### Nome + Data (obrigatório)

Toda saída (relatórios e log) usa o mesmo carimbo de nome+data por execução: `<nome-do-script>_<dd-mon-yyyy_HHmmss>`, com o mês em inglês abreviado e minúsculo (`jan`, `feb`, `mar`, `apr`, `may`, `jun`, `jul`, `aug`, `sep`, `oct`, `nov`, `dec`). Exemplo: `windows-audit_14-jul-2026_153045`.

O horário (`HHmmss`) é mantido junto com a data para que rodar o mesmo script várias vezes no mesmo dia nunca sobrescreva uma execução anterior.

- **Saída**: sempre em `reports/`, dentro de uma **subpasta com esse mesmo nome** — todos os formatos de uma execução ficam juntos: `reports/<nome-do-script>_<dd-mon-yyyy_HHmmss>/<nome-do-script>_<dd-mon-yyyy_HHmmss>.<ext>`. O `--output-path`/`-OutputPath`, quando informado, sobrescreve apenas a raiz onde essa subpasta é criada.
- O log correspondente usa o mesmo nome (sem subpasta): `logs/<nome-do-script>_<dd-mon-yyyy_HHmmss>.log`.
- **Implementação**: as funções de exportação são **definidas dentro de cada script**, não importadas de `shared/`.
- **HTML/CSV/JSON**: gerados diretamente pelo próprio script (sem dependências externas).
- **PDF**: gerado **a partir do HTML já produzido**, convertendo-o via uma ferramenta de navegador headless já presente no ambiente:
  - Windows: `msedge.exe --headless --print-to-pdf=<arquivo>`; se ausente, `chrome.exe` equivalente.
  - Linux: `chromium`/`google-chrome --headless --print-to-pdf` ou `wkhtmltopdf`/`libreoffice --headless --convert-to pdf`, o que estiver disponível no `PATH`.
  - **Degradação graciosa obrigatória**: se nenhuma ferramenta de conversão for encontrada, o script **não falha** — loga um `WARN` e continua. PDF é o único formato com essa exceção.
- **Contrato de dados**: entrada das funções de exportação é sempre uma lista plana de registros com nomes de campo em inglês.

## Padrão de Healthcheck: Status, Limiares e Motivação

Todo script `*-healthcheck` classifica cada checagem num de **quatro níveis de status**: `OK`, `WARNING`, `CRITICAL`, `URGENT` — nessa ordem crescente de severidade (`URGENT` > `CRITICAL` > `WARNING` > `OK`).

### Motivação obrigatória

Todo `Details`/motivo de uma checagem que não seja `OK` **deve explicitar por que** ela foi classificada assim (ex.: *"12% livre está abaixo do limite de warning de 15%"*, não apenas *"12% livre"*).

### Limiares de espaço em disco/datastore

Baseado em **percentual livre**:

- `>= 15%` livre — `OK`
- `< 15%` livre — `WARNING`
- `< 10%` livre — `CRITICAL`
- `< 5%` livre — `URGENT`

Parametrizáveis via `-DiskWarnPercent`/`-DiskCriticalPercent`/`-DiskUrgentPercent` (PowerShell) ou equivalentes `--disk-*` (Bash), mas o **padrão** é sempre 15/10/5.

### Exceção: detecção automática de cluster

Diferente da maioria dos scripts do Framework (que operam sobre um host por execução), `hyperv-audit.ps1` e `hyperv-healthcheck.ps1` detectam em tempo de execução se o host informado faz parte de um Failover Cluster (via módulo `FailoverClusters`, opcional): se sim, enumeram todos os nós (`Get-ClusterNode`) e trazem informação separada por host, mais checagens de nível de cluster (Cluster Shared Volumes, memória agregada). Se standalone ou sem o módulo, comportam-se como um único host — isso não é erro.

Esses dois scripts também trazem, por host, a razão vCPU:core lógico (apenas verificação, `>= 4:1` vira `WARNING`) e memória livre com limite de segurança de 10% (por host e, quando clusterizado, agregado no cluster).

### Arquivos que mais gastam espaço (quando disco/datastore está WARNING ou pior)

Quando uma checagem de disco/datastore resulta em `WARNING`, `CRITICAL` ou `URGENT`, o script busca os **10 maiores arquivos** daquele disco/datastore especificamente e adiciona uma checagem extra com o mesmo status. **Só roda quando necessário** (nunca em discos saudáveis), para não pagar o custo de uma varredura recursiva completa em todo healthcheck.

## Público-alvo

- Administradores de Sistemas
- Analistas de Infraestrutura
- DevOps
- SRE
- Consultores
- MSPs

## Documentação Complementar

- Catálogo completo de automações, roadmap, e as Partes 1/2 da documentação original vivem no repositório guarda-chuva **infra-automation-framework** — consulte-o para o contexto completo do Framework.
- `shared/` neste repositório é só modelo de referência (ver regra de zero dependência acima).
