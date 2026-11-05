<?php
/** Partes comuns do HTML e escape de saída. */
declare(strict_types=1);

/** Escapa texto para HTML (evita injeção de HTML/JavaScript). */
function e(mixed $texto): string
{
    return htmlspecialchars((string) $texto, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

function cabecalho(string $titulo, ?array $usuario = null, ?array $maquina = null): void
{
    ?><!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><?= e($titulo) ?> · Controle de Acesso</title>
<link rel="stylesheet" href="css/estilo.css">
</head>
<body>
<header class="topo">
  <div class="marca">Controle de Acesso à Internet</div>
  <?php if ($usuario !== null && $maquina !== null): ?>
    <div class="sessao">
      <span>Sala <strong><?= e($maquina['sala_nome']) ?></strong></span>
      <span><?= e($usuario['nome']) ?></span>
      <form method="post" action="logout.php">
        <input type="hidden" name="csrf" value="<?= e(token_csrf()) ?>">
        <button type="submit" class="botao-link">Sair</button>
      </form>
    </div>
  <?php endif; ?>
</header>
<main>
<?php
}

function rodape(): void
{
    ?></main>
</body>
</html>
<?php
}

/** Página simples de mensagem (erro, acesso negado). */
function pagina_mensagem(string $titulo, string $texto): void
{
    cabecalho($titulo);
    echo '<section class="cartao mensagem"><h1>' . e($titulo) . '</h1><p>' . e($texto) . '</p></section>';
    rodape();
}
