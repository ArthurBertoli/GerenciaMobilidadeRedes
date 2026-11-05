#!/usr/bin/env bash
# Instala as dependências do servidor do sistema de controle de acesso
# (Apache + PHP, MySQL, phpMyAdmin, JDK, net-snmp, cron) em Ubuntu 24.04.
#
# Uso:  sudo bash instalar-servidor.sh [arquivo-chave-publica-ssh]
#
# O parâmetro opcional é uma chave pública SSH a ser autorizada para o
# usuário que chamou o sudo (acesso sem senha a partir da máquina de
# desenvolvimento). O script pode ser executado mais de uma vez.
#
# NÃO cria banco, usuários do MySQL nem senhas: isso fica para o script
# de criação do banco (db/).

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Execute com sudo: sudo bash $0 [chave.pub]" >&2
    exit 1
fi

export DEBIAN_FRONTEND=noninteractive

passo() { echo; echo "==> $*"; }

passo "Atualizando a lista de pacotes"
apt-get update

# Se já houver MariaDB (ex.: instalado com o NetXMS), usa ele: é compatível
# com MySQL e os dois pacotes conflitam entre si.
if dpkg -s mariadb-server >/dev/null 2>&1; then
    SERVIDOR_BD=mariadb-server
    echo "MariaDB já instalado: será usado no lugar do mysql-server."
else
    SERVIDOR_BD=mysql-server
fi

passo "Instalando Apache, PHP, $SERVIDOR_BD, JDK, net-snmp e utilitários"
apt-get install -y \
    apache2 \
    php libapache2-mod-php php-cli php-mysql php-mbstring php-xml \
    "$SERVIDOR_BD" \
    openjdk-21-jdk-headless \
    snmp \
    cron \
    openssh-server \
    git curl unzip net-tools

passo "Instalando phpMyAdmin (sem banco de configuração próprio)"
debconf-set-selections <<'EOF'
phpmyadmin phpmyadmin/dbconfig-install boolean false
phpmyadmin phpmyadmin/reconfigure-webserver multiselect apache2
EOF
apt-get install -y phpmyadmin

passo "MIBs para o net-snmp (nomes como IF-MIB::ifAdminStatus)"
# snmp-mibs-downloader fica no repositório multiverse; se não estiver
# habilitado, seguimos sem ele (os OIDs numéricos funcionam do mesmo jeito).
if apt-get install -y snmp-mibs-downloader; then
    # Por padrão o Ubuntu desativa o carregamento das MIBs com a linha "mibs :"
    sed -i 's/^mibs :/# mibs :/' /etc/snmp/snmp.conf
else
    echo "AVISO: snmp-mibs-downloader indisponível; use OIDs numéricos."
fi

passo "Habilitando e iniciando os serviços"
for s in apache2 mysql mariadb cron ssh; do
    if systemctl list-unit-files "$s.service" >/dev/null 2>&1 \
       && systemctl list-unit-files "$s.service" | grep -q "^$s.service"; then
        systemctl enable --now "$s" || echo "AVISO: falha ao iniciar $s"
    fi
done

if [[ $# -ge 1 && -f "$1" ]]; then
    passo "Autorizando a chave SSH $1 para o usuário ${SUDO_USER:-root}"
    USUARIO="${SUDO_USER:-root}"
    HOME_USUARIO="$(getent passwd "$USUARIO" | cut -d: -f6)"
    install -d -m 700 -o "$USUARIO" -g "$USUARIO" "$HOME_USUARIO/.ssh"
    touch "$HOME_USUARIO/.ssh/authorized_keys"
    if ! grep -qxF "$(cat "$1")" "$HOME_USUARIO/.ssh/authorized_keys"; then
        cat "$1" >> "$HOME_USUARIO/.ssh/authorized_keys"
    fi
    chown "$USUARIO:$USUARIO" "$HOME_USUARIO/.ssh/authorized_keys"
    chmod 600 "$HOME_USUARIO/.ssh/authorized_keys"
fi

passo "Resumo"
echo "Apache : $(apache2 -v | head -1)"
echo "PHP    : $(php -v | head -1)"
echo "BD     : $(mysql --version)"
echo "Java   : $(java -version 2>&1 | head -1)"
echo "SNMP   : $(snmpget --version 2>&1 | head -1)"
echo
for s in apache2 mysql mariadb cron ssh; do
    estado="$(systemctl is-active "$s" 2>/dev/null || true)"
    if [[ -n "$estado" && "$estado" != "inactive" ]]; then
        echo "serviço $s: $estado"
    fi
done
echo
echo "Portas em escuta (80 = Apache, 3306 = MySQL, 22 = SSH):"
ss -tlnp | grep -E ':(80|3306|22)\s' || true
echo
echo "IPs da máquina:"
ip -4 -brief addr show | grep -v '^lo' || true
echo
echo "phpMyAdmin: http://<IP-da-VM>/phpmyadmin"
