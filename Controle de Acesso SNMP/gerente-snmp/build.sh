#!/usr/bin/env bash
# Compila o gerente SNMP e gera dist/gerente-snmp.jar.
# Requer JDK 21 ou mais novo (compila para Java 21, a versão do servidor).
# Uso: bash gerente-snmp/build.sh
set -euo pipefail
cd "$(dirname "$0")"

LIB=lib/snmp4j-3.8.2.jar
# Driver JDBC do MySQL: só é necessário para EXECUTAR (o código usa a API java.sql)
DRIVER=lib/mysql-connector-j-8.4.0.jar
rm -rf build dist
mkdir -p build/classes dist

echo "==> Compilando"
javac --release 21 -encoding UTF-8 -Xlint:all -Werror \
      -cp "$LIB" -d build/classes $(find src -name '*.java')

if [[ ! -f "$DRIVER" ]]; then
    echo "AVISO: $DRIVER não encontrado; o modo com banco não vai funcionar até ele estar em lib/."
fi

echo "==> Empacotando dist/gerente-snmp.jar"
# Class-Path é relativo ao jar: dist/../lib/...
printf 'Main-Class: br.udesc.ogmr.gerente.GerenteSnmp\nClass-Path: ../%s ../%s\n' "$LIB" "$DRIVER" > build/MANIFEST.MF
jar --create --file dist/gerente-snmp.jar --manifest build/MANIFEST.MF -C build/classes .

echo "Pronto. Execute: gerente-snmp/gerente ajuda"
