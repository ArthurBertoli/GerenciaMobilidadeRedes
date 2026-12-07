<?php
/**
 * Agendamento pelo crontab do Linux (exigência do enunciado).
 *
 * O crontab do usuário do Apache (www-data) é REGRAVADO a partir do banco
 * sempre que algo muda (sincronizar_agenda). O banco é a fonte da verdade:
 *  - bloqueio "agendado"        -> uma linha para bloquear no início e outra para liberar no fim
 *  - bloqueio "ativo" ou "erro" -> uma linha para liberar no fim
 *  - concluído / cancelado      -> nenhuma linha (é assim que a entrada já
 *                                  executada sai do crontab)
 * Linhas de outros sistemas no mesmo crontab são preservadas.
 *
 * Cada linha chama scripts/cron-executar.sh, que roda o gerente e depois
 * sincroniza de novo (removendo a própria entrada). Como o cron não tem
 * campo de ano, uma entrada esquecida dispararia de novo no ano seguinte;
 * por isso ela é sempre removida depois de executada.
 *
 * Há também uma "faxina" a cada 10 minutos (e ao abrir a tela) que executa o
 * que ficou para trás, por exemplo se o servidor estava desligado na hora:
 * nenhum bloqueio passa do prazo (regra 4).
 */
declare(strict_types=1);

const MARCA_CRON = '# controle-acesso:';

function raiz_projeto(): string
{
    return dirname(__DIR__, 2);
}

/** Fuso do relógio do sistema (o cron usa a hora do sistema, que pode ser UTC). */
function fuso_do_sistema(): DateTimeZone
{
    $cfg = config('CRON_FUSO', '');
    if ($cfg !== '') {
        return new DateTimeZone($cfg);
    }
    $link = @readlink('/etc/localtime');
    if (is_string($link) && ($p = strpos($link, 'zoneinfo/')) !== false) {
        try {
            return new DateTimeZone(substr($link, $p + 9));
        } catch (Exception) {
            // cai no padrão abaixo
        }
    }
    return new DateTimeZone('UTC');
}

/** "minuto hora dia mês *" do crontab para um instante (convertido para o fuso do sistema). */
function horario_cron(DateTimeImmutable $quando): string
{
    $q = $quando->setTimezone(fuso_do_sistema());
    return sprintf('%d %d %d %d *', (int) $q->format('i'), (int) $q->format('G'),
        (int) $q->format('j'), (int) $q->format('n'));
}

function linha_bloqueio(DateTimeImmutable $quando, string $acao, int $id): string
{
    return sprintf('%s %s/scripts/cron-executar.sh %s %d %sbloqueio=%d:%s',
        horario_cron($quando), raiz_projeto(), $acao, $id, MARCA_CRON, $id, $acao);
}

function linha_faxina(): string
{
    $raiz = raiz_projeto();
    return "*/10 * * * * /usr/bin/php $raiz/scripts/agenda-cron.php >> $raiz/var/cron.log 2>&1 "
        . MARCA_CRON . 'faxina';
}

/**
 * Executa o que ficou atrasado e regrava o crontab. Devolve uma lista de
 * textos com o que foi feito (para o log da faxina).
 */
function sincronizar_agenda(): array
{
    $trava = fopen(raiz_projeto() . '/var/agenda.lock', 'c');
    if ($trava === false || !flock($trava, LOCK_EX)) {
        throw new RuntimeException('não foi possível travar a agenda (pasta var/ sem permissão?)');
    }
    try {
        $feito = executar_atrasados();

        $agora = new DateTimeImmutable('now');
        $linhas = [linha_faxina()];
        $em_vigor = db()->query(
            "SELECT id, inicio, fim, estado FROM bloqueio WHERE estado IN ('agendado', 'ativo', 'erro') ORDER BY inicio"
        )->fetchAll();
        foreach ($em_vigor as $b) {
            $inicio = new DateTimeImmutable($b['inicio']);
            $fim = new DateTimeImmutable($b['fim']);
            if ($b['estado'] === 'agendado' && $inicio > $agora) {
                $linhas[] = linha_bloqueio($inicio, 'bloquear', (int) $b['id']);
            }
            if ($fim > $agora) {
                $linhas[] = linha_bloqueio($fim, 'liberar', (int) $b['id']);
            }
        }

        $outras = array_values(array_filter(ler_crontab(), fn (string $l) => !str_contains($l, MARCA_CRON)));
        escrever_crontab(array_merge($outras, $linhas));

        // Cópia legível do que foi agendado (o crontab do www-data só o root lê)
        @file_put_contents(
            raiz_projeto() . '/var/crontab-gerado.txt',
            '# Gerado em ' . $agora->format('d/m/Y H:i:s') . ' (horários no fuso do sistema: '
            . fuso_do_sistema()->getName() . ")\n" . implode("\n", $linhas) . "\n"
        );
        return $feito;
    } finally {
        flock($trava, LOCK_UN);
        fclose($trava);
    }
}

/**
 * Bloqueios cujo horário já passou sem execução (servidor desligado, falha do cron...).
 * Só conta como atrasado o que venceu há mais de ATRASO_TOLERADO_MIN minutos: no
 * minuto exato quem age é a própria entrada do cron (evita os dois agirem juntos).
 */
const ATRASO_TOLERADO_MIN = 2;

function executar_atrasados(): array
{
    $agora = new DateTimeImmutable('-' . ATRASO_TOLERADO_MIN . ' minutes');
    $feito = [];
    $em_vigor = db()->query(
        "SELECT id, inicio, fim, estado FROM bloqueio WHERE estado IN ('agendado', 'ativo', 'erro')"
    )->fetchAll();
    foreach ($em_vigor as $b) {
        $id = (int) $b['id'];
        $inicio = new DateTimeImmutable($b['inicio']);
        $fim = new DateTimeImmutable($b['fim']);
        if ($fim <= $agora) {
            if ($b['estado'] === 'agendado') {
                // A janela inteira passou sem o bloqueio acontecer: não faz sentido bloquear agora.
                db()->prepare("UPDATE bloqueio SET estado = 'cancelado' WHERE id = ? AND estado = 'agendado'")
                    ->execute([$id]);
                registrar_log('cancelar', false, "bloqueio $id não executado: o horário passou com o sistema parado",
                    null, 'cron', $id);
                $feito[] = "bloqueio $id: horário passou sem execução, cancelado";
            } else {
                $r = executar_gerente(['liberar', '--bloqueio', $id, '--origem', 'cron']);
                $feito[] = "bloqueio $id: liberação atrasada executada (saída {$r['codigo']})";
            }
        } elseif ($b['estado'] === 'agendado' && $inicio <= $agora) {
            $r = executar_gerente(['bloquear', '--bloqueio', $id, '--origem', 'cron']);
            $feito[] = "bloqueio $id: início atrasado executado (saída {$r['codigo']})";
        }
    }
    return $feito;
}

/**
 * Chamado ao abrir a tela e a cada atualização automática: se algum horário
 * passou sem execução (servidor desligado, cron parado), resolve agora.
 * A consulta é barata; a sincronização só roda quando há atraso de fato.
 */
function resolver_atrasados(): void
{
    $atrasados = db()->query(
        "SELECT COUNT(*) FROM bloqueio
          WHERE (estado IN ('ativo', 'erro') AND fim <= NOW() - INTERVAL " . ATRASO_TOLERADO_MIN . " MINUTE)
             OR (estado = 'agendado' AND inicio <= NOW() - INTERVAL " . ATRASO_TOLERADO_MIN . " MINUTE)"
    )->fetchColumn();
    if ($atrasados > 0) {
        try {
            sincronizar_agenda();
        } catch (Throwable $e) {
            error_log('[controle-acesso] falha ao resolver atrasos: ' . $e->getMessage());
        }
    }
}

/** Linhas do crontab do usuário atual (vazio se ainda não houver crontab). */
function ler_crontab(): array
{
    $proc = proc_open(['crontab', '-l'], [1 => ['pipe', 'w'], 2 => ['pipe', 'w']], $pipes);
    if (!is_resource($proc)) {
        throw new RuntimeException('não foi possível executar o crontab');
    }
    $saida = stream_get_contents($pipes[1]);
    fclose($pipes[1]);
    fclose($pipes[2]);
    if (proc_close($proc) !== 0) {
        return []; // "no crontab for www-data"
    }
    return array_values(array_filter(explode("\n", (string) $saida), fn (string $l) => trim($l) !== ''));
}

function escrever_crontab(array $linhas): void
{
    $proc = proc_open(['crontab', '-'], [0 => ['pipe', 'r'], 1 => ['pipe', 'w'], 2 => ['pipe', 'w']], $pipes);
    if (!is_resource($proc)) {
        throw new RuntimeException('não foi possível executar o crontab');
    }
    fwrite($pipes[0], implode("\n", $linhas) . "\n");
    fclose($pipes[0]);
    $erro = stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);
    if (proc_close($proc) !== 0) {
        throw new RuntimeException('o crontab recusou as linhas: ' . trim((string) $erro));
    }
}
