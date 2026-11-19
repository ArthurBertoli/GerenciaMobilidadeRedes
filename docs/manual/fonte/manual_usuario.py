"""Manual do Usuário (professor). Gera docs/Manual-do-Usuario.docx."""
import os

from docx_util import Manual

AQUI = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(AQUI, "..", "img")
SAIDA = os.path.join(AQUI, "..", "..", "Manual-do-Usuario.docx")


def img(nome):
    return os.path.join(IMG, nome)


m = Manual("Manual do Usuário")
m.capa("Manual do Usuário",
       "Sistema de Controle de Acesso à Internet via SNMP",
       "Para o professor que bloqueia e libera o acesso das máquinas da sala")
m.sumario()

# ---------------------------------------------------------------- 1
m.h1("1. Para que serve o sistema")
m.p("O sistema permite ao professor **bloquear o acesso à Internet** das máquinas da sala durante uma aula ou "
    "prova, e **liberar** novamente depois. O bloqueio é feito **desligando a porta do switch** em que cada "
    "máquina está ligada; ao liberar, a porta é religada.")
m.p("Tudo é feito por uma página web, aberta no navegador da **máquina autorizada** da sala (normalmente o "
    "computador da mesa do professor). Com ela é possível:")
m.lista([
    "ver todas as máquinas da sala, com nome, IP, MAC, porta do switch e se estão **liberadas** ou **bloqueadas**;",
    "bloquear **uma** máquina, **várias** selecionadas ou a **sala inteira** com um clique;",
    "bloquear **agora** ou **agendar** o bloqueio para uma data e hora futuras;",
    "liberar antes do prazo, ou deixar que o sistema libere **sozinho** no fim do prazo.",
])
m.nota("importante", "Todo bloqueio precisa de um **prazo** (em minutos, horas ou dias). Assim nenhuma máquina "
       "fica bloqueada por esquecimento: no fim do prazo o sistema libera a máquina automaticamente.")
m.nota("atencao", "Como a porta do switch é desligada, a máquina bloqueada fica **sem nenhuma rede** (Internet e rede "
       "local), e não só sem Internet. A mudança é imediata.")

# ---------------------------------------------------------------- 2
m.h1("2. Como entrar no sistema")
m.h2("2.1 Abrir a página")
m.passos([
    "Na **máquina autorizada** da sala, abra o navegador (Edge, Chrome ou Firefox).",
    "Digite o endereço do sistema informado pelo administrador, por exemplo `http://10.0.0.10/`.",
    "Aparece a tela **Entrar**, que já mostra o nome da máquina autorizada e da sala (Figura 1).",
])
m.figura(img("tela-login.png"), 10, "Tela de entrada (dados de exemplo).")
m.h2("2.2 Fazer login")
m.passos([
    "Digite o seu **login** e a sua **senha** (fornecidos pelo administrador).",
    "Clique em **Entrar**. Você vai para a tela principal da sala.",
])
m.p("Se o login ou a senha estiverem errados, aparece a mensagem **\"Login ou senha incorretos.\"** Confira e tente "
    "de novo. A senha nunca é mostrada nem guardada pelo sistema em texto.")
m.h2("2.3 \"Acesso não autorizado\"")
m.p("Por segurança, o sistema **só abre na máquina autorizada** da sala. Em qualquer outro computador aparece a "
    "mensagem da Figura 2, antes mesmo do login.")
m.figura(img("tela-negado.png"), 10, "Mensagem exibida fora da máquina autorizada.")
m.p("Se você está na máquina certa e mesmo assim vê essa mensagem, peça ao administrador para conferir o cadastro "
    "da máquina (ela pode ter sido trocada).")
m.h2("2.4 Sair e tempo de sessão")
m.lista([
    "Para sair, clique em **Sair**, no canto superior direito.",
    "Depois de **30 minutos sem usar** o sistema, a sessão expira e é preciso entrar de novo.",
    "A sessão vale só para a máquina em que o login foi feito.",
])

# ---------------------------------------------------------------- 3
m.h1("3. A tela principal")
m.p("Depois do login aparece a tela da sua sala (Figura 3). Ela tem quatro partes, de cima para baixo.")
m.figura(img("tela-principal.png"), 16.4, "Tela principal da sala (dados de exemplo).")
m.h2("3.1 Resumo")
m.p("Mostra o nome da sala, quantas máquinas e switches ela tem, a hora da última atualização e as contagens "
    "de máquinas **liberadas** e **bloqueadas**. Logo abaixo aparece a mensagem do resultado da última ação, "
    "por exemplo \"1 máquina(s) bloqueada(s) até 15:00.\"")
m.h2("3.2 Caixa de ações")
m.p("É onde se escolhe **quando** bloquear (agora ou agendado), o **prazo** e a ação desejada. Os botões "
    "**vermelhos** bloqueiam; os **verdes** liberam. Veja os capítulos 4 a 6.")
m.h2("3.3 Tabela de máquinas")
m.tabela(["Coluna", "O que mostra"], [
    ["Caixa de seleção", "Marca a máquina para as ações \"selecionadas\". A caixa do cabeçalho marca todas as que podem ser bloqueadas."],
    ["Máquina", "Nome do computador. Etiquetas: **esta máquina** (a que você está usando) e **protegida** (nunca é bloqueada)."],
    ["IP e MAC", "Endereços do computador, conforme o cadastro."],
    ["Porta do switch", "Switch e porta em que a máquina está ligada (e o número interno, ifIndex)."],
    ["Status", "**Liberada** ou **Bloqueada**, lido do switch na hora, com um ícone (veja abaixo)."],
    ["Cabo", "**conectado** se há algo ligado e funcionando na porta; **desconectado** se não."],
], [3.6, 12.8], legenda="Colunas da tabela de máquinas")
m.figura(img("tela-icones.png"), 9, "Ícones de status da porta.")
m.lista([
    "**Porta aberta (verde) – Liberada:** a máquina tem acesso à rede.",
    "**Porta fechada com X (vermelha) – Bloqueada:** a porta foi desligada pelo sistema.",
    "**Contorno tracejado (cinza) – Switch sem resposta:** não foi possível consultar o switch "
    "(passe o mouse sobre o status para ver o motivo).",
])
m.h2("3.4 Bloqueios ativos e agendados")
m.p("Lista os bloqueios que ainda valem: os **ativos** (já em andamento) e os **agendados** (que vão começar). "
    "Para cada um aparecem as máquinas, o horário, quem pediu e quando o sistema vai agir sozinho. Os botões "
    "**Liberar agora** e **Cancelar agendamento** ficam ao lado.")
m.h2("3.5 Atualização automática")
m.p("A tela se **atualiza sozinha a cada 5 segundos**, sem precisar recarregar a página: status, ícones, "
    "contagens e lista de bloqueios. A linha de uma máquina que mudou de status pisca rapidamente. As máquinas "
    "marcadas e os campos já preenchidos não se perdem.")
m.nota("dica", "Ao lado do horário aparece \"atualização automática a cada 5 s\". Se aparecer \"sem contato com o "
       "servidor\", o sistema continua tentando sozinho; se persistir, avise o administrador.")

# ---------------------------------------------------------------- 4
m.h1("4. Bloquear agora")
m.h2("4.1 Uma ou algumas máquinas")
m.passos([
    "Na tabela, **marque a caixa** de cada máquina que deve ser bloqueada.",
    "Em **Quando**, deixe marcado **Agora**.",
    "Em **Prazo do bloqueio**, informe a quantidade e escolha **minuto(s)**, **hora(s)** ou **dia(s)**. "
    "Exemplo: `50` minuto(s) para uma aula.",
    "Clique em **Bloquear selecionadas**.",
    "Confira a mensagem verde, por exemplo \"2 máquina(s) bloqueada(s) até 15:00.\" As máquinas passam a "
    "mostrar **Bloqueada** e o bloqueio aparece em \"Bloqueios ativos e agendados\".",
])
m.h2("4.2 A sala inteira (um clique)")
m.passos([
    "Não é preciso marcar nada na tabela.",
    "Em **Quando**, deixe **Agora** e informe o **prazo**.",
    "Clique em **Bloquear sala inteira** e confirme na pergunta que aparece.",
    "Todas as máquinas da sala são bloqueadas, **exceto as protegidas** (a sua máquina e as ligações "
    "com outros equipamentos).",
])
m.h2("4.3 Prazo")
m.lista([
    "O prazo é **obrigatório**: vai de **1 minuto a 30 dias**.",
    "Sem prazo (ou com prazo zero) o sistema não bloqueia e mostra a mensagem da Figura 5.",
    "No fim do prazo o sistema **libera sozinho**, mesmo que ninguém esteja com a página aberta.",
])
m.figura(img("tela-erro-prazo.png"), 15, "Mensagem quando o prazo não é informado.")

# ---------------------------------------------------------------- 5
m.h1("5. Agendar um bloqueio")
m.p("Use o agendamento para preparar com antecedência o bloqueio de uma prova ou de uma aula futura.")
m.passos([
    "Marque as máquinas desejadas na tabela (ou use o botão da sala inteira no passo 5).",
    "Em **Quando**, escolha **Agendar para** e preencha a **data e a hora de início** (Figura 6).",
    "Informe o **prazo** (por quanto tempo o bloqueio vai durar a partir do início).",
    "Clique em **Bloquear selecionadas**.",
    "Ou clique em **Bloquear sala inteira** para agendar a sala toda.",
    "A mensagem confirma: \"Bloqueio agendado: 4 máquina(s), de 16:00 de 24/11 até 17:30 de 24/11.\" "
    "O bloqueio aparece na lista como **Agendado**.",
])
m.figura(img("tela-agendar.png"), 16, "Agendamento: início em 24/11 às 16:00, por 90 minutos (dados de exemplo).")
m.lista([
    "O início precisa ser **a partir do próximo minuto** e no máximo **30 dias** à frente.",
    "No horário de início o sistema **bloqueia sozinho**; no fim do prazo, **libera sozinho**. "
    "Não é preciso estar com a página aberta.",
])
m.h2("5.1 Cancelar um agendamento")
m.passos([
    "Em **Bloqueios ativos e agendados**, encontre o bloqueio marcado como **Agendado**.",
    "Clique em **Cancelar agendamento**. O bloqueio sai da lista e nada será feito.",
])
m.nota("dica", "Só é possível cancelar um bloqueio que **ainda não começou**. Depois que ele começou, use "
       "**Liberar agora** (capítulo 6).")

# ---------------------------------------------------------------- 6
m.h1("6. Liberar (desbloquear)")
m.p("Há duas formas de liberar: **automática**, no fim do prazo, e **manual**, a qualquer momento.")
m.h2("6.1 Liberação automática")
m.p("Não é preciso fazer nada: no horário de fim indicado na lista (\"Libera sozinho às ...\") o sistema religa "
    "as portas. Se o servidor estiver desligado nesse horário, ele libera assim que voltar a funcionar.")
m.h2("6.2 Liberar um bloqueio inteiro")
m.passos([
    "Em **Bloqueios ativos e agendados**, encontre o bloqueio **Ativo**.",
    "Clique em **Liberar agora**. Todas as máquinas daquele bloqueio são liberadas.",
])
m.h2("6.3 Liberar algumas máquinas")
m.passos([
    "Marque na tabela as máquinas que devem ser liberadas.",
    "Clique em **Liberar selecionadas**. Não é preciso informar prazo.",
])
m.h2("6.4 Liberar a sala inteira")
m.p("Clique em **Liberar sala inteira** para religar todas as máquinas da sala de uma vez.")
m.nota("dica", "Se uma máquina estiver em **dois bloqueios** ao mesmo tempo (por exemplo, um de 2 horas e outro "
       "da sala inteira de 30 minutos), ao terminar o mais curto ela **continua bloqueada** até o fim do outro. "
       "A mensagem avisa: \"continua bloqueada por outro bloqueio em vigor\".")

# ---------------------------------------------------------------- 7
m.h1("7. Máquinas protegidas", nova_pagina=False)
m.p("Algumas portas **nunca** podem ser desligadas, para que a sala não perca a rede e o próprio sistema "
    "continue funcionando:")
m.lista([
    "a porta da **máquina autorizada** (a sua): se ela fosse desligada, você perderia o acesso ao sistema;",
    "as portas que ligam o switch a **outros equipamentos** (outro switch, roteador ou o servidor): "
    "desligá-las derrubaria a sala inteira.",
])
m.p("Essas máquinas aparecem com a etiqueta **protegida**. Mesmo se forem selecionadas, ficam de fora do bloqueio, "
    "e o sistema avisa quantas foram puladas.")

# ---------------------------------------------------------------- 8
m.h1("8. Mensagens e soluções")
m.tabela(["Mensagem ou situação", "O que significa / o que fazer"], [
    ["Acesso não autorizado", "Você não está na máquina autorizada da sala. Use o computador do professor ou peça ao administrador para conferir o cadastro."],
    ["Login ou senha incorretos", "Confira os dados. Se esqueceu a senha, peça uma nova ao administrador."],
    ["A página expirou. Tente de novo.", "A página ficou aberta por muito tempo. Repita a ação."],
    ["Informe o prazo do bloqueio...", "Todo bloqueio precisa de prazo (de 1 minuto a 30 dias)."],
    ["Informe um início válido...", "No agendamento, a data precisa ser do próximo minuto em diante e até 30 dias à frente."],
    ["As máquinas selecionadas são protegidas...", "Só foram selecionadas máquinas protegidas, que nunca podem ser bloqueadas."],
    ["Selecione pelo menos uma máquina.", "Marque as máquinas na tabela ou use o botão da sala inteira."],
    ["Status \"Switch sem resposta\"", "O switch não respondeu à consulta. O sistema tenta de novo a cada 5 s; se persistir, avise o administrador."],
    ["Mensagem amarela com \"Problemas: ...\"", "Parte das máquinas não pôde ser bloqueada/liberada (o motivo aparece na mensagem). As demais foram atendidas."],
    ["\"sem contato com o servidor\" ao lado do horário", "A página não conseguiu falar com o servidor. Ela tenta de novo sozinha; se persistir, verifique a rede ou avise o administrador."],
], [5.6, 10.8], legenda="Mensagens mais comuns")

# ---------------------------------------------------------------- 9
m.h1("9. Resumo rápido", nova_pagina=False)
m.tabela(["Quero...", "Faça assim"], [
    ["Bloquear algumas máquinas agora", "Marque as máquinas → Agora → prazo → **Bloquear selecionadas**"],
    ["Bloquear a sala toda agora", "Agora → prazo → **Bloquear sala inteira** → confirmar"],
    ["Agendar um bloqueio", "Marque (ou use sala inteira) → **Agendar para** + data/hora → prazo → botão vermelho"],
    ["Cancelar um agendamento", "Na lista, **Cancelar agendamento**"],
    ["Liberar um bloqueio antes do fim", "Na lista, **Liberar agora**"],
    ["Liberar algumas máquinas", "Marque as máquinas → **Liberar selecionadas**"],
    ["Liberar a sala toda", "**Liberar sala inteira**"],
    ["Sair do sistema", "**Sair**, no canto superior direito"],
], [6.0, 10.4], legenda="Tarefas e como realizá-las")

m.salvar(SAIDA)
print("gerado:", os.path.normpath(SAIDA))
