# RPG Clicker MVP — Plano de Implementação

> **Execução:** Siga este plano tarefa a tarefa dentro do escopo autorizado pelo usuário. Cada etapa é uma ação curta (2–5 min). Não salve planos apenas em conversa; este arquivo é o contrato de trabalho.

**Goal:** Entregar um MVP jogável de RPG clicker incremental (idle) para PC (Steam) com suporte a Android, contendo ciclo de combate por clique, progressão de atributos via upgrades, recompensas offline ao retomar o jogo e pelo menos um evento recorrente (ex: evento de tempo limitado).

**Architecture:** Godot 4.8 com GDScript. Arquitetura baseada em cenas: `Main` (loop do jogo), `HUD` (interface), `Combat` (combate incremental por clique), `Upgrades` (progressão de atributos), `SaveSystem` (persistência local) e `OfflineReward` (cálculo de ganhos enquanto o jogo estiver fechado). O game loop atualiza recursos por tempo (`delta`), processa cliques de combate, salva automaticamente e calcula recompensas offline ao carregar.

**Tech Stack:** Godot 4.8 stable, GDScript, export templates Windows + Android, JDK 25, Android SDK (a configurar), Git.

**Responsáveis:**
- Humano: aprova plano, critérios de aceite, revisa diffs, autoriza download/instalação de engine e SDKs, executa build/deploy.
- Agente: escreve código GDScript, cenas, testes, documentação e executa comandos não destrutivos.

**Definition of Done (global):**
- [ ] Todas as tarefas implementadas e verificadas.
- [ ] Projeto Godot abre e roda no editor sem erros.
- [ ] Build para Windows executado com sucesso (teste local).
- [ ] Exportação para Android verificada (mesmo que sem dispositivo físico conectado).
- [ ] Critérios de aceite (AC-001…AC-NNN) verificados.
- [ ] Commit(s) realizados com mensagens descritivas.
- [ ] Plano marcado como concluído neste arquivo.

---

## Context

**Discovered facts** (técnicos, verificados)
- Pasta do projeto contém apenas `AGENTS.md`. Não há código, manifestos nem documentação específica do jogo.
- Não há repositório Git inicializado (`git status` confirmou ausência de repo).
- Godot 4.8 stable foi localizado na API do GitHub (`godotengine/godot-builds`), mas **não baixado**.
- Export templates do Godot 4.8 (`Godot_v4.8-stable_export_templates.tpz`, ~1,35 GB) identificados, mas não baixados.
- JDK 25 instalado com `keytool.exe` disponível em `C:\Program Files\Java\jdk-25\bin\keytool.exe` (fora do PATH).
- Android SDK **não encontrado** no PATH nem nos caminhos consultados.
- `adb` e `sdkmanager.bat` não estão no PATH.
- Git, Python, FFmpeg e `curl.exe` disponíveis.

**Open questions** (precisam de decisão do usuário antes de avançar)
- O usuário autoriza o download do Godot 4.8 (~centenas de MB) e dos export templates (~1,35 GB)?
- O usuário deseja configurar o Android SDK agora ou focar primeiro no build para Windows e deixar o Android para uma etapa posterior?
- Há preferência por alguma pasta específica para instalar Godot e Android SDK?

**Decisions** (já tomadas)
- Engine: Godot 4.8 stable + GDScript.
- Gênero: Idle/Incremental RPG.
- Plataforma principal: PC (Steam), com suporte a Android.
- Escopo: MVP jogável rápido.

---

## Tarefas (bite-sized)

### Fase 0 — Preparação do ambiente

**Step 0.1:** Criar repositório Git local e commit inicial (`AGENTS.md`).
- Arquivo: `git init`, `git add AGENTS.md`, `git commit -m "chore: projeto inicial com AGENTS.md"`
- Saída esperada: repositório Git criado com 1 commit.
- AC: `git log --oneline` exibe o commit inicial.

**Step 0.2:** Baixar Godot 4.8 stable (editor para Windows).
- Arquivo: nenhum (download externo).
- Comando: baixar via `curl` ou navegador a partir da release 4.8-stable do `godotengine/godot-builds`.
- Saída esperada: executável do Godot disponível localmente.
- AC: `Godot.exe --version` retorna `4.8`.

**Step 0.3:** Baixar export templates do Godot 4.8.
- Arquivo: `Godot_v4.8-stable_export_templates.tpz`.
- Saída esperada: templates extraídos na pasta de templates do Godot.
- AC: o editor de Godot lista os templates de exportação disponíveis.

**Step 0.4:** (Opcional, decidir com o usuário) Baixar e configurar Android SDK + build tools.
- Arquivo: nenhum (SDK externo).
- Saída esperada: `sdkmanager` e `adb` disponíveis.
- AC: `sdkmanager --version` e `adb version` retornam versões.

**Step 0.5:** Verificar compatibilidade do JDK 25 com Godot 4.8 para exportação Android.
- Arquivo: nenhum.
- Comando: `javac -version` e `keytool -help`.
- Saída esperada: confirmação de que o JDK 25 funciona para assinatura Android (ou alerta de incompatibilidade).
- AC: resultado documentado no plano.

### Fase 1 — Estrutura base do projeto Godot

**Step 1.1:** Criar projeto Godot vazio (`project.godot`).
- Arquivo: `project.godot`, `default_env.tres`.
- Comando: Godot → New Project → selecionar pasta do projeto.
- Saída esperada: projeto Godot criado e abrindo no editor.
- AC: o editor de Godot abre o projeto sem erros.

**Step 1.2:** Configurar cena principal `Main.tscn` com nós `Node` raiz + `CanvasLayer`.
- Arquivo: `Main.tscn`, `Main.gd`.
- Saída esperada: cena principal carregada no editor.
- AC: `Main` é a cena definida como "Main Scene" nas Project Settings.

**Step 1.3:** Implementar `SaveSystem.gd` (salvar/carregar JSON em `user://save.json`).
- Arquivo: `SaveSystem.gd`.
- Saída esperada: funções `save_game(data)` e `load_data()`.
- AC: teste manual — salvar dados, reiniciar o jogo, dados persistem.

### Fase 2 — Loop de jogo incremental

**Step 2.1:** Implementar recursos básicos (ouro, ouro por segundo, nível).
- Arquivo: `Main.gd`.
- Saída esperada: variáveis `gold`, `gold_per_second`, `level` atualizadas a cada frame via `_process(delta)`.
- AC: ouro aumenta automaticamente com o tempo.

**Step 2.2:** Implementar combate por clique (dano ao inimigo, recompensa por clique).
- Arquivo: `Combat.tscn`, `Combat.gd`, sinal conectado ao botão de clique.
- Saída esperada: clicar causa dano ao inimigo e gera ouro.
- AC: clique repetido derrota o inimigo e concede recompensa.

**Step 2.3:** Implementar HUD com exibição de ouro, nível e botão de ataque.
- Arquivo: `HUD.tscn`, `HUD.gd`.
- Saída esperada: interface atualiza valores em tempo real.
- AC: números na tela correspondem aos valores internos do jogo.

### Fase 3 — Progressão e upgrades

**Step 3.1:** Criar tela de upgrades (aumentar ouro por segundo, dano do clique, multiplicador).
- Arquivo: `Upgrades.tscn`, `Upgrades.gd`.
- Saída esperada: lista de upgrades com custo crescente e efeito aplicado.
- AC: comprar um upgrade reduz o ouro e aumenta o atributo correspondente.

**Step 3.2:** Integrar upgrades ao loop principal (efeito refletido em `gold_per_second` e dano).
- Arquivo: `Main.gd`, `Upgrades.gd`.
- Saída esperada: após comprar upgrade, o jogo reflete o novo valor.
- AC: ouro por segundo aumenta após upgrade correspondente.

### Fase 4 — Recompensas offline

**Step 4.1:** Registrar timestamp de saída ao fechar o jogo.
- Arquivo: `Main.gd`, `_notification(Main.NOTIFICATION_WM_CLOSE_REQUEST)`.
- Saída esperada: `last_exit_time` salvo em `user://save.json`.
- AC: timestamp salvo ao fechar.

**Step 4.2:** Calcular recompensas offline ao carregar o jogo (tempo offline × produção).
- Arquivo: `OfflineReward.gd`, `Main.gd` (no `_ready`).
- Saída esperada: jogador recebe ouro acumulado enquanto esteve ausente (com limite máximo).
- AC: ao retomar após tempo offline, ouro aumenta proporcionalmente.

### Fase 5 — Evento recorrente

**Step 5.1:** Implementar evento de tempo limitado (ex: "Evento de Bônus" ativo em janelas de tempo).
- Arquivo: `EventManager.gd`.
- Saída esperada: evento ativa/desativa conforme horário, com aviso no HUD.
- AC: evento aparece e oferece bônus temporário em janela definida.

**Step 5.2:** Integrar evento ao HUD e ao cálculo de recompensas.
- Arquivo: `HUD.gd`, `EventManager.gd`.
- Saída esperada: bônus do evento aplicado durante sua vigência.
- AC: produção durante o evento é maior que o normal.

### Fase 6 — Builds e verificação

**Step 6.1:** Configurar preset de exportação Windows.
- Arquivo: `export_presets.cfg`.
- Saída esperada: preset Windows configurado.
- AC: exportação para Windows gera `.exe` executável.

**Step 6.2:** Gerar build para Windows e testar localmente.
- Comando: Godot → Export Project → Windows Desktop.
- Saída esperada: `.exe` funcional.
- AC: o `.exe` abre e o jogo é jogável.

**Step 6.3:** (Opcional, decidir com o usuário) Configurar exportação Android.
- Arquivo: `export_presets.cfg` (Android).
- Saída esperada: preset Android configurado com keystore (usando `keytool` do JDK 25).
- AC: exportação Android gera `.apk` (mesmo sem dispositivo para instalar).

**Step 6.4:** Revisar critérios de aceite globais e marcar plano como concluído.
- Arquivo: `docs/plans/2026-12-14-rpg-cliker-mvp.md`.
- AC: todos os itens do Definition of Done marcados.

---

## Critérios de aceite (AC)

```
AC-001: O jogo inicia e exibe a tela principal com ouro, nível e botão de ataque.
- Scenario: jogo iniciado do zero
- Action: abrir o jogo
- Expected: HUD mostra ouro = 0, nível = 1, botão de ataque visível
- Must not: travar ou exibir erro no console do Godot
- Verification: execução local no editor Godot
- Priority: Required

AC-002: O ouro aumenta automaticamente com o tempo (ouro por segundo).
- Scenario: jogo em execução sem interação
- Action: aguardar 10 segundos sem clicar
- Expected: ouro > 0 e igual a (gold_per_second × tempo)
- Must not: ouro permanecer zerado sem interação
- Verification: observar valores no HUD
- Priority: Required

AC-003: Clicar no botão de ataque causa dano e concede ouro.
- Scenario: inimigo vivo na tela
- Action: clicar no botão de ataque
- Expected: vida do inimigo diminui; ouro aumenta ao derrotar
- Must not: clique não surtir efeito
- Verification: clique repetido até derrotar o inimigo
- Priority: Required

AC-004: Comprar um upgrade reduz o ouro e aumenta o atributo correspondente.
- Scenario: jogador com ouro suficiente
- Action: comprar upgrade de "ouro por segundo"
- Expected: ouro diminui pelo custo; gold_per_second aumenta
- Must not: upgrade aplicar efeito sem cobrar custo
- Verification: comprar upgrade e conferir HUD
- Priority: Required

AC-005: Ao fechar e reabrir o jogo, o progresso é mantido.
- Scenario: jogo salvo e fechado
- Action: reabrir o jogo
- Expected: ouro e nível são os mesmos da última sessão
- Must not: progresso resetado ao reabrir
- Verification: fechar e abrir o jogo, conferir valores
- Priority: Required

AC-006: Ao retomar após tempo offline, o jogador recebe recompensas proporcionais.
- Scenario: jogo fechado por tempo X
- Action: reabrir o jogo
- Expected: mensagem de recompensa offline e ouro aumentado
- Must not: pular recompensa offline ou conceder valor ilimitado
- Verification: fechar, aguardar, abrir e conferir notificação
- Priority: Required

AC-007: Pelo menos um evento recorrente está ativo e oferece bônus temporário.
- Scenario: janela de evento aberta
- Action: jogar durante o evento
- Expected: bônus aplicado (ex: ouro ×2) e aviso no HUD
- Must not: bônus persistir após fim do evento
- Verification: jogar dentro e fora da janela do evento
- Priority: Important

AC-008: Build para Windows gera executável funcional.
- Scenario: projeto pronto
- Action: exportar para Windows Desktop
- Expected: .exe gerado e abre o jogo
- Must not: exportação falhar ou .exe não abrir
- Verification: executar o .exe gerado
- Priority: Required
```

---

## Próxima ação necessária

Antes de baixar o Godot (~centenas de MB) e os export templates (~1,35 GB), preciso da sua confirmação:

1. **Autoriza o download e instalação do Godot 4.8 e dos export templates?**
2. **Quer configurar o Android SDK agora ou focar primeiro no build para Windows?**

Após sua aprovação, inicio a Fase 0 (passos 0.1 a 0.5).
