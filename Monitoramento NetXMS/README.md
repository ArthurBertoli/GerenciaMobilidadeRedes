# Monitoramento de ataques de inundação ICMP com NetXMS e SNMPv3

Trabalho intermediário da disciplina de **Gerência e Mobilidade em Redes** (Udesc), feito por Arthur Bertoli Silva e André Trentini.

O trabalho instala, configura e usa a plataforma de gerência de redes **NetXMS 7.0.0** para monitorar, via **SNMPv3**, um cenário de detecção de ataques de *ping flood*.

## Ambiente

- **VM 1:** servidor Ubuntu 24.04 com o servidor NetXMS e o banco PostgreSQL.
- **VM 2:** host Ubuntu 18.04 com o agente Net-SNMP, configurado com um usuário SNMPv3.
- **Hospedeiro Windows:** console desktop do NetXMS.

As duas VMs rodam no VirtualBox.

## O que foi feito

1. Configuração do agente Net-SNMP com SNMPv3 (autenticação e criptografia) e validação com `snmpwalk`, primeiro localmente e depois pela rede.
2. Instalação do servidor NetXMS, criação do banco com `nxdbmgr` e conexão do console.
3. Cadastro das credenciais SNMPv3, descoberta do nó e coleta das interfaces e da MIB.
4. Criação de DCIs (itens de coleta) sobre os contadores ICMP, de um *threshold* e de um alarme.
5. Ataques simulados de cerca de 6.000 requisições por segundo.

## Resultados

- Os contadores escalares do grupo `icmp` da MIB-II apareciam deslocados por uma incompatibilidade entre o Net-SNMP e o formato de `/proc/net/snmp` do kernel. Por isso a fonte dos dados passou a ser a tabela `icmpMsgStatsTable`.
- O NetXMS detectou a inundação já na primeira coleta, gerou o alarme e o encerrou sozinho ao fim do ataque.
- A variação dos contadores confirmou a correlação esperada: uma resposta enviada por requisição recebida e 98 octetos recebidos por requisição.

## Arquivos

| Arquivo | Conteúdo |
|---|---|
| `relatorio-netxms.docx` | relatório final |
| `relatorio-latex/` | fonte LaTeX do relatório (Overleaf) e figuras |
| `Apresentação sobre netXMS.pdf` | slides da apresentação |
| `Roteiro da apresentação – NetXMS.pdf` | roteiro da apresentação |

O enunciado está na raiz do repositório: `TrabalhoIntermediario-ExperimentacaoPlataformasSNMP.pdf`.
