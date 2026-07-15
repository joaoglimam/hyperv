#!/usr/bin/env bash
# Nome / Name..............: lib.sh
# Domínio / Domain.........: Shared
# Classificação / Level....: N/A (biblioteca / library, não é uma automação)
# Impacto / Impact.........: Nenhuma alteração / No changes (funções puras de logging/relatório)
# Descrição / Description..: Funções compartilhadas de logging e geração de relatórios (CSV/JSON/HTML)
#                             usadas por todos os domínios Bash do Framework.
#                             Shared logging and report generation functions used by all Bash domains.
# Requisitos / Requirements: N/A
# Dry-run..................: N/A
#
# Uso / Usage: source "$(dirname "$0")/../../shared/lib.sh"
#
# Contrato / Contract: ver CLAUDE.md, seções "Padrao de Logging e Tratamento de Erros" e "Engine de Relatorios".
# Ainda não implementado / not yet implemented — apenas as assinaturas existem.

set -euo pipefail

log_info() {
    echo "log_info ainda nao foi implementada. Ver CLAUDE.md (Padrao de Logging e Tratamento de Erros)." >&2
    return 1
}

log_warn() {
    echo "log_warn ainda nao foi implementada. Ver CLAUDE.md (Padrao de Logging e Tratamento de Erros)." >&2
    return 1
}

log_error() {
    echo "log_error ainda nao foi implementada. Ver CLAUDE.md (Padrao de Logging e Tratamento de Erros)." >&2
    return 1
}

export_report_csv() {
    echo "export_report_csv ainda nao foi implementada. Ver CLAUDE.md (Engine de Relatorios)." >&2
    return 1
}

export_report_json() {
    echo "export_report_json ainda nao foi implementada. Ver CLAUDE.md (Engine de Relatorios)." >&2
    return 1
}

export_report_html() {
    echo "export_report_html ainda nao foi implementada. Ver CLAUDE.md (Engine de Relatorios)." >&2
    return 1
}
