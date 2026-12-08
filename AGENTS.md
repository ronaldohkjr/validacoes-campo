# Instruções para IAs que trabalham neste projeto

> **Regra de manutenção:** `AGENTS.md` (lido pelo Codex) e `CLAUDE.md` (lido pelo Claude) têm **o mesmo conteúdo**. Sempre que alterar um, altere o outro no mesmo commit, deixando os dois idênticos.

## O que é o projeto

**Validações de Campo** é o portal de um supervisor de validação de campo de equipamentos de **agricultura de precisão** (pilotos automáticos, monitores, controladores ISOBUS etc.). Ele acompanha:

- **Homologação em cliente:** instalar e homologar os produtos da empresa nas máquinas novas dos clientes. **O cliente é o centro**: cada projeto é um cliente, que pode ter várias máquinas.
- **Checklist de versões** (na interface; o valor interno salvo continua `"validacao"`): testes de versões novas de software/firmware e de hardware novo. As "máquinas" aqui se chamam **unidades de teste**. Não use o termo "validação" na interface para esse tipo.

O dono e os usuários falam **português do Brasil**. Toda a interface, as mensagens e os textos ficam em português, com linguagem simples, voltada a quem trabalha em campo.

- Site em uso: https://ronaldohkjr.github.io/validacoes-campo/ (GitHub Pages + Supabase, login por e-mail e senha)
- Versão secundária: um Artifact no claude.ai, publicado a partir do mesmo `app.html` (só o Claude publica essa versão)

## Arquivos

| Arquivo | O que é |
|---|---|
| `app.html` | **A fonte do app inteiro** (HTML + CSS + JS num arquivo só, sem framework e sem build de JS). Edite aqui. |
| `build.sh` | Gera o `index.html` a partir do `app.html`, acrescentando o cabeçalho da página, a biblioteca do Supabase e o `config.js`. |
| `index.html` | **Gerado. Não edite à mão.** É o que o GitHub Pages publica. Rode `./build.sh` depois de mudar o `app.html` e commite os dois. |
| `config.js` | URL do projeto Supabase e a chave **publishable** (pública por natureza). |
| `supabase/setup.sql` | Script completo do banco (tabelas, regras de acesso, storage, admins). Pode rodar de novo sem apagar dados. |
| `supabase/00N_*.sql` | Scripts incrementais para quem já tinha o banco. Cada mudança no banco vira um arquivo novo **e** entra no `setup.sql`. |
| `supabase/functions/criar-atendente/index.ts` | Função do Supabase (Deno) que cria logins; só aceita administradores. |
| `.github/workflows/manter-supabase-ativo.yml` | Rotina diária do GitHub que acessa o banco para o Supabase (plano gratuito) não pausar o projeto por falta de uso. Não remova. |
| `docs/CONFIGURAR.md` | Guia passo a passo para o dono configurar Supabase e GitHub Pages, explicando cada passo. |
| `README.md` | Visão geral e lista de funcionalidades. Atualize quando acrescentar uma funcionalidade. |

## Publicação

- Todo push na branch `main` publica o site no GitHub Pages em 1 a 3 minutos, **para a equipe inteira**. Não envie para a `main` nada que não tenha sido testado.
- Se a `main` estiver protegida, trabalhe numa branch e abra um pull request para o dono aprovar.
- Commits e pull requests com mensagens em português, explicando o que mudou para o usuário.

## Como o app funciona (dentro do `app.html`)

### Modos de armazenamento (adaptadores)
O app escolhe o modo ao iniciar (função `boot`):
1. **Supabase** (o site): quando `window.APP_CONFIG` tem URL e chave. Pede login (`renderLogin`). Adaptador `supaStore`.
2. **claude.ai**: quando existe `window.claude.use` (o Artifact). Adaptador `dbStore`.
3. **Local**: sem nenhum dos dois, usa `localStorage` (`localStore`) e mostra um aviso de "Modo local".

Os três adaptadores têm a mesma interface: `subscribe`, `set`, `update` (só os campos alterados), `del`, `newId`, `uploadCover`, `uploadFile`, `removeFiles`, `fileUrls`/`coverUrls`. **Qualquer recurso novo de dados precisa funcionar nos três** (no modo claude.ai/local os anexos são só fotos reduzidas, guardadas dentro do projeto).

### Dados
Cada projeto é um documento JSON na coleção/tabela `projects` (no Supabase: coluna `data` jsonb). Campos principais:

- `tipo`: `"homologacao"` ou `"validacao"`; `titulo`, `status`, `prioridade`, `capa`
- `created`/`createdBy` e `updated`/`updatedBy` (data em milissegundos e id do usuário): o salvamento atualiza `updated*` sozinho. O cartão mostra "Atualizado há X dias por…" e "Criado por…" (`cardMeta`; projetos antigos sem `createdBy` usam o primeiro autor da jornada/histórico via `creatorOf`).
- Dados do cliente (`cliente`, `cidade`, `contato`, `contatoTel`…) ou da versão (`produto`, `versaoSw`, `engenharia`…), definidos em `FIELDS`
- `etapa`, `etapasHist[]`, `etapasPend[]`: jornada (etapas em `JORNADA`)
- `encerrado`: `{data, autor}` quando o projeto foi encerrado (na etapa Encerrado, botão "Encerrar projeto"), ou `null`. Use `isClosed(p)`: projetos encerrados saem do painel, da Agenda e do resumo e aparecem na aba **Encerrados** (`renderClosed`); "Reabrir projeto" volta `encerrado` para `null`.
- `maquinas[]`: `{id, fazenda, fabricante, modelo, ano, serie, produto, versaoSw, versaoHw, situacao, checklist[]}` (validação: `{id, nome, serie, versaoHw, local, situacao, etapaTeste, checklist[]}`; `etapaTeste` é `"bancada"` ou `"campo"`, e unidades antigas sem o campo contam como bancada: leia sempre por `etapaTeste(m)`. Na interface a aba se chama **Checklist**, dividida em **Checklist de bancada** e **Checklist de campo**, cada um com as suas unidades). Configuração em `MACH`. Projetos antigos sem `maquinas` são convertidos na hora por `machinesOf()`; para alterar, use `ensureMachines()`. A **fazenda** fica em cada máquina (um cliente pode ter máquinas em fazendas diferentes); projetos antigos têm `fazenda` no projeto, então leia sempre por `mval(p, m, "fazenda")` / `farmsOf(p)`.
- `diario[]`: histórico `{id, data, tipo, texto, autor, maquinas?, anexos?, prazoOriginal?, auto?, editadoEm?, editadoPor?}`. `auto: true` marca linhas automáticas (mudança de etapa ou de situação de máquina). Registros feitos à mão podem ser editados (`openRegister({ entry })`), sem disparar automação e sem data futura.
- `proximo`: o próximo passo, que é **uma atividade com data futura** `{id, tipo, texto, prazo, criado, autor, maquinas?, anexos?}` ou `null`. Há um só por projeto. `nextOf(p)` lê esse campo.
- Anexos: `{ref, nome, tipo, tamanho, img}`. `ref` com `sa:` (bucket `anexos`), `sb:` (bucket `capas`) ou `data:` (modo claude.ai/local).

**Compatibilidade:** os dados reais da equipe já estão no banco. Nunca mude o formato de um campo existente sem tratar os dados antigos na leitura (como `machinesOf`, `toLog`, `state.tab === "checklist"` → `"maquinas"`).

### Salvamento
- **Formulários de dados** (aba Dados e dados de cada máquina) têm botão **Salvar**: o que é digitado fica num rascunho (`state.draft`, `setDraft`/`saveDraft`) até clicar em Salvar, com aviso "Alterações não salvas" e bloqueio para sair (`guardDraft`). Todo formulário novo de dados deve seguir esse padrão, com `saveBar()`.
- Ações de um clique (checklist, status, situação, etapa) salvam na hora; o topo mostra "Salvando…" e "Salvo às HH:MM" (`updateSaving`).

- **Depois de qualquer `await`** (envio de foto/anexo, chamada ao servidor), leia o projeto de novo com `state.projects.get(id)` antes de alterá-lo: uma atualização do servidor durante a espera troca o objeto, e alterar a cópia antiga perde os dados sem aviso.

`changed(id, campos, opts)` agenda o salvamento: com atraso para digitação, um envio por vez por projeto, e mandando **só os campos alterados** (no Supabase, pela função `merge_project`). Sempre passe a lista exata de campos que você mudou; assim duas pessoas editando ao mesmo tempo não apagam o trabalho uma da outra.

### Telas
- Painel inicial (só projetos não encerrados): cartões (`projectCard`) ou colunas por etapa (`boardView`); resumo no topo (`renderSummary`); Agenda (`renderAgenda`); aba Encerrados (`renderClosed`).
- Projeto (`renderDetail`): coluna lateral com o botão **Registrar atividade**, a jornada vertical (`journeySide`) e os dados do cliente e das máquinas; abas **Histórico** (com o próximo passo no topo), **Máquinas** e **Dados**.
- Um formulário único (`openRegister` / `renderRegister` / `saveRegister`) registra atividades. Com **data futura**, a atividade vira o próximo passo.
- Automação (`applyAutomation`): registrar Instalação ou Treinamento conclui a etapa da jornada; Teste coloca a jornada em testes; máquinas marcadas mudam de situação. A jornada só anda para frente; voltar uma etapa desfaz a última mudança (`undoLastStage`).
- Equipe (só administradores, tabela `admins`): o botão **Equipe** chama a função `criar-atendente`.
- **Produtos do checklist de versões** (`PRODUTOS`: Isoview, agroNave, Sprayer, Spreader): o formulário de novo projeto pede o produto quando o tipo é checklist de versões, e na aba Dados o campo Produto é uma lista (`produtoOpts`; um valor antigo fora da lista continua aparecendo). Para um produto novo, acrescente-o em `PRODUTOS` e grave os modelos dele em `checklist_modelos`.
- **Modelos de checklist por produto** (tabela `checklist_modelos`: `{id, nome, produto, etapa, itens: [{g, t, h?, d?}]}`, onde `h: 1` marca um título e `d: "<grupo>"` um valor a digitar, com `etapa` = `"bancada"`, `"campo"` ou vazio para os dois; só administradores gravam): carregados no login para `state.modelos`. Num checklist de versões cujo **Produto** contém o `produto` do modelo (sem diferenciar maiúsculas, acentos e espaços), uma unidade nova e o botão "Usar checklist …" usam o modelo da etapa da unidade (`modeloDe(p, etapa)`, `makeChecklist(tipo, p, etapa)`; hoje: "IsoView" na bancada, só o que se testa com a tela sem nada conectado, e "IsoView de campo" no campo, o que precisa de sensor, ECU, GPS real ou máquina; itens de identificação e a navegação básica ficam nos dois). Itens com `h: 1` viram `titulo: true` no checklist: aparecem só como separador (o menu ou a introdução dos subitens), sem botões OK/Falha/N.A., e ficam fora das contagens (`countList`); se um título antigo tem falha ou observação registrada, ela continua aparecendo nele e a falha entra na contagem. Itens com `d` (nº de série, versões, licença, dados de GPS e do compensador) não entram no checklist: viram campos digitáveis nos dados da unidade, agrupados por `d` (`makeDados(p, etapa)` → `m.dadosEq: [{id, grupo, rotulo, valor}]`, salvos pela mesma barra Salvar com chaves `dq:<id>` e listados no relatório); senão, a lista genérica de `TEMPLATES`. Nos modos claude.ai e local não há modelos: vale sempre a lista genérica. O modelo IsoView tem cerca de 1.400 itens; os textos dos testes ficam só no banco, nunca no repositório (público).

### Visual
- Cores só por tokens CSS no `:root`, com tema escuro em `@media (prefers-color-scheme: dark)` e `:root[data-theme="dark"]`. Não use cores fixas nos componentes.
- Fontes: Barlow Condensed (títulos), IBM Plex Sans (texto), IBM Plex Mono (números, séries, versões).
- Tem que funcionar no **celular** (os usuários estão em campo): teste em 400 px de largura, sem rolagem horizontal.
- Sem emojis como ícones. Textos curtos e diretos.
- Janelas de formulário não fecham ao clicar fora; Esc só fecha se não houver nada digitado.

## Segurança (obrigatório)

- **Nunca** coloque no site, no código ou no repositório a chave **secret** / **service_role** do Supabase. Ela só existe dentro da função do Supabase (`Deno.env`).
- O repositório é **público**: nunca commite dados de clientes (nomes, telefones, exportações do banco, fotos). Scripts de migração com dados reais ficam fora do Git.
- Toda tabela nova precisa de RLS ligado e de regras (policies); só usuários com login (`authenticated`) acessam. Buckets de storage são privados, com URLs assinadas.
- Permissões de administrador são conferidas **no servidor** (função ou RLS), nunca só escondendo um botão.
- Texto vindo dos dados sempre passa por `esc()` antes de entrar no HTML.

## Banco de dados (Supabase)

- Mudança no banco = novo arquivo `supabase/00N_descricao.sql` (que possa rodar de novo sem erro) **e** o mesmo trecho no fim do `setup.sql`.
- O dono roda os scripts manualmente no SQL Editor. Depois de criar um script, explique a ele o que fazer e acrescente o passo no `docs/CONFIGURAR.md`.
- O app deve mostrar uma mensagem clara quando faltar configurar algo no banco (como em `attError`).

## Como testar antes de enviar

1. `./build.sh`
2. Confira a sintaxe do JavaScript: extraia o conteúdo do `<script>` do `app.html` e rode `node --check`.
3. Abra o `index.html` num navegador sem `config.js` preenchido (modo local), ou com um Supabase simulado (substitua o script da biblioteca por um objeto `window.supabase` falso), e percorra o fluxo alterado: computador **e** celular (400 px), sem erros no console.
4. Teste com dados no formato antigo (projeto sem `maquinas`, `proximo.tipo` = `"contato"`) para não quebrar os projetos existentes.
