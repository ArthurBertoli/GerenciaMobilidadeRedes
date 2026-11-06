<?php
/**
 * Sincroniza a agenda pela linha de comando (usado pelo crontab):
 * executa o que ficou atrasado e regrava o crontab a partir do banco.
 *
 * Roda como o usuário do Apache (www-data), dono do crontab do sistema:
 *   - depois de cada entrada executada (scripts/cron-executar.sh);
 *   - a cada 10 minutos, como faxina (linha fixa no crontab).
 */
declare(strict_types=1);

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}
date_default_timezone_set('America/Sao_Paulo');

$app = __DIR__ . '/../web/app';
require "$app/config.php";
require "$app/banco.php";
require "$app/log.php";
require "$app/gerente.php";
require "$app/agenda.php";

try {
    foreach (sincronizar_agenda() as $feito) {
        echo date('Y-m-d H:i:s') . " faxina: $feito\n";
    }
} catch (Throwable $e) {
    fwrite(STDERR, date('Y-m-d H:i:s') . ' erro ao sincronizar a agenda: ' . $e->getMessage() . "\n");
    exit(1);
}
