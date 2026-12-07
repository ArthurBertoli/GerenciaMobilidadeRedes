package br.udesc.ogmr.gerente;

/**
 * Erro ao falar com o agente SNMP do switch.
 * O {@link Tipo} permite à interface web mostrar uma mensagem adequada
 * (ex.: "switch fora do ar" é diferente de "porta não existe").
 */
public final class ErroSnmp extends Exception {

    private static final long serialVersionUID = 1L;

    public enum Tipo {
        /** IP inválido, rede inacessível, socket com problema. */
        REDE,
        /** Nenhuma resposta dentro do timeout: switch fora do ar, IP ou community errados. */
        SEM_RESPOSTA,
        /** O agente respondeu com erro (ex.: noAccess, notWritable). */
        ERRO_AGENTE,
        /** O ifIndex pedido não existe na ifTable do switch. */
        PORTA_INEXISTENTE
    }

    private final Tipo tipo;

    public ErroSnmp(Tipo tipo, String mensagem) {
        super(mensagem);
        this.tipo = tipo;
    }

    public Tipo getTipo() {
        return tipo;
    }
}
