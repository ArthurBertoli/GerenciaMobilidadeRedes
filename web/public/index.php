<?php
/**
 * Tela principal: as máquinas da sala da máquina autorizada (regra 2), com
 * nome, IP, MAC, porta do switch e status (regra 6), e as ações de
 * bloqueio/liberação imediatos (regras 4 e 5).
 *
 * O status vem do switch na hora (SNMP GET pelo gerente):
 *  - ifAdminStatus = down -> Bloqueada (fomos nós que desligamos a porta)
 *  - ifAdminStatus = up   -> Liberada
 *  - ifOperStatus mostra se há cabo/máquina ligada (informação extra)
 */
declare(strict_types=1);
require __DIR__ . '/../app/inicio.php';

[$usuario, $maquina] = exigir_login();

// ---------------------------------------------------------------- ações (POST)
// Padrão Post/Redirect/Get: processa, guarda a mensagem na sessão e redireciona,
// para um F5 não repetir o bloqueio.
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $acao = (string) ($_POST['acao'] ?? '');
    if (!conferir_csrf($_POST['csrf'] ?? null)) {
        $msg = ['tipo' => 'erro', 'texto' => 'A página expirou. Tente de novo.'];
    } elseif (in_array($acao, ['bloquear_selecionadas', 'bloquear_sala'], true)) {
        $minutos = prazo_em_minutos($_POST['prazo'] ?? null, $_POST['unidade'] ?? null);
        $agendar = ($_POST['quando'] ?? 'agora') === 'agendar';
        $inicio = $agendar ? inicio_agendado($_POST['inicio'] ?? null) : null;
        if ($minutos === null) {
            $msg = ['tipo' => 'erro', 'texto' => 'Informe o prazo do bloqueio (de 1 minuto a 30 dias). Todo bloqueio precisa de prazo.'];
        } elseif ($agendar && $inicio === null) {
            $msg = ['tipo' => 'erro', 'texto' => 'Informe um início válido: a partir do próximo minuto e até 30 dias à frente.'];
        } else {
            $hosts = $acao === 'bloquear_sala' ? null : ids_do_formulario($_POST['hosts'] ?? []);
            $msg = bloquear($usuario, $maquina, $hosts, $minutos, $inicio);
        }
    } elseif ($acao === 'cancelar') {
        $msg = cancelar_agendamento($usuario, $maquina, (int) ($_POST['bloqueio'] ?? 0));
    } elseif ($acao === 'liberar_selecionadas') {
        $msg = liberar_agora($usuario, $maquina, ids_do_formulario($_POST['hosts'] ?? []));
    } elseif ($acao === 'liberar_sala') {
        $msg = liberar_agora($usuario, $maquina, null);
    } elseif ($acao === 'encerrar') {
        $msg = encerrar_bloqueio($usuario, $maquina, (int) ($_POST['bloqueio'] ?? 0));
    } else {
        $msg = ['tipo' => 'erro', 'texto' => 'Ação desconhecida.'];
    }
    $_SESSION['mensagem'] = $msg;
    header('Location: index.php');
    exit;
}

$mensagem = $_SESSION['mensagem'] ?? null;
unset($_SESSION['mensagem']);

// ---------------------------------------------------------------- dados
// Se algum horário passou sem execução (servidor desligado, cron parado), resolve agora
$atrasados = db()->query(
    "SELECT COUNT(*) FROM bloqueio
      WHERE (estado IN ('ativo', 'erro') AND fim <= NOW() - INTERVAL " . ATRASO_TOLERADO_MIN . " MINUTE)
         OR (estado = 'agendado' AND inicio <= NOW() - INTERVAL " . ATRASO_TOLERADO_MIN . " MINUTE)"
)->fetchColumn();
if ($atrasados > 0) {
    com_agenda(['tipo' => 'ok', 'texto' => '']);
}

$maquinas = status_da_sala((int) $maquina['sala_id']);
$bloqueios = bloqueios_em_vigor((int) $maquina['sala_id']);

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
const ROTULO_ESTADO = ['agendado' => 'Agendado', 'ativo' => 'Ativo', 'erro' => 'Com erro'];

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

<?php if ($mensagem !== null): ?>
  <p class="mensagem-acao m-<?= e($mensagem['tipo']) ?>" role="status"><?= e($mensagem['texto']) ?></p>
<?php endif; ?>

<?php if ($maquinas === []): ?>
  <section class="cartao"><p>Nenhuma máquina cadastrada nesta sala. Peça ao administrador para conferir o cadastro.</p></section>
<?php else: ?>
<form method="post" action="index.php" id="form-acoes">
  <input type="hidden" name="csrf" value="<?= e(token_csrf()) ?>">

  <div class="barra-acoes">
    <div class="campos-bloqueio">
      <fieldset class="prazo">
        <legend>Quando</legend>
        <label class="opcao"><input type="radio" name="quando" value="agora" checked> Agora</label>
        <label class="opcao"><input type="radio" name="quando" value="agendar" id="quando-agendar"> Agendar para</label>
        <input type="datetime-local" name="inicio" id="inicio" aria-label="Início do bloqueio agendado"
               min="<?= e((new DateTimeImmutable('+1 minute'))->format('Y-m-d\TH:i')) ?>"
               max="<?= e((new DateTimeImmutable('+30 days'))->format('Y-m-d\TH:i')) ?>">
      </fieldset>
      <fieldset class="prazo">
        <legend>Prazo do bloqueio</legend>
        <input type="number" name="prazo" id="prazo" min="1" max="43200" value="1" required aria-label="Quantidade">
        <select name="unidade" id="unidade" aria-label="Unidade">
          <option value="minutos">minuto(s)</option>
          <option value="horas" selected>hora(s)</option>
          <option value="dias">dia(s)</option>
        </select>
      </fieldset>
    </div>
    <div class="botoes">
      <button type="submit" name="acao" value="bloquear_selecionadas" class="b-bloquear">Bloquear selecionadas</button>
      <button type="submit" name="acao" value="bloquear_sala" class="b-bloquear b-sala"
              data-confirmar="Bloquear TODAS as máquinas da sala <?= e($maquina['sala_nome']) ?>? As protegidas ficam de fora.">Bloquear sala inteira</button>
      <span class="separador" aria-hidden="true"></span>
      <button type="submit" name="acao" value="liberar_selecionadas" class="b-liberar" formnovalidate>Liberar selecionadas</button>
      <button type="submit" name="acao" value="liberar_sala" class="b-liberar" formnovalidate>Liberar sala inteira</button>
    </div>
  </div>

  <div class="tabela-rolagem">
    <table class="maquinas">
      <thead>
        <tr>
          <th scope="col" class="col-sel"><input type="checkbox" id="selecionar-todas" title="Selecionar todas" aria-label="Selecionar todas as máquinas bloqueáveis"></th>
          <th scope="col">Máquina</th>
          <th scope="col">IP</th>
          <th scope="col">MAC</th>
          <th scope="col">Porta do switch</th>
          <th scope="col">Status</th>
          <th scope="col">Cabo</th>
        </tr>
      </thead>
      <tbody>
      <?php foreach ($maquinas as $m): $esta = $m['host_mac'] === $maquina['host_mac']; ?>
        <tr data-porta-id="<?= e($m['porta_id']) ?>" class="<?= $esta ? 'esta-maquina' : '' ?>">
          <td class="col-sel">
            <input type="checkbox" name="hosts[]" value="<?= e($m['host_id']) ?>" id="h<?= e($m['host_id']) ?>"
                   class="<?= $m['protegida'] ? 'sel-protegida' : 'sel-maquina' ?>"
                   aria-label="Selecionar <?= e($m['host_nome']) ?>">
          </td>
          <td>
            <label for="h<?= e($m['host_id']) ?>" class="nome"><?= e($m['host_nome']) ?></label>
            <?php if ($esta): ?><span class="etiqueta">esta máquina</span><?php endif; ?>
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
  <p class="dica">Máquinas <span class="etiqueta protegida">protegidas</span> (a máquina autorizada e as ligações com outros
     equipamentos) nunca são bloqueadas, mesmo se selecionadas.</p>
</form>
<?php endif; ?>

<section class="bloqueios">
  <h2>Bloqueios em vigor</h2>
  <?php if ($bloqueios === []): ?>
    <p class="contexto">Nenhum bloqueio em vigor nesta sala.</p>
  <?php else: ?>
    <ul class="lista-bloqueios">
    <?php foreach ($bloqueios as $b): ?>
      <li>
        <div>
          <span class="estado e-<?= e($b['estado']) ?>"><?= e(ROTULO_ESTADO[$b['estado']] ?? $b['estado']) ?></span>
          <strong><?= e($b['qtd']) ?> máquina(s)</strong>
          de <?= e(formatar_data_hora($b['inicio'])) ?> até <strong><?= e(formatar_data_hora($b['fim'])) ?></strong>
          <span class="apagado">· por <?= e($b['usuario_nome']) ?></span>
          <div class="apagado maquinas-bloqueio"><?= e($b['maquinas']) ?></div>
          <div class="apagado maquinas-bloqueio">
            <?= $b['estado'] === 'agendado'
                ? 'Bloqueia sozinho às ' . e(formatar_data_hora($b['inicio'])) . ' e libera às ' . e(formatar_data_hora($b['fim'])) . ' (crontab).'
                : 'Libera sozinho às ' . e(formatar_data_hora($b['fim'])) . ' (crontab).' ?>
          </div>
        </div>
        <form method="post" action="index.php">
          <input type="hidden" name="csrf" value="<?= e(token_csrf()) ?>">
          <input type="hidden" name="bloqueio" value="<?= e($b['id']) ?>">
          <?php if ($b['estado'] === 'agendado'): ?>
            <button type="submit" name="acao" value="cancelar" class="b-liberar">Cancelar agendamento</button>
          <?php else: ?>
            <button type="submit" name="acao" value="encerrar" class="b-liberar">Liberar agora</button>
          <?php endif; ?>
        </form>
      </li>
    <?php endforeach; ?>
    </ul>
  <?php endif; ?>
</section>
<script src="js/tela.js"></script>
<?php
rodape();
