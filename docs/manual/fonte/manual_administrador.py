"""Manual do Administrador. Gera docs/Manual-do-Administrador.docx."""
import os

from docx_util import Manual

AQUI = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(AQUI, "..", "img")
SAIDA = os.path.join(AQUI, "..", "..", "Manual-do-Administrador.docx")

m = Manual("Manual do Administrador")
m.capa("Manual do Administrador",
       "Sistema de Controle de Acesso à Internet via SNMP",
       "Instalação, banco de dados de configuração e manutenção")
m.sumario()

# ================================================================ 1
m.h1("1. Visão geral")
m.p("O sistema controla o acesso à Internet das máquinas de um laboratório **desligando e religando a porta "
    "física do switch** em que cada máquina está ligada. Isso é feito por **SNMP SET** na variável "
    "`ifAdminStatus` da MIB-II (`1.3.6.1.2.1.2.2.1.7.<ifIndex>`): o valor **2 (down)** desliga a porta "
    "(bloqueia) e o valor **1 (up)** religa (libera). O estado real da porta é lido de `ifOperStatus` "
    "(`1.3.6.1.2.1.2.2.1.8.<ifIndex>`).")
m.p("O professor usa uma página web, que só abre na **máquina autorizada** da sala (identificada pelo endereço "
    "MAC) e exige login e senha. Todo bloqueio tem prazo; a liberação no fim do prazo e os bloqueios agendados "
    "são executados pelo **crontab** do Linux.")
m.figura(os.path.join(IMG, "arquitetura.png"), 16.4, "Componentes do sistema. Servidor web, gerente SNMP, banco e crontab ficam na mesma máquina.")
m.tabela(["Componente", "Tecnologia", "Onde fica no projeto"], [
    ["Interface web", "PHP 8.3 + Apache 2.4", "`web/public/` (páginas) e `web/app/` (código incluído)"],
    ["Gerente SNMP", "Java 21 + SNMP4J 3.8.2", "`gerente-snmp/` (fonte em `src/`, bibliotecas em `lib/`)"],
    ["Banco de configuração", "MySQL 8.0", "`db/01-esquema.sql` (tabelas), `db/02-dados-teste.sql` (dados fictícios)"],
    ["Agendamento", "crontab do usuário do Apache", "`web/app/agenda.php`, `scripts/cron-executar.sh`, `scripts/agenda-cron.php`"],
    ["Utilitários", "bash", "`scripts/` (instalação, criação do banco, testes)"],
], [3.6, 4.0, 8.8], legenda="Componentes e pastas do projeto")
m.h2("1.1 Regras que o sistema garante")
m.lista([
    "A interface só aparece para uma **máquina autorizada** (MAC cadastrado); depois exige login e senha.",
    "A máquina autorizada só controla as portas **da sua própria sala**.",
    "Portas de **interconexão** (uplink para outro switch, roteador ou data center) e a porta da **máquina "
    "autorizada** **nunca** são desligadas. A verificação é feita **no gerente SNMP**, a última barreira antes do SET.",
    "Todo bloqueio tem **prazo**; a liberação é manual ou automática (crontab).",
    "Uma sala pode ter máquinas em **vários switches**, e um switch pode atender **várias salas**.",
    "Toda a configuração (switches, communities, portas, máquinas, MACs autorizados, usuários) fica **no banco**.",
])

# ================================================================ 2
m.h1("2. Instalação")
m.h2("2.1 Requisitos")
m.tabela(["Item", "Requisito"], [
    ["Servidor", "Linux Ubuntu Server 24.04 (testado), com acesso à Internet durante a instalação."],
    ["Rede do servidor", "Na **mesma rede local (camada 2)** das máquinas autorizadas: o servidor descobre o MAC do "
                         "cliente pela tabela ARP. Também precisa alcançar o IP de gerência dos switches (UDP 161)."],
    ["Switches", "Agente SNMP v2c (ou v1) ativo, com uma community de **leitura** e uma de **escrita**. "
                 "Recomendado: restringir a escrita SNMP ao IP do servidor (ACL do switch)."],
    ["Máquina autorizada", "Qualquer computador com navegador, ligado a uma porta do switch da sala."],
], [3.6, 12.8], legenda="Requisitos")
m.h2("2.2 Passo a passo")
m.p("Os comandos abaixo são executados no servidor, dentro da pasta do projeto entregue. Os que começam com "
    "`sudo` pedem a senha do administrador do Linux.")
m.passos([
    "**Instalar os pacotes** (Apache, PHP, MySQL, phpMyAdmin, Java 21, net-snmp, cron):",
])
m.codigo("sudo bash scripts/instalar-servidor.sh")
m.passos([
    "**Preparar a pasta do sistema e o site do Apache.** Cria `/opt/controle-acesso` (dono = seu usuário, "
    "grupo = `www-data`) e um site do Apache cuja raiz é `web/public`:",
], inicio=2)
m.codigo("sudo bash scripts/preparar-servidor-web.sh")
m.passos([
    "**Copiar o projeto** para `/opt/controle-acesso` e criar a pasta de execução `var/`:",
], inicio=3)
m.codigo("cp -r . /opt/controle-acesso/\ncd /opt/controle-acesso\nmkdir -p var && chmod 2770 var\nchmod +x scripts/*.sh gerente-snmp/gerente")
m.passos([
    "**Criar o arquivo de configuração** `.env` a partir do modelo e preencher as senhas (use só letras, "
    "números e `_.@%+=-`). Ele nunca vai para o Git (seção 2.3):",
], inicio=4)
m.codigo("cp .env.example .env\nnano .env\nchmod 640 .env")
m.passos([
    "**Compilar o gerente SNMP:**",
], inicio=5)
m.codigo("bash gerente-snmp/build.sh")
m.passos([
    "**Criar o banco**, os dois usuários do MySQL e as permissões. Em produção, use `--sem-teste` para não "
    "carregar os dados fictícios:",
], inicio=6)
m.codigo("sudo bash scripts/criar-banco.sh --sem-teste")
m.passos([
    "**Cadastrar** salas, switches, portas, máquinas, a máquina autorizada e os usuários (capítulo 4).",
    "**Testar:** consulte uma sala pelo gerente (`gerente-snmp/gerente status --sala <nome>`) e abra "
    "`http://<IP-do-servidor>/` na máquina autorizada.",
], inicio=7)
m.nota("dica", "O crontab do usuário do Apache é criado **automaticamente** na primeira ação feita pela interface. "
       "Não é preciso editá-lo à mão (seção 5.3).")
m.nota("atencao", "O script `scripts/instalar-agente-teste.sh` cria um agente SNMP **de teste** com placas de rede "
       "falsas, usado só no desenvolvimento. **Não** o execute no servidor de produção.")
m.h2("2.3 Arquivo de configuração (.env)")
m.tabela(["Variável", "Significado", "Exemplo"], [
    ["DB_HOST / DB_PORT", "Servidor e porta do MySQL", "`localhost` / `3306`"],
    ["DB_NAME", "Nome do banco", "`controle_acesso`"],
    ["DB_USER / DB_PASS", "Usuário da aplicação (PHP e gerente) e sua senha", "`controle_app` / (senha forte)"],
    ["DB_ADMIN_USER / DB_ADMIN_PASS", "Usuário do administrador (phpMyAdmin) e sua senha", "`controle_admin` / (senha forte)"],
    ["DB_FUSO", "Fuso horário usado nas conexões com o banco", "`-03:00` (Brasília)"],
    ["CRON_FUSO (opcional)", "Força o fuso do relógio do sistema usado no crontab", "`UTC`"],
    ["JAVA_BIN (opcional)", "Caminho do Java usado pela interface", "`/usr/bin/java`"],
], [4.6, 7.6, 4.2], legenda="Variáveis do .env")
m.p("O `.env` fica em `/opt/controle-acesso/.env`, com permissão `640` (leitura para o dono e para o grupo do "
    "Apache). As **communities SNMP não ficam no .env**: elas são cadastradas no banco, por switch.")

# ================================================================ 3
m.h1("3. Banco de dados de configuração")
m.p("O banco `controle_acesso` guarda toda a configuração e o histórico. Cada coluna tem um comentário no "
    "próprio banco, visível no phpMyAdmin (aba **Estrutura** de cada tabela).")
m.h2("3.1 Acesso pelo phpMyAdmin")
m.passos([
    "Abra `http://<IP-do-servidor>/phpmyadmin`.",
    "Entre com o usuário **controle_admin** e a senha `DB_ADMIN_PASS` do `.env`.",
    "Escolha o banco **controle_acesso**. Para executar os comandos deste manual, use a aba **SQL**.",
])
m.tabela(["Usuário MySQL", "Usado por", "Permissões"], [
    ["controle_admin", "Administrador (phpMyAdmin)", "Todas, apenas no banco `controle_acesso`."],
    ["controle_app", "Interface PHP e gerente Java", "Lê todas as tabelas; grava **só** `bloqueio`, `bloqueio_porta`, `log_acao` e a coluna `usuario.ultimo_acesso`. Não altera configuração nem apaga o log."],
], [3.4, 4.6, 8.4], legenda="Usuários do banco")
m.h2("3.2 Relação entre as tabelas")
m.codigo(
    "sala ──1:N── porta ──N:1── switch_rede\n"
    "               │\n"
    "              1:1\n"
    "               │\n"
    "              host            usuario ──1:N── bloqueio ──N:N (bloqueio_porta)── porta\n"
    "\n"
    "log_acao: registra ações (aponta para usuario, bloqueio e porta)")
m.lista([
    "Cada **porta** pertence a um **switch** e (se for de acesso) a uma **sala**. É assim que uma sala pode ter "
    "portas em vários switches e um switch pode atender várias salas.",
    "Cada **host** (máquina) está ligado a **uma** porta. A sala de uma máquina é a sala da porta dela.",
    "A **máquina autorizada** é um host com `autorizado = 1`. Ela controla a sala da porta em que está.",
])

def tabela_colunas(nome, descricao, colunas):
    m.h3(f"Tabela {nome}")
    m.p(descricao)
    m.tabela(["Coluna", "Tipo", "Significado"], colunas, [3.4, 3.6, 9.4], tam=9)

m.h2("3.3 Tabelas e colunas")
m.p("As tabelas `sala`, `switch_rede`, `porta`, `host` e `usuario` são **preenchidas pelo administrador**. "
    "As tabelas `bloqueio`, `bloqueio_porta` e `log_acao` são **preenchidas pelo sistema** e não devem ser "
    "alteradas à mão.")
tabela_colunas("sala", "Ambientes físicos (salas, laboratórios) controlados pelo sistema.", [
    ["id", "INT, automático", "Identificador interno."],
    ["nome", "VARCHAR(50), único", "Identificação da sala, por exemplo `F203`. Aparece na interface."],
    ["descricao", "VARCHAR(255), opcional", "Texto livre, por exemplo \"Laboratório de Redes\"."],
])
tabela_colunas("switch_rede", "Switches gerenciados e seus parâmetros SNMP.", [
    ["id", "INT, automático", "Identificador interno."],
    ["nome", "VARCHAR(50), único", "Nome amigável, por exemplo `sw-f2-a`."],
    ["ip", "VARCHAR(45), único", "IP de gerência do switch (endereço do agente SNMP)."],
    ["modelo", "VARCHAR(100), opcional", "Modelo/firmware (o `sysDescr` do switch), para documentação."],
    ["versao_snmp", "'1' ou '2c'", "Versão do SNMP usada com este switch. Padrão `2c`."],
    ["porta_snmp", "SMALLINT", "Porta UDP do agente SNMP. Padrão `161`."],
    ["community_leitura", "VARCHAR(64)", "Community usada nos GET (consulta de status)."],
    ["community_escrita", "VARCHAR(64)", "Community usada nos SET (bloquear/liberar). Trate como senha."],
    ["ativo", "0 ou 1", "`0` = switch desativado: o sistema recusa bloquear portas dele."],
])
tabela_colunas("porta", "Portas físicas dos switches: o mapeamento ifIndex ↔ porta ↔ sala.", [
    ["id", "INT, automático", "Identificador interno."],
    ["switch_id", "→ switch_rede.id", "Switch ao qual a porta pertence."],
    ["if_index", "INT", "**ifIndex** da porta na ifTable (MIB-II). É o número usado no OID do SET. Único por switch."],
    ["rotulo", "VARCHAR(30)", "Nome/número impresso na porta física, por exemplo `5` ou `Gi0/5`."],
    ["sala_id", "→ sala.id", "Sala atendida pela porta. Pode ficar vazio **só** em portas de interconexão."],
    ["tipo", "'acesso' ou 'interconexao'", "`acesso` = liga uma máquina. `interconexao` = uplink para switch, roteador ou data center: **nunca é desligada**."],
    ["descricao", "VARCHAR(255), opcional", "Texto livre, por exemplo \"uplink para o data center\"."],
])
tabela_colunas("host", "Máquinas e a porta em que estão ligadas.", [
    ["id", "INT, automático", "Identificador interno."],
    ["nome", "VARCHAR(100)", "Nome da máquina, por exemplo `F203-PC05`. Aparece na interface."],
    ["ip", "VARCHAR(45), único, opcional", "Endereço IP da máquina (informativo)."],
    ["mac", "CHAR(17), único", "MAC no formato `AA:BB:CC:DD:EE:FF`, **em maiúsculas e com dois-pontos** (o banco recusa outro formato)."],
    ["porta_id", "→ porta.id, único", "Porta do switch onde a máquina está ligada. Uma porta tem no máximo uma máquina."],
    ["autorizado", "0 ou 1", "`1` = **máquina autorizada** a usar a interface. A porta dela passa a ser protegida e a sala dela é a que ela controla."],
])
tabela_colunas("usuario", "Pessoas que podem fazer login na interface.", [
    ["id", "INT, automático", "Identificador interno."],
    ["login", "VARCHAR(50), único", "Nome de login."],
    ["nome", "VARCHAR(100)", "Nome completo (aparece no topo da tela)."],
    ["senha_hash", "VARCHAR(255)", "Hash gerado por `password_hash()` do PHP. **Nunca** a senha em texto (seção 4.7)."],
    ["ativo", "0 ou 1", "`0` = login desativado."],
    ["criado_em", "DATETIME", "Data de cadastro (automática)."],
    ["ultimo_acesso", "DATETIME", "Último login bem-sucedido (preenchido pelo sistema)."],
])
tabela_colunas("bloqueio (sistema)", "Cada pedido de bloqueio, sempre com prazo.", [
    ["id", "INT, automático", "Identificador do bloqueio (usado nas linhas do crontab)."],
    ["usuario_id", "→ usuario.id", "Quem pediu o bloqueio."],
    ["sala_id", "→ sala.id", "Sala da máquina autorizada que pediu."],
    ["inicio / fim", "DATETIME", "Quando as portas são desligadas e religadas. O banco exige `fim > inicio`."],
    ["estado", "texto", "`agendado` (aguardando o início), `ativo` (portas desligadas), `concluido` (liberado), `cancelado` (cancelado antes de começar) ou `erro` (algum SET falhou; detalhes no log)."],
    ["liberado_em", "DATETIME", "Quando foi efetivamente liberado."],
    ["criado_em / observacao", "", "Data do pedido e tipo (imediato/agendado, sala inteira)."],
])
tabela_colunas("bloqueio_porta (sistema)", "Quais portas cada bloqueio desliga (uma máquina, várias ou a sala inteira).", [
    ["bloqueio_id", "→ bloqueio.id", "Bloqueio."],
    ["porta_id", "→ porta.id", "Porta incluída no bloqueio. Uma liberação manual retira a porta dos bloqueios ativos."],
])
tabela_colunas("log_acao (sistema)", "Histórico de tudo o que o sistema faz.", [
    ["id / quando", "", "Identificador e data/hora (com milissegundos)."],
    ["origem", "'web', 'cron' ou 'gerente'", "Quem gerou: interface web, crontab ou o gerente chamado à mão."],
    ["acao", "texto", "`bloquear`, `liberar`, `recusado`, `agendar`, `cancelar`, `login`, `login_falhou`, `logout`, `acesso_negado`."],
    ["sucesso", "0 ou 1", "`1` = deu certo; `0` = falhou ou foi recusado."],
    ["mensagem", "texto", "Detalhes, por exemplo `ifAdminStatus.5 = down(2)` ou o motivo da recusa/erro."],
    ["usuario_id, bloqueio_id, porta_id", "", "Usuário, bloqueio e porta envolvidos, quando houver."],
    ["switch_ip, if_index", "", "Cópia do switch e do ifIndex no momento da ação (o histórico continua legível se o cadastro mudar)."],
    ["ip_cliente", "texto", "IP de quem fez a requisição web."],
])
m.h2("3.4 Visões (views)")
m.tabela(["View", "Para que serve"], [
    ["v_porta_protegida", "Diz, para cada porta, se ela é **protegida** (`protegida = 1`) e o **motivo**: porta de interconexão ou porta de máquina autorizada. O gerente SNMP consulta esta view **antes de todo SET**."],
    ["v_maquina", "Lista cada máquina com sala, switch, porta, ifIndex e se é protegida (sem as communities). É o que a tela principal mostra."],
], [4.0, 12.4], legenda="Views do banco")
m.h2("3.5 Regras verificadas pelo próprio banco")
m.lista([
    "MAC só no formato `AA:BB:CC:DD:EE:FF` (maiúsculas).",
    "Porta de acesso precisa ter sala; máquina autorizada precisa ter porta.",
    "Um mesmo ifIndex não se repete no mesmo switch; uma porta tem no máximo uma máquina.",
    "Bloqueio com `fim` anterior ao `inicio` é recusado.",
    "Não é possível apagar uma sala, switch ou porta que ainda tem registros ligados a ela (chaves estrangeiras).",
])

# ================================================================ 4
m.h1("4. Procedimentos de manutenção")
m.p("Os exemplos usam nomes e endereços **fictícios**; troque pelos reais. Execute-os na aba **SQL** do "
    "phpMyAdmin (banco `controle_acesso`, usuário `controle_admin`). Também é possível usar as telas de "
    "inserção/edição do phpMyAdmin com os mesmos valores.")
m.nota("importante", "Antes de mexer em portas ou switches de uma sala, confira se não há **bloqueio ativo** "
       "nela (lista \"Bloqueios ativos e agendados\" da interface) e libere-os, se preciso.")

m.h2("4.1 Cadastrar uma nova sala")
m.codigo("INSERT INTO sala (nome, descricao)\nVALUES ('F204', 'Laboratório de Programação');")
m.p("Depois cadastre as portas da sala (4.3), as máquinas (4.4) e a máquina autorizada (4.6).")

m.h2("4.2 Cadastrar um switch")
m.codigo("INSERT INTO switch_rede\n"
         "       (nome, ip, modelo, versao_snmp, porta_snmp, community_leitura, community_escrita)\n"
         "VALUES ('sw-f2-b', '10.0.0.3', 'modelo do switch', '2c', 161,\n"
         "        'community-leitura', 'community-escrita');")
m.p("Para descobrir o **ifIndex** de cada porta física, liste as portas pelo gerente (só leitura):")
m.codigo("/opt/controle-acesso/gerente-snmp/gerente portas 10.0.0.3 -c community-leitura")
m.p("A saída mostra `ifIndex`, `ifDescr` (nome da porta) e os status. **Confirme no mundo físico** antes de "
    "cadastrar: tire o cabo de uma máquina e veja o `ifOperStatus` daquele ifIndex mudar para `down`:")
m.codigo("/opt/controle-acesso/gerente-snmp/gerente status 10.0.0.3 5 -c community-leitura")

m.h2("4.3 Cadastrar portas")
m.p("Cadastre **todas** as portas de interconexão (uplinks) como `interconexao`, para que nunca sejam desligadas, "
    "e as portas das máquinas como `acesso`, com a sala:")
m.codigo("SET @sw   = (SELECT id FROM switch_rede WHERE nome = 'sw-f2-b');\n"
         "SET @sala = (SELECT id FROM sala WHERE nome = 'F204');\n"
         "INSERT INTO porta (switch_id, if_index, rotulo, sala_id, tipo, descricao) VALUES\n"
         " (@sw, 1, '1', NULL,  'interconexao', 'uplink para o data center'),\n"
         " (@sw, 5, '5', @sala, 'acesso', NULL),\n"
         " (@sw, 6, '6', @sala, 'acesso', NULL);")
m.nota("atencao", "Um uplink cadastrado por engano como `acesso` poderia ser desligado e derrubar a sala. Confira "
       "o tipo de cada porta que liga o switch a outro equipamento.")

m.h2("4.4 Cadastrar uma máquina (host)")
m.codigo("INSERT INTO host (nome, ip, mac, porta_id, autorizado)\n"
         "SELECT 'F204-PC05', '10.0.4.105', 'AA:BB:CC:DD:EE:05', p.id, 0\n"
         "  FROM porta p JOIN switch_rede s ON s.id = p.switch_id\n"
         " WHERE s.nome = 'sw-f2-b' AND p.if_index = 5;")
m.p("O MAC vai **em maiúsculas e com dois-pontos**. No Windows, o comando `ipconfig /all` mostra o \"Endereço "
    "Físico\" com hífens (`AA-BB-...`): troque os hífens por dois-pontos. No Linux, use `ip link`.")

m.h2("4.5 Substituir ou mover uma máquina")
m.p("**Máquina trocada na mesma porta** (computador novo): atualize nome, MAC e IP.")
m.codigo("UPDATE host SET nome = 'F204-PC05', mac = 'AA:BB:CC:DD:EE:99', ip = '10.0.4.105'\n WHERE nome = 'F204-PC05';")
m.p("**Máquina mudou de porta**: aponte para a porta nova (ela precisa estar cadastrada e livre).")
m.codigo("UPDATE host\n"
         "   SET porta_id = (SELECT p.id FROM porta p\n"
         "                     JOIN switch_rede s ON s.id = p.switch_id\n"
         "                    WHERE s.nome = 'sw-f2-b' AND p.if_index = 6)\n"
         " WHERE nome = 'F204-PC05';")
m.p("**Máquina retirada da sala**:")
m.codigo("DELETE FROM host WHERE nome = 'F204-PC05';")

m.h2("4.6 Máquina autorizada: cadastrar, trocar e ter mais de uma")
m.p("A máquina autorizada é um host com `autorizado = 1`. Ela pode abrir a interface e controla **a sala da "
    "porta em que está**. A porta dela passa a ser **protegida automaticamente**.")
m.p("**Cadastrar** (o computador do professor na porta 2):")
m.codigo("INSERT INTO host (nome, ip, mac, porta_id, autorizado)\n"
         "SELECT 'F204-PROF', '10.0.4.100', 'AA:BB:CC:DD:EE:01', p.id, 1\n"
         "  FROM porta p JOIN switch_rede s ON s.id = p.switch_id\n"
         " WHERE s.nome = 'sw-f2-b' AND p.if_index = 2;")
m.p("**Trocar a máquina autorizada** (o computador do professor foi substituído): **altere o MAC** cadastrado. "
    "Sem isso, a nova máquina recebe \"Acesso não autorizado\".")
m.codigo("UPDATE host SET mac = 'AA:BB:CC:DD:EE:77' WHERE nome = 'F204-PROF';")
m.nota("dica", "Não sabe o MAC da máquina nova? Abra o sistema nela uma vez (vai aparecer \"Acesso não "
       "autorizado\") e consulte o log: a mensagem mostra o IP e o **MAC visto pelo servidor**.")
m.codigo("SELECT quando, ip_cliente, mensagem FROM log_acao\n WHERE acao = 'acesso_negado' ORDER BY id DESC LIMIT 5;")
m.p("**Mais de uma máquina autorizada**: basta marcar `autorizado = 1` em outros hosts. Cada uma controla a sala "
    "da sua porta (pode haver duas na mesma sala). **Retirar a autorização**:")
m.codigo("UPDATE host SET autorizado = 0 WHERE nome = 'F204-PROF';")

m.h2("4.7 Usuários (login e senha)")
m.p("A senha é guardada como **hash** (`password_hash` do PHP). Gere o hash no servidor; o comando lê a senha "
    "digitada sem que ela fique no histórico do terminal:")
m.codigo("php -r 'echo password_hash(trim(fgets(STDIN)), PASSWORD_DEFAULT), PHP_EOL;'")
m.p("Digite a senha, tecle Enter e copie o resultado (começa com `$2y$`). Depois:")
m.codigo("-- novo usuário\nINSERT INTO usuario (login, nome, senha_hash)\nVALUES ('fiorese', 'Adriano Fiorese', '<hash gerado>');\n\n"
         "-- trocar a senha\nUPDATE usuario SET senha_hash = '<novo hash>' WHERE login = 'fiorese';\n\n"
         "-- desativar (sem apagar o histórico)\nUPDATE usuario SET ativo = 0 WHERE login = 'fiorese';")
m.p("Os usuários não são ligados a uma sala: a sala vem sempre da máquina autorizada em que o login é feito.")

m.h2("4.8 Substituir o switch de uma sala")
m.passos([
    "Libere os bloqueios ativos da sala (interface ou `gerente liberar --sala <nome>`).",
    "**Mesmo IP de gerência no switch novo:** atualize o cadastro existente (modelo e communities) e confira o "
    "ifIndex de cada porta com `gerente portas` (modelos diferentes numeram as portas de forma diferente). "
    "Corrija com `UPDATE porta SET if_index = ... WHERE id = ...`.",
    "**IP novo:** cadastre o switch novo (4.2) e as portas dele (4.3).",
    "Mova cada máquina para a porta nova (`UPDATE host SET porta_id = ...`, seção 4.5).",
    "Desative o switch antigo, preservando o histórico:",
])
m.codigo("UPDATE switch_rede SET ativo = 0 WHERE nome = 'sw-f2-antigo';")
m.passos(["Teste: `gerente status --sala <nome>` deve mostrar todas as máquinas da sala com status."], inicio=6)

m.h2("4.9 Sala atendida por mais de um switch / switch com várias salas")
m.p("Não há configuração especial: basta cadastrar as portas de cada switch com a `sala_id` correta. Para conferir:")
m.codigo("SELECT sala_nome, switch_nome, COUNT(*) AS maquinas\n  FROM v_maquina GROUP BY sala_nome, switch_nome ORDER BY sala_nome;")

# ================================================================ 5
m.h1("5. Operação")
m.h2("5.1 Gerente SNMP pela linha de comando")
m.p("O gerente é o programa que a interface e o crontab chamam. O administrador também pode usá-lo diretamente "
    "(em `/opt/controle-acesso`):")
m.tabela(["Comando", "O que faz"], [
    ["`gerente-snmp/gerente status --sala F204`", "Status de todas as máquinas da sala (lê o switch)."],
    ["`gerente-snmp/gerente status --host F204-PC05`", "Status de uma máquina (por nome, IP, MAC ou id)."],
    ["`gerente-snmp/gerente bloquear --host F204-PC05`", "Desliga a porta da máquina. Recusa portas protegidas e grava no log."],
    ["`gerente-snmp/gerente liberar --sala F204`", "Religa as portas da sala."],
    ["`gerente-snmp/gerente liberar --bloqueio 42`", "Encerra o bloqueio 42 (o mesmo que o crontab faz no fim do prazo)."],
    ["`gerente-snmp/gerente portas <ip> -c <community>`", "Lista as portas de um switch (para descobrir ifIndex)."],
    ["`gerente-snmp/gerente ajuda`", "Mostra todas as opções."],
], [7.6, 8.8], legenda="Comandos do gerente", tam=8.5)
m.p("Códigos de saída: `0` ok, `1` erro de SNMP/rede/banco, `2` uso incorreto, `3` recusado (porta protegida), "
    "`4` não encontrado no cadastro. A opção `--json` produz a saída lida pela interface.")
m.nota("atencao", "O modo direto (`--sem-banco`) envia SET **sem** verificar portas protegidas e **sem** gravar "
       "log. Use apenas em testes, conferindo o ifIndex duas vezes.")
m.h2("5.2 Registros (log)")
m.tabela(["Onde", "O que tem"], [
    ["Tabela `log_acao`", "Todas as ações: bloqueios, liberações, recusas, agendamentos, logins e acessos negados."],
    ["`/opt/controle-acesso/var/cron.log`", "Execuções do crontab (início/fim de bloqueios e faxina)."],
    ["`/opt/controle-acesso/var/crontab-gerado.txt`", "Cópia legível das linhas atuais do crontab (com o fuso usado)."],
    ["`/var/log/apache2/controle-acesso-erro.log`", "Erros da interface web (PHP)."],
], [6.4, 10.0], legenda="Onde encontrar os registros")
m.p("Consultas úteis no phpMyAdmin:")
m.codigo("-- últimas 50 ações\nSELECT quando, origem, acao, sucesso, mensagem FROM log_acao ORDER BY id DESC LIMIT 50;\n\n"
         "-- falhas e recusas de hoje\nSELECT quando, origem, acao, mensagem FROM log_acao\n WHERE sucesso = 0 AND quando >= CURDATE() ORDER BY id DESC;\n\n"
         "-- bloqueios em vigor\nSELECT id, sala_id, inicio, fim, estado FROM bloqueio\n WHERE estado IN ('agendado', 'ativo', 'erro');")
m.h2("5.3 Agendamento (crontab)")
m.p("O crontab do usuário do Apache (`www-data`) é **regravado automaticamente** pelo sistema a partir do banco, "
    "sempre que algo muda. Para cada bloqueio agendado há uma linha para bloquear no início e outra para liberar "
    "no fim; para cada bloqueio ativo, uma linha para liberar no fim. Depois de executada, a linha é removida. "
    "Há ainda uma linha fixa de **faxina** a cada 10 minutos, que executa o que tenha ficado atrasado (por exemplo, "
    "se o servidor estava desligado na hora de liberar).")
m.lista([
    "Ver as linhas atuais: `cat /opt/controle-acesso/var/crontab-gerado.txt` (ou `sudo crontab -l -u www-data`).",
    "O crontab usa o relógio do sistema. Se o servidor estiver em UTC, os horários são convertidos automaticamente.",
    "O serviço `cron` precisa estar ativo: `systemctl status cron`.",
])
m.h2("5.4 Cópia de segurança do banco")
m.codigo("# gerar a cópia\nsudo mysqldump controle_acesso > backup-controle-acesso-$(date +%F).sql\n\n"
         "# restaurar\nsudo mysql controle_acesso < backup-controle-acesso-AAAA-MM-DD.sql")
m.p("Guarde a cópia fora do servidor. Ela contém as communities SNMP e os hashes de senha: trate como "
    "informação confidencial.")
m.h2("5.5 Testes automáticos")
m.tabela(["Script", "O que testa"], [
    ["`bash scripts/testar-banco.sh`", "Regras e permissões do banco (27 verificações). Não precisa de sudo."],
    ["`bash scripts/testar-gerente.sh`", "Gerente com banco (24 verificações). Exige o agente SNMP de teste (só desenvolvimento)."],
    ["`bash scripts/testar-web.sh`", "Interface de ponta a ponta (45 verificações), no ambiente de desenvolvimento."],
], [6.0, 10.4], legenda="Scripts de teste")

# ================================================================ 6
m.h1("6. Segurança", nova_pagina=False)
m.lista([
    "Só a máquina autorizada vê a interface: o servidor descobre o MAC pelo IP da conexão (tabela ARP), sem "
    "confiar em dados enviados pelo navegador.",
    "Senhas de usuário guardadas como hash (`password_hash`); a senha nunca é gravada nem registrada no log.",
    "Sessão presa à máquina (MAC e IP), expira após 30 minutos sem uso; formulários com token CSRF.",
    "O PHP chama o gerente sem passar por shell (lista de argumentos): nenhum texto do usuário vira comando.",
    "O usuário MySQL da aplicação não altera a configuração nem apaga o log.",
    "O `.env` e o código em `web/app` não são acessíveis pelo navegador (o Apache só serve `web/public`).",
    "As communities SNMP v2c trafegam em texto puro: restrinja no switch quem pode fazer SET (ACL para o IP do "
    "servidor) e não reutilize a community de escrita em outros equipamentos.",
])

# ================================================================ 7
m.h1("7. Solução de problemas")
m.tabela(["Problema", "Causa provável", "O que fazer"], [
    ["\"Acesso não autorizado\" na máquina do professor", "MAC não cadastrado/trocado, ou a máquina está em outra rede (o ARP mostra o MAC do roteador).",
     "Ver o MAC no log (`acao = 'acesso_negado'`) e corrigir `host.mac` (4.6). Confirmar que servidor e máquina estão na mesma rede local."],
    ["Status \"Switch sem resposta\"", "IP ou community de leitura errados, SNMP desligado no switch, rede.",
     "`gerente status <ip> <ifIndex> -c <community>` e `ping` no IP do switch. Corrigir `switch_rede`."],
    ["Bloqueio falha com \"No access\" ou \"notWritable\"", "Community de escrita errada, só de leitura ou bloqueada por ACL.",
     "Conferir `community_escrita` e a configuração SNMP do switch."],
    ["Status \"Erro na consulta\" em uma máquina", "ifIndex cadastrado não existe no switch.",
     "`gerente portas <ip> -c <community>` e corrigir `porta.if_index`."],
    ["Máquina \"bloqueada\" continua navegando", "Porta errada no cadastro (ifIndex de outra porta).",
     "Refazer o teste do cabo (4.2) e corrigir a porta do host."],
    ["Bloqueio não foi liberado no horário", "Serviço cron parado ou servidor desligado.",
     "`systemctl status cron`; ver `var/cron.log`. A faxina libera em até 10 min; ou liberar pela interface."],
    ["Página com \"Erro interno\"", "MySQL parado, `.env` ilegível ou erro de PHP.",
     "`systemctl status mysql apache2`; permissões do `.env` (640, grupo www-data); ver o log de erro do Apache."],
    ["\"sem contato com o servidor\" na tela", "Rede entre a máquina e o servidor, ou servidor sobrecarregado.",
     "Verificar a rede; a página tenta de novo sozinha."],
], [4.2, 5.4, 6.8], legenda="Problemas comuns", tam=8.5)

m.salvar(SAIDA)
print("gerado:", os.path.normpath(SAIDA))
