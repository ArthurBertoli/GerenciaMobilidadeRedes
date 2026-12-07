<?php
/** Encerra a sessão. Só aceita POST com token CSRF (um link de outro site não desloga ninguém). */
declare(strict_types=1);
require __DIR__ . '/../app/inicio.php';

$maquina = exigir_maquina_autorizada();
$usuario = usuario_logado($maquina);

if ($_SERVER['REQUEST_METHOD'] === 'POST' && conferir_csrf($_POST['csrf'] ?? null) && $usuario !== null) {
    registrar_log('logout', true, "na máquina {$maquina['host_nome']}", $usuario['id']);
    encerrar_sessao();
}
header('Location: login.php');
exit;
