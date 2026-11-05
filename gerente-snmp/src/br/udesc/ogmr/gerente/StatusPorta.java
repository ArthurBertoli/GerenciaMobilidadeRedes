package br.udesc.ogmr.gerente;

/**
 * Estado de uma porta do switch, lido da ifTable (MIB-II).
 *
 * @param ifIndex índice da porta na ifTable
 * @param descricao ifDescr (nome da porta no switch); pode ser null
 * @param admin ifAdminStatus: o que mandamos a porta fazer (1 up, 2 down)
 * @param oper ifOperStatus: o que a porta está fazendo de fato (1 up, 2 down, ...)
 */
public record StatusPorta(int ifIndex, String descricao, int admin, int oper) {

    /** Valor de ifAdminStatus para porta ligada (máquina liberada). */
    public static final int UP = 1;
    /** Valor de ifAdminStatus para porta desligada (máquina bloqueada). */
    public static final int DOWN = 2;

    /** A máquina está bloqueada quando NÓS desligamos a porta (ifAdminStatus = down). */
    public boolean bloqueada() {
        return admin == DOWN;
    }

    /** Nome do valor, conforme a IF-MIB (RFC 2863). */
    public static String nome(int valor) {
        return switch (valor) {
            case 1 -> "up";
            case 2 -> "down";
            case 3 -> "testing";
            case 4 -> "unknown";
            case 5 -> "dormant";
            case 6 -> "notPresent";
            case 7 -> "lowerLayerDown";
            default -> "desconhecido(" + valor + ")";
        };
    }
}
