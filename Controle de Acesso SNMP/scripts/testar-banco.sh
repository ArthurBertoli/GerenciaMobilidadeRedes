#!/usr/bin/env bash
# Testa as regras e permissões do banco. Não precisa de sudo.
#
# Uso (na pasta do projeto, no servidor):  bash scripts/testar-banco.sh
#
# Usa as credenciais do .env (usuário da aplicação e do administrador).
# Toda escrita de teste é feita dentro de uma transação desfeita
# (ROLLBACK): o banco termina exatamente como estava.
# Os testes de valores só rodam se os dados FICTÍCIOS (TESTE-*) estiverem
# carregados.

set -uo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
ENV="$RAIZ/.env"
ler() { grep -E "^$1=" "$ENV" | tail -1 | cut -d= -f2- | tr -d '\r'; }

APP="$(mktemp)"; ADM="$(mktemp)"
trap 'rm -f "$APP" "$ADM"' EXIT
chmod 600 "$APP" "$ADM"
printf '[client]\nuser=%s\npassword=%s\ndatabase=%s\n' "$(ler DB_USER)" "$(ler DB_PASS)" "$(ler DB_NAME)" > "$APP"
printf '[client]\nuser=%s\npassword=%s\ndatabase=%s\n' "$(ler DB_ADMIN_USER)" "$(ler DB_ADMIN_PASS)" "$(ler DB_NAME)" > "$ADM"

OK=0; FALHA=0
ok()    { echo "  [OK]     $1"; OK=$((OK + 1)); }
falha() { echo "  [FALHOU] $1"; echo "           -> $2"; FALHA=$((FALHA + 1)); }

sql() { mysql --defaults-extra-file="$1" -N -B -e "$2" 2>&1; }

# O comando deve funcionar
espera_ok() {
    local out; if out="$(sql "$2" "$3")"; then ok "$1"; else falha "$1" "$out"; fi
}
# O comando deve falhar com o código de erro do MySQL indicado
espera_erro() {
    local out
    if out="$(sql "$2" "$4")"; then falha "$1" "foi aceito, mas devia ser recusado"
    elif grep -q "ERROR $3" <<< "$out"; then ok "$1 (recusado: erro $3)"
    else falha "$1" "$out"; fi
}
# A consulta deve devolver exatamente o valor esperado
espera_valor() {
    local out; out="$(sql "$2" "$4")"
    if [[ "$out" == "$3" ]]; then ok "$1 = $3"; else falha "$1" "esperado '$3', veio '$out'"; fi
}

echo "== Conexão"
espera_ok "usuário da aplicação conecta"      "$APP" "SELECT 1"
espera_ok "usuário administrador conecta"     "$ADM" "SELECT 1"

if [[ "$(sql "$APP" "SELECT COUNT(*) FROM sala WHERE nome LIKE 'TESTE-%'")" -gt 0 ]]; then
    echo "== Regras com os dados FICTÍCIOS"
    espera_valor "portas protegidas (uplinks + máquinas autorizadas)" "$APP" "1,2,5,8,9" \
        "SELECT GROUP_CONCAT(v.porta_id ORDER BY v.porta_id) FROM v_porta_protegida v JOIN switch_rede w ON w.id = v.switch_id WHERE v.protegida = 1 AND w.nome LIKE 'TESTE-sw-%'"
    espera_valor "motivo da porta 1" "$APP" "porta de interconexão" \
        "SELECT motivo FROM v_porta_protegida WHERE porta_id = 1"
    espera_valor "motivo da porta 2" "$APP" "porta da máquina autorizada" \
        "SELECT motivo FROM v_porta_protegida WHERE porta_id = 2"
    espera_valor "regra 1+2: sala da máquina autorizada pelo MAC" "$APP" "TESTE-F203" \
        "SELECT sala_nome FROM v_maquina WHERE host_mac = '02:00:00:00:00:01' AND autorizado = 1"
    espera_valor "regra 1: MAC não autorizado não acha sala" "$APP" "0" \
        "SELECT COUNT(*) FROM v_maquina WHERE host_mac = '02:00:00:00:00:11' AND autorizado = 1"
    espera_valor "regra 2: máquinas da sala TESTE-F203" "$APP" "5" \
        "SELECT COUNT(*) FROM v_maquina WHERE sala_nome = 'TESTE-F203'"
    espera_valor "regra 7: switches da sala TESTE-F203" "$APP" "2" \
        "SELECT COUNT(DISTINCT p.switch_id) FROM porta p JOIN sala s ON s.id = p.sala_id WHERE s.nome = 'TESTE-F203'"
    espera_valor "regra 7: salas do switch TESTE-sw-a" "$APP" "2" \
        "SELECT COUNT(DISTINCT p.sala_id) FROM porta p JOIN switch_rede w ON w.id = p.switch_id WHERE w.nome = 'TESTE-sw-a'"
    HASH="$(sql "$APP" "SELECT senha_hash FROM usuario WHERE login = 'professor'")"
    if php -r 'exit(password_verify("professor123", $argv[1]) ? 0 : 1);' "$HASH"; then
        ok "senha de teste confere com password_verify"
    else
        falha "senha de teste confere com password_verify" "hash não confere"
    fi
fi

echo "== Restrições (CHECK, chaves únicas e estrangeiras)"
espera_erro "bloqueio com fim antes do início (regra 4)" "$APP" 3819 \
    "START TRANSACTION; INSERT INTO bloqueio (usuario_id, sala_id, inicio, fim) VALUES (1, 1, NOW(), NOW() - INTERVAL 1 HOUR); ROLLBACK;"
espera_erro "MAC fora do formato (minúsculas)" "$ADM" 3819 \
    "START TRANSACTION; INSERT INTO host (nome, mac) VALUES ('x', '02:00:00:00:00:aa'); ROLLBACK;"
espera_erro "porta de acesso sem sala" "$ADM" 3819 \
    "START TRANSACTION; INSERT INTO porta (switch_id, if_index, rotulo, tipo) VALUES (1, 99, '99', 'acesso'); ROLLBACK;"
espera_erro "host autorizado sem porta" "$ADM" 3819 \
    "START TRANSACTION; INSERT INTO host (nome, mac, autorizado) VALUES ('x', '02:00:00:00:00:AA', 1); ROLLBACK;"
espera_erro "mesmo ifIndex duas vezes no mesmo switch" "$ADM" 1062 \
    "START TRANSACTION; INSERT INTO porta (switch_id, if_index, rotulo, sala_id) VALUES (1, 3, 'x', 1); ROLLBACK;"
espera_erro "duas máquinas na mesma porta" "$ADM" 1062 \
    "START TRANSACTION; INSERT INTO host (nome, mac, porta_id) VALUES ('x', '02:00:00:00:00:AA', 3); ROLLBACK;"
espera_erro "host em porta que não existe" "$ADM" 1452 \
    "START TRANSACTION; INSERT INTO host (nome, mac, porta_id) VALUES ('x', '02:00:00:00:00:AA', 9999); ROLLBACK;"

echo "== Permissões do usuário da aplicação"
espera_ok   "lê a community do switch (o gerente precisa)" "$APP" "SELECT community_escrita FROM switch_rede LIMIT 1"
espera_ok   "cria bloqueio válido" "$APP" \
    "START TRANSACTION; INSERT INTO bloqueio (usuario_id, sala_id, inicio, fim) VALUES (1, 1, NOW(), NOW() + INTERVAL 1 HOUR); ROLLBACK;"
espera_ok   "grava no log" "$APP" \
    "START TRANSACTION; INSERT INTO log_acao (origem, acao, sucesso) VALUES ('web', 'teste', 1); ROLLBACK;"
espera_ok   "atualiza último acesso do usuário" "$APP" \
    "START TRANSACTION; UPDATE usuario SET ultimo_acesso = NOW() WHERE id = 1; ROLLBACK;"
espera_erro "não cadastra host"            "$APP" 1142 "INSERT INTO host (nome, mac) VALUES ('x', '02:00:00:00:00:AA')"
espera_erro "não altera switch/community"  "$APP" 1142 "UPDATE switch_rede SET community_escrita = 'x'"
espera_erro "não troca senha de usuário"   "$APP" 1143 "UPDATE usuario SET senha_hash = 'x' WHERE id = 1"
espera_erro "não apaga o log"              "$APP" 1142 "DELETE FROM log_acao"
espera_erro "não apaga tabelas"            "$APP" 1142 "DROP TABLE log_acao"

echo
echo "Resultado: $OK ok, $FALHA falha(s)"
[[ $FALHA -eq 0 ]]
