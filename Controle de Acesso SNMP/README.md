# Controle de Acesso à Internet via SNMP

Trabalho final da disciplina de Gerência de Redes (OGMR) — Udesc Joinville, Prof. Adriano Fiorese.
Equipe IV: Arthur e André.

O sistema bloqueia e libera o acesso à Internet das máquinas de um laboratório desligando e religando
a porta física do switch onde cada máquina está ligada, por meio de **SNMP SET** na variável
`ifAdminStatus` da MIB-II (`1.3.6.1.2.1.2.2.1.7.<ifIndex>`: `1` = up/liberada, `2` = down/bloqueada).

## Arquitetura

```
Browser (máquina autorizada)
   │  HTTP
   ▼
Apache + PHP (web/) ──── MySQL (db/)  ◄── configuração: salas, switches, portas, hosts, usuários
   │            │
   │            └── crontab (agendamentos)
   ▼                    │
Gerente SNMP em Java (gerente-snmp/, SNMP4J) ◄┘
   │  SNMP v2c SET/GET
   ▼
Switch
```

- O front end só é exibido para máquinas autorizadas (MAC cadastrado) e exige login e senha.
- Cada máquina autorizada só controla as portas da sua sala.
- Portas da máquina autorizada e portas de interconexão nunca são bloqueadas (validado no gerente SNMP).
- Todo bloqueio tem prazo; o desbloqueio é manual ou automático via crontab.

## Estrutura

| Pasta | Conteúdo |
|---|---|
| `web/` | front end PHP |
| `gerente-snmp/` | gerente SNMP em Java |
| `db/` | scripts SQL (criação e dados de teste) |
| `docs/` | enunciado, manual do administrador, manual do usuário |
| `scripts/` | utilitários (instalação, testes) |

## Configuração

Credenciais (banco etc.) ficam em `.env`, que **não** é versionado. Copie `.env.example` para `.env`
e preencha. IPs de switches, communities SNMP e mapeamentos ficam no banco de dados.

## Instalação e uso

- `docs/Manual-do-Administrador.docx`: instalação do servidor (Ubuntu 24.04, Apache, PHP 8.3, MySQL 8.0), criação do banco, cadastro de salas, switches, portas, máquinas e usuários, crontab, backup, segurança e solução de problemas.
- `docs/Manual-do-Usuario.docx`: uso da interface web (login, bloqueio e liberação imediatos, agendamentos).

Para compilar o gerente SNMP (JDK 21 ou mais novo):

```bash
bash gerente-snmp/build.sh      # gera gerente-snmp/dist/gerente-snmp.jar
gerente-snmp/gerente ajuda      # lista os comandos
```

Os testes automáticos ficam em `scripts/`:

- `testar-banco.sh`: regras e permissões do banco, rodado no servidor.
- `testar-gerente.sh`: gerente SNMP contra um agente SNMP de teste na VM.
- `testar-web.sh`: interface web de ponta a ponta, rodado a partir da máquina de desenvolvimento.
