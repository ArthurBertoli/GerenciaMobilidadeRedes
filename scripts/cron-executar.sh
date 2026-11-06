#!/usr/bin/env bash
# Executado pelo CRONTAB do usuário do Apache (www-data) no horário de um bloqueio.
# As linhas do crontab são geradas pela interface web (web/app/agenda.php).
#
# Uso (pelo cron): cron-executar.sh bloquear|liberar <id-do-bloqueio>
#
#  1. Chama o gerente SNMP: bloquear|liberar --bloqueio <id> --origem cron
#     (ele desliga/religa as portas, grava o log e muda o estado do bloqueio).
#  2. Sincroniza a agenda: como o estado mudou, a entrada que acabou de rodar
#     sai do crontab (o cron não tem ano; sem isso ela voltaria no ano seguinte).
# Tudo vai para var/cron.log.
set -uo pipefail
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
export TZ=America/Sao_Paulo   # só para as datas do log ficarem no horário local

ACAO="${1:-}"
ID="${2:-}"
if [[ ! "$ACAO" =~ ^(bloquear|liberar)$ || ! "$ID" =~ ^[0-9]+$ ]]; then
    echo "uso: $0 bloquear|liberar <id-do-bloqueio>" >&2
    exit 2
fi

{
    echo "$(date '+%F %T') cron: $ACAO bloqueio $ID"
    "$RAIZ/gerente-snmp/gerente" "$ACAO" --bloqueio "$ID" --origem cron
    echo "  saída do gerente: $?"
    /usr/bin/php "$RAIZ/scripts/agenda-cron.php"
} >> "$RAIZ/var/cron.log" 2>&1
