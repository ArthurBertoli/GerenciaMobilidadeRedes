<?php
/**
 * GET api/status.php -> JSON com o estado atual da sala, para a atualização
 * automática da tela (polling AJAX, regra 6): status de cada porta lido do
 * switch na hora, contagens e a lista de bloqueios ativos e agendados.
 * Respostas de erro também em JSON (401 sessão expirada, 403 máquina não autorizada).
 */
declare(strict_types=1);
require __DIR__ . '/../../app/inicio.php';

[$usuario, $maquina] = exigir_login(true);
$salaId = (int) $maquina['sala_id'];

resolver_atrasados();

$maquinas = [];
$totais = ['liberada' => 0, 'bloqueada' => 0, 'sem_resposta' => 0, 'erro' => 0];
foreach (status_da_sala($salaId) as $m) {
    $totais[$m['status']]++;
    $maquinas[] = [
        'portaId' => (int) $m['porta_id'],
        'status' => $m['status'],
        'rotulo' => ROTULO_STATUS[$m['status']],
        'cabo' => $m['cabo'],
        'mensagem' => $m['mensagem'],
    ];
}

$bloqueios = [];
foreach (bloqueios_em_vigor($salaId) as $b) {
    $bloqueios[] = [
        'id' => (int) $b['id'],
        'estado' => $b['estado'],
        'rotuloEstado' => ROTULO_ESTADO[$b['estado']] ?? $b['estado'],
        'qtd' => (int) $b['qtd'],
        'maquinas' => $b['maquinas'],
        'inicio' => formatar_data_hora($b['inicio']),
        'fim' => formatar_data_hora($b['fim']),
        'usuario' => $b['usuario_nome'],
    ];
}

responder_json([
    'ok' => true,
    'sala' => $maquina['sala_nome'],
    'atualizado' => date('H:i:s'),
    'totais' => $totais,
    'maquinas' => $maquinas,
    'bloqueios' => $bloqueios,
]);
