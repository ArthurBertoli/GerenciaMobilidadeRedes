<?php
/**
 * Regra 1: a interface só aparece para uma MÁQUINA AUTORIZADA.
 *
 * Como o servidor descobre qual máquina está pedindo a página:
 *  1. Pega o IP de origem da conexão TCP (REMOTE_ADDR). Não usamos cabeçalhos
 *     como X-Forwarded-For, que o próprio cliente poderia inventar.
 *  2. Procura esse IP na tabela ARP do servidor (/proc/net/arp) e obtém o MAC.
 *     Para responder à conexão o servidor teve de descobrir esse MAC, então a
 *     entrada sempre existe, desde que o cliente esteja NA MESMA REDE LOCAL.
 *     Se o cliente estiver atrás de um roteador, o ARP mostra o MAC do
 *     roteador, que não está cadastrado: acesso negado. Isso cumpre o
 *     enunciado ("a máquina autorizada deve estar dentro da rede local").
 *  3. Procura o MAC no banco entre os hosts com autorizado = 1. A sala dessa
 *     máquina é a sala que ela pode controlar (regra 2).
 */
declare(strict_types=1);

/** MAC no formato do banco: AA:BB:CC:DD:EE:FF (maiúsculas, com ':'), ou null. */
function normalizar_mac(string $mac): ?string
{
    $m = strtoupper(str_replace('-', ':', trim($mac)));
    return preg_match('/^([0-9A-F]{2}:){5}[0-9A-F]{2}$/', $m) === 1 ? $m : null;
}

/** MAC do IP na tabela ARP do servidor; null se não houver entrada válida. */
function mac_do_ip(string $ip): ?string
{
    if (filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_IPV4) === false) {
        return null; // IPv6 não é suportado pela tabela ARP
    }
    $linhas = @file('/proc/net/arp', FILE_IGNORE_NEW_LINES);
    if ($linhas === false) {
        return null;
    }
    // Formato: IP address  HW type  Flags  HW address  Mask  Device
    foreach (array_slice($linhas, 1) as $linha) {
        $c = preg_split('/\s+/', trim($linha));
        if (count($c) >= 4 && $c[0] === $ip && $c[2] !== '0x0') {
            $mac = normalizar_mac($c[3]);
            if ($mac !== null && $mac !== '00:00:00:00:00:00') {
                return $mac;
            }
        }
    }
    return null;
}

/**
 * A máquina autorizada de onde veio a requisição, ou null.
 * Devolve host_id, host_nome, host_ip, host_mac, sala_id, sala_nome e ip_cliente.
 */
function maquina_autorizada(): ?array
{
    $ip = $_SERVER['REMOTE_ADDR'] ?? '';
    $mac = mac_do_ip($ip);
    if ($mac === null) {
        return null;
    }
    $st = db()->prepare(
        'SELECT host_id, host_nome, host_ip, host_mac, sala_id, sala_nome
           FROM v_maquina
          WHERE host_mac = ? AND autorizado = 1'
    );
    $st->execute([$mac]);
    $maquina = $st->fetch();
    if ($maquina === false) {
        return null;
    }
    $maquina['ip_cliente'] = $ip;
    return $maquina;
}

/**
 * Para a página com 403 se a requisição não vier de uma máquina autorizada.
 * $api = true: responde em JSON (chamadas AJAX) em vez de HTML.
 */
function exigir_maquina_autorizada(bool $api = false): array
{
    $maquina = maquina_autorizada();
    if ($maquina === null) {
        $ip = $_SERVER['REMOTE_ADDR'] ?? '?';
        $mac = mac_do_ip($ip) ?? 'desconhecido';
        registrar_log('acesso_negado', false, "máquina não autorizada: IP $ip, MAC $mac");
        if ($api) {
            responder_json(['ok' => false, 'erro' => 'maquina_nao_autorizada'], 403);
        }
        http_response_code(403);
        pagina_mensagem(
            'Acesso não autorizado',
            'Este sistema só pode ser usado a partir de uma máquina autorizada da sala. '
            . 'Se esta deveria ser uma máquina autorizada, peça ao administrador para conferir o cadastro.'
        );
        exit;
    }
    return $maquina;
}
