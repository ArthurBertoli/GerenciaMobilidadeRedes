<?php
/**
 * Registro de ações em log_acao (origem 'web' na interface, 'cron' na agenda).
 * Falha ao gravar o log nunca derruba a página: só vai para o error_log.
 */
declare(strict_types=1);

function registrar_log(string $acao, bool $sucesso, ?string $mensagem = null, ?int $usuarioId = null,
                       string $origem = 'web', ?int $bloqueioId = null): void
{
    try {
        $st = db()->prepare(
            'INSERT INTO log_acao (origem, acao, sucesso, mensagem, usuario_id, bloqueio_id, ip_cliente)
             VALUES (?, ?, ?, ?, ?, ?, ?)'
        );
        $st->execute([
            $origem,
            $acao,
            $sucesso ? 1 : 0,
            $mensagem === null ? null : mb_substr($mensagem, 0, 500),
            $usuarioId,
            $bloqueioId,
            $_SERVER['REMOTE_ADDR'] ?? null,
        ]);
    } catch (Throwable $e) {
        error_log('[controle-acesso] falha ao gravar log: ' . $e->getMessage());
    }
}
