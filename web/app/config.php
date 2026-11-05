<?php
/**
 * Lê o arquivo .env da raiz do projeto (fora do Git e fora de web/public).
 * Nada de configuração fica fixo no código (regra 8): credenciais aqui,
 * o resto (switches, portas, máquinas, usuários) no banco.
 */
declare(strict_types=1);

function config(string $chave, ?string $padrao = null): string
{
    static $valores = null;
    if ($valores === null) {
        $arquivo = getenv('CONTROLE_ENV') ?: dirname(__DIR__, 2) . '/.env';
        $linhas = @file($arquivo, FILE_IGNORE_NEW_LINES);
        if ($linhas === false) {
            throw new RuntimeException("Arquivo de configuração não encontrado: $arquivo");
        }
        $valores = [];
        foreach ($linhas as $linha) {
            $linha = trim($linha);
            if ($linha === '' || $linha[0] === '#') {
                continue;
            }
            $igual = strpos($linha, '=');
            if ($igual > 0) {
                $valores[trim(substr($linha, 0, $igual))] = trim(substr($linha, $igual + 1));
            }
        }
    }
    if (isset($valores[$chave]) && $valores[$chave] !== '') {
        return $valores[$chave];
    }
    if ($padrao !== null) {
        return $padrao;
    }
    throw new RuntimeException("Configuração ausente no .env: $chave");
}
