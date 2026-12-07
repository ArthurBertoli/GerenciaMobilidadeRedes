#!/usr/bin/env bash
# Prepara o servidor para hospedar o sistema em /opt/controle-acesso.
# Rode UMA vez (precisa de sudo). Depois disso, atualizar os arquivos não
# precisa mais de sudo (scripts/enviar-para-vm.sh).
#
# Uso: sudo bash scripts/preparar-servidor-web.sh
#
# O que faz:
#  1. Cria /opt/controle-acesso, dono = quem chamou o sudo, grupo = www-data
#     (o Apache). O bit setgid faz os arquivos novos herdarem o grupo www-data.
#     Permissão 2750: o Apache lê, outros usuários da máquina não entram.
#  2. Cria o site do Apache com DocumentRoot em web/public (só essa pasta fica
#     acessível pelo navegador; o resto do projeto, inclusive o .env, não).
#  3. Desativa o site padrão do Apache e ativa o novo. O phpMyAdmin continua
#     em /phpmyadmin.

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Execute com sudo: sudo bash $0" >&2
    exit 1
fi
DONO="${SUDO_USER:-root}"
DESTINO=/opt/controle-acesso

echo "==> Criando $DESTINO (dono $DONO, grupo www-data)"
# Cada nível criado explicitamente: o install -d cria pastas intermediárias
# com dono root, o que impediria enviar arquivos sem sudo depois.
for d in "$DESTINO" "$DESTINO/web" "$DESTINO/web/public"; do
    install -d -m 2750 -o "$DONO" -g www-data "$d"
    chown "$DONO":www-data "$d"
    chmod 2750 "$d"
done

echo "==> Site do Apache"
cat > /etc/apache2/sites-available/controle-acesso.conf <<EOF
# Sistema de controle de acesso à Internet (trabalho OGMR)
<VirtualHost *:80>
    DocumentRoot $DESTINO/web/public

    <Directory $DESTINO/web/public>
        Options -Indexes
        AllowOverride None
        Require all granted
        DirectoryIndex index.php
    </Directory>

    ErrorLog \${APACHE_LOG_DIR}/controle-acesso-erro.log
    CustomLog \${APACHE_LOG_DIR}/controle-acesso-acesso.log combined
</VirtualHost>
EOF
a2dissite -q 000-default >/dev/null 2>&1 || true
a2ensite -q controle-acesso
apache2ctl configtest
systemctl reload apache2

echo
echo "Pronto: $DESTINO criado e site ativo em http://<IP-do-servidor>/"
