# Hyper-V

Parte do **Infra Automation Framework** (repositórios: `windows`, `linux`, `vmware`, `hyperv`, `active-directory` + guarda-chuva `infra-automation-framework`).

Scripts de inventário (Nível 0) e operação (Nível 2: checkpoints, exportação, importação, expansão de VHDX, migração) para ambientes Hyper-V.

Estrutura: `scripts/` (código), `reports/` (saída gerada, git-ignorado), `logs/` (saída gerada, git-ignorado).

Ver classificação de nível, convenção de cabeçalho e padrão de desenvolvimento em [CLAUDE.md](CLAUDE.md). Backlog completo, catálogo e roadmap: ver o repositório guarda-chuva **infra-automation-framework**.

Todo script aqui é 100% autocontido (sem `Import-Module` de arquivo do repositório — a única dependência de módulo é o próprio módulo Hyper-V) e gera HTML, CSV, JSON e PDF a cada execução em `reports/`, além de um log em `logs/`.

**Nota de teste**: os scripts abaixo foram validados apenas via parser estático do PowerShell — o módulo Hyper-V (e o FailoverClusters) não estão disponíveis no ambiente de desenvolvimento. Testar contra um host/cluster Hyper-V real antes do primeiro uso em produção.

Inspirados/aprimorados a partir de ideias do [Hyper-V Reporting Script](https://github.com/ghostinthewires/Hyper-V-Reporting-Script) (não é uma cópia — reimplementado do zero seguindo as convenções deste Framework).

## Detecção automática de cluster

Ambos os scripts detectam, na própria execução, se o host informado (`-ComputerName`) faz parte de um **Failover Cluster**:

- Se **clusterizado**: enumera todos os nós via `Get-ClusterNode` e traz uma linha/checagem **separada por host**, além de uma seção/checagem própria de nível de **cluster** (Cluster Shared Volumes, memória agregada do cluster).
- Se **standalone** (ou módulo `FailoverClusters` ausente): comporta-se como um único host, sem seção de cluster. Isso **não é um erro** — é um estado normal para hosts não clusterizados.

Essa é a única exceção documentada à regra geral de "um host por execução" — decorre de Hyper-V ser tipicamente implantado em cluster, onde "o host" e "o ambiente" não são a mesma coisa.

## Scripts

| Script | Nível | Descrição |
|---|---|---|
| `hyperv-audit.ps1` | 0 (Read Only) | Inventário geral combinado: hosts (separados por nó), VMs, virtual switches, discos locais, Cluster Shared Volumes e resumo do cluster (quando clusterizado) |
| `hyperv-healthcheck.ps1` | 0 (Read Only) | Avaliação de saúde: VMs críticas, heartbeat, checkpoints antigos, replicação, **razão vCPU:core lógico**, **memória livre por host e por cluster (mínimo 10%)**, **espaço em disco local e CSV (15%/10%/5%)** |

### Verificações adicionadas nesta rodada

- **Razão vCPU:core lógico** — por host, apenas nível de verificação (não bloqueia nada): `< 4:1` OK, `>= 4:1` WARNING (parametrizável via `-VCpuToLogicalWarnRatio`).
- **Memória livre — nível de segurança de 10%** — checado por host e, se clusterizado, também agregado no cluster inteiro (soma de capacidade/alocação de todos os nós). Abaixo de 10% livre = WARNING (parametrizável via `-HostMemoryFreeWarnPercent`).
- **Espaço em disco local e Cluster Shared Volumes** — mesmos limiares do domínio Windows (15% warning / 10% critical / 5% urgent), com listagem dos 10 maiores arquivos quando um disco/CSV entra em alerta (mesma lógica de "só escaneia quando necessário").

## Uso

```powershell
# Host standalone
.\hyperv-audit.ps1
.\hyperv-healthcheck.ps1 -ComputerName HYPERV-01 -CheckpointAgeWarnDays 14

# Host que faz parte de um cluster — detecta e cobre todos os nos automaticamente
.\hyperv-audit.ps1 -ComputerName HYPERV-CLUSTER-NODE-01
.\hyperv-healthcheck.ps1 -ComputerName HYPERV-CLUSTER-NODE-01 -VCpuToLogicalWarnRatio 4 -HostMemoryFreeWarnPercent 10
```
