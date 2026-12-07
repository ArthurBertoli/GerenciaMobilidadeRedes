# CLAUDE.md — Controle de Acesso à Internet via SNMP

Responda **sempre em português**.

## Contexto

- Aluno: Arthur, Ciência da Computação, Udesc Joinville. Disciplina: Gerência de Redes (OGMR), Prof. Adriano Fiorese.
- Equipe IV do enunciado: **Arthur e André** (por enquanto o planejamento é feito como se o Arthur fizesse tudo sozinho).
- Enunciado completo: `docs/enunciado.pdf`.
- Sistema: controle de acesso à Internet de um laboratório; bloqueia/libera máquinas desligando/religando a porta física do switch via **SNMP SET**.
- **Prazo: 24/11/2026** — apresentação com switch real e ≥ 3 máquinas (servidor web, máquina autorizada do professor, máquina-alvo) + código no Moodle.
- Cronograma e progresso: `CHECKLIST.md` (manter atualizado; ver regras abaixo).

## Arquitetura (decidida)

- Front end web em **PHP**, servido pelo **Apache**.
- Gerente SNMP em **Java** com **SNMP4J** (alternativa permitida: WebNMS SNMP), distribuída no Moodle.
- Banco de configuração em **MySQL** (o administrador alimenta via phpMyAdmin; não é exigida tela de administração).
- Agendamento de bloqueio/desbloqueio pelo **crontab** do Linux, escrito pelo script PHP quando o usuário clica em agendar.
- **SNMP v2c**. Variável: `ifAdminStatus` da MIB-II, OID `1.3.6.1.2.1.2.2.1.7.<ifIndex>`; `1` = up (liberada), `2` = down (bloqueada). Status operacional: `ifOperStatus` `1.3.6.1.2.1.2.2.1.8.<ifIndex>`.
- Gerente SNMP, crontab e servidor HTTP rodam **na mesma máquina servidora**.
- A máquina autorizada fica **dentro da rede local gerenciada** (o servidor descobre o MAC do cliente a partir do IP, ex.: tabela ARP).

Estrutura de pastas:

| Pasta | Conteúdo |
|---|---|
| `web/` | código PHP (front end) |
| `gerente-snmp/` | código Java (gerente SNMP) |
| `db/` | scripts SQL (criação e dados de teste) |
| `docs/` | enunciado, manual do administrador, manual do usuário |
| `scripts/` | utilitários (instalação, testes) |

## Regras do sistema (não podem ser violadas)

1. A interface só aparece se a requisição vier de uma **máquina autorizada** (MAC cadastrado no banco). Depois disso, exige **login e senha**. Pode haver mais de uma máquina autorizada.
2. A máquina autorizada só controla as portas **da sala em que ela está**.
3. Portas da máquina autorizada e portas de **interconexão** (uplink para switch, roteador ou data center) **NUNCA** podem ser bloqueadas. Essa validação tem que existir **no próprio gerente SNMP**, não só na interface.
4. Todo bloqueio exige **prazo** (minutos, horas ou dias). Desbloqueio manual ou automático (crontab).
5. Bloqueio **imediato ou agendado**, de uma máquina, de várias selecionadas ou da **sala inteira com um clique**.
6. A interface mostra cada máquina (nome, IP, MAC e porta do switch) com status bloqueada/liberada, **atualizando sozinha** (sem recarregar a página).
7. Uma sala pode ser atendida por **mais de um switch**, e um switch pode atender **mais de uma sala**.
8. Toda configuração (IPs dos switches, communities SNMP, mapeamento host ↔ porta, MACs autorizados, usuários) fica **no banco**. Nada disso fixo no código.

## Regras de trabalho

- **NUNCA** executar `snmpset` (ou qualquer comando que altere o switch real) sem mostrar o comando ao Arthur e esperar **aprovação explícita**. Um SET errado pode derrubar o uplink e deixar a sala sem rede. `snmpget`/`snmpwalk` (só leitura) podem ser usados, mas avise antes de rodar contra o switch do laboratório.
- **Não fazer `git push`** sem perguntar. Commits locais pequenos e frequentes estão liberados, com mensagens claras em português.
- Senhas, communities e credenciais **nunca** vão para o repositório. Usar `.env` (fora do Git; modelo em `.env.example`). Dados reais do laboratório em arquivos `*.local.sql` (ignorados). Dados de teste versionados usam valores fictícios.
- Senhas de usuário no banco com `password_hash` (verificação com `password_verify`).
- O Arthur vai apresentar e responder perguntas do professor: **explicar as partes importantes** do que for implementado (por que esse OID, como funciona o agendamento, etc.).
- `CHECKLIST.md`: marcar `- [x]` só quando a tarefa estiver realmente concluída e testada (ou o Arthur confirmar) e dizer o que foi marcado. Se algo atrasar ou mudar, avisar e propor reorganização dos dias seguintes.
- **Painel visual do checklist** (artefato): https://claude.ai/artifact/9RpTMrocJcsxFDgxFw4RH3 — fonte em `docs/painel-checklist.html`. As tarefas ficam no HTML (ids como `0511a` = 05/11, 1ª tarefa; pendências `p-*`); o estado marcado fica no banco do artefato, coleção `tarefas`, documento `<id>` = `{feito, em}`.
  - Manter os dois sincronizados: ao marcar algo no `CHECKLIST.md`, gravar também no banco (ferramenta `ArtifactData`). No início de cada sessão, ler a coleção `tarefas` — o que o Arthur marcou no painel conta como confirmação — e refletir no `CHECKLIST.md`.
  - Se tarefas mudarem (texto, dia), editar `docs/painel-checklist.html` e republicar na mesma URL.

## Banco de dados (criado em 05/11)

- Banco `controle_acesso` no MySQL da VM. Esquema em `db/01-esquema.sql` (cada coluna tem COMMENT), dados FICTÍCIOS em `db/02-dados-teste.sql` (nomes `TESTE-*`, IPs 192.0.2.x, MACs 02:00:00:…, usuário de teste `professor`), dados reais em `db/*.local.sql` (fora do Git).
- Tabelas: `sala`, `switch_rede`, `porta` (switch + ifIndex + sala + tipo acesso/interconexao), `host` (mac único, porta única, `autorizado`), `usuario` (senha_hash), `bloqueio` (inicio/fim/estado), `bloqueio_porta`, `log_acao`.
- Views: `v_porta_protegida` (protegida = interconexão OU host autorizado; o gerente Java DEVE consultá-la antes de todo SET) e `v_maquina` (lista da tela principal, sem communities).
- MAC sempre em MAIÚSCULAS com `:` (CHECK no banco): o PHP precisa normalizar o MAC lido da tabela ARP antes de comparar.
- Usuários MySQL (senhas no `.env`): `controle_app` (PHP e Java; lê tudo, escreve só bloqueio, bloqueio_porta, log_acao e usuario.ultimo_acesso) e `controle_admin` (phpMyAdmin; tudo neste banco).
- Na VM o projeto fica em `/opt/controle-acesso` (enviado por `scripts/enviar-para-vm.sh`). Criar/recriar: `sudo bash scripts/criar-banco.sh [--recriar] [--sem-teste]` (sudo: o Arthur digita a senha). Testar: `bash scripts/testar-banco.sh` (sem sudo).

## Gerente SNMP (Java, criado em 05/11)

- Código em `gerente-snmp/src/br/udesc/ogmr/gerente/` (`GerenteSnmp` = CLI, `ClienteSnmp` = SNMP4J, `Banco` = JDBC, `Config` = lê o `.env`, `PortaAlvo`, `StatusPorta`, `ErroSnmp`, `Json`). Libs em `gerente-snmp/lib/`: SNMP4J 3.8.2 e MySQL Connector/J 8.4.0 (baixado do Maven Central em 05/11, SHA-1 conferido). Compilar: `bash gerente-snmp/build.sh` (gera `gerente-snmp/dist/`, fora do Git). Executar: `gerente-snmp/gerente <comando>`.
- **Modo com banco (padrão, desde 05/11):** `status|bloquear|liberar --host <nome|ip|mac|id>` / `--sala <nome|id>` / `<ip-switch> <ifIndex>`. Switch, community e ifIndex vêm do banco. Antes de todo SET consulta `v_porta_protegida`: alvo explícito protegido = recusado (saída 3); na sala, protegidas são puladas ("ignorada"). Liberar é sempre permitido. Contexto do log: `--usuario <login> --bloqueio <id> --origem web|cron|gerente --ip-cliente <ip>`. Grava em `log_acao` bloquear/liberar/recusado/falhas (status não é registrado).
- **Modo direto:** `status <ip> <ifIndex> -c ...`, `portas <ip> -c ...`, `bloquear|liberar <ip> <ifIndex> -c ... --sem-banco` (SEM checar portas protegidas e SEM log; só para testes/laboratório).
- Saída: 0 ok, 1 erro (SNMP/rede/banco), 2 uso incorreto, 3 recusado, 4 não encontrado. `--json` em todos os comandos (o PHP vai usar).
- O `.env` é achado em `GERENTE_ENV`, ou na raiz do projeto deduzida do jar, ou na pasta atual.
- Testes: `bash scripts/testar-gerente.sh` (sem sudo; exige o agente de teste) cadastra temporariamente o agente 127.0.0.1, roda 24 verificações e apaga tudo no fim.
- Agente SNMP de TESTE na VM (`scripts/instalar-agente-teste.sh`, sudo): snmpd só em 127.0.0.1; communities `teste-leitura` (lê tudo) e `teste-escrita` (escreve SÓ no ifAdminStatus das placas falsas `teste0`/`teste1`, ifIndex 4 e 5 hoje). As placas dummy somem ao reiniciar a VM: rodar o script de novo.
- Observado: no agente de teste o `ifOperStatus` demora alguns segundos para refletir o `down` (cache do snmpd). Status "bloqueada" vem do `ifAdminStatus`.

## Interface web (PHP, desde 05/11)

- **Implantação na VM:** o projeto roda em `/opt/controle-acesso` (dono arthur, grupo www-data, 2750; `.env` 640). Preparado uma vez com `sudo bash scripts/preparar-servidor-web.sh` (site Apache `controle-acesso`, DocumentRoot `web/public`; phpMyAdmin continua em `/phpmyadmin`). Atualizar a VM a partir do Windows, SEM sudo: `bash scripts/enviar-para-vm.sh` (envia arquivos do Git + `.env` + `db/*.local.sql` e recompila o gerente). A cópia antiga em `~/controle-acesso` na VM ficou obsoleta.
- `web/public/` = o que o navegador acessa (`login.php`, `logout.php`, `index.php`, `css/`); `web/app/` = código incluído (`inicio.php`, `config.php`, `banco.php`, `log.php`, `maquina.php`, `sessao.php`, `layout.php`), inacessível pelo navegador.
- Regra 1: `maquina.php` pega `REMOTE_ADDR`, acha o MAC em `/proc/net/arp`, normaliza para maiúsculas e busca em `v_maquina` com `autorizado = 1`. Não autorizado = 403 + log `acesso_negado`. Só IPv4.
- Sessão presa a MAC + IP da máquina, expira em 30 min, CSRF em todo POST, logout só por POST. Log: `login`, `login_falhou`, `logout`, `acesso_negado`.
- Tela principal (`index.php`): máquinas da sala (`v_maquina`) com nome, IP, MAC, switch/porta/ifIndex, status (Liberada/Bloqueada pelo ifAdminStatus; "Switch sem resposta") e cabo (ifOperStatus). O status vem do gerente: `web/app/gerente.php` chama `java -jar gerente-snmp.jar status --sala <id> --json` via `proc_open` com lista de argumentos (sem shell). `api/status.php` devolve o mesmo em JSON (401/403 em JSON). O gerente desiste de um switch depois do primeiro timeout na mesma execução.
- **Bloqueio/liberação imediatos** (`web/app/acoes.php`, POST em `index.php` com PRG): prazo obrigatório 1 min a 30 dias (minutos/horas/dias). Bloquear grava `bloqueio` (inicio=agora, fim=agora+prazo, estado agendado) + `bloqueio_porta` (só máquinas da sala, sem protegidas) e chama `gerente bloquear --bloqueio <id>` (o gerente muda o estado para ativo/erro). "Liberar agora" = `gerente liberar --bloqueio <id>` (concluido). Liberação manual de máquinas/sala chama o gerente e RETIRA essas portas dos bloqueios ativos; bloqueio sem portas = concluido. Fim de um bloqueio não religa portas cobertas por outro bloqueio ativo (gerente: "ignorada"). Na sala inteira, protegidas são puladas também no liberar.
- **Agendamento (crontab do www-data, `web/app/agenda.php`):** o banco é a fonte da verdade; `sincronizar_agenda()` regrava as linhas marcadas `# controle-acesso:` (preserva as outras): agendado = bloquear@início + liberar@fim; ativo/erro = liberar@fim; mais uma faxina `*/10` (`scripts/agenda-cron.php`). Horários convertidos para o fuso do SISTEMA (a VM está em UTC; `CRON_FUSO` no `.env` força outro). Cada linha chama `scripts/cron-executar.sh bloquear|liberar <id>` → gerente `--bloqueio <id> --origem cron` → sincroniza de novo (a entrada executada sai do crontab). A faxina (e a abertura da tela) executa o que ficou atrasado: ativo vencido = libera; agendado com janela inteira no passado = cancelado. Trava em `var/agenda.lock`; log em `var/cron.log`; cópia legível em `var/crontab-gerado.txt` (o crontab do www-data só o root lê). Tela: "Quando: Agora | Agendar para" (início ≥ próximo minuto, ≤ 30 dias), "Cancelar agendamento" (só agendado). Imediato: fim arredondado para o minuto seguinte.
- **Atualização automática (regra 6):** `web/public/js/tela.js` consulta `api/status.php` a cada 5 s (setTimeout após cada resposta, sem sobreposição) e atualiza no lugar status, ícone (símbolos SVG `#porta-aberta`, `#porta-fechada`, `#porta-desconhecida` no fim do `index.php`), cabo, contagens, horário e a lista de bloqueios (redesenhada só se mudou, com DOM/textContent). Pausa com a aba escondida (`document.hidden`) e retoma na hora ao voltar; 401 → login, 403 → recarrega. A API também chama `resolver_atrasados()`.
- Fuso: PHP (America/Sao_Paulo) e as duas conexões ao MySQL usam `SET time_zone = DB_FUSO` (`-03:00` no `.env`), porque a VM está em UTC. Ao consultar o banco à mão, faça `SET time_zone='-03:00'` antes de comparar com NOW().
- Testes da web: `bash scripts/testar-web.sh` no Windows (45 verificações, sala DEV-LAB; limpa o que cria).
- **Dados de desenvolvimento** (`db/dev.local.sql`, fora do Git, recarregável): sala `DEV-LAB` no switch `DEV-agente-local` = 127.0.0.1 (o agente de teste): `DEV-WINDOWS-ARTHUR` (o Windows do Arthur, MAC host-only `0A:00:27:00:00:0B`, autorizado, porta lo ifIndex 1), `DEV-PC01` (teste0, ifIndex 4), `DEV-PC02` (teste1, ifIndex 5), enp0s8 (ifIndex 3) como interconexão. Abrir `http://192.168.56.10/` no Windows. Testes por curl usam `--resolve controle.test:80:192.168.56.10`. O `testar-gerente.sh` cadastra o agente como `localhost` para não colidir com o 127.0.0.1 dos dados DEV.

## Manuais (Word, criados em 18/11)

- `docs/Manual-do-Usuario.docx` (11 p.) e `docs/Manual-do-Administrador.docx` (16 p.), gerados por código: `docs/manual/fonte/manual_usuario.py` e `manual_administrador.py` (python-docx; funções em `docx_util.py`). Imagens em `docs/manual/img/` (telas de EXEMPLO montadas com o HTML/CSS reais por `gerar_telas.py` + `arquitetura.html`, fotografadas com o Edge headless).
- Regerar: `cd docs/manual/fonte && python manual_usuario.py && python manual_administrador.py`, depois `powershell -ExecutionPolicy Bypass -File atualizar_no_word.ps1 <docx> <pdf>` (atualiza o sumário no Word e exporta PDF).
- 18/11: o Arthur e o André testaram no laboratório e "deu tudo certo" (switch real, SET, fluxos); tarefas de laboratório e casos especiais marcadas por confirmação dele.

## Respostas do professor

- **Artigo: é exigido**, além dos manuais do administrador e do usuário (confirmado em 05/11). É escrito aos poucos: fundamentação em 10/11, arquitetura em 16/11, testes em 18/11, introdução/conclusão e revisão em 21/11.

## Pendências com o professor (aguardando resposta)

- Modelo do switch do laboratório.
- Community SNMP de escrita e se o switch já aceita SET.
- Horários disponíveis do laboratório.
- Formato do artigo (modelo, ex.: SBC; número máximo de páginas).

## Ambiente

- Máquina do Arthur: Windows 10 Pro. Projeto em `C:\Users\arthu\OneDrive\Desktop\Trabalho Final OGMR` (pasta sincronizada pelo OneDrive).
- O sistema final roda em Linux (crontab, Apache).
- **Servidor de desenvolvimento**: VM VirtualBox "Gerente NetXMS" (Ubuntu 24.04, 4 GB RAM, disco de 12 GB). Placa 1 NAT (Internet), placa 2 host-only com IP fixo `192.168.56.10`.
  - Acesso: `ssh ogmr-vm` (atalho em `~/.ssh/config`, chave `~/.ssh/ogmr_vm`, usuário `arthur`). O `sudo` pede senha: comandos com sudo o Arthur digita; nunca digitar senha por ele.
  - Instalado via `scripts/instalar-servidor.sh`: Apache 2.4.58, PHP 8.3, MySQL 8.0 (root por auth_socket), phpMyAdmin (`http://192.168.56.10/phpmyadmin`), OpenJDK 21 (compilar com `--release 21` no Windows), net-snmp 5.9.4 com MIBs carregadas, cron (sem `cron.allow`/`cron.deny`, então o `www-data` pode usar crontab).
  - O servidor NetXMS (netxmsd) de um trabalho anterior continua instalado e ativo na VM.
  - Snapshot "antes trabalho final OGMR" = estado anterior à instalação.
  - Na demonstração no laboratório, o servidor precisa estar na mesma rede (L2) da máquina autorizada, para descobrir o MAC via ARP: placa em modo bridge, não NAT.
