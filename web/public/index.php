<?php
/**
 * Tela principal (provisória). Por enquanto só confirma máquina, sala e usuário;
 * a lista de máquinas com status entra na etapa de 12/11.
 */
declare(strict_types=1);
require __DIR__ . '/../app/inicio.php';

[$usuario, $maquina] = exigir_login();

cabecalho('Sala ' . $maquina['sala_nome'], $usuario, $maquina);
?>
<section class="cartao">
  <h1>Sala <?= e($maquina['sala_nome']) ?></h1>
  <p>Você entrou como <strong><?= e($usuario['nome']) ?></strong> a partir da máquina autorizada
     <strong><?= e($maquina['host_nome']) ?></strong> (<?= e($maquina['ip_cliente']) ?>, <?= e($maquina['host_mac']) ?>).</p>
  <p class="contexto">A lista de máquinas da sala com o status de cada uma aparece aqui na próxima etapa.</p>
</section>
<?php
rodape();
