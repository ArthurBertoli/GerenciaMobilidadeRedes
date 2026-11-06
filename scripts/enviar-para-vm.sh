#!/usr/bin/env bash
# Envia o projeto para o servidor (VM) e recompila o gerente SNMP lá.
# Roda na máquina de desenvolvimento (Git Bash no Windows), na raiz do projeto.
# Não precisa de sudo (depois de preparar-servidor-web.sh ter rodado uma vez).
#
# Uso: bash scripts/enviar-para-vm.sh
#   HOST=ogmr-vm DEST=/opt/controle-acesso   (padrões; podem ser trocados)
#
# Envia: os arquivos do Git (inclusive os ainda não commitados), o .env e os
# db/*.local.sql. O .env fica com permissão 640 (dono + grupo www-data).
set -euo pipefail
cd "$(dirname "$0")/.."
HOST="${HOST:-ogmr-vm}"
DEST="${DEST:-/opt/controle-acesso}"

{
    git ls-files --cached --others --exclude-standard
    echo .env
    ls db/*.local.sql 2>/dev/null || true
} | sort -u | while IFS= read -r f; do [[ -e "$f" ]] && printf '%s\n' "$f"; done \
  | tar czf - -T - \
  | ssh "$HOST" "set -e; tar xzf - -C '$DEST' --no-same-owner; chmod 640 '$DEST/.env';
                 mkdir -p '$DEST/var'; chmod 2770 '$DEST/var';
                 chmod +x '$DEST'/scripts/*.sh '$DEST/gerente-snmp/gerente';
                 cd '$DEST' && bash gerente-snmp/build.sh >/dev/null && echo 'Enviado para $HOST:$DEST e gerente compilado.'"
