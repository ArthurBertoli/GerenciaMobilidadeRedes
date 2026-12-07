-- =====================================================================
-- DADOS DE TESTE: TUDO NESTE ARQUIVO É FICTÍCIO
-- =====================================================================
-- Nenhum valor abaixo corresponde ao laboratório real. Para deixar isso
-- evidente em qualquer tela (phpMyAdmin, interface web, logs):
--
--   * Nomes começam com "TESTE-" e descrições com "[FICTÍCIO]".
--   * IPs na faixa 192.0.2.0/24 (TEST-NET-1, RFC 5737): reservada para
--     documentação, não existe em nenhuma rede real.
--   * MACs começam com 02:00:00 (endereço "localmente administrado",
--     não pertence a nenhum fabricante).
--   * Communities "teste-leitura" / "teste-escrita".
--   * Usuário de teste: login "professor", senha "professor123"
--     (guardada só como hash bcrypt, gerado com password_hash do PHP).
--
-- Os dados REAIS do laboratório (IP do switch, communities, ifIndex de
-- cada porta, MACs) vão em um arquivo db/*.local.sql, que NÃO vai para
-- o Git. Para carregar só os dados reais: criar-banco.sh --sem-teste
--
-- Cenário montado (cobre as regras 3 e 7):
--
--   TESTE-sw-a (192.0.2.2)               TESTE-sw-b (192.0.2.3)
--   ifIndex 1  uplink data center  [P]   ifIndex 1  ligação c/ sw-a  [P]
--   ifIndex 2  TESTE-F203-PROF     [P]   ifIndex 2  TESTE-F203-PC03
--   ifIndex 3  TESTE-F203-PC01           ifIndex 3  TESTE-F203-PC04
--   ifIndex 4  TESTE-F203-PC02           ifIndex 4  (livre, sala F203)
--   ifIndex 5  TESTE-F204-PROF     [P]
--   ifIndex 6  TESTE-F204-PC01
--   ifIndex 7  TESTE-F204-PC02
--   ifIndex 8  ligação c/ sw-b     [P]
--
--   [P] = protegida (interconexão ou máquina autorizada)
--   * Sala TESTE-F203 usa dois switches (sw-a e sw-b).
--   * Switch sw-a atende duas salas (TESTE-F203 e TESTE-F204).
--   * Duas máquinas autorizadas, uma por sala.
-- =====================================================================

SET NAMES utf8mb4;

INSERT INTO sala (id, nome, descricao) VALUES
    (1, 'TESTE-F203', '[FICTÍCIO] Laboratório de Redes (dados de teste)'),
    (2, 'TESTE-F204', '[FICTÍCIO] Laboratório de Programação (dados de teste)');

INSERT INTO switch_rede (id, nome, ip, modelo, versao_snmp, porta_snmp, community_leitura, community_escrita, ativo) VALUES
    (1, 'TESTE-sw-a', '192.0.2.2', '[FICTÍCIO] switch de teste de 8 portas', '2c', 161, 'teste-leitura', 'teste-escrita', 1),
    (2, 'TESTE-sw-b', '192.0.2.3', '[FICTÍCIO] switch de teste de 4 portas', '2c', 161, 'teste-leitura', 'teste-escrita', 1);

INSERT INTO porta (id, switch_id, if_index, rotulo, sala_id, tipo, descricao) VALUES
    -- TESTE-sw-a
    ( 1, 1, 1, '1', NULL, 'interconexao', '[FICTÍCIO] uplink para o data center (servidor web)'),
    ( 2, 1, 2, '2', 1,    'acesso',       '[FICTÍCIO] mesa do professor F203'),
    ( 3, 1, 3, '3', 1,    'acesso',       NULL),
    ( 4, 1, 4, '4', 1,    'acesso',       NULL),
    ( 5, 1, 5, '5', 2,    'acesso',       '[FICTÍCIO] mesa do professor F204'),
    ( 6, 1, 6, '6', 2,    'acesso',       NULL),
    ( 7, 1, 7, '7', 2,    'acesso',       NULL),
    ( 8, 1, 8, '8', NULL, 'interconexao', '[FICTÍCIO] ligação com TESTE-sw-b'),
    -- TESTE-sw-b
    ( 9, 2, 1, '1', NULL, 'interconexao', '[FICTÍCIO] ligação com TESTE-sw-a'),
    (10, 2, 2, '2', 1,    'acesso',       NULL),
    (11, 2, 3, '3', 1,    'acesso',       NULL),
    (12, 2, 4, '4', 1,    'acesso',       '[FICTÍCIO] porta livre, sem máquina');

INSERT INTO host (id, nome, ip, mac, porta_id, autorizado) VALUES
    (1, 'TESTE-F203-PROF', '192.0.2.101', '02:00:00:00:00:01',  2, 1),
    (2, 'TESTE-F203-PC01', '192.0.2.111', '02:00:00:00:00:11',  3, 0),
    (3, 'TESTE-F203-PC02', '192.0.2.112', '02:00:00:00:00:12',  4, 0),
    (4, 'TESTE-F203-PC03', '192.0.2.113', '02:00:00:00:00:13', 10, 0),
    (5, 'TESTE-F203-PC04', '192.0.2.114', '02:00:00:00:00:14', 11, 0),
    (6, 'TESTE-F204-PROF', '192.0.2.102', '02:00:00:00:00:02',  5, 1),
    (7, 'TESTE-F204-PC01', '192.0.2.121', '02:00:00:00:00:21',  6, 0),
    (8, 'TESTE-F204-PC02', '192.0.2.122', '02:00:00:00:00:22',  7, 0);

-- Senha de teste "professor123" (hash bcrypt; a senha em si não fica no banco)
INSERT INTO usuario (id, login, nome, senha_hash, ativo) VALUES
    (1, 'professor', '[FICTÍCIO] Professor de teste', '$2y$10$U55gU0RtDnwiAdecvbo3dOg2/U5hhBo4afs2Ybb40jpfbp0jMG91u', 1);

-- Um bloqueio de exemplo, já concluído, para a interface ter histórico
INSERT INTO bloqueio (id, usuario_id, sala_id, inicio, fim, estado, liberado_em, observacao) VALUES
    (1, 1, 1, '2026-11-01 10:00:00', '2026-11-01 11:00:00', 'concluido', '2026-11-01 11:00:00',
     '[FICTÍCIO] exemplo de bloqueio concluído');

INSERT INTO bloqueio_porta (bloqueio_id, porta_id) VALUES (1, 3), (1, 4);

INSERT INTO log_acao (quando, origem, acao, sucesso, mensagem, usuario_id, bloqueio_id, porta_id, switch_ip, if_index, ip_cliente) VALUES
    ('2026-11-01 10:00:00.000', 'gerente', 'bloquear', 1, '[FICTÍCIO] ifAdminStatus.3 = down(2)', 1, 1, 3, '192.0.2.2', 3, '192.0.2.101'),
    ('2026-11-01 10:00:00.050', 'gerente', 'bloquear', 1, '[FICTÍCIO] ifAdminStatus.4 = down(2)', 1, 1, 4, '192.0.2.2', 4, '192.0.2.101'),
    ('2026-11-01 11:00:00.000', 'cron',    'liberar',  1, '[FICTÍCIO] ifAdminStatus.3 = up(1)',   1, 1, 3, '192.0.2.2', 3, NULL),
    ('2026-11-01 11:00:00.040', 'cron',    'liberar',  1, '[FICTÍCIO] ifAdminStatus.4 = up(1)',   1, 1, 4, '192.0.2.2', 4, NULL),
    ('2026-11-01 10:05:00.000', 'gerente', 'recusado', 0, '[FICTÍCIO] porta protegida: porta de interconexão', 1, NULL, 1, '192.0.2.2', 1, '192.0.2.101');
