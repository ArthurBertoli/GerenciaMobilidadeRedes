<?php
/**
 * Registro de ações da interface web em log_acao (origem = 'web').
 * Falha ao gravar o log nunca derruba a página: só vai para o error_log.
 */
declare(strict_types=1);

function registrar_log(string $acao, bool $sucesso, ?string $mensagem = null, ?int $usuarioId = null): void
{
    try {
        $st = db()->prepare(
            'INSERT INTO log_acao (origem, acao, sucesso, mensagem, usuario_id, ip_cliente)
             VALUES (\'web\', ?, ?, ?, ?, ?)'
        );
        $st->execute([
            $acao,
            $sucesso ? 1 : 0,
            $mensagem === null ? null : mb_substr($mensagem, 0, 500),
            $usuarioId,
            $_SERVER['REMOTE_ADDR'] ?? null,
        ]);
    } catch (Throwable $e) {
        error_log('[controle-acesso] falha ao gravar log: ' . $e->getMessage());
    }
}
