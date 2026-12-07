<?php
/**
 * Tela de login. Só aparece para máquina autorizada (regra 1); quem não é
 * recebe 403 antes mesmo de ver o formulário.
 */
declare(strict_types=1);
require __DIR__ . '/../app/inicio.php';

$maquina = exigir_maquina_autorizada();

if (usuario_logado($maquina) !== null) {
    header('Location: index.php');
    exit;
}

$erro = null;
$login = '';
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $login = trim((string) ($_POST['login'] ?? ''));
    $senha = (string) ($_POST['senha'] ?? '');
    if (!conferir_csrf($_POST['csrf'] ?? null)) {
        $erro = 'A página expirou. Tente entrar de novo.';
    } elseif ($login === '' || $senha === '') {
        $erro = 'Informe o login e a senha.';
    } elseif (fazer_login($login, $senha, $maquina)) {
        header('Location: index.php');
        exit;
    } else {
        $erro = 'Login ou senha incorretos.';
    }
}

cabecalho('Entrar');
?>
<section class="cartao login">
  <h1>Entrar</h1>
  <p class="contexto">
    Máquina autorizada <strong><?= e($maquina['host_nome']) ?></strong>,
    sala <strong><?= e($maquina['sala_nome']) ?></strong>
  </p>
  <?php if ($erro !== null): ?>
    <p class="alerta" role="alert"><?= e($erro) ?></p>
  <?php endif; ?>
  <form method="post" action="login.php" class="formulario">
    <input type="hidden" name="csrf" value="<?= e(token_csrf()) ?>">
    <label for="login">Login</label>
    <input id="login" name="login" type="text" autocomplete="username" required autofocus value="<?= e($login) ?>">
    <label for="senha">Senha</label>
    <input id="senha" name="senha" type="password" autocomplete="current-password" required>
    <button type="submit">Entrar</button>
  </form>
</section>
<?php
rodape();
