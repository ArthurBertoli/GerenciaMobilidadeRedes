#!/usr/bin/env bash
# Testa o gerente SNMP integrado ao banco, contra o agente SNMP de TESTE da VM.
# Não precisa de sudo, mas exige:
#   - o agente de teste rodando (sudo bash scripts/instalar-agente-teste.sh)
#   - o gerente compilado (bash gerente-snmp/build.sh) com o driver JDBC em lib/
#
# Uso (na pasta do projeto, no servidor):  bash scripts/testar-gerente.sh
#
# O script cadastra temporariamente um "switch" localhost (o agente de teste;
# "localhost" e não 127.0.0.1 porque o IP do switch é único e 127.0.0.1
# já é usado pelos dados de desenvolvimento db/dev.local.sql)
# com as placas FALSAS teste0/teste1 e uma porta de interconexão, roda os
# comandos do gerente, confere o resultado no Linux e no log, e no fim
# APAGA tudo o que cadastrou (inclusive as linhas de log do teste).

set -uo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
ENV="$RAIZ/.env"
G="$RAIZ/gerente-snmp/gerente"
ler() { grep -E "^$1=" "$ENV" | tail -1 | cut -d= -f2- | tr -d '\r'; }

ADM="$(mktemp)"; SAIDA="$(mktemp)"
trap 'limpar; rm -f "$ADM" "$SAIDA"' EXIT
chmod 600 "$ADM"
printf '[client]\nuser=%s\npassword=%s\ndatabase=%s\n' "$(ler DB_ADMIN_USER)" "$(ler DB_ADMIN_PASS)" "$(ler DB_NAME)" > "$ADM"
sqla() { mysql --defaults-extra-file="$ADM" -N -B -e "$1"; }

I0="$(cat /sys/class/net/teste0/ifindex 2>/dev/null)"
I1="$(cat /sys/class/net/teste1/ifindex 2>/dev/null)"
I_REAL="$(cat /sys/class/net/enp0s8/ifindex)"
if [[ -z "$I0" || -z "$I1" ]]; then
    echo "Placas teste0/teste1 não existem. Rode: sudo bash scripts/instalar-agente-teste.sh" >&2
    exit 1
fi

OK=0; FALHA=0
ok()    { echo "  [OK]     $1"; OK=$((OK + 1)); }
falha() { echo "  [FALHOU] $1"; echo "           -> $2"; FALHA=$((FALHA + 1)); }
estado() { ip -br link show "$1" | awk '{print $2}'; }   # UNKNOWN/UP = ligada, DOWN = desligada

# roda o gerente; confere o código de saída e (opcional) um trecho da saída
espera() {
    local desc="$1" codigo="$2" trecho="$3"; shift 3
    "$G" "$@" > "$SAIDA" 2>&1
    local c=$?
    if [[ $c -ne $codigo ]]; then
        falha "$desc" "saída $c (esperado $codigo): $(head -c 300 "$SAIDA")"
    elif [[ -n "$trecho" ]] && ! grep -q -- "$trecho" "$SAIDA"; then
        falha "$desc" "não achei '$trecho' em: $(head -c 300 "$SAIDA")"
    else
        ok "$desc (saída $c)"
    fi
}
confere() { if [[ "$2" == "$3" ]]; then ok "$1 = $3"; else falha "$1" "esperado '$3', veio '$2'"; fi; }

limpar() {
    [[ -z "${LOG0:-}" ]] && return
    "$G" liberar 127.0.0.1 "$I0" -c teste-escrita --sem-banco --json >/dev/null 2>&1
    "$G" liberar 127.0.0.1 "$I1" -c teste-escrita --sem-banco --json >/dev/null 2>&1
    sqla "DELETE FROM log_acao WHERE id > $LOG0;
          DELETE h FROM host h JOIN porta p ON p.id = h.porta_id JOIN switch_rede s ON s.id = p.switch_id WHERE s.nome = 'TESTE-agente-local';
          DELETE p FROM porta p JOIN switch_rede s ON s.id = p.switch_id WHERE s.nome = 'TESTE-agente-local';
          DELETE FROM switch_rede WHERE nome = 'TESTE-agente-local';
          DELETE FROM sala WHERE nome = 'TESTE-AGENTE';" 2>/dev/null
    LOG0=""
    echo "== Limpeza: cadastro temporário e linhas de log do teste removidos"
}

echo "== Preparando cadastro temporário (agente 127.0.0.1: teste0=ifIndex $I0, teste1=ifIndex $I1)"
LOG0="$(sqla "SELECT COALESCE(MAX(id), 0) FROM log_acao")"
sqla "
INSERT INTO sala (nome, descricao) VALUES ('TESTE-AGENTE', '[FICTÍCIO] sala do agente de teste');
INSERT INTO switch_rede (nome, ip, modelo, community_leitura, community_escrita)
     VALUES ('TESTE-agente-local', 'localhost', '[FICTÍCIO] agente snmpd da VM', 'teste-leitura', 'teste-escrita');
SET @sw = LAST_INSERT_ID();
SET @sala = (SELECT id FROM sala WHERE nome = 'TESTE-AGENTE');
INSERT INTO porta (switch_id, if_index, rotulo, sala_id, tipo, descricao) VALUES
     (@sw, $I0, 'teste0', @sala, 'acesso', '[FICTÍCIO] placa falsa'),
     (@sw, $I1, 'teste1', @sala, 'acesso', '[FICTÍCIO] placa falsa'),
     (@sw, $I_REAL, 'enp0s8', NULL, 'interconexao', '[FICTÍCIO] placa real da VM: protegida');
INSERT INTO host (nome, ip, mac, porta_id, autorizado) VALUES
     ('TESTE-AGENTE-PC01', '192.0.2.201', '02:00:00:00:AA:01', (SELECT id FROM porta WHERE switch_id = @sw AND if_index = $I0), 0),
     ('TESTE-AGENTE-PROF', '192.0.2.202', '02:00:00:00:AA:02', (SELECT id FROM porta WHERE switch_id = @sw AND if_index = $I1), 1);
" || { echo "falha ao preparar o cadastro" >&2; exit 1; }
HOST_ID="$(sqla "SELECT id FROM host WHERE nome = 'TESTE-AGENTE-PC01'")"

echo "== Uma máquina (--host)"
espera "status por nome"                0 "LIBERADA"   status --host TESTE-AGENTE-PC01
espera "bloquear por nome, com contexto" 0 '"ok":true' bloquear --host TESTE-AGENTE-PC01 --usuario professor --origem web --ip-cliente 192.0.2.101 --json
confere "teste0 no Linux após bloquear" "$(estado teste0)" "DOWN"
espera "status por MAC em minúsculas"   0 '"bloqueada":true' status --host 02:00:00:00:aa:01 --json
espera "liberar por id"                 0 '"ok":true' liberar --host "$HOST_ID" --json
confere "teste0 no Linux após liberar"  "$(estado teste0)" "UNKNOWN"

echo "== Portas protegidas (regra 3, verificada no gerente)"
espera "bloquear máquina autorizada é recusado" 3 "porta da máquina autorizada" bloquear --host TESTE-AGENTE-PROF
confere "teste1 continua ligada" "$(estado teste1)" "UNKNOWN"
espera "bloquear porta de interconexão é recusado" 3 "porta de interconexão" bloquear localhost "$I_REAL"
confere "enp0s8 continua ligada" "$(estado enp0s8)" "UP"

echo "== Sala inteira (--sala)"
espera "bloquear sala: 1 ok, protegida ignorada" 0 '"ignoradas":1' bloquear --sala TESTE-AGENTE --usuario professor --json
confere "teste0 (aluno) desligada"   "$(estado teste0)" "DOWN"
confere "teste1 (autorizada) ligada" "$(estado teste1)" "UNKNOWN"
# liberar a sala também pula a protegida (não mandamos SET à toa para portas protegidas)
espera "liberar sala: 1 ok, protegida pulada" 0 '"ok":1,"recusadas":0,"ignoradas":1' liberar --sala TESTE-AGENTE --json
confere "teste0 religada"            "$(estado teste0)" "UNKNOWN"

echo "== Erros"
espera "host inexistente"            4 "NAO_ENCONTRADO" bloquear --host NAO-EXISTE
espera "sala inexistente"            4 "não cadastrada" bloquear --sala NAO-EXISTE
espera "-c no modo com banco"        2 "vem do cadastro" bloquear localhost "$I0" -c teste-escrita
espera "switch fora do ar (fictício)" 1 "SEM_RESPOSTA" bloquear --host TESTE-F203-PC01 -t 300 --tentativas 0 --json
espera "status de sala com switches fora do ar" 1 '"erros":3' status --sala TESTE-F204 -t 300 --tentativas 0 --json

echo "== Log (log_acao)"
confere "bloqueios/liberações com sucesso" "$(sqla "SELECT COUNT(*) FROM log_acao WHERE id > $LOG0 AND acao IN ('bloquear','liberar') AND sucesso = 1")" "4"
confere "recusas registradas"              "$(sqla "SELECT COUNT(*) FROM log_acao WHERE id > $LOG0 AND acao = 'recusado'")" "2"
confere "falha de SNMP registrada"         "$(sqla "SELECT COUNT(*) FROM log_acao WHERE id > $LOG0 AND sucesso = 0 AND acao = 'bloquear'")" "1"
confere "contexto do 1º bloqueio (origem, usuário, IP)" \
    "$(sqla "SELECT CONCAT(l.origem, ' ', u.login, ' ', l.ip_cliente) FROM log_acao l JOIN usuario u ON u.id = l.usuario_id WHERE l.id > $LOG0 ORDER BY l.id LIMIT 1")" \
    "web professor 192.0.2.101"

limpar
echo
echo "Resultado: $OK ok, $FALHA falha(s)"
[[ $FALHA -eq 0 ]]
