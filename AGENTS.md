# Guia de Projeto Padrão

Este é o guia base (template) que você e os agentes de código devem seguir em **todos os próximos projetos de codificação**. Ele define como planejar, implementar, revisar e entregar trabalho de forma consistente, independente da stack.

---

## 1. Como usar este guia

- **Você (humano):** define o objetivo, aprova planos e critérios de aceite, e decide quando entregar.
- **Agentes de código:** seguem este guia para entender convenções, comandos, onde salvar planos e como reportar progresso.
- Este arquivo deve ser copiado/adaptado para a raiz de cada novo projeto.

---

## 2. Stacks suportadas

Os projetos deste repositório podem usar uma ou mais das seguintes stacks:

| Stack | Tecnologias principais |
|-------|------------------------|
| Web / Fullstack | JavaScript/TypeScript, React, Next.js, Node.js |
| Mobile | Flutter, React Native, Swift (iOS) |
| Backend / API | Python, Django, FastAPI, Flask |

Antes de começar qualquer tarefa, confirme qual stack o projeto alvo usa e leia a documentação específica desse projeto (se existir).

---

## 3. Onde salvar planos de implementação

Todo plano de implementação deve ser salvo em:

```
docs/plans/YYYY-MM-DD-<nome-da-feature>.md
```

Exemplo: `docs/plans/2026-12-13-cadastro-de-usuario.md`

Não salve planos apenas em conversa ou mensagem. O plano é o contrato de trabalho entre você e os agentes.

---

## 4. Estrutura obrigatória de um plano de implementação

Cada plano deve conter:

1. **Goal** — uma frase com o resultado observável.
2. **Architecture** — 2–3 frases sobre a abordagem.
3. **Tech Stack** — tecnologias usadas.
4. **Responsáveis** — quem faz o quê (humano vs agente).
5. **Tarefas** — divididas em etapas pequenas (2–5 min cada), com:
   - Arquivos a criar/modificar/testar (caminhos exatos).
   - Comandos exatos com saída esperada.
   - Critérios de aceite por tarefa.
6. **Critérios de aceite globais (AC)** — condições observáveis que devem ser verdadeiras para considerar a entrega completa.
7. **Definition of Done** — checklist de entrega (testes passando, lint, build, commit).

Use o modelo em `docs/plans/TEMPLATE.md` como ponto de partida.

---

## 5. Granularidade das tarefas (bite-sized)

Cada etapa deve ser uma ação única de curta duração. Exemplo:

- **Step 1:** Escrever o teste falhando.
- **Step 2:** Rodar o teste para confirmar falha.
- **Step 3:** Implementar o mínimo para passar.
- **Step 4:** Rodar o teste para confirmar sucesso.
- **Step 5:** Commit.

Não faça mudanças grandes de uma vez. Divida em tarefas pequenas e commite frequentemente.

---

## 6. Critérios de aceite (AC)

Critérios de aceite devem ser observáveis e verificáveis. Use o formato:

```
AC-001: <comportamento observável>
- Scenario: <condição inicial>
- Action: <gatilho único>
- Expected: <resultado observável>
- Must not: <efeito colateral proibido, se aplicável>
- Verification: <método e evidência>
- Priority: Required | Important | Optional
```

Não use termos vagos como "corretamente", "seguro", "rápido" sem definir evidência observável.

---

## 7. Responsabilidades (humano vs agente)

| Atividade | Responsável |
|-----------|-------------|
| Definir o objetivo e escopo | Humano |
| Aprovar plano e critérios de aceite | Humano |
| Escrever código e testes | Agente (sob supervisão) |
| Revisar diffs e decidir merge | Humano |
| Executar comandos destrutivos / deploy | Humano (apenas com autorização explícita) |
| Manter este AGENTS.md atualizado | Humano + agente (em conjunto) |

O agente nunca deve executar comandos que modifiquem produção, deletem histórico ou exponham segredos sem sua autorização explícita.

---

## 8. Segurança e limites

- Nunca inclua segredos, chaves de API, tokens ou credenciais nos planos, commits ou AGENTS.md.
- Use valores sintéticos ou redactados em exemplos e testes.
- Não execute deploy, migração de banco, reescrita de histórico ou operações destrutivas sem aprovação explícita sua.
- Se uma tarefa envolver autenticação, dados persistentes ou API externa, use o fluxo de **Intent-Driven Development** antes de implementar: defina critérios de aceite e valide riscos primeiro.

---

## 9. Notificações via Telegram (Telegram Bridge)

Quando o agente precisar de sua permissão ou quiser te avisar algo, ele pode enviar uma mensagem para o seu celular via Telegram.

**Como funciona:**
1. O agente escreve a mensagem em `outbox.txt`.
2. Um bot rodando localmente no seu PC lê esse arquivo e envia para o seu Telegram.
3. Você responde no Telegram e a resposta fica gravada em `inbox.txt`, onde o agente lê.

**Arquivos envolvidos:**
- `telegram_bridge/bot.py` — o bot que roda localmente.
- `telegram_bridge/send.py` — comando para o agente enfileirar mensagens.
- `outbox.txt` — fila de saída (agente → celular).
- `inbox.txt` — fila de entrada (celular → agente).
- `.env` — seu token e chat_id (nunca commite este arquivo).

**Como ativar:**
1. Crie um bot com o @BotFather e obtenha o token.
2. Inicie conversa com o bot e obtenha seu `chat_id` (via `getUpdates` ou @userinfobot).
3. Copie `.env.example` para `.env` e preencha `TELEGRAM_BOT_TOKEN` e `TELEGRAM_CHAT_ID`.
4. Rode `python telegram_bridge/bot.py` no seu PC enquanto quiser receber notificações.

**Quando travar:** se o agente precisar de uma decisão sua, ele escreverá em `outbox.txt` e você receberá a notificação no celular.

## 9b. Executor de comandos remoto (Opção C — controle pelo celular)

Você pode rodar comandos no seu PC diretamente pelo Telegram, através de um executor local que fica monitorando o `inbox.txt`.

**Como ativar:**
1. Rode em um terminal separado (deixe aberto):
   ```bash
   python telegram_bridge/command_executor.py
   ```
2. Pelo Telegram, envie mensagens para o @OpenCodeDaniel_Bot começando com `CMD:`:
   - `CMD: status` — confere se o executor está ativo
   - `CMD: git status` — status do repositório
   - `CMD: ls telegram_bridge` — lista arquivos
   - `CMD: cat AGENTS.md` — mostra conteúdo de arquivo
   - `CMD: python telegram_bridge/send.py "texto"` — executa um script Python

**Como funciona:**
1. Você envia `CMD: <comando>` pelo Telegram.
2. O bot grava em `inbox.txt`.
3. O `command_executor.py` (rodando no seu PC) detecta, executa o comando localmente e escreve o resultado em `outbox.txt`.
4. O `bot.py` envia o resultado de volta para o seu celular.

**Segurança:** apenas comandos da whitelist são executados (help, status, pwd, ls, cat, git status/log, python). Não há shell livre.

---

## 9c. Vigia do Telegram para o OpenCode (Opção D — o agente responde pelo celular)

O `agent_watcher.py` fecha o ciclo: entrega as mensagens do Telegram ao **OpenCode** e traz a resposta de volta.

**Como ativar:**
1. O servidor do OpenCode precisa estar no ar (`opencode service start`).
2. Rode em um terminal separado:
   ```bash
   python telegram_bridge/agent_watcher.py
   ```
   (atalho: `abrir_watcher.bat`)

**Como funciona:**
1. Você manda uma mensagem no Telegram (sem `CMD:`).
2. O `bot.py` grava em `inbox.txt`.
3. O `agent_watcher.py` injeta a mensagem na sessão do OpenCode (`POST /api/session/{id}/prompt`).
4. O agente trabalha e a resposta é escrita em `outbox.txt` pelo próprio vigia.
5. O `bot.py` envia a resposta para o seu celular.

**Detalhes importantes:**
- A sessão do agente é fixa (`ses_telegram`) e vive no diretório deste projeto — o histórico conversa com o Telegram.
- O modelo é fixado pelo vigia (`openai/gpt-6-luna` por padrão) porque o modelo padrão do OpenCode costuma ser um modelo **grátis com limite de uso**. Troque no `.env`: `OPENCODE_MODEL=openai/gpt-6-sol`.
- Mensagens com `CMD:` **não** vão para o agente: são do `command_executor.py`.
- Se o agente pedir permissão, o vigia pergunta no Telegram. Responda `SIM` ou `NAO`.
- O vigia é quem escreve a resposta no `outbox.txt`: o agente não deve chamar `send.py` quando a mensagem veio do Telegram.
- Só pode haver **um vigia** por projeto: ele trava `telegram_bridge/.agent_watcher.lock`. Se você abrir o `abrir_watcher.bat` duas vezes, a segunda instância avisa e sai (sem isso, a resposta chegaria duplicada no Telegram).

---

## 10. Comandos gerais (adapte por projeto)

Como este é um template, os comandos exatos dependem de cada projeto. Quando clonar/criar um novo projeto:

1. Leia o `README*`, `CONTRIBUTING*` e manifestos (`package.json`, `pubspec.yaml`, `requirements.txt`, etc.).
2. Identifique os comandos de instal

---

## 11. Design do jogo — fonte da verdade

O design completo deste jogo (**RPG Clicker Incremental "Grimório Vivo"**, com inimigo adaptativo que lê o estilo de jogo do jogador) está em:

### `docs/plans/2026-12-14-brief-design-jogo-clicker.md`

- **Leia o brief ANTES de implementar, planejar ou propor qualquer coisa.** Ele define: conceito, gameplay loop (3 camadas + camada tática), mecânicas, sistema do inimigo adaptativo, direção de arte (*Grimório Vivo & Aço Sombrio*), inventário de assets, implementação técnica, roteiro de produção, MVP enxuto e critérios de aceite (AC-001…AC-016).
- O brief **substitui** qualquer decisão anterior que conflite — inclusive a paleta do GDD antigo.
- Documentos complementares: `docs/plans/2026-12-14-gdd-mvp-jogo-cliker.md` (GDD), `docs/plans/2026-12-14-rpg-cliker-mvp.md` (plano de implementação), `docs/plans/2026-12-14-rpg-cliker-mvp-plano-de-testes.md` (plano de testes), `docs/security/auditoria-seguranca.md` (auditoria).
- Ao concluir uma etapa, **marque o AC correspondente** e registre a evidência da verificação (comando + saída) no doc da fase.

### Ambiente local

- **Godot 4.8** (não está no PATH): `tools/godot/Godot_v4.8-stable_win64.exe`
- Rodar o projeto: `tools/godot/Godot_v4.8-stable_win64.exe --path . --headless`
- Export templates extraídos em `tools/godot/templates/templates/` (para exportar, copie para `~/.local/share/godot/export_templates/4.8.stable/`)
- Binários pesados **não** entram no Git (ver `.gitignore`); o remote é `https://github.com/Daniellllllll1/JogoClicker.git`.