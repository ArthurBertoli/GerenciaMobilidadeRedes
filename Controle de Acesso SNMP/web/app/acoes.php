<?php
/**
 * Ações da tela principal: bloquear e liberar máquinas.
 *
 * Regras aplicadas aqui (e de novo no gerente, que é a última barreira):
 *  - Regra 2: só máquinas da sala da máquina autorizada entram (ids de outras
 *    salas enviados no formulário são ignorados).
 *  - Regra 3: máquinas protegidas nunca entram num bloqueio.
 *  - Regra 4: todo bloqueio tem prazo (minutos, horas ou dias); o fim fica
 *    gravado no bloqueio e a liberação automática é agendada no crontab
 *    (agenda.php). Também dá para liberar manualmente antes.
 *
 * Fluxo do bloqueio imediato:
 *  1. grava o pedido em bloqueio (inicio = agora, fim = agora + prazo) e as
 *     portas em bloqueio_porta, numa transação;
 *  2. chama o gerente: bloquear --bloqueio <id>. Ele desliga as portas
 *     (SET ifAdminStatus = 2), grava o log e muda o estado para "ativo".
 */
declare(strict_types=1);

const ROTULO_STATUS = [
    'liberada' => 'Liberada',
    'bloqueada' => 'Bloqueada',
    'sem_resposta' => 'Switch sem resposta',
    'erro' => 'Erro na consulta',
];
const ROTULO_ESTADO = ['agendado' => 'Agendado', 'ativo' => 'Ativo', 'erro' => 'Com erro'];

const UNIDADES_PRAZO = ['minutos' => 1, 'horas' => 60, 'dias' => 1440];
const PRAZO_MAXIMO_MIN = 30 * 1440; // 30 dias

/** Prazo em minutos, ou null se inválido (vazio, zero, negativo, unidade desconhecida, acima do máximo). */
function prazo_em_minutos(mixed $quantidade, mixed $unidade): ?int
{
    if (!is_string($unidade) || !isset(UNIDADES_PRAZO[$unidade])) {
        return null;
    }
    $q = filter_var($quantidade, FILTER_VALIDATE_INT, ['options' => ['min_range' => 1]]);
    if ($q === false) {
        return null;
    }
    $minutos = $q * UNIDADES_PRAZO[$unidade];
    return $minutos <= PRAZO_MAXIMO_MIN ? $minutos : null;
}

/** Ids inteiros e positivos de um campo de formulário (ex.: hosts[]). */
function ids_do_formulario(mixed $valores): array
{
    if (!is_array($valores)) {
        return [];
    }
    $ids = array_filter(array_map('intval', $valores), fn (int $i) => $i > 0);
    return array_values(array_unique($ids));
}

/** Máquinas da sala (regra 2). $hostIds = null: todas. */
function maquinas_escolhidas(int $salaId, ?array $hostIds): array
{
    $sql = 'SELECT host_id, host_nome, porta_id, protegida FROM v_maquina WHERE sala_id = ?';
    $params = [$salaId];
    if ($hostIds !== null) {
        if ($hostIds === []) {
            return [];
        }
        $sql .= ' AND host_id IN (' . implode(',', array_fill(0, count($hostIds), '?')) . ')';
        $params = array_merge($params, $hostIds);
    }
    $st = db()->prepare($sql . ' ORDER BY host_nome');
    $st->execute($params);
    return $st->fetchAll();
}

/**
 * Início de um bloqueio agendado, a partir do campo datetime-local do formulário
 * (ex.: 2026-11-14T14:30). null se inválido, no passado (precisa ser pelo menos
 * no minuto seguinte, para o cron não perder o horário) ou a mais de 30 dias.
 */
function inicio_agendado(mixed $texto): ?DateTimeImmutable
{
    if (!is_string($texto)) {
        return null;
    }
    $d = DateTimeImmutable::createFromFormat('!Y-m-d\TH:i', $texto);
    if ($d === false) {
        return null;
    }
    $agora = new DateTimeImmutable('now');
    $proximoMinuto = $agora->setTime((int) $agora->format('H'), (int) $agora->format('i'))->modify('+1 minute');
    if ($d < $proximoMinuto || $d > $agora->modify('+30 days')) {
        return null;
    }
    return $d;
}

/**
 * Bloqueio imediato ($inicio = null) ou agendado. $hostIds = null: sala inteira.
 * Devolve ['tipo' => 'ok'|'aviso'|'erro', 'texto' => mensagem para a tela].
 */
function bloquear(array $usuario, array $maquina, ?array $hostIds, int $minutos, ?DateTimeImmutable $inicio = null): array
{
    $escolhidas = maquinas_escolhidas((int) $maquina['sala_id'], $hostIds);
    $bloqueaveis = array_values(array_filter($escolhidas, fn ($m) => !$m['protegida']));
    $protegidas = count($escolhidas) - count($bloqueaveis);
    if ($bloqueaveis === []) {
        return ['tipo' => 'erro', 'texto' => $escolhidas === []
            ? 'Selecione pelo menos uma máquina.'
            : 'As máquinas selecionadas são protegidas e não podem ser bloqueadas.'];
    }

    $agendado = $inicio !== null;
    if (!$agendado) {
        $inicio = new DateTimeImmutable('now');
        // O cron trabalha em minutos: o fim é arredondado para o minuto seguinte
        // (o bloqueio dura no máximo alguns segundos a mais, nunca a menos).
        $fim = $inicio->modify("+$minutos minutes");
        if ((int) $fim->format('s') > 0) {
            $fim = $fim->setTime((int) $fim->format('H'), (int) $fim->format('i'))->modify('+1 minute');
        }
    } else {
        $fim = $inicio->modify("+$minutos minutes");
    }
    $tipo = ($agendado ? 'agendado' : 'imediato') . ($hostIds === null ? ': sala inteira' : '');
    $pdo = db();
    $pdo->beginTransaction();
    try {
        $pdo->prepare(
            'INSERT INTO bloqueio (usuario_id, sala_id, inicio, fim, estado, observacao)
             VALUES (?, ?, ?, ?, \'agendado\', ?)'
        )->execute([
            $usuario['id'], $maquina['sala_id'], $inicio->format('Y-m-d H:i:s'), $fim->format('Y-m-d H:i:s'),
            $tipo,
        ]);
        $bloqueioId = (int) $pdo->lastInsertId();
        $ins = $pdo->prepare('INSERT INTO bloqueio_porta (bloqueio_id, porta_id) VALUES (?, ?)');
        foreach ($bloqueaveis as $m) {
            $ins->execute([$bloqueioId, $m['porta_id']]);
        }
        $pdo->commit();
    } catch (Throwable $e) {
        $pdo->rollBack();
        throw $e;
    }

    if ($agendado) {
        registrar_log('agendar', true, sprintf('bloqueio %d agendado: %d máquina(s), de %s até %s',
            $bloqueioId, count($bloqueaveis), $inicio->format('d/m H:i'), $fim->format('d/m H:i')),
            $usuario['id'], 'web', $bloqueioId);
        $msg = ['tipo' => 'ok', 'texto' => sprintf('Bloqueio agendado: %d máquina(s), de %s até %s.',
            count($bloqueaveis), formatar_data_hora($inicio), formatar_data_hora($fim))];
    } else {
        $r = executar_gerente(['bloquear', '--bloqueio', $bloqueioId, '--usuario', $usuario['login'],
            '--origem', 'web', '--ip-cliente', $maquina['ip_cliente']]);
        $msg = resumo_gerente($r, 'bloqueada(s)', 'até ' . formatar_data_hora($fim));
    }
    if ($protegidas > 0) {
        $msg['texto'] .= " $protegidas protegida(s) não entraram no bloqueio.";
    }
    // Põe no crontab a liberação automática no fim (e, se agendado, o início)
    return com_agenda($msg);
}

/** Cancela um bloqueio AGENDADO (que ainda não começou) da sala. */
function cancelar_agendamento(array $usuario, array $maquina, int $bloqueioId): array
{
    $st = db()->prepare("UPDATE bloqueio SET estado = 'cancelado' WHERE id = ? AND sala_id = ? AND estado = 'agendado'");
    $st->execute([$bloqueioId, $maquina['sala_id']]);
    if ($st->rowCount() === 0) {
        return ['tipo' => 'erro', 'texto' => 'Esse agendamento não existe nesta sala ou já começou.'];
    }
    registrar_log('cancelar', true, "bloqueio $bloqueioId cancelado antes de começar", $usuario['id'], 'web', $bloqueioId);
    return com_agenda(['tipo' => 'ok', 'texto' => 'Agendamento cancelado.']);
}

/** Regrava o crontab depois de uma mudança; se falhar, avisa sem desfazer o que já foi feito. */
function com_agenda(array $msg): array
{
    try {
        sincronizar_agenda();
    } catch (Throwable $e) {
        error_log('[controle-acesso] falha ao atualizar o crontab: ' . $e->getMessage());
        $msg['tipo'] = 'aviso';
        $msg['texto'] .= ' ATENÇÃO: não foi possível atualizar o agendamento automático (crontab); avise o administrador.';
    }
    return $msg;
}

/** Liberação manual. $hostIds = null: sala inteira. */
function liberar_agora(array $usuario, array $maquina, ?array $hostIds): array
{
    $salaId = (int) $maquina['sala_id'];
    $contexto = ['--usuario', $usuario['login'], '--origem', 'web', '--ip-cliente', $maquina['ip_cliente']];
    if ($hostIds === null) {
        $r = executar_gerente(array_merge(['liberar', '--sala', $salaId], $contexto));
    } else {
        $escolhidas = maquinas_escolhidas($salaId, $hostIds);
        if ($escolhidas === []) {
            return ['tipo' => 'erro', 'texto' => 'Selecione pelo menos uma máquina.'];
        }
        $args = ['liberar'];
        foreach ($escolhidas as $m) {
            array_push($args, '--host', $m['host_id']);
        }
        $r = executar_gerente(array_merge($args, $contexto));
    }

    // Liberação manual vale mais que os bloqueios em vigor: as portas liberadas saem
    // deles (o histórico completo fica em log_acao), e o bloqueio que ficar sem
    // nenhuma porta é dado como concluído. Assim o fim automático desses bloqueios
    // não mexe mais nessas máquinas.
    $liberadas = [];
    foreach ($r['dados']['portas'] ?? [] as $p) {
        if (($p['resultado'] ?? '') === 'ok') {
            $liberadas[] = (int) $p['portaId'];
        }
    }
    if ($liberadas !== []) {
        retirar_portas_dos_bloqueios($salaId, $liberadas);
    }
    return com_agenda(resumo_gerente($r, 'liberada(s)', ''));
}

/** Encerra (libera) um bloqueio ativo da sala pelo id. */
function encerrar_bloqueio(array $usuario, array $maquina, int $bloqueioId): array
{
    $st = db()->prepare('SELECT estado FROM bloqueio WHERE id = ? AND sala_id = ?');
    $st->execute([$bloqueioId, $maquina['sala_id']]);
    $estado = $st->fetchColumn();
    if (!in_array($estado, ['ativo', 'erro'], true)) {
        return ['tipo' => 'erro', 'texto' => 'Esse bloqueio não está ativo nesta sala.'];
    }
    $r = executar_gerente(['liberar', '--bloqueio', $bloqueioId, '--usuario', $usuario['login'],
        '--origem', 'web', '--ip-cliente', $maquina['ip_cliente']]);
    return com_agenda(resumo_gerente($r, 'liberada(s)', ''));
}

function retirar_portas_dos_bloqueios(int $salaId, array $portasLiberadas): void
{
    $marcas = implode(',', array_fill(0, count($portasLiberadas), '?'));
    $pdo = db();
    $pdo->beginTransaction();
    try {
        $pdo->prepare(
            "DELETE bp FROM bloqueio_porta bp
               JOIN bloqueio b ON b.id = bp.bloqueio_id
              WHERE b.sala_id = ? AND b.estado IN ('ativo', 'erro') AND bp.porta_id IN ($marcas)"
        )->execute(array_merge([$salaId], $portasLiberadas));
        $pdo->prepare(
            "UPDATE bloqueio b SET b.estado = 'concluido', b.liberado_em = NOW()
              WHERE b.sala_id = ? AND b.estado IN ('ativo', 'erro')
                AND NOT EXISTS (SELECT 1 FROM bloqueio_porta bp WHERE bp.bloqueio_id = b.id)"
        )->execute([$salaId]);
        $pdo->commit();
    } catch (Throwable $e) {
        $pdo->rollBack();
        throw $e;
    }
}

/** Bloqueios ainda em vigor na sala (agendados, ativos ou com erro), com as máquinas de cada um. */
function bloqueios_em_vigor(int $salaId): array
{
    $st = db()->prepare(
        "SELECT b.id, b.inicio, b.fim, b.estado, u.nome AS usuario_nome,
                COUNT(bp.porta_id) AS qtd,
                GROUP_CONCAT(COALESCE(h.nome, CONCAT('porta ', p.rotulo)) ORDER BY h.nome SEPARATOR ', ') AS maquinas
           FROM bloqueio b
           JOIN usuario u ON u.id = b.usuario_id
           LEFT JOIN bloqueio_porta bp ON bp.bloqueio_id = b.id
           LEFT JOIN porta p ON p.id = bp.porta_id
           LEFT JOIN host h ON h.porta_id = bp.porta_id
          WHERE b.sala_id = ? AND b.estado IN ('agendado', 'ativo', 'erro')
          GROUP BY b.id, b.inicio, b.fim, b.estado, u.nome
          ORDER BY b.inicio"
    );
    $st->execute([$salaId]);
    return $st->fetchAll();
}

/** Mensagem para a tela a partir da resposta JSON do gerente. */
function resumo_gerente(array $r, string $verbo, string $complemento): array
{
    $d = $r['dados'];
    if ($d === null || !isset($d['totais'])) {
        $motivo = $d['mensagem'] ?? ($r['erro'] !== '' ? $r['erro'] : 'falha ao executar o gerente SNMP');
        return ['tipo' => 'erro', 'texto' => 'Não foi possível concluir: ' . $motivo];
    }
    $t = $d['totais'];
    $texto = trim("{$t['ok']} máquina(s) $verbo $complemento") . '.';
    $problemas = [];
    foreach ($d['portas'] as $p) {
        if (in_array($p['resultado'] ?? '', ['erro', 'recusado'], true)) {
            $problemas[] = ($p['host'] ?? 'porta ' . $p['porta']) . ': ' . ($p['mensagem'] ?? $p['resultado']);
        }
    }
    if (($t['ignoradas'] ?? 0) > 0 && $verbo === 'liberada(s)') {
        $texto .= " {$t['ignoradas']} continua(m) bloqueada(s) por outro bloqueio em vigor.";
    }
    if ($problemas !== []) {
        $texto .= ' Problemas: ' . implode('; ', $problemas) . '.';
    }
    $tipo = $problemas === [] ? 'ok' : ($t['ok'] > 0 ? 'aviso' : 'erro');
    return ['tipo' => $tipo, 'texto' => $texto];
}

function formatar_data_hora(DateTimeInterface|string $quando): string
{
    $d = is_string($quando) ? new DateTimeImmutable($quando) : $quando;
    $hoje = (new DateTimeImmutable('today'))->format('Y-m-d');
    return $d->format('Y-m-d') === $hoje ? $d->format('H:i') : $d->format('H:i \d\e d/m');
}
