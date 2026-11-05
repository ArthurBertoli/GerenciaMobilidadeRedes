<?php
/**
 * GET api/status.php -> JSON com as máquinas da sala e o status de cada porta.
 * Usado pela atualização automática da tela (polling AJAX, etapa de 15/11).
 */
declare(strict_types=1);
require __DIR__ . '/../../app/inicio.php';

[$usuario, $maquina] = exigir_login(true);

responder_json([
    'ok' => true,
    'sala' => $maquina['sala_nome'],
    'atualizado' => date('H:i:s'),
    'maquinas' => status_da_sala((int) $maquina['sala_id']),
]);
