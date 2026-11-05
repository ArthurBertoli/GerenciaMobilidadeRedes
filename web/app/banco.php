<?php
/**
 * Conexão com o MySQL (PDO), usando o usuário da aplicação (DB_USER), que só
 * pode ler a configuração e gravar bloqueios e log.
 */
declare(strict_types=1);

function db(): PDO
{
    static $pdo = null;
    if ($pdo === null) {
        $dsn = sprintf(
            'mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4',
            config('DB_HOST', 'localhost'),
            config('DB_PORT', '3306'),
            config('DB_NAME')
        );
        $pdo = new PDO($dsn, config('DB_USER'), config('DB_PASS'), [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
    }
    return $pdo;
}
