#!/usr/bin/env bash
# Testa a interface web de ponta a ponta, como um usuário clicando, a partir da
# máquina de desenvolvimento (Windows, Git Bash), que precisa estar cadastrada
# como máquina autorizada da sala DEV-LAB (db/dev.local.sql).
#
# Uso (na raiz do projeto): bash scripts/testar-web.sh
#
# Usa a sala DEV-LAB (agente SNMP da VM, placas falsas teste0/teste1) e o
# usuário de teste dos dados FICTÍCIOS. Confere a tela, o estado das placas
# no Linux e o banco. No fim apaga os bloqueios e o log criados pelo teste.
set -uo pipefail
cd "$(dirname "$0")/.."

VM="${VM:-ogmr-vm}"
IP_VM="${IP_VM:-192.168.56.10}"
U="http://controle.test"
R=(--resolve "controle.test:80:$IP_VM")
JAR="$(mktemp)"; PAG="$(mktemp)"
trap 'limpar; rm -f "$JAR" "$PAG"' EXIT

# SQL na VM como administrador do banco (credenciais do .env da VM)
sqla() {
    ssh -o BatchMode=yes "$VM" "cd /opt/controle-acesso && mysql --defaults-extra-file=<(printf '[client]\nuser=%s\npassword=%s\n' \"\$(grep ^DB_ADMIN_USER= .env|cut -d= -f2)\" \"\$(grep ^DB_ADMIN_PASS= .env|cut -d= -f2)\") -N -B controle_acesso" <<< "$1"
}
placa() { ssh -o BatchMode=yes "$VM" "ip -br link show $1" | awk '{print $2}'; }   # DOWN = desligada
gerente() { ssh -o BatchMode=yes "$VM" "/opt/controle-acesso/gerente-snmp/gerente $*" >/dev/null 2>&1; }
# quantas linhas da cópia do crontab casam com o padrão (grep básico)
cron_linhas() { ssh -o BatchMode=yes "$VM" "grep -c '$1' /opt/controle-acesso/var/crontab-gerado.txt" ; }

OK=0; FALHA=0
ok()    { echo "  [OK]     $1"; OK=$((OK + 1)); }
falha() { echo "  [FALHOU] $1"; echo "           -> $2"; FALHA=$((FALHA + 1)); }
confere() { if [[ "$2" == "$3" ]]; then ok "$1 = $3"; else falha "$1" "esperado '$3', veio '$2'"; fi; }
contem()  { if grep -q -- "$2" "$PAG"; then ok "$1"; else falha "$1" "não achei '$2' na página: $(mensagem)"; fi; }

c() { curl -s "${R[@]}" -b "$JAR" -c "$JAR" "$@"; }
csrf() { c "$U/index.php" | sed -n 's/.*name="csrf" value="\([0-9a-f]*\)".*/\1/p' | head -1; }
# envia uma ação da tela (POST) e guarda a página seguinte (depois do redirecionamento)
acao() { c -L -o "$PAG" --data-urlencode "csrf=$(csrf)" "$@" "$U/index.php"; }
mensagem() { sed -n 's/.*class="mensagem-acao[^>]*>\([^<]*\)<.*/\1/p' "$PAG"; }

limpar() {
    [[ -z "${B0:-}" ]] && return
    sqla "DELETE FROM bloqueio WHERE id > $B0;"
    # liberar a sala pela tela religa as placas e regrava o crontab (como o usuário web)
    acao --data "acao=liberar_sala" >/dev/null
    sqla "DELETE FROM log_acao WHERE id > $L0;"
    B0=""
    echo "== Limpeza: bloqueios e log do teste removidos, placas religadas"
}

echo "== Preparando"
gerente liberar --sala DEV-LAB
sqla "UPDATE bloqueio b JOIN sala s ON s.id = b.sala_id SET b.estado = 'concluido', b.liberado_em = NOW()
      WHERE s.nome = 'DEV-LAB' AND b.estado IN ('ativo','erro','agendado');"
B0="$(sqla "SELECT COALESCE(MAX(id),0) FROM bloqueio")"
L0="$(sqla "SELECT COALESCE(MAX(id),0) FROM log_acao")"
PC01="$(sqla "SELECT id FROM host WHERE nome='DEV-PC01'")"
PC02="$(sqla "SELECT id FROM host WHERE nome='DEV-PC02'")"
WIN="$(sqla "SELECT id FROM host WHERE nome='DEV-WINDOWS-ARTHUR'")"
OUTRA="$(sqla "SELECT id FROM host WHERE nome='TESTE-F203-PC01'")"

T="$(c "$U/login.php" | sed -n 's/.*name="csrf" value="\([0-9a-f]*\)".*/\1/p' | head -1)"
c -o /dev/null --data-urlencode "csrf=$T" --data-urlencode "login=professor" --data-urlencode "senha=professor123" "$U/login.php"
c -o "$PAG" "$U/index.php"; contem "login e tela da sala DEV-LAB" "Sala DEV-LAB"

echo "== Prazo obrigatório (regra 4)"
acao --data "acao=bloquear_selecionadas&hosts[]=$PC01&prazo=&unidade=horas";   contem "sem prazo é recusado" "Informe o prazo"
acao --data "acao=bloquear_selecionadas&hosts[]=$PC01&prazo=0&unidade=horas";  contem "prazo zero é recusado" "Informe o prazo"
acao --data "acao=bloquear_selecionadas&hosts[]=$PC01&prazo=31&unidade=dias";  contem "prazo acima de 30 dias é recusado" "Informe o prazo"
acao --data "acao=bloquear_selecionadas&hosts[]=$PC01&prazo=2&unidade=semanas"; contem "unidade inválida é recusada" "Informe o prazo"
confere "nenhum bloqueio criado" "$(sqla "SELECT COUNT(*) FROM bloqueio WHERE id > $B0")" "0"

echo "== Segurança do formulário"
c -L -o "$PAG" --data "acao=bloquear_selecionadas&hosts[]=$PC01&prazo=1&unidade=horas" "$U/index.php"
contem "sem token CSRF é recusado" "A página expirou"
acao --data "acao=bloquear_selecionadas&hosts[]=$WIN&prazo=1&unidade=horas";   contem "só máquina protegida: recusado (regra 3)" "protegidas e não podem"
acao --data "acao=bloquear_selecionadas&hosts[]=$OUTRA&prazo=1&unidade=horas"; contem "máquina de outra sala é ignorada (regra 2)" "Selecione pelo menos uma"
confere "ainda nenhum bloqueio criado" "$(sqla "SELECT COUNT(*) FROM bloqueio WHERE id > $B0")" "0"

echo "== Uma máquina"
acao --data "acao=bloquear_selecionadas&hosts[]=$PC01&prazo=2&unidade=horas"
contem "mensagem de sucesso" "1 máquina(s) bloqueada(s) até"
confere "teste0 (DEV-PC01) no Linux" "$(placa teste0)" "DOWN"
contem "tabela mostra Bloqueada" "Bloqueada"
contem "lista de bloqueios em vigor" "e-ativo"
B1="$(sqla "SELECT MAX(id) FROM bloqueio")"
confere "estado do bloqueio" "$(sqla "SELECT estado FROM bloqueio WHERE id = $B1")" "ativo"
confere "prazo gravado (minutos)" "$(sqla "SELECT TIMESTAMPDIFF(MINUTE, inicio, fim) FROM bloqueio WHERE id = $B1")" "120"
confere "início gravado no horário local (diferença < 2 min)" "$(sqla "SET time_zone = '-03:00'; SELECT ABS(TIMESTAMPDIFF(SECOND, inicio, NOW())) < 120 FROM bloqueio WHERE id = $B1")" "1"
c -o "$PAG" "$U/api/status.php"
contem "API de atualização: porta bloqueada" '"status":"bloqueada","rotulo":"Bloqueada"'
contem "API de atualização: bloqueio ativo na lista" '"estado":"ativo"'
contem "API de atualização: contagem" '"bloqueada":1'
confere "log do bloqueio (web, professor)" \
    "$(sqla "SELECT CONCAT(l.origem,' ',u.login) FROM log_acao l JOIN usuario u ON u.id=l.usuario_id WHERE l.bloqueio_id=$B1 AND l.acao='bloquear' AND l.sucesso=1")" \
    "web professor"

echo "== Sala inteira (regra 5)"
acao --data "acao=bloquear_sala&prazo=30&unidade=minutos"
contem "2 bloqueadas, a protegida fica de fora" "2 máquina(s) bloqueada(s)"
contem "aviso da protegida" "1 protegida(s) não entraram"
confere "teste1 (DEV-PC02) no Linux" "$(placa teste1)" "DOWN"
B2="$(sqla "SELECT MAX(id) FROM bloqueio")"
confere "portas no bloqueio da sala" "$(sqla "SELECT COUNT(*) FROM bloqueio_porta WHERE bloqueio_id = $B2")" "2"

echo "== Fim de um bloqueio com sobreposição"
acao --data "acao=encerrar&bloqueio=$B2"
contem "1 liberada, 1 continua bloqueada" "continua(m) bloqueada(s) por outro bloqueio"
confere "teste1 (só no bloqueio da sala) religada" "$(placa teste1)" "UNKNOWN"
confere "teste0 (também no bloqueio de 2 h) continua desligada" "$(placa teste0)" "DOWN"
confere "bloqueio da sala concluído" "$(sqla "SELECT estado FROM bloqueio WHERE id = $B2")" "concluido"

echo "== Liberação manual de máquina selecionada"
acao --data "acao=liberar_selecionadas&hosts[]=$PC01"
contem "mensagem" "1 máquina(s) liberada(s)"
confere "teste0 religada" "$(placa teste0)" "UNKNOWN"
confere "bloqueio de 2 h ficou sem portas e foi concluído" "$(sqla "SELECT estado FROM bloqueio WHERE id = $B1")" "concluido"
contem "nenhum bloqueio em vigor" "Nenhum bloqueio em vigor"
confere "liberações automáticas dos bloqueios encerrados saíram do crontab" \
    "$(cron_linhas "bloqueio=$B1:\|bloqueio=$B2:")" "0"

echo "== Agendamento e cancelamento (crontab)"
PASSADO="$(ssh -o BatchMode=yes "$VM" "TZ=America/Sao_Paulo date -d '-5 min' '+%Y-%m-%dT%H:%M'")"
acao --data "acao=bloquear_selecionadas&hosts[]=$PC02&quando=agendar&inicio=$PASSADO&prazo=10&unidade=minutos"
contem "início no passado é recusado" "Informe um início válido"
acao --data "acao=bloquear_selecionadas&hosts[]=$PC02&quando=agendar&prazo=10&unidade=minutos"
contem "agendar sem data é recusado" "Informe um início válido"
INI="$(ssh -o BatchMode=yes "$VM" "TZ=America/Sao_Paulo date -d '+15 min' '+%Y-%m-%dT%H:%M'")"
acao --data "acao=bloquear_selecionadas&hosts[]=$PC02&quando=agendar&inicio=$INI&prazo=10&unidade=minutos"
contem "agendamento aceito" "Bloqueio agendado"
B3="$(sqla "SELECT MAX(id) FROM bloqueio")"
confere "estado" "$(sqla "SELECT estado FROM bloqueio WHERE id = $B3")" "agendado"
confere "duas linhas no crontab (bloquear no início, liberar no fim)" "$(cron_linhas "bloqueio=$B3:")" "2"
confere "a placa ainda não foi desligada" "$(placa teste1)" "UNKNOWN"
contem "aparece com o botão de cancelar" "Cancelar agendamento"
acao --data "acao=cancelar&bloqueio=$B3"
contem "cancelado" "Agendamento cancelado"
confere "estado após cancelar" "$(sqla "SELECT estado FROM bloqueio WHERE id = $B3")" "cancelado"
confere "linhas saíram do crontab" "$(cron_linhas "bloqueio=$B3:")" "0"

echo "== Liberar sala inteira"
acao --data "acao=liberar_sala"
contem "2 liberadas (a protegida é pulada)" "2 máquina(s) liberada(s)."

limpar
echo
echo "Resultado: $OK ok, $FALHA falha(s)"
[[ $FALHA -eq 0 ]]
