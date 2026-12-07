package br.udesc.ogmr.gerente;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

import org.snmp4j.CommunityTarget;
import org.snmp4j.smi.UdpAddress;

/**
 * Gerente SNMP: programa de linha de comando que consulta, bloqueia e libera
 * portas de switch. É chamado pelo PHP (bloqueio imediato e status) e pelo
 * crontab (bloqueio agendado e desbloqueio no fim do prazo).
 *
 * <h2>Modo com banco (padrão)</h2>
 * O alvo é uma máquina (--host), uma sala inteira (--sala) ou uma porta
 * cadastrada (ip do switch + ifIndex). O gerente busca no MySQL o switch,
 * a community e o ifIndex, e CONSULTA v_porta_protegida antes de cada SET:
 * porta de interconexão ou da máquina autorizada nunca é desligada (regra 3).
 * Cada bloqueio, liberação ou recusa é gravado em log_acao.
 *
 * <h2>Modo direto (--sem-banco)</h2>
 * Fala com qualquer switch pelo IP, ifIndex e community da linha de comando,
 * sem consultar o banco e SEM verificar portas protegidas. Só para testes
 * (ex.: laboratório antes do cadastro).
 */
public final class GerenteSnmp {

    static final int SAIDA_OK = 0;
    static final int SAIDA_ERRO = 1;
    static final int SAIDA_USO = 2;
    static final int SAIDA_RECUSADO = 3;
    static final int SAIDA_NAO_ENCONTRADO = 4;

    private static final PrintStream OUT = new PrintStream(System.out, true, StandardCharsets.UTF_8);
    private static final PrintStream ERR = new PrintStream(System.err, true, StandardCharsets.UTF_8);

    private GerenteSnmp() {
    }

    public static void main(String[] args) {
        System.exit(executar(args));
    }

    static int executar(String[] args) {
        Opcoes op;
        try {
            op = Opcoes.ler(args);
        } catch (IllegalArgumentException e) {
            ERR.println("Erro: " + e.getMessage());
            ERR.println("Use 'gerente ajuda' para ver os comandos e opções.");
            return SAIDA_USO;
        }
        if (op.comando == null || op.comando.equals("ajuda")) {
            OUT.println(USO);
            return op.comando == null ? SAIDA_USO : SAIDA_OK;
        }
        try (ClienteSnmp cliente = new ClienteSnmp(op.timeoutMs, op.tentativas)) {
            if (op.direto()) {
                return Direto.executar(cliente, op);
            }
            try (Banco banco = Banco.conectar()) {
                return comBanco(cliente, banco, op);
            }
        } catch (SQLException | IOException e) {
            return falhaGeral(op, "BANCO", "erro ao acessar o banco/configuração: " + e.getMessage());
        }
    }

    // ================================================================ modo com banco

    private static int comBanco(ClienteSnmp cliente, Banco banco, Opcoes op) throws SQLException {
        List<PortaAlvo> portas;
        String alvoDescricao;
        // --bloqueio sozinho = alvo (as portas daquele bloqueio; é o que o crontab usa).
        // Junto com --host/--sala/porta, --bloqueio é só contexto para o log.
        boolean alvoBloqueio = op.alvoEhBloqueio();
        if (!op.hosts.isEmpty()) {
            portas = new ArrayList<>();
            for (String h : op.hosts) {
                List<PortaAlvo> doHost = banco.portasDoHost(h);
                if (doHost.isEmpty()) {
                    return falhaGeral(op, "NAO_ENCONTRADO", "máquina não encontrada no cadastro: " + h, SAIDA_NAO_ENCONTRADO);
                }
                for (PortaAlvo p : doHost) {
                    if (portas.stream().noneMatch(x -> x.portaId() == p.portaId())) {
                        portas.add(p);
                    }
                }
            }
            alvoDescricao = op.hosts.size() == 1 ? "host " + op.hosts.get(0) : op.hosts.size() + " máquinas";
        } else if (alvoBloqueio) {
            String estado = banco.estadoBloqueio(op.bloqueio);
            if (estado == null) {
                return falhaGeral(op, "NAO_ENCONTRADO", "bloqueio não encontrado: " + op.bloqueio, SAIDA_NAO_ENCONTRADO);
            }
            boolean encerrado = estado.equals("cancelado") || estado.equals("concluido");
            // Bloqueio já encerrado: nada a fazer (ex.: o cron disparou depois de um "Liberar agora").
            if (encerrado && !op.comando.equals("status")) {
                banco.registrar(op.origem, "recusado", false, op.comando + " do bloqueio " + op.bloqueio
                        + ": o bloqueio está " + estado, banco.usuarioId(op.usuario), op.bloqueio, null, op.ipCliente);
                return falhaGeral(op, "RECUSADO", "o bloqueio " + op.bloqueio + " está " + estado + "; nada foi feito",
                        SAIDA_RECUSADO);
            }
            portas = banco.portasDoBloqueio(op.bloqueio);
            alvoDescricao = "bloqueio " + op.bloqueio;
        } else if (op.sala != null) {
            portas = banco.portasDaSala(op.sala);
            alvoDescricao = "sala " + op.sala;
            if (portas == null) {
                return falhaGeral(op, "NAO_ENCONTRADO", "sala não cadastrada: " + op.sala, SAIDA_NAO_ENCONTRADO);
            }
        } else {
            portas = banco.portaPorSwitch(op.ip, op.ifIndex);
            alvoDescricao = "switch " + op.ip + " ifIndex " + op.ifIndex;
        }
        if (portas.isEmpty()) {
            String msg = op.sala != null ? "a sala " + op.sala + " não tem máquinas cadastradas"
                    : "não encontrado no cadastro: " + alvoDescricao;
            return falhaGeral(op, "NAO_ENCONTRADO", msg, SAIDA_NAO_ENCONTRADO);
        }

        Integer usuarioId = banco.usuarioId(op.usuario);
        List<Map<String, Object>> resultados = new ArrayList<>();
        int ok = 0;
        int recusadas = 0;
        int ignoradas = 0;
        int erros = 0;
        // Switch que já não respondeu nesta execução: não insiste nas outras portas dele
        // (uma sala com 20 máquinas num switch fora do ar levaria 20 timeouts).
        Set<String> foraDoAr = new HashSet<>();
        // Fim de um bloqueio: portas ainda cobertas por outro bloqueio ativo continuam desligadas.
        Set<Integer> cobertas = alvoBloqueio && op.comando.equals("liberar")
                ? banco.portasCobertasPorOutros(op.bloqueio) : Set.of();

        for (PortaAlvo p : portas) {
            Map<String, Object> r = new LinkedHashMap<>();
            r.put("portaId", p.portaId());
            r.put("host", p.hostNome());
            r.put("sala", p.salaNome());
            r.put("switch", p.switchNome());
            r.put("switchIp", p.switchIp());
            r.put("ifIndex", p.ifIndex());
            r.put("porta", p.rotulo());
            r.put("protegida", p.protegida());

            if (op.comando.equals("status")) {
                try {
                    if (foraDoAr.contains(p.switchIp())) {
                        throw semResposta(p);
                    }
                    StatusPorta s = cliente.status(alvo(cliente, p, false), p.ifIndex());
                    r.put("resultado", "ok");
                    colocarStatus(r, s);
                    ok++;
                } catch (ErroSnmp e) {
                    if (e.getTipo() == ErroSnmp.Tipo.SEM_RESPOSTA) {
                        foraDoAr.add(p.switchIp());
                    }
                    r.put("resultado", "erro");
                    r.put("erro", e.getTipo().name());
                    r.put("mensagem", e.getMessage());
                    erros++;
                }
                resultados.add(r);
                continue;
            }

            // bloquear / liberar
            int valor = op.comando.equals("bloquear") ? StatusPorta.DOWN : StatusPorta.UP;
            if (cobertas.contains(p.portaId())) {
                r.put("resultado", "ignorada");
                r.put("mensagem", "continua bloqueada: está em outro bloqueio ativo");
                ignoradas++;
                resultados.add(r);
                continue;
            }
            // Sala inteira: as protegidas ficam de fora nos DOIS sentidos. Nunca são desligadas
            // por nós, então não há o que religar, e não mandamos SET à toa para o uplink.
            if (op.sala != null && p.protegida() && valor == StatusPorta.UP) {
                r.put("resultado", "ignorada");
                r.put("mensagem", "porta protegida: " + p.motivo());
                ignoradas++;
                resultados.add(r);
                continue;
            }
            String motivoRecusa = null;
            if (p.protegida() && valor == StatusPorta.DOWN) {
                motivoRecusa = "porta protegida: " + p.motivo();
            } else if (!p.switchAtivo()) {
                motivoRecusa = "switch " + p.switchNome() + " está desativado no cadastro";
            }
            if (motivoRecusa != null) {
                // Numa sala inteira, as protegidas são simplesmente puladas; num alvo explícito, é recusa.
                boolean ignorar = op.sala != null && p.protegida();
                r.put("resultado", ignorar ? "ignorada" : "recusado");
                r.put("mensagem", motivoRecusa);
                if (ignorar) {
                    ignoradas++;
                } else {
                    recusadas++;
                    banco.registrar(op.origem, "recusado", false, op.comando + " " + p.descricao() + ": " + motivoRecusa,
                            usuarioId, op.bloqueio, p, op.ipCliente);
                }
                resultados.add(r);
                continue;
            }
            try {
                if (foraDoAr.contains(p.switchIp())) {
                    throw semResposta(p);
                }
                int confirmado = cliente.definirAdminStatus(alvo(cliente, p, true), p.ifIndex(), valor);
                String msg = "ifAdminStatus." + p.ifIndex() + " = " + StatusPorta.nome(confirmado) + "(" + confirmado
                        + ") em " + p.descricao();
                banco.registrar(op.origem, op.comando, true, msg, usuarioId, op.bloqueio, p, op.ipCliente);
                r.put("resultado", "ok");
                r.put("admin", confirmado);
                r.put("adminNome", StatusPorta.nome(confirmado));
                r.put("bloqueada", confirmado == StatusPorta.DOWN);
                ok++;
            } catch (ErroSnmp e) {
                if (e.getTipo() == ErroSnmp.Tipo.SEM_RESPOSTA) {
                    foraDoAr.add(p.switchIp());
                }
                banco.registrar(op.origem, op.comando, false, e.getTipo() + ": " + e.getMessage() + " (" + p.descricao() + ")",
                        usuarioId, op.bloqueio, p, op.ipCliente);
                r.put("resultado", "erro");
                r.put("erro", e.getTipo().name());
                r.put("mensagem", e.getMessage());
                erros++;
            }
            resultados.add(r);
        }

        // Bloqueio executado pelo seu id (web ou crontab): atualiza o estado dele no banco.
        if (alvoBloqueio && !op.comando.equals("status")) {
            if (op.comando.equals("bloquear")) {
                banco.atualizarBloqueio(op.bloqueio, erros + recusadas > 0 ? "erro" : "ativo", false);
            } else {
                banco.atualizarBloqueio(op.bloqueio, erros > 0 ? "erro" : "concluido", erros == 0);
            }
        }

        int saida = erros > 0 ? SAIDA_ERRO : recusadas > 0 ? SAIDA_RECUSADO : SAIDA_OK;
        if (op.json) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("ok", saida == SAIDA_OK);
            m.put("comando", op.comando);
            m.put("alvo", alvoDescricao);
            Map<String, Object> totais = new LinkedHashMap<>();
            totais.put("ok", ok);
            totais.put("recusadas", recusadas);
            totais.put("ignoradas", ignoradas);
            totais.put("erros", erros);
            m.put("totais", totais);
            m.put("portas", resultados);
            OUT.println(Json.objeto(m));
        } else {
            OUT.printf("%s: %s%n", op.comando, alvoDescricao);
            for (Map<String, Object> r : resultados) {
                String quem = r.get("host") + " (" + r.get("switch") + " porta " + r.get("porta")
                        + ", ifIndex " + r.get("ifIndex") + ")";
                String detalhe = r.containsKey("mensagem") ? String.valueOf(r.get("mensagem"))
                        : r.containsKey("operNome") ? "admin=" + r.get("adminNome") + " oper=" + r.get("operNome")
                        + ((Boolean) r.get("bloqueada") ? " -> BLOQUEADA" : " -> LIBERADA")
                        : "ifAdminStatus = " + r.get("adminNome");
                OUT.printf("  [%-8s] %s: %s%n", String.valueOf(r.get("resultado")).toUpperCase(), quem, detalhe);
            }
            OUT.printf("Total: %d ok, %d recusada(s), %d ignorada(s) por proteção, %d erro(s)%n",
                    ok, recusadas, ignoradas, erros);
        }
        return saida;
    }

    private static ErroSnmp semResposta(PortaAlvo p) {
        return new ErroSnmp(ErroSnmp.Tipo.SEM_RESPOSTA,
                "switch " + p.switchNome() + " (" + p.switchIp() + ") não respondeu nesta execução; porta não tentada");
    }

    /** Monta o destino SNMP com a community de leitura (GET) ou de escrita (SET) do cadastro. */
    private static CommunityTarget<UdpAddress> alvo(ClienteSnmp cliente, PortaAlvo p, boolean escrita)
            throws ErroSnmp {
        return cliente.alvo(p.switchIp(), p.portaSnmp(),
                escrita ? p.communityEscrita() : p.communityLeitura(), p.versaoSnmp());
    }

    // ================================================================ modo direto

    /** Comandos sem banco: IP, ifIndex e community vêm da linha de comando. */
    private static final class Direto {

        static int executar(ClienteSnmp cliente, Opcoes op) {
            try {
                CommunityTarget<UdpAddress> alvo = cliente.alvo(op.ip, op.porta, op.community, op.versao);
                return switch (op.comando) {
                    case "status" -> status(cliente, alvo, op);
                    case "bloquear" -> alterar(cliente, alvo, op, StatusPorta.DOWN);
                    case "liberar" -> alterar(cliente, alvo, op, StatusPorta.UP);
                    case "portas" -> portas(cliente, alvo, op);
                    default -> throw new IllegalStateException(op.comando);
                };
            } catch (ErroSnmp e) {
                return falhaGeral(op, e.getTipo().name(), e.getMessage());
            }
        }

        private static int status(ClienteSnmp cliente, CommunityTarget<UdpAddress> alvo, Opcoes op)
                throws ErroSnmp {
            StatusPorta s = cliente.status(alvo, op.ifIndex);
            if (op.json) {
                Map<String, Object> m = base(op, true);
                colocarStatus(m, s);
                OUT.println(Json.objeto(m));
            } else {
                OUT.printf("Switch %s, ifIndex %d: ifAdminStatus=%s(%d) ifOperStatus=%s(%d) -> %s%n",
                        op.ip, s.ifIndex(), StatusPorta.nome(s.admin()), s.admin(),
                        StatusPorta.nome(s.oper()), s.oper(), s.bloqueada() ? "BLOQUEADA" : "LIBERADA");
            }
            return SAIDA_OK;
        }

        private static int alterar(ClienteSnmp cliente, CommunityTarget<UdpAddress> alvo, Opcoes op, int valor)
                throws ErroSnmp {
            if (!op.json) {
                ERR.println("AVISO: modo direto (--sem-banco): sem verificação de portas protegidas e sem log.");
            }
            long inicio = System.nanoTime();
            int confirmado = cliente.definirAdminStatus(alvo, op.ifIndex, valor);
            long ms = (System.nanoTime() - inicio) / 1_000_000;
            StatusPorta depois = cliente.status(alvo, op.ifIndex);
            if (op.json) {
                Map<String, Object> m = base(op, true);
                m.put("pedido", StatusPorta.nome(valor));
                m.put("confirmadoPeloAgente", StatusPorta.nome(confirmado));
                m.put("tempoSetMs", ms);
                colocarStatus(m, depois);
                OUT.println(Json.objeto(m));
            } else {
                OUT.printf("SET ifAdminStatus.%d = %s(%d) em %s: confirmado %s (%d ms)%n",
                        op.ifIndex, StatusPorta.nome(valor), valor, op.ip, StatusPorta.nome(confirmado), ms);
                OUT.printf("Agora: ifAdminStatus=%s ifOperStatus=%s -> %s%n",
                        StatusPorta.nome(depois.admin()), StatusPorta.nome(depois.oper()),
                        depois.bloqueada() ? "BLOQUEADA" : "LIBERADA");
            }
            return SAIDA_OK;
        }

        private static int portas(ClienteSnmp cliente, CommunityTarget<UdpAddress> alvo, Opcoes op)
                throws ErroSnmp {
            List<StatusPorta> portas = cliente.listarPortas(alvo);
            if (op.json) {
                List<Object> lista = new ArrayList<>();
                for (StatusPorta s : portas) {
                    Map<String, Object> m = new LinkedHashMap<>();
                    m.put("ifIndex", s.ifIndex());
                    m.put("descricao", s.descricao());
                    colocarStatus(m, s);
                    lista.add(m);
                }
                Map<String, Object> m = base(op, true);
                m.put("portas", lista);
                OUT.println(Json.objeto(m));
            } else {
                OUT.printf("%-8s %-30s %-16s %-16s%n", "ifIndex", "ifDescr", "ifAdminStatus", "ifOperStatus");
                for (StatusPorta s : portas) {
                    OUT.printf("%-8d %-30s %-16s %-16s%n", s.ifIndex(), s.descricao(),
                            StatusPorta.nome(s.admin()), StatusPorta.nome(s.oper()));
                }
                OUT.printf("%d porta(s)%n", portas.size());
            }
            return SAIDA_OK;
        }
    }

    // ================================================================ auxiliares

    private static int falhaGeral(Opcoes op, String tipo, String mensagem) {
        return falhaGeral(op, tipo, mensagem, SAIDA_ERRO);
    }

    private static int falhaGeral(Opcoes op, String tipo, String mensagem, int saida) {
        if (op.json) {
            Map<String, Object> m = base(op, false);
            m.put("erro", tipo);
            m.put("mensagem", mensagem);
            OUT.println(Json.objeto(m));
        } else {
            ERR.println("Erro (" + tipo + "): " + mensagem);
        }
        return saida;
    }

    private static Map<String, Object> base(Opcoes op, boolean ok) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("ok", ok);
        m.put("comando", op.comando);
        if (op.ip != null) {
            m.put("switch", op.ip);
        }
        if (op.ifIndex > 0) {
            m.put("ifIndex", op.ifIndex);
        }
        if (!op.hosts.isEmpty()) {
            m.put("hosts", new ArrayList<Object>(op.hosts));
        }
        if (op.bloqueio != null) {
            m.put("bloqueio", op.bloqueio);
        }
        if (op.sala != null) {
            m.put("sala", op.sala);
        }
        return m;
    }

    private static void colocarStatus(Map<String, Object> m, StatusPorta s) {
        m.put("admin", s.admin());
        m.put("adminNome", StatusPorta.nome(s.admin()));
        m.put("oper", s.oper());
        m.put("operNome", StatusPorta.nome(s.oper()));
        m.put("bloqueada", s.bloqueada());
    }

    static final String USO = """
            Gerente SNMP: controle de acesso por porta de switch (ifAdminStatus, MIB-II)

            Modo com banco (padrão): verifica portas protegidas e grava no log
              gerente status|bloquear|liberar <alvo> [contexto]
              Alvos (um tipo por vez):
                --host <nome|ip|mac|id>   uma máquina (repita --host para várias)
                --sala <nome|id>          todas as máquinas da sala (protegidas são puladas)
                <ip-switch> <ifIndex>     uma porta cadastrada
                --bloqueio <id>           as portas de um bloqueio cadastrado (usado pelo crontab);
                                          atualiza o estado dele: bloquear -> ativo, liberar -> concluido
              Contexto para o log: --usuario <login>  --origem web|cron|gerente  --ip-cliente <ip>
                                   (--bloqueio junto com outro alvo = só contexto)

            Modo direto (testes; SEM banco, SEM verificação de portas protegidas, SEM log)
              gerente status   <ip-switch> <ifIndex> -c <community>
              gerente portas   <ip-switch>           -c <community>
              gerente bloquear <ip-switch> <ifIndex> -c <community> --sem-banco
              gerente liberar  <ip-switch> <ifIndex> -c <community> --sem-banco

            Opções SNMP (modo direto): -p <porta UDP> (161)  -v <1|2c> (2c)
            Opções gerais: -t <timeout ms> (2000)  --tentativas <n> (1)  --json
            Community no modo direto também pode vir da variável GERENTE_COMMUNITY.

            Saída: 0 ok | 1 erro (SNMP, rede ou banco) | 2 uso incorreto
                   3 recusado (porta protegida) | 4 alvo não encontrado no cadastro""";

    /** Opções da linha de comando. */
    static final class Opcoes {
        String comando;
        String ip;
        int ifIndex;
        final List<String> hosts = new ArrayList<>();
        String sala;
        String community;
        int porta = 161;
        String versao = "2c";
        int timeoutMs = 2000;
        int tentativas = 1;
        boolean json;
        boolean semBanco;
        String usuario;
        Integer bloqueio;
        String origem = "gerente";
        String ipCliente;

        /** Modo direto: --sem-banco, ou consulta com -c (leitura direta não precisa de cadastro). */
        boolean direto() {
            return semBanco || comando.equals("portas") || (community != null && comando.equals("status")
                    && hosts.isEmpty() && sala == null && bloqueio == null);
        }

        /** --bloqueio sem nenhum outro alvo: age sobre as portas daquele bloqueio. */
        boolean alvoEhBloqueio() {
            return bloqueio != null && hosts.isEmpty() && sala == null && ip == null;
        }

        static Opcoes ler(String[] args) {
            Opcoes op = new Opcoes();
            List<String> pos = new ArrayList<>();
            for (int i = 0; i < args.length; i++) {
                String a = args[i];
                switch (a) {
                    case "-c", "--community" -> op.community = valor(args, ++i, a);
                    case "-p", "--porta" -> op.porta = numero(valor(args, ++i, a), a, 1, 65535);
                    case "-v", "--versao" -> {
                        op.versao = valor(args, ++i, a);
                        if (!op.versao.equals("1") && !op.versao.equals("2c")) {
                            throw new IllegalArgumentException("versão deve ser 1 ou 2c");
                        }
                    }
                    case "-t", "--timeout" -> op.timeoutMs = numero(valor(args, ++i, a), a, 100, 60000);
                    case "--tentativas" -> op.tentativas = numero(valor(args, ++i, a), a, 0, 10);
                    case "--json" -> op.json = true;
                    case "--sem-banco" -> op.semBanco = true;
                    case "--host" -> op.hosts.add(valor(args, ++i, a));
                    case "--sala" -> op.sala = valor(args, ++i, a);
                    case "--usuario" -> op.usuario = valor(args, ++i, a);
                    case "--bloqueio" -> op.bloqueio = numero(valor(args, ++i, a), a, 1, Integer.MAX_VALUE);
                    case "--ip-cliente" -> op.ipCliente = valor(args, ++i, a);
                    case "--origem" -> {
                        op.origem = valor(args, ++i, a);
                        if (!List.of("web", "cron", "gerente").contains(op.origem)) {
                            throw new IllegalArgumentException("origem deve ser web, cron ou gerente");
                        }
                    }
                    case "-h", "--help", "ajuda" -> op.comando = "ajuda";
                    default -> {
                        if (a.startsWith("-")) {
                            throw new IllegalArgumentException("opção desconhecida: " + a);
                        }
                        pos.add(a);
                    }
                }
            }
            if ("ajuda".equals(op.comando) || pos.isEmpty()) {
                return op;
            }
            op.comando = pos.get(0);
            if (!List.of("status", "bloquear", "liberar", "portas").contains(op.comando)) {
                throw new IllegalArgumentException("comando desconhecido: " + op.comando);
            }
            if (op.community == null) {
                op.community = System.getenv("GERENTE_COMMUNITY");
            }

            int alvos = (op.hosts.isEmpty() ? 0 : 1) + (op.sala != null ? 1 : 0) + (pos.size() > 1 ? 1 : 0);
            if (op.comando.equals("portas")) {
                if (pos.size() != 2 || !op.hosts.isEmpty() || op.sala != null) {
                    throw new IllegalArgumentException("o comando 'portas' espera <ip-switch>");
                }
                op.ip = pos.get(1);
            } else if (alvos > 1 || (alvos == 0 && op.bloqueio == null)) {
                throw new IllegalArgumentException(
                        "informe UM tipo de alvo: --host, --sala, <ip-switch> <ifIndex> ou --bloqueio");
            } else if (pos.size() > 1) {
                if (pos.size() != 3) {
                    throw new IllegalArgumentException("esperado <ip-switch> <ifIndex>");
                }
                op.ip = pos.get(1);
                op.ifIndex = numero(pos.get(2), "ifIndex", 1, Integer.MAX_VALUE);
            }

            if (op.semBanco && (!op.hosts.isEmpty() || op.sala != null || op.bloqueio != null)) {
                throw new IllegalArgumentException("--host, --sala e --bloqueio precisam do banco; não use --sem-banco");
            }
            if (op.direto() && (op.community == null || op.community.isEmpty())) {
                throw new IllegalArgumentException("no modo direto, informe a community (-c) ou GERENTE_COMMUNITY");
            }
            if (!op.direto() && op.community != null && !op.comando.equals("status")) {
                throw new IllegalArgumentException("no modo com banco a community vem do cadastro; não use -c "
                        + "(para o modo direto, use --sem-banco)");
            }
            return op;
        }

        private static String valor(String[] args, int i, String opcao) {
            if (i >= args.length) {
                throw new IllegalArgumentException("faltou o valor de " + opcao);
            }
            return args[i];
        }

        private static int numero(String texto, String nome, int min, int max) {
            try {
                int n = Integer.parseInt(texto);
                if (n < min || n > max) {
                    throw new IllegalArgumentException(nome + " fora do intervalo " + min + ".." + max + ": " + texto);
                }
                return n;
            } catch (NumberFormatException e) {
                throw new IllegalArgumentException(nome + " deve ser um número: " + texto);
            }
        }
    }
}
