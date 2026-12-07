#!/usr/bin/env bash
# Agente SNMP de TESTE na própria VM: simula um switch para testar o
# gerente SNMP (GET e SET) sem precisar do laboratório.
#
# Uso: sudo bash scripts/instalar-agente-teste.sh
# (rode de novo depois de reiniciar a VM: as placas falsas somem no boot)
#
# O que faz:
#  1. Instala o agente net-snmp (snmpd).
#  2. Cria duas placas de rede FALSAS (dummy): teste0 e teste1. Elas não
#     estão ligadas a nada; desligá-las não afeta a rede da VM.
#  3. Configura o snmpd para escutar SÓ em 127.0.0.1, com:
#       community "teste-leitura": lê tudo
#       community "teste-escrita": lê tudo, mas só ESCREVE no
#         ifAdminStatus de teste0 e teste1
#     Ou seja: nem por engano um SET consegue desligar enp0s3/enp0s8.
#  4. Faz o snmpd rodar como root, porque mudar o estado de uma placa
#     de rede exige privilégio (no Ubuntu ele roda como Debian-snmp).
#     Seguro aqui porque só escuta em localhost.

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Execute com sudo: sudo bash $0" >&2
    exit 1
fi

export DEBIAN_FRONTEND=noninteractive

echo "==> Instalando o agente snmpd"
apt-get install -y snmpd >/dev/null
echo "    ok"

echo "==> Criando as placas falsas teste0 e teste1"
for d in teste0 teste1; do
    ip link show "$d" >/dev/null 2>&1 || ip link add "$d" type dummy
    ip link set "$d" up
done
I0="$(cat /sys/class/net/teste0/ifindex)"
I1="$(cat /sys/class/net/teste1/ifindex)"
echo "    teste0 = ifIndex $I0, teste1 = ifIndex $I1"

echo "==> Configurando /etc/snmp/snmpd.conf"
if [[ -f /etc/snmp/snmpd.conf && ! -f /etc/snmp/snmpd.conf.original ]]; then
    cp /etc/snmp/snmpd.conf /etc/snmp/snmpd.conf.original
fi
cat > /etc/snmp/snmpd.conf <<EOF
# Agente SNMP de TESTE (trabalho OGMR). Gerado por scripts/instalar-agente-teste.sh
# Original salvo em /etc/snmp/snmpd.conf.original
agentAddress udp:127.0.0.1:161

sysLocation VM de desenvolvimento (agente de TESTE, nao e o switch real)
sysContact  Equipe IV OGMR

# Quem é quem (só aceita pedidos vindos da própria VM)
com2sec  sec_leitura  127.0.0.1  teste-leitura
com2sec  sec_escrita  127.0.0.1  teste-escrita
group    grp_leitura  v1   sec_leitura
group    grp_leitura  v2c  sec_leitura
group    grp_escrita  v1   sec_escrita
group    grp_escrita  v2c  sec_escrita

# O que cada um vê e escreve
view     tudo           included  .1
view     so_dummies     included  .1.3.6.1.2.1.2.2.1.7.$I0
view     so_dummies     included  .1.3.6.1.2.1.2.2.1.7.$I1

#        grupo        contexto modelo nivel  prefixo leitura escrita     notificação
access   grp_leitura  ""       any    noauth exact   tudo    none        none
access   grp_escrita  ""       any    noauth exact   tudo    so_dummies  none
EOF

echo "==> Fazendo o snmpd rodar como root (necessário para mudar o estado da placa)"
EXEC_ORIGINAL="$(systemctl cat snmpd.service | grep -E '^ExecStart=/' | head -1)"
EXEC_NOVO="$(sed -E 's/ -u [^ ]+//; s/ -g [^ ]+//' <<< "$EXEC_ORIGINAL")"
mkdir -p /etc/systemd/system/snmpd.service.d
cat > /etc/systemd/system/snmpd.service.d/teste-ogmr.conf <<EOF
# Gerado por scripts/instalar-agente-teste.sh (remova este arquivo para desfazer)
[Service]
ExecStart=
$EXEC_NOVO
EOF
systemctl daemon-reload
systemctl enable snmpd >/dev/null 2>&1
systemctl restart snmpd
sleep 1
systemctl is-active snmpd

echo "==> Teste rápido"
snmpget -v2c -c teste-leitura 127.0.0.1 SNMPv2-MIB::sysLocation.0 IF-MIB::ifDescr."$I0" IF-MIB::ifAdminStatus."$I0"

echo
echo "Pronto. Placas de teste: teste0 (ifIndex $I0) e teste1 (ifIndex $I1)."
echo "Para desfazer: sudo rm /etc/systemd/system/snmpd.service.d/teste-ogmr.conf;"
echo "               sudo cp /etc/snmp/snmpd.conf.original /etc/snmp/snmpd.conf;"
echo "               sudo systemctl daemon-reload; sudo systemctl restart snmpd"
