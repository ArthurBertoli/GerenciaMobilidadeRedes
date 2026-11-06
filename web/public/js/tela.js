// Tela principal: seleção de máquinas, confirmações e ATUALIZAÇÃO AUTOMÁTICA.
// (Arquivo próprio porque a política de segurança da página bloqueia scripts embutidos.)
(function () {
  'use strict';

  var INTERVALO_MS = 5000;           // de quanto em quanto tempo consulta o status
  var SIMBOLO = { liberada: 'porta-aberta', bloqueada: 'porta-fechada' };
  var enviando = false;              // um formulário foi enviado: não atualiza mais esta página

  // ---------------------------------------------------------------- seleção e formulários

  // "Selecionar todas" marca só as máquinas bloqueáveis (as protegidas ficam de fora)
  var todas = document.getElementById('selecionar-todas');
  if (todas) {
    todas.addEventListener('change', function () {
      document.querySelectorAll('input.sel-maquina').forEach(function (c) { c.checked = todas.checked; });
    });
  }

  // "Agendar para": a data passa a ser obrigatória; clicar na data já marca "Agendar"
  var inicio = document.getElementById('inicio');
  var agendarRadio = document.getElementById('quando-agendar');
  if (inicio && agendarRadio) {
    var exigirData = function () { inicio.required = agendarRadio.checked; };
    document.querySelectorAll('input[name="quando"]').forEach(function (r) { r.addEventListener('change', exigirData); });
    inicio.addEventListener('focus', function () { agendarRadio.checked = true; exigirData(); });
    exigirData();
  }

  // Pede confirmação antes de ações sobre a sala inteira
  document.querySelectorAll('button[data-confirmar]').forEach(function (b) {
    b.addEventListener('click', function (ev) {
      if (!window.confirm(b.getAttribute('data-confirmar'))) {
        ev.preventDefault();
      }
    });
  });

  // Evita clique duplo: depois de enviar, desabilita os botões do formulário
  function aoEnviar(ev) {
    var f = ev.currentTarget;
    enviando = true;
    setTimeout(function () {
      f.querySelectorAll('button').forEach(function (b) { b.disabled = true; });
    }, 0);
  }
  document.querySelectorAll('form').forEach(function (f) { f.addEventListener('submit', aoEnviar); });

  // ---------------------------------------------------------------- atualização automática (regra 6)
  // A cada INTERVALO_MS pede api/status.php (que consulta o switch via gerente SNMP)
  // e atualiza só o que mudou: status e ícone de cada porta, cabo, contagens e a
  // lista de bloqueios. Seleções e campos preenchidos não são perdidos.

  var tabela = document.querySelector('table.maquinas');
  var listaBloqueios = document.getElementById('lista-bloqueios');
  var situacao = document.getElementById('situacao-atualizacao');
  var temporizador = null;
  var consultando = false;

  function proxima(ms) {
    clearTimeout(temporizador);
    temporizador = setTimeout(atualizar, ms);
  }

  function mostrarSituacao(texto, erro) {
    if (!situacao) { return; }
    situacao.textContent = texto;
    situacao.classList.toggle('erro', !!erro);
  }

  function atualizar() {
    if (enviando || consultando) { return; }
    if (document.hidden) { return; }   // aba em segundo plano: retoma quando voltar
    consultando = true;
    fetch('api/status.php', { credentials: 'same-origin', cache: 'no-store', headers: { Accept: 'application/json' } })
      .then(function (r) {
        if (r.status === 401) { window.location.href = 'login.php'; throw new Error('sessão expirada'); }
        if (r.status === 403) { window.location.reload(); throw new Error('máquina não autorizada'); }
        if (!r.ok) { throw new Error('HTTP ' + r.status); }
        return r.json();
      })
      .then(function (dados) {
        aplicar(dados);
        mostrarSituacao('· atualização automática a cada ' + (INTERVALO_MS / 1000) + ' s', false);
      })
      .catch(function () {
        mostrarSituacao('· sem contato com o servidor; tentando de novo…', true);
      })
      .finally(function () {
        consultando = false;
        if (!enviando) { proxima(INTERVALO_MS); }
      });
  }

  function texto(id, valor) {
    var e = document.getElementById(id);
    if (e) { e.textContent = valor; }
  }

  function aplicar(d) {
    texto('atualizado', d.atualizado);
    texto('total-liberada', d.totais.liberada);
    texto('total-bloqueada', d.totais.bloqueada);
    var semStatus = d.totais.sem_resposta + d.totais.erro;
    texto('total-sem-status', semStatus);
    var itemSemStatus = document.getElementById('item-sem-status');
    if (itemSemStatus) { itemSemStatus.hidden = semStatus === 0; }

    if (tabela) {
      d.maquinas.forEach(function (m) {
        var tr = tabela.querySelector('tr[data-porta-id="' + m.portaId + '"]');
        if (!tr) { return; }
        var st = tr.querySelector('.status');
        var mudou = !st.classList.contains('st-' + m.status);
        st.className = 'status st-' + m.status;
        if (m.mensagem) { st.title = m.mensagem; } else { st.removeAttribute('title'); }
        st.querySelector('.rotulo').textContent = m.rotulo;
        st.querySelector('use').setAttribute('href', '#' + (SIMBOLO[m.status] || 'porta-desconhecida'));
        tr.querySelector('.cabo').textContent = m.cabo || '—';
        if (mudou) {                      // destaca a linha que mudou de status
          tr.classList.remove('mudou');
          void tr.offsetWidth;            // reinicia a animação
          tr.classList.add('mudou');
        }
      });
    }
    desenharBloqueios(d.bloqueios);
  }

  function el(tag, classe, conteudo) {
    var e = document.createElement(tag);
    if (classe) { e.className = classe; }
    if (conteudo !== undefined && conteudo !== null) { e.textContent = conteudo; }
    return e;
  }

  function oculto(nome, valor) {
    var i = el('input');
    i.type = 'hidden';
    i.name = nome;
    i.value = valor;
    return i;
  }

  // Redesenha a lista de bloqueios (só se mudou e se o usuário não estiver com o foco nela)
  function desenharBloqueios(lista) {
    if (!listaBloqueios) { return; }
    var assinatura = JSON.stringify(lista);
    if (listaBloqueios.dataset.assinatura === assinatura) { return; }
    if (listaBloqueios.contains(document.activeElement)) { return; }
    listaBloqueios.dataset.assinatura = assinatura;

    var csrf = document.getElementById('bloqueios').dataset.csrf;
    document.getElementById('sem-bloqueios').hidden = lista.length > 0;
    listaBloqueios.textContent = '';
    lista.forEach(function (b) {
      var li = el('li');
      var info = el('div');
      info.appendChild(el('span', 'estado e-' + b.estado, b.rotuloEstado));
      info.appendChild(document.createTextNode(' '));
      info.appendChild(el('strong', null, b.qtd + ' máquina(s)'));
      info.appendChild(document.createTextNode(' de ' + b.inicio + ' até '));
      info.appendChild(el('strong', null, b.fim));
      info.appendChild(el('span', 'apagado', ' · por ' + b.usuario));
      info.appendChild(el('div', 'apagado maquinas-bloqueio', b.maquinas || ''));
      info.appendChild(el('div', 'apagado maquinas-bloqueio', b.estado === 'agendado'
        ? 'Bloqueia sozinho às ' + b.inicio + ' e libera às ' + b.fim + ' (crontab).'
        : 'Libera sozinho às ' + b.fim + ' (crontab).'));
      li.appendChild(info);

      var f = el('form');
      f.method = 'post';
      f.action = 'index.php';
      f.appendChild(oculto('csrf', csrf));
      f.appendChild(oculto('bloqueio', String(b.id)));
      var agendado = b.estado === 'agendado';
      var botao = el('button', 'b-liberar', agendado ? 'Cancelar agendamento' : 'Liberar agora');
      botao.type = 'submit';
      botao.name = 'acao';
      botao.value = agendado ? 'cancelar' : 'encerrar';
      f.appendChild(botao);
      f.addEventListener('submit', aoEnviar);
      li.appendChild(f);
      listaBloqueios.appendChild(li);
    });
  }

  if (tabela || listaBloqueios) {
    mostrarSituacao('· atualização automática a cada ' + (INTERVALO_MS / 1000) + ' s', false);
    proxima(INTERVALO_MS);
    // Ao voltar para a aba, atualiza na hora
    document.addEventListener('visibilitychange', function () {
      if (!document.hidden) { proxima(0); }
    });
  }
})();
