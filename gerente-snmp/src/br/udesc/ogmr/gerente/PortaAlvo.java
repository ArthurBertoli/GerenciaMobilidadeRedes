package br.udesc.ogmr.gerente;

/**
 * Uma porta encontrada no banco, com tudo que o gerente precisa para
 * agir sobre ela: dados SNMP do switch e se ela é protegida.
 *
 * @param portaId id em porta
 * @param ifIndex ifIndex usado no OID
 * @param rotulo nome impresso na porta física
 * @param switchNome nome do switch
 * @param switchIp IP de gerência do switch
 * @param portaSnmp porta UDP do agente
 * @param versaoSnmp "1" ou "2c"
 * @param communityLeitura community para GET
 * @param communityEscrita community para SET
 * @param switchAtivo false se o switch estiver desativado no cadastro
 * @param salaNome sala da porta (null em interconexão)
 * @param hostNome máquina ligada (null se porta livre)
 * @param protegida true se for interconexão ou da máquina autorizada (v_porta_protegida)
 * @param motivo motivo da proteção, se protegida
 */
public record PortaAlvo(
        int portaId,
        int ifIndex,
        String rotulo,
        String switchNome,
        String switchIp,
        int portaSnmp,
        String versaoSnmp,
        String communityLeitura,
        String communityEscrita,
        boolean switchAtivo,
        String salaNome,
        String hostNome,
        boolean protegida,
        String motivo) {

    /** Descrição curta para mensagens e log, ex.: "TESTE-F203-PC01 (TESTE-sw-a porta 3, ifIndex 3)". */
    public String descricao() {
        String quem = hostNome != null ? hostNome : "porta livre";
        return quem + " (" + switchNome + " porta " + rotulo + ", ifIndex " + ifIndex + ")";
    }
}
