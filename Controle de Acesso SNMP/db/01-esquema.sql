-- =====================================================================
-- Controle de Acesso à Internet via SNMP: esquema do banco de dados
-- MySQL 8.0, InnoDB, utf8mb4
--
-- Carregado por scripts/criar-banco.sh dentro do banco já criado
-- (o nome do banco vem do .env). ATENÇÃO: apaga e recria as tabelas.
--
-- Regras do sistema refletidas aqui:
--  * Tudo que é configuração (switches, communities, portas, hosts,
--    MACs autorizados, usuários) fica neste banco (regra 8).
--  * Portas protegidas (uplink e máquina autorizada) são definidas na
--    view v_porta_protegida, consultada pelo gerente SNMP antes de
--    qualquer SET (regra 3).
-- =====================================================================

SET NAMES utf8mb4;

DROP VIEW IF EXISTS v_maquina;
DROP VIEW IF EXISTS v_porta_protegida;
DROP TABLE IF EXISTS log_acao;
DROP TABLE IF EXISTS bloqueio_porta;
DROP TABLE IF EXISTS bloqueio;
DROP TABLE IF EXISTS usuario;
DROP TABLE IF EXISTS host;
DROP TABLE IF EXISTS porta;
DROP TABLE IF EXISTS switch_rede;
DROP TABLE IF EXISTS sala;

-- ---------------------------------------------------------------------
-- sala: ambiente físico cujas máquinas são controladas
-- ---------------------------------------------------------------------
CREATE TABLE sala (
    id          INT UNSIGNED  NOT NULL AUTO_INCREMENT COMMENT 'Identificador interno',
    nome        VARCHAR(50)   NOT NULL COMMENT 'Identificação da sala, ex.: F203',
    descricao   VARCHAR(255)  NULL     COMMENT 'Texto livre, ex.: Laboratório de Redes',
    PRIMARY KEY (id),
    UNIQUE KEY uq_sala_nome (nome)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Salas (ambientes físicos) controladas pelo sistema';

-- ---------------------------------------------------------------------
-- switch_rede: switches gerenciados via SNMP
-- ---------------------------------------------------------------------
CREATE TABLE switch_rede (
    id                 INT UNSIGNED       NOT NULL AUTO_INCREMENT COMMENT 'Identificador interno',
    nome               VARCHAR(50)        NOT NULL COMMENT 'Nome amigável, ex.: sw-f2-a',
    ip                 VARCHAR(45)        NOT NULL COMMENT 'IP de gerência do switch (agente SNMP)',
    modelo             VARCHAR(100)       NULL     COMMENT 'Modelo/firmware (sysDescr), para documentação',
    versao_snmp        ENUM('1','2c')     NOT NULL DEFAULT '2c' COMMENT 'Versão do SNMP usada com este switch',
    porta_snmp         SMALLINT UNSIGNED  NOT NULL DEFAULT 161  COMMENT 'Porta UDP do agente SNMP',
    community_leitura  VARCHAR(64)        NOT NULL COMMENT 'Community para GET (consultar status)',
    community_escrita  VARCHAR(64)        NOT NULL COMMENT 'Community para SET (bloquear/liberar)',
    ativo              TINYINT(1)         NOT NULL DEFAULT 1 COMMENT '0 = switch desativado (ignorado pelo sistema)',
    PRIMARY KEY (id),
    UNIQUE KEY uq_switch_nome (nome),
    UNIQUE KEY uq_switch_ip (ip)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Switches gerenciados e seus parâmetros SNMP';

-- ---------------------------------------------------------------------
-- porta: porta física de um switch (identificada pelo ifIndex)
--   tipo 'acesso'       = liga uma máquina; pertence a uma sala
--   tipo 'interconexao' = uplink para switch/roteador/data center;
--                         NUNCA pode ser bloqueada
-- Uma sala pode ter portas em vários switches e um switch pode ter
-- portas de várias salas (regra 7).
-- ---------------------------------------------------------------------
CREATE TABLE porta (
    id         INT UNSIGNED                    NOT NULL AUTO_INCREMENT COMMENT 'Identificador interno',
    switch_id  INT UNSIGNED                    NOT NULL COMMENT 'Switch ao qual a porta pertence',
    if_index   INT UNSIGNED                    NOT NULL COMMENT 'ifIndex da porta na ifTable (MIB-II); usado no OID do SET',
    rotulo     VARCHAR(30)                     NOT NULL COMMENT 'Nome/número impresso na porta física, ex.: 5 ou Gi0/5',
    sala_id    INT UNSIGNED                    NULL     COMMENT 'Sala atendida pela porta; vazio só em portas de interconexão',
    tipo       ENUM('acesso','interconexao')   NOT NULL DEFAULT 'acesso' COMMENT 'acesso = máquina; interconexao = uplink (protegida)',
    descricao  VARCHAR(255)                    NULL     COMMENT 'Texto livre, ex.: uplink para o data center',
    PRIMARY KEY (id),
    UNIQUE KEY uq_porta_switch_ifindex (switch_id, if_index),
    KEY idx_porta_sala (sala_id),
    CONSTRAINT fk_porta_switch FOREIGN KEY (switch_id) REFERENCES switch_rede (id),
    CONSTRAINT fk_porta_sala   FOREIGN KEY (sala_id)   REFERENCES sala (id),
    CONSTRAINT ck_porta_acesso_tem_sala CHECK (tipo = 'interconexao' OR sala_id IS NOT NULL)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Portas físicas dos switches (mapeamento ifIndex ↔ porta ↔ sala)';

-- ---------------------------------------------------------------------
-- host: máquina ligada a uma porta de acesso
--   autorizado = 1 -> máquina que pode abrir a interface web (do
--   professor); a porta dela fica protegida e a sala dela define
--   quais portas ela controla (regras 1, 2 e 3).
-- ---------------------------------------------------------------------
CREATE TABLE host (
    id          INT UNSIGNED  NOT NULL AUTO_INCREMENT COMMENT 'Identificador interno',
    nome        VARCHAR(100)  NOT NULL COMMENT 'Nome da máquina, ex.: F203-PC05',
    ip          VARCHAR(45)   NULL     COMMENT 'Endereço IP da máquina',
    mac         CHAR(17)      NOT NULL COMMENT 'MAC no formato AA:BB:CC:DD:EE:FF (maiúsculas)',
    porta_id    INT UNSIGNED  NULL     COMMENT 'Porta do switch onde a máquina está ligada',
    autorizado  TINYINT(1)    NOT NULL DEFAULT 0 COMMENT '1 = máquina autorizada a usar a interface web',
    PRIMARY KEY (id),
    UNIQUE KEY uq_host_mac (mac),
    UNIQUE KEY uq_host_ip (ip),
    UNIQUE KEY uq_host_porta (porta_id),
    CONSTRAINT fk_host_porta FOREIGN KEY (porta_id) REFERENCES porta (id),
    CONSTRAINT ck_host_mac_formato CHECK (REGEXP_LIKE(mac, '^([0-9A-F]{2}:){5}[0-9A-F]{2}$', 'c')),
    CONSTRAINT ck_host_autorizado_tem_porta CHECK (autorizado = 0 OR porta_id IS NOT NULL)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Máquinas (hosts) e a porta em que estão ligadas';

-- ---------------------------------------------------------------------
-- usuario: quem pode fazer login na interface web
--   A sala controlada NÃO vem do usuário, e sim da máquina autorizada
--   de onde o acesso parte (regra 2).
-- ---------------------------------------------------------------------
CREATE TABLE usuario (
    id             INT UNSIGNED  NOT NULL AUTO_INCREMENT COMMENT 'Identificador interno',
    login          VARCHAR(50)   NOT NULL COMMENT 'Nome de login',
    nome           VARCHAR(100)  NOT NULL COMMENT 'Nome completo',
    senha_hash     VARCHAR(255)  NOT NULL COMMENT 'Hash gerado por password_hash() do PHP (nunca a senha)',
    ativo          TINYINT(1)    NOT NULL DEFAULT 1 COMMENT '0 = login desativado',
    criado_em      DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Data de cadastro',
    ultimo_acesso  DATETIME      NULL     COMMENT 'Último login bem-sucedido',
    PRIMARY KEY (id),
    UNIQUE KEY uq_usuario_login (login)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Usuários da interface web';

-- ---------------------------------------------------------------------
-- bloqueio: um pedido de bloqueio com prazo (regra 4)
--   agendado  -> aguardando o horário de início (entrada no crontab)
--   ativo     -> portas desligadas; aguardando o fim
--   concluido -> portas religadas (no fim do prazo ou manualmente)
--   cancelado -> cancelado antes de começar
--   erro      -> algum SET falhou (detalhes em log_acao)
-- ---------------------------------------------------------------------
CREATE TABLE bloqueio (
    id           INT UNSIGNED  NOT NULL AUTO_INCREMENT COMMENT 'Identificador do bloqueio (usado nas entradas do crontab)',
    usuario_id   INT UNSIGNED  NOT NULL COMMENT 'Quem pediu o bloqueio',
    sala_id      INT UNSIGNED  NOT NULL COMMENT 'Sala da máquina autorizada que pediu',
    inicio       DATETIME      NOT NULL COMMENT 'Quando as portas são desligadas',
    fim          DATETIME      NOT NULL COMMENT 'Quando as portas são religadas automaticamente',
    estado       ENUM('agendado','ativo','concluido','cancelado','erro') NOT NULL DEFAULT 'agendado' COMMENT 'Situação atual',
    liberado_em  DATETIME      NULL     COMMENT 'Quando foi efetivamente liberado (fim do prazo ou manual)',
    criado_em    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Quando o pedido foi feito',
    observacao   VARCHAR(255)  NULL     COMMENT 'Texto livre',
    PRIMARY KEY (id),
    KEY idx_bloqueio_estado_fim (estado, fim),
    CONSTRAINT fk_bloqueio_usuario FOREIGN KEY (usuario_id) REFERENCES usuario (id),
    CONSTRAINT fk_bloqueio_sala    FOREIGN KEY (sala_id)    REFERENCES sala (id),
    CONSTRAINT ck_bloqueio_prazo CHECK (fim > inicio)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Bloqueios imediatos ou agendados, sempre com prazo';

-- ---------------------------------------------------------------------
-- bloqueio_porta: quais portas cada bloqueio afeta
--   (uma máquina, várias selecionadas ou a sala inteira: regra 5)
-- ---------------------------------------------------------------------
CREATE TABLE bloqueio_porta (
    bloqueio_id  INT UNSIGNED  NOT NULL COMMENT 'Bloqueio',
    porta_id     INT UNSIGNED  NOT NULL COMMENT 'Porta afetada',
    PRIMARY KEY (bloqueio_id, porta_id),
    KEY idx_bloqueio_porta_porta (porta_id),
    CONSTRAINT fk_bp_bloqueio FOREIGN KEY (bloqueio_id) REFERENCES bloqueio (id) ON DELETE CASCADE,
    CONSTRAINT fk_bp_porta    FOREIGN KEY (porta_id)    REFERENCES porta (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Portas incluídas em cada bloqueio';

-- ---------------------------------------------------------------------
-- log_acao: registro de tudo que o sistema faz
--   switch_ip e if_index são copiados no momento da ação, para o
--   histórico continuar legível mesmo se a porta for alterada depois.
-- ---------------------------------------------------------------------
CREATE TABLE log_acao (
    id           BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT COMMENT 'Identificador do registro',
    quando       DATETIME(3)      NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT 'Data e hora (milissegundos)',
    origem       ENUM('web','cron','gerente') NOT NULL COMMENT 'Quem gerou: interface web, crontab ou gerente SNMP',
    acao         VARCHAR(30)      NOT NULL COMMENT 'ex.: bloquear, liberar, consultar, recusado, login, login_falhou',
    sucesso      TINYINT(1)       NOT NULL COMMENT '1 = deu certo; 0 = falhou ou foi recusado',
    mensagem     VARCHAR(500)     NULL     COMMENT 'Detalhes ou mensagem de erro',
    usuario_id   INT UNSIGNED     NULL     COMMENT 'Usuário envolvido, se houver',
    bloqueio_id  INT UNSIGNED     NULL     COMMENT 'Bloqueio envolvido, se houver',
    porta_id     INT UNSIGNED     NULL     COMMENT 'Porta envolvida, se houver',
    switch_ip    VARCHAR(45)      NULL     COMMENT 'Cópia do IP do switch no momento da ação',
    if_index     INT UNSIGNED     NULL     COMMENT 'Cópia do ifIndex no momento da ação',
    ip_cliente   VARCHAR(45)      NULL     COMMENT 'IP de quem fez a requisição web',
    PRIMARY KEY (id),
    KEY idx_log_quando (quando),
    CONSTRAINT fk_log_usuario  FOREIGN KEY (usuario_id)  REFERENCES usuario (id)  ON DELETE SET NULL,
    CONSTRAINT fk_log_bloqueio FOREIGN KEY (bloqueio_id) REFERENCES bloqueio (id) ON DELETE SET NULL,
    CONSTRAINT fk_log_porta    FOREIGN KEY (porta_id)    REFERENCES porta (id)    ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Histórico de ações (SETs, recusas, logins, erros)';

-- ---------------------------------------------------------------------
-- v_porta_protegida: a porta pode ser bloqueada?
--   protegida = 1 se for de interconexão OU tiver máquina autorizada.
--   O gerente SNMP consulta esta view antes de todo SET (regra 3).
-- ---------------------------------------------------------------------
CREATE VIEW v_porta_protegida AS
SELECT
    p.id        AS porta_id,
    p.switch_id,
    p.if_index,
    p.sala_id,
    p.tipo,
    CASE
        WHEN p.tipo = 'interconexao' THEN 1
        WHEN EXISTS (SELECT 1 FROM host h WHERE h.porta_id = p.id AND h.autorizado = 1) THEN 1
        ELSE 0
    END AS protegida,
    CASE
        WHEN p.tipo = 'interconexao' THEN 'porta de interconexão'
        WHEN EXISTS (SELECT 1 FROM host h WHERE h.porta_id = p.id AND h.autorizado = 1) THEN 'porta da máquina autorizada'
        ELSE NULL
    END AS motivo
FROM porta p;

-- ---------------------------------------------------------------------
-- v_maquina: o que a tela principal lista (sem communities)
--   uma linha por host, com sala, switch e porta.
-- ---------------------------------------------------------------------
CREATE VIEW v_maquina AS
SELECT
    h.id          AS host_id,
    h.nome        AS host_nome,
    h.ip          AS host_ip,
    h.mac         AS host_mac,
    h.autorizado,
    s.id          AS sala_id,
    s.nome        AS sala_nome,
    sw.id         AS switch_id,
    sw.nome       AS switch_nome,
    sw.ip         AS switch_ip,
    p.id          AS porta_id,
    p.if_index,
    p.rotulo      AS porta_rotulo,
    vp.protegida,
    vp.motivo     AS motivo_protecao
FROM host h
JOIN porta p              ON p.id = h.porta_id
JOIN switch_rede sw       ON sw.id = p.switch_id
LEFT JOIN sala s          ON s.id = p.sala_id
JOIN v_porta_protegida vp ON vp.porta_id = p.id;
