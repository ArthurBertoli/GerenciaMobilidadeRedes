# Gera (em docs/manual/fonte/) telas de EXEMPLO do sistema (mesmo HTML/CSS da interface) com os dados
# fictícios de teste, para as figuras do manual do usuário.
import html
import os

DIR = os.path.dirname(os.path.abspath(__file__))
e = html.escape

SIMBOLOS = """
<svg xmlns="http://www.w3.org/2000/svg" class="simbolos" aria-hidden="true">
  <symbol id="porta-aberta" viewBox="0 0 24 24">
    <path d="M4 5h16v11h-4v3H8v-3H4z" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/>
    <path d="M8 8.5v3M10.7 8.5v3M13.3 8.5v3M16 8.5v3" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/>
  </symbol>
  <symbol id="porta-fechada" viewBox="0 0 24 24">
    <path d="M4 5h16v11h-4v3H8v-3H4z" fill="currentColor" fill-opacity=".2" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/>
    <path d="M9 7.5l6 6.5M15 7.5l-6 6.5" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>
  </symbol>
  <symbol id="porta-desconhecida" viewBox="0 0 24 24">
    <path d="M4 5h16v11h-4v3H8v-3H4z" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" stroke-dasharray="3 2.5"/>
  </symbol>
</svg>"""

ICONE = {"liberada": "porta-aberta", "bloqueada": "porta-fechada"}
ROTULO = {"liberada": "Liberada", "bloqueada": "Bloqueada", "sem_resposta": "Switch sem resposta"}


def pagina(titulo, corpo, logado=True, sala="TESTE-F203", com_topo=True):
    if not com_topo:
        return f"""<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<title>{e(titulo)}</title><link rel="stylesheet" href="../../../web/public/css/estilo.css"></head>
<body style="background:#fff"><main style="padding:12px">{corpo}</main>{SIMBOLOS}</body></html>"""
    topo = ""
    if logado:
        topo = f"""<div class="sessao"><span>Sala <strong>{sala}</strong></span>
      <span>Professor de teste</span>
      <form><button type="button" class="botao-link">Sair</button></form></div>"""
    return f"""<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<title>{e(titulo)}</title><link rel="stylesheet" href="../../../web/public/css/estilo.css">
<style>@media (prefers-color-scheme: dark) {{ :root {{ color-scheme: light; }} }}</style></head>
<body><header class="topo"><div class="marca">Controle de Acesso à Internet</div>{topo}</header>
<main>{corpo}</main>{SIMBOLOS}</body></html>"""


def status(st):
    return (f'<span class="status st-{st}"><svg class="icone-porta"><use href="#{ICONE.get(st, "porta-desconhecida")}"></use></svg>'
            f'<span class="rotulo">{ROTULO[st]}</span></span>')


def barra(agendar=False):
    data = 'value="2026-11-24T16:00"' if agendar else ""
    return f"""<div class="barra-acoes"><div class="campos-bloqueio">
  <fieldset class="prazo"><legend>Quando</legend>
    <label class="opcao"><input type="radio" name="q" {'' if agendar else 'checked'}> Agora</label>
    <label class="opcao"><input type="radio" name="q" {'checked' if agendar else ''}> Agendar para</label>
    <input type="datetime-local" {data}></fieldset>
  <fieldset class="prazo"><legend>Prazo do bloqueio</legend>
    <input type="number" value="{'90' if agendar else '1'}">
    <select><option {'selected' if agendar else ''}>minuto(s)</option><option {'' if agendar else 'selected'}>hora(s)</option><option>dia(s)</option></select>
  </fieldset></div>
  <div class="botoes">
    <button type="button" class="b-bloquear">Bloquear selecionadas</button>
    <button type="button" class="b-bloquear">Bloquear sala inteira</button>
    <span class="separador"></span>
    <button type="button" class="b-liberar">Liberar selecionadas</button>
    <button type="button" class="b-liberar">Liberar sala inteira</button>
  </div></div>"""


MAQUINAS = [
    # nome, ip, mac, switch, porta, ifindex, status, cabo, protegida, esta, marcada
    ("TESTE-F203-PROF", "192.0.2.101", "02:00:00:00:00:01", "TESTE-sw-a", "2", 2, "liberada", "conectado", True, True, False),
    ("TESTE-F203-PC01", "192.0.2.111", "02:00:00:00:00:11", "TESTE-sw-a", "3", 3, "bloqueada", "desconectado", False, False, False),
    ("TESTE-F203-PC02", "192.0.2.112", "02:00:00:00:00:12", "TESTE-sw-a", "4", 4, "liberada", "conectado", False, False, True),
    ("TESTE-F203-PC03", "192.0.2.113", "02:00:00:00:00:13", "TESTE-sw-b", "2", 2, "liberada", "conectado", False, False, True),
    ("TESTE-F203-PC04", "192.0.2.114", "02:00:00:00:00:14", "TESTE-sw-b", "3", 3, "liberada", "desconectado", False, False, False),
]


def tabela():
    linhas = []
    for n, ip, mac, sw, porta, idx, st, cabo, prot, esta, marc in MAQUINAS:
        etq = ('<span class="etiqueta">esta máquina</span>' if esta else "") + \
              ('<span class="etiqueta protegida">protegida</span>' if prot else "")
        linhas.append(f"""<tr class="{'esta-maquina' if esta else ''}">
<td class="col-sel"><input type="checkbox" {'checked' if marc else ''}></td>
<td><label class="nome">{n}</label>{etq}</td><td class="mono">{ip}</td><td class="mono">{mac}</td>
<td class="porta-switch">{sw} · porta {porta} <span class="apagado">(ifIndex {idx})</span></td>
<td>{status(st)}</td><td class="apagado cabo">{cabo}</td></tr>""")
    return f"""<div class="tabela-rolagem"><table class="maquinas"><thead><tr>
<th class="col-sel"><input type="checkbox"></th><th>Máquina</th><th>IP</th><th>MAC</th><th>Porta do switch</th><th>Status</th><th>Cabo</th>
</tr></thead><tbody>{''.join(linhas)}</tbody></table></div>
<p class="dica">Máquinas <span class="etiqueta protegida">protegidas</span> (a máquina autorizada e as ligações com outros
equipamentos) nunca são bloqueadas, mesmo se selecionadas.</p>"""


BLOQUEIOS = """<section class="bloqueios"><h2>Bloqueios ativos e agendados</h2><ul class="lista-bloqueios">
<li><div><span class="estado e-ativo">Ativo</span> <strong>1 máquina(s)</strong> de 14:00 até <strong>15:00</strong>
<span class="apagado"> · por Professor de teste</span><div class="apagado maquinas-bloqueio">TESTE-F203-PC01</div>
<div class="apagado maquinas-bloqueio">Libera sozinho às 15:00 (crontab).</div></div>
<form><button type="button" class="b-liberar">Liberar agora</button></form></li>
<li><div><span class="estado e-agendado">Agendado</span> <strong>4 máquina(s)</strong> de 16:00 de 24/11 até <strong>17:30 de 24/11</strong>
<span class="apagado"> · por Professor de teste</span><div class="apagado maquinas-bloqueio">TESTE-F203-PC01, TESTE-F203-PC02, TESTE-F203-PC03, TESTE-F203-PC04</div>
<div class="apagado maquinas-bloqueio">Bloqueia sozinho às 16:00 de 24/11 e libera às 17:30 de 24/11 (crontab).</div></div>
<form><button type="button" class="b-liberar">Cancelar agendamento</button></form></li>
</ul></section>"""

RESUMO = """<section class="resumo"><div><h1>Sala TESTE-F203</h1>
<p class="contexto">5 máquina(s) em 2 switch(es) · atualizado às <time>14:05:30</time>
<span class="situacao">· atualização automática a cada 5 s</span></p></div>
<ul class="contagem"><li class="st-liberada"><strong>4</strong> liberada(s)</li><li class="st-bloqueada"><strong>1</strong> bloqueada(s)</li></ul></section>"""

paginas = {
    "tela-login.html": pagina("Entrar", """<section class="cartao login"><h1>Entrar</h1>
<p class="contexto">Máquina autorizada <strong>TESTE-F203-PROF</strong>, sala <strong>TESTE-F203</strong></p>
<form class="formulario"><label>Login</label><input type="text" value="professor">
<label>Senha</label><input type="password" value="xxxxxxxxxx"><button type="button">Entrar</button></form></section>""", logado=False),
    "tela-negado.html": pagina("Acesso não autorizado", """<section class="cartao mensagem"><h1>Acesso não autorizado</h1>
<p>Este sistema só pode ser usado a partir de uma máquina autorizada da sala. Se esta deveria ser uma máquina autorizada,
peça ao administrador para conferir o cadastro.</p></section>""", logado=False),
    "tela-principal.html": pagina("Sala TESTE-F203", RESUMO
        + '<p class="mensagem-acao m-ok">1 máquina(s) bloqueada(s) até 15:00.</p>'
        + barra() + tabela() + BLOQUEIOS),
    "tela-agendar.html": pagina("Agendar", barra(agendar=True)),
    "tela-erro-prazo.html": pagina("Erro", '<p class="mensagem-acao m-erro">Informe o prazo do bloqueio (de 1 minuto a 30 dias). '
                                   'Todo bloqueio precisa de prazo.</p>'),
    "tela-icones.html": pagina("Ícones", '<p style="display:flex;gap:18px;font-size:1.05rem">'
                               + status("liberada") + status("bloqueada")
                               + '<span class="status st-sem_resposta"><svg class="icone-porta"><use href="#porta-desconhecida"></use></svg>'
                               + '<span class="rotulo">Switch sem resposta</span></span></p>', com_topo=False),
}
for nome, conteudo in paginas.items():
    with open(os.path.join(DIR, nome), "w", encoding="utf-8") as f:
        f.write(conteudo)
print("ok:", ", ".join(paginas))
