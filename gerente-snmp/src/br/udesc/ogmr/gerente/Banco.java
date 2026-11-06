package br.udesc.ogmr.gerente;

import java.io.IOException;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/**
 * Acesso ao banco de configuração (MySQL) pelo gerente.
 *
 * Toda consulta de portas passa pela view v_porta_protegida, que diz se a
 * porta pode ser desligada. Assim a regra "uplink e máquina autorizada
 * nunca são bloqueados" é verificada aqui no gerente, e não só na interface.
 * Conecta com o usuário da aplicação (DB_USER do .env), que só pode ler a
 * configuração e gravar no log.
 */
final class Banco implements AutoCloseable {

    /** Colunas comuns a todas as consultas de porta. */
    private static final String SELECT_PORTA = """
            SELECT p.id, p.if_index, p.rotulo,
                   sw.nome, sw.ip, sw.porta_snmp, sw.versao_snmp,
                   sw.community_leitura, sw.community_escrita, sw.ativo,
                   s.nome AS sala_nome, h.nome AS host_nome,
                   vp.protegida, vp.motivo
              FROM porta p
              JOIN switch_rede sw       ON sw.id = p.switch_id
              JOIN v_porta_protegida vp ON vp.porta_id = p.id
              LEFT JOIN sala s          ON s.id = p.sala_id
              LEFT JOIN host h          ON h.porta_id = p.id
            """;

    private final Connection conexao;

    private Banco(Connection conexao) {
        this.conexao = conexao;
    }

    /** Conecta usando DB_HOST, DB_PORT, DB_NAME, DB_USER e DB_PASS do .env. */
    static Banco conectar() throws IOException, SQLException {
        Config c = Config.carregar();
        String url = "jdbc:mysql://" + c.obter("DB_HOST", "localhost") + ":" + c.obter("DB_PORT", "3306")
                + "/" + c.obter("DB_NAME")
                + "?characterEncoding=UTF-8&connectTimeout=5000&socketTimeout=10000";
        Connection conexao = DriverManager.getConnection(url, c.obter("DB_USER"), c.obter("DB_PASS"));
        // Mesmo fuso do PHP: NOW() e os horários de início/fim dos bloqueios ficam no horário local
        try (PreparedStatement ps = conexao.prepareStatement("SET time_zone = ?")) {
            ps.setString(1, c.obter("DB_FUSO", "-03:00"));
            ps.execute();
        }
        return new Banco(conexao);
    }

    /**
     * A porta de UMA máquina, procurada por id, nome, IP ou MAC.
     * Devolve lista vazia se não achar; erro se a chave for ambígua.
     */
    List<PortaAlvo> portasDoHost(String chave) throws SQLException {
        String mac = chave.toUpperCase(Locale.ROOT).replace('-', ':');
        List<PortaAlvo> r = consultar(SELECT_PORTA
                + " WHERE h.nome = ? OR h.ip = ? OR h.mac = ? OR h.id = ? ORDER BY p.id",
                chave, chave, mac, idOuMenosUm(chave));
        if (r.size() > 1) {
            throw new SQLException("mais de uma máquina corresponde a '" + chave + "'; use o id");
        }
        return r;
    }

    /**
     * As portas de acesso COM máquina ligada de uma sala, procurada por id ou nome.
     * Inclui as protegidas (o gerente decide ignorá-las). null se a sala não existir.
     */
    List<PortaAlvo> portasDaSala(String chave) throws SQLException {
        try (PreparedStatement ps = conexao.prepareStatement("SELECT id FROM sala WHERE nome = ? OR id = ?")) {
            ps.setString(1, chave);
            ps.setInt(2, idOuMenosUm(chave));
            try (ResultSet rs = ps.executeQuery()) {
                if (!rs.next()) {
                    return null;
                }
            }
        }
        return consultar(SELECT_PORTA
                + " WHERE (s.nome = ? OR s.id = ?) AND h.id IS NOT NULL ORDER BY sw.nome, p.if_index",
                chave, idOuMenosUm(chave));
    }

    /** Uma porta pelo IP do switch e ifIndex; lista vazia se não estiver cadastrada. */
    List<PortaAlvo> portaPorSwitch(String ipSwitch, int ifIndex) throws SQLException {
        return consultar(SELECT_PORTA + " WHERE sw.ip = ? AND p.if_index = ?", ipSwitch, ifIndex);
    }

    /** As portas de um bloqueio cadastrado (bloqueio_porta). */
    List<PortaAlvo> portasDoBloqueio(int bloqueioId) throws SQLException {
        return consultar(SELECT_PORTA
                + " JOIN bloqueio_porta bp ON bp.porta_id = p.id WHERE bp.bloqueio_id = ? ORDER BY sw.nome, p.if_index",
                bloqueioId);
    }

    /**
     * Portas deste bloqueio que também estão em OUTRO bloqueio ativo. No fim deste
     * bloqueio elas não podem ser religadas: o outro ainda está valendo.
     */
    Set<Integer> portasCobertasPorOutros(int bloqueioId) throws SQLException {
        String sql = """
                SELECT DISTINCT bp.porta_id
                  FROM bloqueio_porta bp
                  JOIN bloqueio_porta outra ON outra.porta_id = bp.porta_id AND outra.bloqueio_id <> bp.bloqueio_id
                  JOIN bloqueio b ON b.id = outra.bloqueio_id AND b.estado = 'ativo'
                 WHERE bp.bloqueio_id = ?""";
        Set<Integer> portas = new HashSet<>();
        try (PreparedStatement ps = conexao.prepareStatement(sql)) {
            ps.setInt(1, bloqueioId);
            try (ResultSet rs = ps.executeQuery()) {
                while (rs.next()) {
                    portas.add(rs.getInt(1));
                }
            }
        }
        return portas;
    }

    /** Estado atual do bloqueio (agendado, ativo, concluido, cancelado, erro) ou null se não existir. */
    String estadoBloqueio(int bloqueioId) throws SQLException {
        try (PreparedStatement ps = conexao.prepareStatement("SELECT estado FROM bloqueio WHERE id = ?")) {
            ps.setInt(1, bloqueioId);
            try (ResultSet rs = ps.executeQuery()) {
                return rs.next() ? rs.getString(1) : null;
            }
        }
    }

    /** Muda o estado do bloqueio; com liberado = true grava também liberado_em = agora. */
    void atualizarBloqueio(int bloqueioId, String estado, boolean liberado) throws SQLException {
        String sql = liberado
                ? "UPDATE bloqueio SET estado = ?, liberado_em = NOW() WHERE id = ?"
                : "UPDATE bloqueio SET estado = ? WHERE id = ?";
        try (PreparedStatement ps = conexao.prepareStatement(sql)) {
            ps.setString(1, estado);
            ps.setInt(2, bloqueioId);
            ps.executeUpdate();
        }
    }

    /** id do usuário pelo login (para o log); null se não existir. */
    Integer usuarioId(String login) throws SQLException {
        if (login == null) {
            return null;
        }
        try (PreparedStatement ps = conexao.prepareStatement("SELECT id FROM usuario WHERE login = ?")) {
            ps.setString(1, login);
            try (ResultSet rs = ps.executeQuery()) {
                return rs.next() ? rs.getInt(1) : null;
            }
        }
    }

    /** Grava uma linha em log_acao. */
    void registrar(String origem, String acao, boolean sucesso, String mensagem, Integer usuarioId,
                   Integer bloqueioId, PortaAlvo porta, String ipCliente) throws SQLException {
        String sql = """
                INSERT INTO log_acao (origem, acao, sucesso, mensagem, usuario_id, bloqueio_id,
                                      porta_id, switch_ip, if_index, ip_cliente)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""";
        try (PreparedStatement ps = conexao.prepareStatement(sql)) {
            ps.setString(1, origem);
            ps.setString(2, acao);
            ps.setBoolean(3, sucesso);
            ps.setString(4, mensagem == null || mensagem.length() <= 500 ? mensagem : mensagem.substring(0, 500));
            inteiroOuNulo(ps, 5, usuarioId);
            inteiroOuNulo(ps, 6, bloqueioId);
            inteiroOuNulo(ps, 7, porta == null ? null : porta.portaId());
            ps.setString(8, porta == null ? null : porta.switchIp());
            inteiroOuNulo(ps, 9, porta == null ? null : porta.ifIndex());
            ps.setString(10, ipCliente);
            ps.executeUpdate();
        }
    }

    @Override
    public void close() throws SQLException {
        conexao.close();
    }

    // ------------------------------------------------------------------

    private List<PortaAlvo> consultar(String sql, Object... parametros) throws SQLException {
        try (PreparedStatement ps = conexao.prepareStatement(sql)) {
            for (int i = 0; i < parametros.length; i++) {
                ps.setObject(i + 1, parametros[i]);
            }
            List<PortaAlvo> lista = new ArrayList<>();
            try (ResultSet rs = ps.executeQuery()) {
                while (rs.next()) {
                    lista.add(new PortaAlvo(
                            rs.getInt(1), rs.getInt(2), rs.getString(3),
                            rs.getString(4), rs.getString(5), rs.getInt(6), rs.getString(7),
                            rs.getString(8), rs.getString(9), rs.getBoolean(10),
                            rs.getString("sala_nome"), rs.getString("host_nome"),
                            rs.getBoolean("protegida"), rs.getString("motivo")));
                }
            }
            return lista;
        }
    }

    private static int idOuMenosUm(String chave) {
        return chave.matches("\\d{1,9}") ? Integer.parseInt(chave) : -1;
    }

    private static void inteiroOuNulo(PreparedStatement ps, int i, Integer v) throws SQLException {
        if (v == null) {
            ps.setNull(i, Types.INTEGER);
        } else {
            ps.setInt(i, v);
        }
    }
}
