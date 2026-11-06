<?php
/**
 * Início comum a todas as páginas: carrega as funções, define cabeçalhos de
 * segurança e trata erros sem expor detalhes ao navegador.
 *
 * A pasta web/app NÃO é acessível pelo navegador (o Apache só serve
 * web/public). As páginas fazem: require __DIR__ . '/../app/inicio.php';
 */
declare(strict_types=1);

ini_set('display_errors', '0');
ini_set('log_errors', '1');
date_default_timezone_set('America/Sao_Paulo');

require __DIR__ . '/config.php';
require __DIR__ . '/banco.php';
require __DIR__ . '/log.php';
require __DIR__ . '/maquina.php';
require __DIR__ . '/sessao.php';
require __DIR__ . '/layout.php';
require __DIR__ . '/gerente.php';
require __DIR__ . '/agenda.php';
require __DIR__ . '/acoes.php';

// Cabeçalhos de segurança: sem iframes de outros sites, sem adivinhar tipo
// de arquivo, sem scripts/estilos de fora do próprio servidor.
header('X-Frame-Options: DENY');
header('X-Content-Type-Options: nosniff');
header('Referrer-Policy: same-origin');
header("Content-Security-Policy: default-src 'self'; frame-ancestors 'none'; form-action 'self'");

set_exception_handler(function (Throwable $e): void {
    error_log('[controle-acesso] ' . $e);
    if (!headers_sent()) {
        http_response_code(500);
    }
    pagina_mensagem('Erro interno', 'Ocorreu um erro inesperado. Tente novamente; se persistir, avise o administrador.');
});
