# Checklist — Controle de Acesso à Internet via SNMP

Prazo final: **Ter 24/11/2026** (apresentação + código no Moodle).

Legenda: 🧪 = depende do laboratório (switch real) · 🎉 = feriado

## Pendências com o professor

- [x] Enviar dúvidas ao professor
- [x] Resposta: é exigido artigo além dos manuais? **Sim, o artigo é exigido.**
- [x] Resposta: modelo do switch do laboratório (resolvido no laboratório)
- [x] Resposta: community SNMP de escrita / switch já aceita SET? (resolvido: SET funcionou)
- [x] Resposta: horários disponíveis do laboratório (resolvido)
- [ ] Resposta: formato do artigo (modelo, ex.: SBC; número máximo de páginas)

---

## Semana 1 — base e gerente SNMP

### Qui 05/11 — Dúvidas e ambiente
- [x] Enviar dúvidas ao professor
- [x] Criar o repositório Git
- [x] Preparar o Linux com Apache, PHP e MySQL
- [x] Instalar o JDK

### Sex 06/11 — Estudo de SNMP 🧪
- [x] Revisar MIB-II (ifTable, ifIndex, ifAdminStatus, ifOperStatus) — resumo em `docs/estudo/mib2-resumo.pdf`
- [x] Baixar a SNMP4J do Moodle — versão 3.8.2, jar em `gerente-snmp/lib/`
- [x] Testar snmpget e snmpset no switch pela linha de comando — feito no laboratório (confirmado em 18/11)

### Sáb 07/11 — Banco de dados
- [x] Modelar tabelas (salas, switches, portas, hosts, máquinas autorizadas, usuários, agendamentos e log) — adiantado em 05/11
- [x] Script SQL de criação — `db/01-esquema.sql` + `scripts/criar-banco.sh`
- [x] Dados de teste — `db/02-dados-teste.sql` (tudo marcado FICTÍCIO)
- [x] Marcar portas protegidas — `porta.tipo` + view `v_porta_protegida` (27 testes ok em `scripts/testar-banco.sh`)

### Dom 08/11 — Gerente SNMP isolado
- [x] Programa Java que bloqueia, desbloqueia e consulta status pelo IP do switch e ifIndex — adiantado em 05/11
- [x] Testar pela linha de comando — contra o agente SNMP de teste da VM (GET, SET em placa falsa, erros); switch real fica para 10/11

### Seg 09/11 — Gerente integrado ao banco
- [x] Receber host ou sala e buscar as portas no MySQL — adiantado em 05/11 (`--host`, `--sala`, `<ip> <ifIndex>`)
- [x] Recusar portas protegidas no próprio gerente — via `v_porta_protegida` (saída 3)
- [x] Registrar cada ação no log — `log_acao` com usuário, origem e IP (24 testes ok em `scripts/testar-gerente.sh`)

### Ter 10/11 — Teste no switch real 🧪
- [x] Rodar o gerente contra o switch — laboratório (confirmado em 18/11)
- [x] Ajustar versão SNMP e community
- [x] Conferir a correspondência entre ifIndex e porta física
- [ ] Artigo: fundamentação (SNMP, MIB-II, ifAdminStatus) — à noite

---

## Semana 2 — aplicação web

### Qua 11/11 — Autenticação
- [x] Verificar se a requisição vem da máquina autorizada (IP do cliente cruzado com o MAC cadastrado) — adiantado em 05/11 (ARP → MAC → `v_maquina`)
- [x] Login com senha em hash — `password_verify`, CSRF, atraso em senha errada
- [x] Sessão PHP — presa à máquina (MAC + IP), expira em 30 min; testado pelo Windows (DEV-WINDOWS-ARTHUR)

### Qui 12/11 — Tela principal
- [x] Listar máquinas da sala com nome, IP, MAC e porta — adiantado em 05/11
- [x] Status de cada uma via SNMP GET — pelo gerente Java; testado com a sala DEV-LAB (agente da VM)

### Sex 13/11 — Bloqueio imediato
- [x] Uma máquina — adiantado em 05/11 (prazo obrigatório; 31 testes ok em `scripts/testar-web.sh`)
- [x] Várias selecionadas
- [x] Sala inteira com um clique (protegidas ficam de fora)
- [x] PHP chamando o gerente Java (`gerente bloquear|liberar --bloqueio <id>`)

### Sáb 14/11 — Agendamento com crontab
- [x] Bloqueio futuro com duração obrigatória — adiantado em 05/11 ("Agendar para"; testado com o cron real)
- [x] Desbloqueio automático ao fim do prazo — cron disparou no minuto certo (VM em UTC, horários convertidos)
- [x] Remover a entrada do crontab após executada — o crontab é regravado a partir do banco; faxina a cada 10 min recupera atrasos
- [x] Cancelar agendamento

### Dom 15/11 — Atualização automática
- [x] Polling via AJAX — adiantado em 05/11 (a cada 5 s; pausa com a aba escondida; conferido no Edge do Arthur)
- [x] Ícones de porta aberta ou fechada — SVG de conector RJ45 (aberta, fechada com X, tracejada = sem resposta)
- [x] Lista de agendamentos pendentes — "Bloqueios ativos e agendados", atualizada sozinha

### Seg 16/11 — Casos especiais
- [x] Sala com mais de um switch
- [x] Switch com mais de uma sala
- [x] Mais de uma máquina autorizada
- [x] Tentativa de bloquear porta protegida
- [x] Erros (switch fora do ar, SET que falhou)
- [ ] Artigo: arquitetura e implementação (gerente, banco, crontab, portas protegidas)

### Ter 17/11 — Teste integrado 🧪
- [x] Montar o cenário com servidor, máquina autorizada e máquina-alvo — laboratório (confirmado em 18/11)
- [x] Rodar todos os fluxos
- [x] Anotar os bugs — "deu tudo certo"

---

## Semana 3 — documentação e entrega

### Qua 18/11 — Correções
- [ ] Corrigir os bugs do teste integrado
- [ ] Refinar a interface
- [ ] Artigo: testes e resultados (dados do teste integrado de 17/11)

### Qui 19/11 — Manual do administrador
- [x] Cada tabela e coluna do banco — `docs/Manual-do-Administrador.docx` (18/11)
- [x] Instalação
- [x] Procedimentos: nova sala, troca de host, troca de switch, troca da máquina autorizada (MAC)

### Sex 20/11 — Manual do usuário 🎉 (feriado; laboratório provavelmente fechado)
- [x] Login e visão geral — `docs/Manual-do-Usuario.docx` (18/11)
- [x] Bloqueio e desbloqueio imediato e agendado
- [x] Uma, algumas ou todas as máquinas
- [x] Capturas de tela — telas do sistema com dados fictícios de exemplo

### Sáb 21/11 — Artigo e revisão
- [ ] Artigo: introdução, conclusão e resumo
- [ ] Revisão final do artigo
- [ ] Revisar manuais e README

### Dom 22/11 — Folga
- [ ] Reserva para o que atrasou

### Seg 23/11 — Ensaio geral 🧪
- [ ] Montar tudo e ensaiar com roteiro
- [ ] Plano B (vídeo gravado e backup do banco)
- [ ] Enviar o código ao Moodle

### Ter 24/11 — Apresentação e entrega 🧪
- [ ] Apresentar o sistema
- [ ] Confirmar o envio no Moodle
