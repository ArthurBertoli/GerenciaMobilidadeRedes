package br.udesc.ogmr.gerente;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.snmp4j.CommunityTarget;
import org.snmp4j.smi.UdpAddress;

/**
 * Gerente SNMP: programa de linha de comando que consulta, bloqueia e libera
 * portas de um switch. É chamado pelo PHP (bloqueio imediato) e pelo crontab
 * (bloqueio agendado e desbloqueio no fim do prazo).
 *
 * <p>Etapa atual (08/11): modo DIRETO, pelo IP do switch e ifIndex.
 * Bloquear/liberar neste modo NÃO consulta o banco, então NÃO verifica
 * portas protegidas; por isso exige a opção explícita --sem-banco.
 * A verificação no banco (regra 3) entra na etapa de 09/11.</p>
 *
 * <p>Códigos de saída: 0 = ok, 1 = erro SNMP/rede, 2 = uso incorreto,
 * 3 = recusado (reservado para portas protegidas, etapa 09/11).</p>
 */
public final class GerenteSnmp {

    static final int SAIDA_OK = 0;
    static final int SAIDA_ERRO_SNMP = 1;
    static final int SAIDA_USO = 2;
    static final int SAIDA_RECUSADO = 3;

    private static final PrintStream OUT = new PrintStream(System.out, true, StandardCharsets.UTF_8);
    private static final PrintStream ERR = new PrintStream(System.err, true, StandardCharsets.UTF_8);

    private GerenteSnmp() {
    }

    public static void main(String[] args) {
        System.exit(executar(args));
    }

    /** Executa um comando e devolve o código de saída (separado do main para facilitar testes). */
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
            CommunityTarget<UdpAddress> alvo = cliente.alvo(op.ip, op.porta, op.community, op.versao);
            return switch (op.comando) {
                case "status" -> status(cliente, alvo, op);
                case "bloquear" -> alterar(cliente, alvo, op, StatusPorta.DOWN);
                case "liberar" -> alterar(cliente, alvo, op, StatusPorta.UP);
                case "portas" -> portas(cliente, alvo, op);
                default -> throw new IllegalStateException("comando não tratado: " + op.comando);
            };
        } catch (ErroSnmp e) {
            if (op.json) {
                Map<String, Object> m = base(op, false);
                m.put("erro", e.getTipo().name());
                m.put("mensagem", e.getMessage());
                OUT.println(Json.objeto(m));
            } else {
                ERR.println("Erro (" + e.getTipo() + "): " + e.getMessage());
            }
            return SAIDA_ERRO_SNMP;
        } catch (IOException e) {
            ERR.println("Erro ao abrir o socket SNMP: " + e.getMessage());
            return SAIDA_ERRO_SNMP;
        }
    }

    // ------------------------------------------------------------------ comandos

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
        if (!op.semBanco) {
            ERR.println("Recusado: nesta etapa, bloquear/liberar só funciona no modo direto,");
            ERR.println("que NÃO verifica portas protegidas (uplink, máquina autorizada).");
            ERR.println("Use --sem-banco para confirmar que sabe o que está fazendo.");
            return SAIDA_USO;
        }
        if (!op.json) {
            ERR.println("AVISO: modo direto (--sem-banco): sem verificação de portas protegidas.");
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

    // ------------------------------------------------------------------ auxiliares

    private static Map<String, Object> base(Opcoes op, boolean ok) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("ok", ok);
        m.put("comando", op.comando);
        m.put("switch", op.ip);
        if (op.ifIndex > 0) {
            m.put("ifIndex", op.ifIndex);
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

            Uso:
              gerente status   <ip-switch> <ifIndex>  [opções]   consulta a porta
              gerente portas   <ip-switch>            [opções]   lista todas as portas
              gerente bloquear <ip-switch> <ifIndex> --sem-banco [opções]   SET ifAdminStatus = 2
              gerente liberar  <ip-switch> <ifIndex> --sem-banco [opções]   SET ifAdminStatus = 1

            Opções:
              -c, --community <texto>   community SNMP (ou variável de ambiente GERENTE_COMMUNITY)
              -p, --porta <n>           porta UDP do agente (padrão 161)
              -v, --versao <1|2c>       versão do SNMP (padrão 2c)
              -t, --timeout <ms>        espera por resposta (padrão 2000)
                  --tentativas <n>      reenvios sem resposta (padrão 1)
                  --json                saída em JSON (usada pelo PHP)
                  --sem-banco           modo direto: NÃO verifica portas protegidas

            Saída: 0 ok | 1 erro SNMP/rede | 2 uso incorreto | 3 recusado""";

    /** Opções da linha de comando. */
    static final class Opcoes {
        String comando;
        String ip;
        int ifIndex;
        String community = System.getenv("GERENTE_COMMUNITY");
        int porta = 161;
        String versao = "2c";
        int timeoutMs = 2000;
        int tentativas = 1;
        boolean json;
        boolean semBanco;

        static Opcoes ler(String[] args) {
            Opcoes op = new Opcoes();
            List<String> posicionais = new ArrayList<>();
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
                    case "-h", "--help", "ajuda" -> op.comando = "ajuda";
                    default -> {
                        if (a.startsWith("-")) {
                            throw new IllegalArgumentException("opção desconhecida: " + a);
                        }
                        posicionais.add(a);
                    }
                }
            }
            if ("ajuda".equals(op.comando) || posicionais.isEmpty()) {
                return op;
            }
            op.comando = posicionais.get(0);
            int esperados = switch (op.comando) {
                case "status", "bloquear", "liberar" -> 3;
                case "portas" -> 2;
                default -> throw new IllegalArgumentException("comando desconhecido: " + op.comando);
            };
            if (posicionais.size() != esperados) {
                throw new IllegalArgumentException("o comando '" + op.comando + "' espera "
                        + (esperados == 3 ? "<ip-switch> <ifIndex>" : "<ip-switch>"));
            }
            op.ip = posicionais.get(1);
            if (esperados == 3) {
                op.ifIndex = numero(posicionais.get(2), "ifIndex", 1, Integer.MAX_VALUE);
            }
            if (op.community == null || op.community.isEmpty()) {
                throw new IllegalArgumentException("informe a community (-c) ou defina GERENTE_COMMUNITY");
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
