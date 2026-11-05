<?php
/**
 * Tela principal: as máquinas da sala da máquina autorizada (regra 2), com
 * nome, IP, MAC, porta do switch e status (regra 6).
 *
 * O status vem do switch na hora (SNMP GET pelo gerente):
 *  - ifAdminStatus = down -> Bloqueada (fomos nós que desligamos a porta)
 *  - ifAdminStatus = up   -> Liberada
 *  - ifOperStatus mostra se há cabo/máquina ligada (informação extra)
 * A atualização automática, sem recarregar, entra na etapa de 15/11.
 */
declare(strict_types=1);
require __DIR__ . '/../app/inicio.php';

[$usuario, $maquina] = exigir_login();
$maquinas = status_da_sala((int) $maquina['sala_id']);

$totais = ['liberada' => 0, 'bloqueada' => 0, 'sem_resposta' => 0, 'erro' => 0];
foreach ($maquinas as $m) {
    $totais[$m['status']]++;
}
$switches = array_unique(array_column($maquinas, 'switch_nome'));

const ROTULO_STATUS = [
    'liberada' => 'Liberada',
    'bloqueada' => 'Bloqueada',
    'sem_resposta' => 'Switch sem resposta',
    'erro' => 'Erro na consulta',
];

cabecalho('Sala ' . $maquina['sala_nome'], $usuario, $maquina);
?>
<section class="resumo">
  <div>
    <h1>Sala <?= e($maquina['sala_nome']) ?></h1>
    <p class="contexto">
      <?= count($maquinas) ?> máquina(s) em <?= count($switches) ?> switch(es)
      · atualizado às <time><?= e(date('H:i:s')) ?></time>
    </p>
  </div>
  <ul class="contagem" aria-label="Resumo">
    <li class="st-liberada"><strong><?= $totais['liberada'] ?></strong> liberada(s)</li>
    <li class="st-bloqueada"><strong><?= $totais['bloqueada'] ?></strong> bloqueada(s)</li>
    <?php if ($totais['sem_resposta'] + $totais['erro'] > 0): ?>
      <li class="st-sem_resposta"><strong><?= $totais['sem_resposta'] + $totais['erro'] ?></strong> sem status</li>
    <?php endif; ?>
  </ul>
</section>

<?php if ($maquinas === []): ?>
  <section class="cartao"><p>Nenhuma máquina cadastrada nesta sala. Peça ao administrador para conferir o cadastro.</p></section>
<?php else: ?>
<div class="tabela-rolagem">
  <table class="maquinas">
    <thead>
      <tr>
        <th scope="col">Máquina</th>
        <th scope="col">IP</th>
        <th scope="col">MAC</th>
        <th scope="col">Porta do switch</th>
        <th scope="col">Status</th>
        <th scope="col">Cabo</th>
      </tr>
    </thead>
    <tbody>
    <?php foreach ($maquinas as $m): ?>
      <tr data-porta-id="<?= e($m['porta_id']) ?>" class="<?= $m['host_mac'] === $maquina['host_mac'] ? 'esta-maquina' : '' ?>">
        <td>
          <span class="nome"><?= e($m['host_nome']) ?></span>
          <?php if ($m['host_mac'] === $maquina['host_mac']): ?><span class="etiqueta">esta máquina</span><?php endif; ?>
          <?php if ($m['protegida']): ?>
            <span class="etiqueta protegida" title="<?= e('Nunca é bloqueada: ' . $m['motivo_protecao']) ?>">protegida</span>
          <?php endif; ?>
        </td>
        <td class="mono"><?= e($m['host_ip'] ?? '—') ?></td>
        <td class="mono"><?= e($m['host_mac']) ?></td>
        <td class="porta-switch"><?= e($m['switch_nome']) ?> · porta <?= e($m['porta_rotulo']) ?>
            <span class="apagado">(ifIndex <?= e($m['if_index']) ?>)</span></td>
        <td>
          <span class="status st-<?= e($m['status']) ?>" <?= $m['mensagem'] ? 'title="' . e($m['mensagem']) . '"' : '' ?>>
            <?= e(ROTULO_STATUS[$m['status']]) ?>
          </span>
        </td>
        <td class="apagado"><?= e($m['cabo'] ?? '—') ?></td>
      </tr>
    <?php endforeach; ?>
    </tbody>
  </table>
</div>
<?php endif; ?>
<?php
rodape();
