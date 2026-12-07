#!/usr/bin/env bash
# Cria o banco do sistema, os dois usuários do MySQL e carrega as tabelas.
#
# Uso (na pasta do projeto, no servidor):
#   sudo bash scripts/criar-banco.sh               cria (recusa se já existir)
#   sudo bash scripts/criar-banco.sh --recriar     APAGA o banco e recria
#   sudo bash scripts/criar-banco.sh --sem-teste   não carrega os dados fictícios
#
# Lê do arquivo .env (raiz do projeto):
#   DB_NAME, DB_USER, DB_PASS, DB_ADMIN_USER, DB_ADMIN_PASS
#
# Carrega, nesta ordem:
#   db/01-esquema.sql      tabelas e views
#   db/02-dados-teste.sql  dados FICTÍCIOS (omitido com --sem-teste)
#   db/*.local.sql         dados reais do laboratório (fora do Git), se houver
#
# Usuários criados (só acessam pelo próprio servidor, localhost):
#   DB_USER        usado pelo PHP e pelo gerente Java. Lê tudo; só escreve
#                  em bloqueio, bloqueio_porta, log_acao e usuario.ultimo_acesso.
#   DB_ADMIN_USER  usado pelo administrador no phpMyAdmin; controle total
#                  apenas deste banco.

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Execute com sudo: sudo bash $0 [--recriar] [--sem-teste]" >&2
    exit 1
fi

RECRIAR=0
TESTE=1
for arg in "$@"; do
    case "$arg" in
        --recriar)   RECRIAR=1 ;;
        --sem-teste) TESTE=0 ;;
        *) echo "Opção desconhecida: $arg" >&2; exit 1 ;;
    esac
done

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
ENV="$RAIZ/.env"
if [[ ! -f "$ENV" ]]; then
    echo "Arquivo $ENV não encontrado. Copie .env.example para .env e preencha." >&2
    exit 1
fi

# Lê uma variável do .env sem executar o arquivo
ler() { grep -E "^$1=" "$ENV" | tail -1 | cut -d= -f2- | tr -d '\r'; }

DB_NAME="$(ler DB_NAME)"
DB_USER="$(ler DB_USER)"
DB_PASS="$(ler DB_PASS)"
DB_ADMIN_USER="$(ler DB_ADMIN_USER)"
DB_ADMIN_PASS="$(ler DB_ADMIN_PASS)"

for v in DB_NAME DB_USER DB_PASS DB_ADMIN_USER DB_ADMIN_PASS; do
    if [[ -z "${!v}" ]]; then echo "Variável $v vazia no .env" >&2; exit 1; fi
done
# Nomes e senhas entram em comandos SQL: aceitar só caracteres seguros
for v in DB_NAME DB_USER DB_ADMIN_USER; do
    [[ "${!v}" =~ ^[A-Za-z0-9_]+$ ]] || { echo "$v só pode ter letras, números e _" >&2; exit 1; }
done
for v in DB_PASS DB_ADMIN_PASS; do
    [[ "${!v}" =~ ^[A-Za-z0-9_.@%+=-]+$ ]] || { echo "$v tem caracteres não permitidos (use letras, números e _.@%+=-)" >&2; exit 1; }
done

echo "==> Banco: $DB_NAME"
TABELAS="$(mysql -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = '$DB_NAME'")"
if [[ "$TABELAS" -gt 0 && $RECRIAR -eq 0 ]]; then
    echo "O banco '$DB_NAME' já existe com $TABELAS tabelas/views. Nada foi alterado." >&2
    echo "Para APAGAR tudo e recriar: sudo bash $0 --recriar" >&2
    exit 1
fi

if [[ $RECRIAR -eq 1 ]]; then
    echo "==> Apagando o banco existente (--recriar)"
    mysql -e "DROP DATABASE IF EXISTS \`$DB_NAME\`"
fi

echo "==> Criando banco e usuários"
mysql <<SQL
CREATE DATABASE IF NOT EXISTS \`$DB_NAME\` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
CREATE USER IF NOT EXISTS '$DB_USER'@'localhost' IDENTIFIED BY '$DB_PASS';
ALTER USER '$DB_USER'@'localhost' IDENTIFIED BY '$DB_PASS';
CREATE USER IF NOT EXISTS '$DB_ADMIN_USER'@'localhost' IDENTIFIED BY '$DB_ADMIN_PASS';
ALTER USER '$DB_ADMIN_USER'@'localhost' IDENTIFIED BY '$DB_ADMIN_PASS';
SQL

echo "==> Carregando db/01-esquema.sql"
mysql "$DB_NAME" < "$RAIZ/db/01-esquema.sql"

if [[ $TESTE -eq 1 ]]; then
    echo "==> Carregando db/02-dados-teste.sql (dados FICTÍCIOS)"
    mysql "$DB_NAME" < "$RAIZ/db/02-dados-teste.sql"
fi

shopt -s nullglob
for f in "$RAIZ"/db/*.local.sql; do
    echo "==> Carregando $(basename "$f") (dados locais)"
    mysql "$DB_NAME" < "$f"
done

echo "==> Permissões"
mysql <<SQL
REVOKE ALL PRIVILEGES, GRANT OPTION FROM '$DB_USER'@'localhost';
GRANT SELECT ON \`$DB_NAME\`.* TO '$DB_USER'@'localhost';
GRANT INSERT, UPDATE, DELETE ON \`$DB_NAME\`.bloqueio       TO '$DB_USER'@'localhost';
GRANT INSERT, UPDATE, DELETE ON \`$DB_NAME\`.bloqueio_porta TO '$DB_USER'@'localhost';
GRANT INSERT                 ON \`$DB_NAME\`.log_acao       TO '$DB_USER'@'localhost';
GRANT UPDATE (ultimo_acesso) ON \`$DB_NAME\`.usuario        TO '$DB_USER'@'localhost';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM '$DB_ADMIN_USER'@'localhost';
GRANT ALL PRIVILEGES ON \`$DB_NAME\`.* TO '$DB_ADMIN_USER'@'localhost';
SQL

echo "==> Resumo"
mysql "$DB_NAME" -t -e "
SELECT 'sala' AS tabela, COUNT(*) AS linhas FROM sala
UNION ALL SELECT 'switch_rede', COUNT(*) FROM switch_rede
UNION ALL SELECT 'porta', COUNT(*) FROM porta
UNION ALL SELECT 'host', COUNT(*) FROM host
UNION ALL SELECT 'usuario', COUNT(*) FROM usuario
UNION ALL SELECT 'bloqueio', COUNT(*) FROM bloqueio
UNION ALL SELECT 'bloqueio_porta', COUNT(*) FROM bloqueio_porta
UNION ALL SELECT 'log_acao', COUNT(*) FROM log_acao;"
echo "Pronto. phpMyAdmin: entre com o usuário $DB_ADMIN_USER (senha no .env)."
