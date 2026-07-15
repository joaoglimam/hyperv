# Shared

**Este diretório NÃO é importado por nenhum script.** Todo script do Framework é 100% autocontido (ver regra de zero dependência de arquivo em [../CLAUDE.md](../CLAUDE.md)) — nenhum `Import-Module`/`source` aponta para cá.

O conteúdo aqui serve apenas como **modelo de referência**: ao escrever um novo script, copie e adapte o padrão de log e exportação de relatório (HTML/CSV/JSON/PDF) definido em `DevAutomation.Common.psm1` / `lib.sh` para dentro do novo script, em vez de importar este diretório.

## Conteúdo

- `DevAutomation.Common/` — modelo de referência em PowerShell (assinatura das funções de log/relatório).
- `lib.sh` — modelo de referência equivalente em Bash.
