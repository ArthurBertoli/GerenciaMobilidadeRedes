<?php
/**
 * Login e sessão.
 *
 * - Senhas: o banco guarda só o hash de password_hash(); conferimos com
 *   password_verify(). A senha nunca é gravada nem registrada no log.
 * - A sessão fica PRESA à máquina autorizada (MAC e IP) em que o login foi
 *   feito: se o mesmo cookie aparecer vindo de outra máquina, a sessão cai.
 * - Expira após 30 minutos sem uso.
 * - Formulários levam um token CSRF, para outro site não conseguir enviar
 *   pedidos em nome do usuário logado.
 */
declare(strict_types=1);

const SESSAO_MAX_INATIVO = 30 * 60;

function iniciar_sessao(): void
{
    if (session_status() === PHP_SESSION_ACTIVE) {
        return;
    }
    ini_set('session.use_strict_mode', '1');
    session_name('controle_acesso');
    session_set_cookie_params([
        'lifetime' => 0,
        'path' => '/',
        'httponly' => true,           // JavaScript não lê o cookie
        'samesite' => 'Strict',       // o cookie não vai em pedidos vindos de outros sites
        'secure' => !empty($_SERVER['HTTPS']),
    ]);
    session_start();
}

function token_csrf(): string
{
    iniciar_sessao();
    if (empty($_SESSION['csrf'])) {
        $_SESSION['csrf'] = bin2hex(random_bytes(32));
    }
    return $_SESSION['csrf'];
}

function conferir_csrf(mixed $token): bool
{
    iniciar_sessao();
    return is_string($token) && !empty($_SESSION['csrf']) && hash_equals($_SESSION['csrf'], $token);
}

/** Usuário logado nesta máquina, ou null (e encerra sessões inválidas). */
function usuario_logado(array $maquina): ?array
{
    iniciar_sessao();
    $u = $_SESSION['usuario'] ?? null;
    if (!is_array($u)) {
        return null;
    }
    $outraMaquina = $u['mac'] !== $maquina['host_mac'] || $u['ip'] !== $maquina['ip_cliente'];
    $expirou = time() - (int) ($u['ultimo_uso'] ?? 0) > SESSAO_MAX_INATIVO;
    if ($outraMaquina || $expirou) {
        encerrar_sessao();
        return null;
    }
    $_SESSION['usuario']['ultimo_uso'] = time();
    return $_SESSION['usuario'];
}

/** Confere login e senha; em caso de sucesso, abre a sessão presa a esta máquina. */
function fazer_login(string $login, string $senha, array $maquina): bool
{
    iniciar_sessao();
    $st = db()->prepare('SELECT id, login, nome, senha_hash FROM usuario WHERE login = ? AND ativo = 1');
    $st->execute([$login]);
    $u = $st->fetch();

    // Mesmo sem usuário, roda password_verify para o tempo de resposta não
    // revelar se o login existe.
    $hash = $u['senha_hash'] ?? password_hash(random_bytes(16), PASSWORD_DEFAULT);
    $ok = password_verify($senha, $hash) && $u !== false;

    if (!$ok) {
        registrar_log('login_falhou', false, "login '$login' na máquina {$maquina['host_nome']}");
        sleep(1); // atrasa tentativas de adivinhar senha
        return false;
    }

    session_regenerate_id(true); // novo id de sessão após o login
    $_SESSION['usuario'] = [
        'id' => (int) $u['id'],
        'login' => $u['login'],
        'nome' => $u['nome'],
        'mac' => $maquina['host_mac'],
        'ip' => $maquina['ip_cliente'],
        'sala_id' => (int) $maquina['sala_id'],
        'ultimo_uso' => time(),
    ];
    db()->prepare('UPDATE usuario SET ultimo_acesso = NOW() WHERE id = ?')->execute([$u['id']]);
    registrar_log('login', true, "na máquina {$maquina['host_nome']} (sala {$maquina['sala_nome']})", (int) $u['id']);
    return true;
}

function encerrar_sessao(): void
{
    iniciar_sessao();
    $_SESSION = [];
    $p = session_get_cookie_params();
    setcookie(session_name(), '', [
        'expires' => time() - 3600,
        'path' => $p['path'],
        'httponly' => true,
        'samesite' => 'Strict',
        'secure' => $p['secure'],
    ]);
    session_destroy();
}

/**
 * Toda página protegida começa por aqui: exige máquina autorizada E login.
 * Devolve [usuario, maquina]. $api = true: erros em JSON (401/403) em vez
 * de redirecionar para o login.
 */
function exigir_login(bool $api = false): array
{
    $maquina = exigir_maquina_autorizada($api);
    $usuario = usuario_logado($maquina);
    if ($usuario === null) {
        if ($api) {
            responder_json(['ok' => false, 'erro' => 'sessao_expirada'], 401);
        }
        header('Location: login.php');
        exit;
    }
    return [$usuario, $maquina];
}

/** Envia JSON e encerra. */
function responder_json(array $dados, int $codigo = 200): never
{
    http_response_code($codigo);
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    echo json_encode($dados, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}
