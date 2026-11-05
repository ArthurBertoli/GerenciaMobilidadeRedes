<?php
/**
 * Ponte entre o PHP e o gerente SNMP em Java.
 *
 * O PHP não fala SNMP: ele chama o gerente (java -jar gerente-snmp.jar ...)
 * e lê a resposta em JSON. Assim toda a lógica SNMP e a verificação de portas
 * protegidas ficam num lugar só, o gerente, que também é chamado pelo crontab.
 *
 * O comando é montado como LISTA de argumentos (proc_open com array): não
 * passa por shell, então nenhum texto vindo do usuário vira comando.
 */
declare(strict_types=1);

/**
 * Executa o gerente e devolve ['codigo' => int, 'dados' => array|null, 'erro' => string].
 * $args: argumentos do gerente, sem o --json (é acrescentado aqui).
 */
function executar_gerente(array $args): array
{
    $jar = dirname(__DIR__, 2) . '/gerente-snmp/dist/gerente-snmp.jar';
    if (!is_file($jar)) {
        return ['codigo' => -1, 'dados' => null, 'erro' => 'gerente SNMP não compilado'];
    }
    $comando = array_merge(
        // Opções que fazem a JVM iniciar mais rápido (o gerente roda por poucos segundos)
        [config('JAVA_BIN', '/usr/bin/java'), '-XX:TieredStopAtLevel=1', '-XX:+UseSerialGC', '-Xshare:auto',
         '-jar', $jar],
        array_map('strval', $args),
        ['--json']
    );
    $proc = proc_open($comando, [1 => ['pipe', 'w'], 2 => ['pipe', 'w']], $pipes);
    if (!is_resource($proc)) {
        return ['codigo' => -1, 'dados' => null, 'erro' => 'não foi possível executar o gerente SNMP'];
    }
    $saida = stream_get_contents($pipes[1]);
    $erro = stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);
    $codigo = proc_close($proc);

    $dados = json_decode((string) $saida, true);
    if (!is_array($dados)) {
        error_log('[controle-acesso] resposta inválida do gerente: ' . $saida . ' ' . $erro);
        $dados = null;
    }
    return ['codigo' => $codigo, 'dados' => $dados, 'erro' => trim((string) $erro)];
}

/**
 * Máquinas da sala (do banco) com o status de cada porta (do switch, via gerente).
 * Cada item: host_id, host_nome, host_ip, host_mac, autorizado, switch_nome,
 * switch_ip, porta_id, if_index, porta_rotulo, protegida, motivo_protecao e
 * 'status': liberada | bloqueada | sem_resposta | erro, mais 'cabo' (conectado/desconectado/null).
 */
function status_da_sala(int $salaId): array
{
    $st = db()->prepare(
        'SELECT host_id, host_nome, host_ip, host_mac, autorizado, switch_nome, switch_ip,
                porta_id, if_index, porta_rotulo, protegida, motivo_protecao
           FROM v_maquina
          WHERE sala_id = ?
          ORDER BY switch_nome, if_index'
    );
    $st->execute([$salaId]);
    $maquinas = $st->fetchAll();

    $porPorta = [];
    $falhaGeral = null;
    if ($maquinas !== []) {
        // Timeout curto: a tela é atualizada com frequência e não pode travar
        $r = executar_gerente(['status', '--sala', $salaId, '-t', '1500', '--tentativas', '0']);
        if ($r['dados'] !== null && isset($r['dados']['portas'])) {
            foreach ($r['dados']['portas'] as $p) {
                $porPorta[(int) $p['portaId']] = $p;
            }
        } else {
            $falhaGeral = $r['dados']['mensagem'] ?? ($r['erro'] !== '' ? $r['erro'] : 'falha ao consultar o gerente SNMP');
        }
    }

    foreach ($maquinas as &$m) {
        $p = $porPorta[(int) $m['porta_id']] ?? null;
        $m['protegida'] = (bool) $m['protegida'];
        $m['autorizado'] = (bool) $m['autorizado'];
        if ($p !== null && ($p['resultado'] ?? '') === 'ok') {
            $m['status'] = $p['bloqueada'] ? 'bloqueada' : 'liberada';
            $m['cabo'] = ((int) $p['oper']) === 1 ? 'conectado' : 'desconectado';
            $m['mensagem'] = null;
        } else {
            $m['status'] = ($p['erro'] ?? '') === 'SEM_RESPOSTA' ? 'sem_resposta' : 'erro';
            $m['cabo'] = null;
            $m['mensagem'] = $p['mensagem'] ?? $falhaGeral;
        }
    }
    unset($m);
    return $maquinas;
}
