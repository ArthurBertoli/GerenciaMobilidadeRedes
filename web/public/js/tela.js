// Tela principal: seleção de máquinas e confirmação de ações em massa.
// (Arquivo próprio porque a política de segurança da página bloqueia scripts embutidos.)
(function () {
  'use strict';

  // "Selecionar todas" marca só as máquinas bloqueáveis (as protegidas ficam de fora)
  var todas = document.getElementById('selecionar-todas');
  if (todas) {
    todas.addEventListener('change', function () {
      document.querySelectorAll('input.sel-maquina').forEach(function (c) { c.checked = todas.checked; });
    });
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
  document.querySelectorAll('form').forEach(function (f) {
    f.addEventListener('submit', function () {
      setTimeout(function () {
        f.querySelectorAll('button').forEach(function (b) { b.disabled = true; });
      }, 0);
    });
  });
})();
