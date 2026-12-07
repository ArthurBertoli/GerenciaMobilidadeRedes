package br.udesc.ogmr.gerente;

import java.io.Closeable;
import java.io.IOException;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

import org.snmp4j.CommunityTarget;
import org.snmp4j.PDU;
import org.snmp4j.Snmp;
import org.snmp4j.TransportMapping;
import org.snmp4j.event.ResponseEvent;
import org.snmp4j.mp.SnmpConstants;
import org.snmp4j.smi.Integer32;
import org.snmp4j.smi.OID;
import org.snmp4j.smi.OctetString;
import org.snmp4j.smi.UdpAddress;
import org.snmp4j.smi.Variable;
import org.snmp4j.smi.VariableBinding;
import org.snmp4j.transport.DefaultUdpTransportMapping;
import org.snmp4j.util.DefaultPDUFactory;
import org.snmp4j.util.TreeEvent;
import org.snmp4j.util.TreeUtils;

/**
 * Conversa SNMP com o agente de um switch, usando a SNMP4J.
 *
 * Tudo gira em torno de duas colunas da ifTable (MIB-II, RFC 1213):
 * <ul>
 *   <li>ifAdminStatus = 1.3.6.1.2.1.2.2.1.7.&lt;ifIndex&gt; (leitura e escrita):
 *       1 = up (liberada), 2 = down (bloqueada). É nela que fazemos o SET.</li>
 *   <li>ifOperStatus = 1.3.6.1.2.1.2.2.1.8.&lt;ifIndex&gt; (só leitura):
 *       mostra se a porta está realmente funcionando.</li>
 * </ul>
 * Uma instância abre um socket UDP; feche com {@link #close()}.
 */
public final class ClienteSnmp implements Closeable {

    /** ifDescr: nome da porta. */
    public static final OID IF_DESCR = new OID("1.3.6.1.2.1.2.2.1.2");
    /** ifAdminStatus: o "interruptor" da porta. */
    public static final OID IF_ADMIN_STATUS = new OID("1.3.6.1.2.1.2.2.1.7");
    /** ifOperStatus: a "lâmpada" da porta. */
    public static final OID IF_OPER_STATUS = new OID("1.3.6.1.2.1.2.2.1.8");

    private final Snmp snmp;
    private final int timeoutMs;
    private final int tentativas;

    /**
     * @param timeoutMs quanto esperar por cada resposta
     * @param tentativas quantas vezes reenviar se não houver resposta
     */
    public ClienteSnmp(int timeoutMs, int tentativas) throws IOException {
        TransportMapping<UdpAddress> transporte = new DefaultUdpTransportMapping();
        this.snmp = new Snmp(transporte);
        transporte.listen();
        this.timeoutMs = timeoutMs;
        this.tentativas = tentativas;
    }

    /**
     * Monta o "destino" SNMP: IP e porta do agente, community e versão.
     * No SNMP v1/v2c a community funciona como uma senha em texto puro.
     */
    public CommunityTarget<UdpAddress> alvo(String ip, int porta, String community, String versao)
            throws ErroSnmp {
        InetAddress endereco;
        try {
            endereco = InetAddress.getByName(ip);
        } catch (UnknownHostException e) {
            throw new ErroSnmp(ErroSnmp.Tipo.REDE, "IP ou nome de switch inválido: " + ip);
        }
        CommunityTarget<UdpAddress> alvo =
                new CommunityTarget<>(new UdpAddress(endereco, porta), new OctetString(community));
        alvo.setVersion("1".equals(versao) ? SnmpConstants.version1 : SnmpConstants.version2c);
        alvo.setTimeout(timeoutMs);
        alvo.setRetries(tentativas);
        return alvo;
    }

    /** GET de ifAdminStatus e ifOperStatus de uma porta (uma única mensagem). */
    public StatusPorta status(CommunityTarget<UdpAddress> alvo, int ifIndex) throws ErroSnmp {
        PDU pdu = new PDU();
        pdu.setType(PDU.GET);
        pdu.add(new VariableBinding(coluna(IF_ADMIN_STATUS, ifIndex)));
        pdu.add(new VariableBinding(coluna(IF_OPER_STATUS, ifIndex)));
        PDU resposta = enviar(pdu, alvo);
        int admin = inteiro(resposta.get(0), ifIndex);
        int oper = inteiro(resposta.get(1), ifIndex);
        return new StatusPorta(ifIndex, null, admin, oper);
    }

    /**
     * SET de ifAdminStatus: 2 desliga a porta (bloqueia), 1 liga (libera).
     * Devolve o valor que o agente confirmou na resposta.
     */
    public int definirAdminStatus(CommunityTarget<UdpAddress> alvo, int ifIndex, int valor)
            throws ErroSnmp {
        PDU pdu = new PDU();
        pdu.setType(PDU.SET);
        pdu.add(new VariableBinding(coluna(IF_ADMIN_STATUS, ifIndex), new Integer32(valor)));
        PDU resposta = enviar(pdu, alvo);
        return inteiro(resposta.get(0), ifIndex);
    }

    /**
     * Percorre (walk) a ifTable e devolve todas as portas, com nome e status.
     * Útil para descobrir qual ifIndex corresponde a cada porta física.
     */
    public List<StatusPorta> listarPortas(CommunityTarget<UdpAddress> alvo) throws ErroSnmp {
        Map<Integer, String> descricoes = new TreeMap<>();
        Map<Integer, Integer> admins = new TreeMap<>();
        Map<Integer, Integer> opers = new TreeMap<>();
        for (VariableBinding vb : percorrer(alvo, IF_DESCR)) {
            descricoes.put(vb.getOid().last(), vb.getVariable().toString());
        }
        for (VariableBinding vb : percorrer(alvo, IF_ADMIN_STATUS)) {
            admins.put(vb.getOid().last(), vb.getVariable().toInt());
        }
        for (VariableBinding vb : percorrer(alvo, IF_OPER_STATUS)) {
            opers.put(vb.getOid().last(), vb.getVariable().toInt());
        }
        List<StatusPorta> portas = new ArrayList<>();
        for (Map.Entry<Integer, String> e : descricoes.entrySet()) {
            int idx = e.getKey();
            portas.add(new StatusPorta(idx, e.getValue(),
                    admins.getOrDefault(idx, 0), opers.getOrDefault(idx, 0)));
        }
        return portas;
    }

    @Override
    public void close() throws IOException {
        snmp.close();
    }

    // ------------------------------------------------------------------

    /** OID de uma célula da ifTable: coluna + "." + ifIndex. */
    private static OID coluna(OID coluna, int ifIndex) {
        OID oid = new OID(coluna);
        oid.append(ifIndex);
        return oid;
    }

    /** Envia a PDU e trata os três desfechos: sem resposta, erro do agente, sucesso. */
    private PDU enviar(PDU pdu, CommunityTarget<UdpAddress> alvo) throws ErroSnmp {
        ResponseEvent<UdpAddress> evento;
        try {
            evento = snmp.send(pdu, alvo);
        } catch (IOException e) {
            throw new ErroSnmp(ErroSnmp.Tipo.REDE, "falha de rede ao enviar SNMP: " + e.getMessage());
        }
        PDU resposta = evento == null ? null : evento.getResponse();
        if (resposta == null) {
            throw new ErroSnmp(ErroSnmp.Tipo.SEM_RESPOSTA,
                    "sem resposta do agente SNMP em " + alvo.getAddress()
                            + " (switch fora do ar, IP errado ou community errada?)");
        }
        if (resposta.getErrorStatus() != PDU.noError) {
            throw new ErroSnmp(ErroSnmp.Tipo.ERRO_AGENTE,
                    "o switch recusou: " + resposta.getErrorStatusText()
                            + " (erro " + resposta.getErrorStatus() + ")");
        }
        return resposta;
    }

    /** Converte a resposta em inteiro; no v2c, ifIndex inexistente vem como "noSuchInstance". */
    private static int inteiro(VariableBinding vb, int ifIndex) throws ErroSnmp {
        Variable v = vb.getVariable();
        if (v == null || v.isException()) {
            throw new ErroSnmp(ErroSnmp.Tipo.PORTA_INEXISTENTE,
                    "ifIndex " + ifIndex + " não existe neste switch"
                            + (v == null ? "" : " (" + v.getSyntaxString() + ")"));
        }
        return v.toInt();
    }

    /** Walk de uma coluna da tabela (GETNEXT repetido até sair da subárvore). */
    private List<VariableBinding> percorrer(CommunityTarget<UdpAddress> alvo, OID raiz)
            throws ErroSnmp {
        TreeUtils arvore = new TreeUtils(snmp, new DefaultPDUFactory(PDU.GETNEXT));
        List<TreeEvent> eventos = arvore.getSubtree(alvo, raiz);
        List<VariableBinding> resultado = new ArrayList<>();
        for (TreeEvent evento : eventos) {
            if (evento.isError()) {
                ErroSnmp.Tipo tipo = evento.getStatus() == TreeEvent.STATUS_TIMEOUT
                        ? ErroSnmp.Tipo.SEM_RESPOSTA : ErroSnmp.Tipo.ERRO_AGENTE;
                throw new ErroSnmp(tipo, "erro ao percorrer " + raiz + ": " + evento.getErrorMessage());
            }
            VariableBinding[] vbs = evento.getVariableBindings();
            if (vbs != null) {
                for (VariableBinding vb : vbs) {
                    if (vb != null) {
                        resultado.add(vb);
                    }
                }
            }
        }
        return resultado;
    }
}
