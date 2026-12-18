# Lista de Critérios de Aceite — Evidências de Verificação

**Projeto:** Grimório Vivo (RPG Clicker Incremental)
**Data:** 15/12/2026
**Fonte da verdade do design:** [`docs/plans/2026-12-14-brief-design-jogo-clicker.md`](2026-12-14-brief-design-jogo-clicker.md) — seção "CRITÉRIOS DE ACEITE GLOBAIS" (linha 437)
**Formato:** AGENTS.md §6 (Scenario / Action / Expected / Must not / Verification / Priority)

**Cobertura exigida pelo brief (18 itens):** clique, recompensa, upgrade persistido, offline, evento, missão, streak, chefe, prestígio, conquistas, save corrompido, performance (60 FPS), primeiro lançamento, leitura do estilo, telegrafo da troca de foco, contramedida ativa com mini-boss, imunidade, contra-jogada (nunca travar o jogador).

Esta lista tem **18 AC globais** (AC-001..AC-018) + uma tabela de AC de Fase 2 (AC-019..AC-027). Os AC-001..AC-011 do **sistema adaptativo** estão detalhados em [`docs/plans/2026-12-14-sistema-adaptativo.md`](2026-12-14-sistema-adaptativo.md) §6 e são referenciados aqui quando se sobrepõem.

---

## Legenda de status

| Símbolo | Significado |
|---------|-------------|
| ✅ | **VERIFICADO** — existe teste automatizado ou execução registrada que prova o comportamento |
| 🟡 | **PARCIAL** — implementado, mas sem verificação automatizada completa (falta teste ou falta execução in-game) |
| ⏳ | **PENDENTE** — não implementado nesta fase (listado como Fase 2, conforme brief "Escopo é lei") |

---

## Bloco A — Loop principal e economia

### AC-001: Clique causa dano ao inimigo e o inimigo morre
- **Scenario:** Inimigo com 12 de vida (índice 1), jogador sem upgrades.
- **Action:** Pressionar o botão de ataque 12 vezes.
- **Expected:** A vida chega a 0 e `Combat.inimigo_derrotado` é emitido com a recompensa.
- **Must not:** Vida negativa; sinal emitido mais de uma vez para o mesmo kill; dano zero reemitindo o sinal.
- **Verification:** `TesteCurvas.gd` (curva de vida/recompensa) + `TestePersistencia.gd` teste 14 (combate + guarda LOW-04: `aplicar_dano` ignora `dano <= 0.0` e NaN).
- **Priority:** Required
- **Status:** ✅

### AC-002: Derrotar um inimigo concede ouro e avança o próximo inimigo
- **Scenario:** Inimigo de índice `n` derrotado.
- **Action:** O sinal `inimigo_derrotado` é tratado pelo `Main`.
- **Expected:** O ouro do jogador aumenta em `recompensa(n) = 5 * 1.18^(n-1)` e o próximo inimigo tem vida `12 * 1.10^n`.
- **Must not:** A recompensa não é multiplicada duas vezes (bug B-09 de crescimento quadrático); o ouro não pode passar do teto `OURO_MAXIMO`.
- **Verification:** `TesteCurvas.gd` — asserções da curva `recompensa_inimigo(n)` e `vida_inimigo(n)`; `TestePersistencia.gd` teste 15 (teto de ouro).
- **Priority:** Required
- **Status:** ✅

### AC-003: Upgrade comprado aumenta o efeito e custa ouro crescente
- **Scenario:** Jogador com ouro suficiente.
- **Action:** Comprar o upgrade de dano por clique no nível `L`.
- **Expected:** O dano passa a `1.0 * 1.40^L`; o custo é `15 * 1.70^L`; o nível do upgrade persiste no save.
- **Must not:** O custo não pode crescer mais devagar que o efeito (senão a progressão não tem gargalo — ver `docs/plans/2026-12-14-curvas-de-balanceamento.md` §3.3).
- **Verification:** `TesteCurvas.gd` (asserções sobre as 3 curvas de upgrade) + `TestePersistencia.gd` teste 1 (round-trip v2 com `nivel_dano`/`nivel_ops`/`nivel_auto`).
- **Priority:** Required
- **Status:** ✅

### AC-004: Ouro por segundo é concedido passivamente
- **Scenario:** Jogador com `ouro_por_segundo = 3.05` e evento inativo.
- **Action:** Aguardar 1 segundo de jogo.
- **Expected:** O ouro aumenta em ~3 unidades (arredondamento para int) e a HUD reflete o novo total.
- **Must not:** O evento multiplica o valor **uma** vez (nunca duas); o bônus não pode ficar acima do teto de ouro.
- **Verification:** `TesteCurvas.gd` (curva `ouro_por_segundo(M)`) + verificação in-game do laço `_process` (ver `docs/plans/evidencia-balanceamento.txt`, coluna `ouro/s`).
- **Priority:** Required
- **Status:** ✅ (curva) / 🟡 (laço em jogo — coberto pelo boot headless, sem captura de tela)

### AC-005: O nível do jogador é monotônico
- **Scenario:** Jogador com 10.000 de ouro (nível 101) e 5.000 de upgrades comprados.
- **Action:** Gastar 9.000 de ouro em upgrades.
- **Expected:** O saldo cai para 1.000, mas o nível **permanece 101** (ou sobe) — nunca desce.
- **Must not:** O nível não pode descer por gastar ouro; `nivel` não pode ficar acima de `NIVEL_MAXIMO`.
- **Verification:** `TestePersistencia.gd` teste 15 — `EconomyManager._recalcular_nivel()` só sobe.
- **Priority:** Required
- **Status:** ✅

---

## Bloco B — Persistência e resiliência

### AC-006: O estado completo sobrevive ao fechamento e reabertura do jogo
- **Scenario:** Jogador com ouro, nível, produção, dano e níveis de upgrade.
- **Action:** Fechar o jogo (grava o save) e reabrir.
- **Expected:** Todos os valores voltam **exatamente** iguais.
- **Must not:** O nível do jogador não pode ser perdido; o `timestamp_saida` deve ser gravado na saída.
- **Verification:** `TestePersistencia.gd` teste 1 (round-trip v2) e `TestePersistenciaSaida.gd` (9/9 — o fluxo de saída grava e o estado é relido).
- **Priority:** Required
- **Status:** ✅

### AC-007: Saves legados (v1/v2/v3) migram para v4 sem perder progresso
- **Scenario:** `save.json` com `save_version = 1`, HMAC v1 válido (esquema real de 8 campos) — e, nas mesmas condições, um save v2 e um save v3.
- **Action:** O jogo carrega o save.
- **Expected:** O progresso é migrado, o HMAC da versão corrente (v4) é recalculado e gravado, e o save passa a v4. Cada esquema legado é verificado com a **própria** chave e a **própria** ordem de campos.
- **Must not:** O HMAC v1 **não pode** ser aceito como v4 (nem o contrário) — rebaixar `save_version` **não** desliga a verificação.
- **Verification:** `TestePersistencia.gd` testes 2, 3 e 7 (v1→v2) · `TestePersistenciaV3.gd` (v2→v3, HMAC v3 congelado) · `TestePersistenciaV4.gd` (v3→v4 e round-trip do v4). O HMAC v1 de referência é **congelado** no teste como `56e145d2067c81ef6ee61a3205ec670bff19c909c67d61197c0bc9723993b42b` (calculado com o módulo `hmac` do Python sobre o esquema v1 extraído do `git show ec2f2b6:scripts/autoload/SaveSystem.gd`).
- **Priority:** Required
- **Status:** ✅

### AC-008: Save adulterado é rejeitado e o jogador volta ao estado padrão
- **Scenario:** `save.json` com ouro alterado à mão.
- **Action:** O jogo carrega o save.
- **Expected:** O HMAC não confere → o estado volta ao padrão e um aviso é emitido.
- **Must not:** O save adulterado **não pode** ser aceito em nenhuma variante: HMAC ausente, HMAC vazio, HMAC malformado, HMAC errado, `save_version` rebaixado, `save_version` = 99.
- **Verification:** `TestePersistencia.gd` testes 3, 4, 5, 6, 7, 8 — 6 cenários de ataque distintos, todos com reset para o estado padrão.
- **Priority:** Required
- **Status:** ✅

### AC-009: Save corrompido cai no backup e o progresso é recuperado
- **Scenario:** `save.json` truncado / substituído por um JSON que não é um save; `save.json.bak` íntegro com 1.111 de ouro.
- **Action:** O jogo carrega o save.
- **Expected:** O jogo recorre ao `.bak`, restaura os 1.111 de ouro e **promove** o backup de volta para `save.json`.
- **Must not:** Um JSON válido que não seja um save (sem `save_version`) não pode ser aceito como save; um arquivo de 128 KiB não pode ser lido para memória.
- **Verification:** `TestePersistencia.gd` testes 9 e 10.
- **Priority:** Required
- **Status:** ✅

### AC-010: Valor autenticado acima do teto é truncado **com aviso**, não em silêncio
- **Scenario:** `save.json` autêntico (HMAC válido) com ouro acima de `OURO_MAXIMO`.
- **Action:** O jogo carrega o save.
- **Expected:** O ouro é truncado ao teto e o sinal `SaveSystem.aviso_save` é emitido com uma mensagem legível.
- **Must not:** O truncamento **não pode** ser silencioso; o save **não pode** ser apagado por isso (o HMAC foi verificado **antes** dos clamps).
- **Verification:** `TestePersistencia.gd` teste 11 (captura do sinal `aviso_save`).
- **Priority:** Required
- **Status:** ✅

### AC-011: O primeiro lançamento não concede recompensa offline
- **Scenario:** Instalação nova, nenhum `save.json` na pasta de usuário.
- **Action:** O jogo inicia pela primeira vez.
- **Expected:** Nenhum ouro de recompensa offline é concedido (o timestamp de saída recebe o tempo **atual**, não zero).
- **Must not:** 24 h de recompensa offline grátis no primeiro lançamento (brief §9.4 — o primeiro lançamento é o tutorial de 30 s).
- **Verification:** `TestePersistencia.gd` teste 12.
- **Priority:** Required
- **Status:** ✅

### AC-012: Recompensa offline é calculada e limitada a 24 h
- **Scenario:** Save com `timestamp_saida` há 2 h; `ouro_por_segundo = 3.05`.
- **Action:** O jogador reabre o jogo.
- **Expected:** O jogador recebe `2h * 3.05 * 0.8` de ouro (eficiência de 80%) e vê o popup de recompensa.
- **Must not:** Mais de 24 h acumuladas; timestamp no futuro não pode gerar ouro; rewind do relógio não pode gerar ouro infinito (limitado a 24 h por ciclo).
- **Verification:** `TestePersistencia.gd` teste 13; `OfflineReward.gd` (`SEGUNDOS_MAXIMOS_OFFLINE = 86400`, `FATOR_EFICIENCIA_OFFLINE = 0.8`).
- **Priority:** Required
- **Status:** ✅

---

## Bloco C — Sistema adaptativo (coração do jogo)

> AC detalhados em [`docs/plans/2026-12-14-sistema-adaptativo.md`](2026-12-14-sistema-adaptativo.md) §6 (AC-001..AC-011 do sistema adaptativo).

### AC-013: O inimigo lê o estilo de jogo do jogador
- **Scenario:** Jogador que só clica (dano manual) durante a janela de observação.
- **Action:** O jogador mantém o mesmo estilo.
- **Expected:** `leitura_dps` sobe proporcionalmente ao **esforço total** da janela (não ao valor absoluto), e `leitura_cura`/`leitura_veneno` ficam em 0.
- **Must not:** Um jogador com 10× mais recursos não pode saturar a leitura trivialmente (normalização por proporção); um eixo abaixo de `SATURACAO_MINIMA` (0,25) não conta como lido.
- **Verification:** `TesteAdaptacao.gd` (suíte do sistema adaptativo) + `TestePersistencia.gd` teste 16 (validação de sanidade dos campos de leitura).
- **Priority:** Required
- **Status:** ✅

### AC-014: Diversificar faz a leitura decair (contra-jogada)
- **Scenario:** Leitura de DPS em 0,8.
- **Action:** O jogador alterna entre dano, cura e veneno.
- **Expected:** A leitura decai a `TAXA_DECAIMENTO_LEITURA` (0,05/s) e o Olho de Adaptação **desce** a `TAXA_DESCIDA_OLHO` (6,0/s) — mais rápido do que sobe (4,0/s).
- **Must not:** A leitura não pode ficar presa para sempre em um estilo antigo.
- **Verification:** `TesteAdaptacao.gd` — caso de decaimento e de queda do olho.
- **Priority:** Required
- **Status:** ✅

### AC-015: O chefe telegrafa antes de punir, com janela de reação
- **Scenario:** O Olho de Adaptação cruza `LIMIAR_TELEGRAFIA` (60%).
- **Action:** O jogador observa a HUD.
- **Expected:** O estado passa a `TELEGRAFA`, o eixo punido é anunciado, e o jogador tem `JANELA_REACAO_S` (3 s) para corrigir o estilo antes de `LIMIAR_PUNICAO` (85%).
- **Must not:** O chefe **nunca** pune sem telegrafar; a troca de eixo respeita `COOLDOWN_TROCA_EIXO_S` (25 s).
- **Verification:** `TesteAdaptacao.gd` — sequência de estados e janelas; `AdaptationManager` emite `telegrafo_iniciado(eixo)`.
- **Priority:** Required
- **Status:** ✅

### AC-016: A punição é ativa, escala e nunca tranca o jogador
- **Scenario:** Eixo DPS punido (Quebra-Cadência).
- **Action:** O jogador continua atacando.
- **Expected:** O dano por clique cai a `PUNICAO_DPS_REDUCAO_CLIQUE` (0,40 → −60% de eficiência no estilo punido), mas o **auto-ataque não é afetado** e a eficiência nunca chega a zero.
- **Must not:** **Nunca mais de 1 eixo punido por vez** (`MAX_EIXOS_PUNIDOS = 1`); punição **nunca** zera a produção do jogador (`PISO_EFICIENCIA_PUNICAO = 0.25`); a punição expira sozinha após `TTL_PUNICAO_S` (60 s) sem leitura viva no eixo; o estado `ADAPTA` tem timeout (`TIMEOUT_ADAPTA_S` = 15 s) e volta a `OBSERVA` sem punir.
- **Verification:** `TesteAdaptacao.gd` — punição por eixo, piso de eficiência, expiração por TTL, timeout do estado ADAPTA; `EnemyVariant.gd` (as 3 punições + variante neutra).
- **Priority:** Required
- **Status:** ✅

### AC-017: A leitura é salva e restaurada entre sessões
- **Scenario:** Jogador com `leitura_dps = 0.7`, `olho = 55`, `eixo_alvo = "dps"`, `cooldown_troca = 12`.
- **Action:** Fecha e reabre o jogo.
- **Expected:** Os 4 valores voltam — o chefe continua "sabendo" de onde o jogador parou.
- **Must not:** Um save v1 (sem os campos adaptativos) não pode quebrar o load — os campos entram com default seguro.
- **Verification:** `TestePersistencia.gd` testes 1, 2 e 16 (os campos adaptativos fazem parte do schema v2 e da migração v1→v2).
- **Priority:** Required
- **Status:** ✅

---

## Bloco D — HUD, feedback e conteúdo

### AC-018: O jogador sempre vê o estado do chefe adaptativo
- **Scenario:** Olho de Adaptação em 72%, telegrafo do eixo DPS ativo.
- **Action:** O jogador olha a HUD.
- **Expected:** O medidor central do Olho, os 3 anéis de saturação (Âmbar = DPS, Jade = cura, Violeta = veneno), o banner de telegrafo e a linha de mira do mini-chefe estão visíveis.
- **Must not:** A informação não pode depender **exclusivamente** de cor (acessibilidade — brief §9.6); o anel e o número do Olho devem ser redundantes.
- **Verification:** `scenes/HUD.tscn` + `scripts/ui/HUD.gd`; assets placeholder em `assets/ui/` (`anel_saturacao_vazio/60/cheio`, `icone_dps/cura/veneno`, `linha_mira`); `scripts/test/TesteIntegracaoAdaptacao.gd` (17/17 — anel sai do estado vazio, anel do DPS em âmbar, banner de telegrafo nomeia o eixo, linha de mira visível).
- **Priority:** Required
- **Status:** ✅ (comportamento verificado por teste automatizado de integração; falta apenas a captura de tela para a conferência visual do layout final — os assets seguem sendo placeholder)

---

## Bloco E — Sistemas de conteúdo ainda não entregues nesta fase

> Conforme o brief: **"Escopo é lei. Se algo não couber, liste como 'Fase 2' em vez de entregar pela metade."**
> A lista abaixo é o **escopo declarado como Fase 2** — não é omissão silenciosa.
>
> **Atualizado em 2026-12-18:** o evento de bônus 2×, o chefe final, a progressão
> entre zonas, a cena do mini-chefe, a medição de 60 FPS e a **build de PC
> exportável** saíram de "Fase 2" — foram implementados e verificados.

| AC | Comportamento | Sistema | Fase | Verificação |
|----|----------------|---------|------|-------------|
| AC-019 | Evento de tempo limitado com bônus 2× na produção | `EventManager.gd` | ✅ **Entregue** — o evento abre a janela, multiplica a produção **e** o dano do clique em 2×, termina no prazo e dois eventos simultâneos **não** se multiplicam entre si | `TesteEventos.gd` 41/41 |
| AC-020 | Missões com objetivo e recompensa | `MissionManager.gd` | ✅ **Entregue** — painel de 3 missões sorteado por semente, progresso por evento, recompensa em ouro, painel redesenhado na HUD | `TesteMissoes.gd` 53/53 · `TesteIntegracaoPrestige.gd` |
| AC-021 | Streak de sessões diárias | `MissionManager.gd` | ✅ **Entregue** — sequência de missões concluídas, bônus de até 2×, exibido na HUD (`SEQUÊNCIA: n`) e persistido no schema v4 | `TesteMissoes.gd` 53/53 · `TestePersistenciaV4.gd` |
| AC-022 | Mini-chefes invocados pela punição ativa | `EnemyVariant` + `MiniBoss.gd` | ✅ **Entregue** — a cena do mini-chefe (`scenes/MiniBoss.tscn`) abre com o selo do eixo punido, fecha ao ser derrotada e o auto-ataque fica imune à punição de DPS | `TesteIntegracaoMiniBoss.gd` 37/37 (cena) · `TesteAdaptacao.gd` 198/198 |
| AC-023 | Chefe final "O Arquivista de Cicatrizes" com 3 fases | `Boss.gd` + `BossCurves` | ✅ **Entregue** — 3 fases com armadura própria, alternância do eixo mirado, telegrafo antes da punição e gatilho no **primeiro inimigo da última zona** (índice 46) | `TesteChefe.gd` 37/37 · `TesteIntegracaoMiniBoss.gd` 37/37 (cena) |
| AC-024 | Prestígio que reseta a progressão e reinicia a leitura | `Prestige.gd` + `PrestigeManager` | ✅ **Entregue** — nível mínimo 10, Almas por raiz quadrada do ouro total, multiplicador permanente de +5%/Alma, reset da corrida **e** da leitura do chefe (brief §3.10), missões da corrida reiniciadas, botão na HUD | `TestePrestige.gd` 37/37 · `TesteIntegracaoPrestige.gd` · `TestePersistenciaV4.gd` |
| AC-025 | Conquistas desbloqueáveis | `AchievementManager.gd` | ✅ **Entregue** — 20 conquistas no catálogo, desbloqueio por evento, recompensa em ouro pela própria fonte (`AchievementCurves.recompensa_por_id`), lista na HUD, persistidas no schema v4 | `TesteConquistas.gd` 47/47 · `TesteIntegracaoOnda2.gd` 54/54 · `TestePersistenciaV4.gd` |
| AC-026 | 60 FPS estáveis no loop principal | `Main.gd` | ✅ **Entregue e medido** — 3 600 quadros do loop principal com auto-ataque ligado: quadro médio **6,96 ms** (pior 39,58 ms), `Performance.TIME_PROCESS` média 0,83 ms, loop do Main 0,04 ms/quadro | `TestePerformance.gd` 5/5 (cena) |
| AC-027 | Progressão entre zonas (mapa de tiers) | `ZoneCurves` + `ZoneManager` | ✅ **Entregue** — 4 zonas × 3 tiers × 5 inimigos (60 mapeados) com **cauda contínua** na última zona; bônus de dano e de ouro por zona no combate e na recompensa; a zona é **derivada do índice do inimigo** (fonte única de verdade, não pode dessincronizar do save) | `TesteZonas.gd` 1162/1162 · `TestePersistenciaV5.gd` 118/118 |
| AC-028 | A build de PC exporta e roda | `export_presets.cfg` | ✅ **Entregue** — o export release para Windows gera `build/windows/GrimorioVivo.exe` + `.pck`; o binário roda headless **sem erro de script** (exit 0) e o pacote exclui `scripts/test/*`, `scenes/Teste*` e `docs/*` | export release + execução headless do binário |

---

## Evidência consolidada das execuções

Todas as suítes foram executadas com o Godot 4.8 do próprio projeto
(`tools/godot/Godot_v4.8-stable_win64_console.exe`), em modo headless, no worktree do projeto.

> **Atualizado em 2026-12-18** — execução única do runner com as **19 suítes**
> do projeto. Total: **PASS 2507 | FAIL 0**.

| Suíte | Arquivo | Resultado |
|-------|---------|-----------|
| Zonas e tiers do mapa | `scripts/test/TesteZonas.gd` | **1162 / 0** |
| Curvas de balanceamento (puras) | `scripts/test/TesteCurvas.gd` | **382 / 0** |
| Sistema adaptativo | `scripts/test/TesteAdaptacao.gd` | **198 / 0** |
| Persistência v5 (zona + prestígio + painéis + estilo) | `scripts/test/TestePersistenciaV5.gd` | **118 / 0** |
| Persistência, integridade e sanidade | `scripts/test/TestePersistencia.gd` | **93 / 0** |
| Eixos de estilo da Onda 2 | `scripts/test/TesteOnda2.gd` | **67 / 0** |
| Integração da Onda 2 | `scripts/test/TesteIntegracaoOnda2.gd` (roda **como cena**) | **54 / 0** |
| Missões e sequência | `scripts/test/TesteMissoes.gd` | **53 / 0** |
| Conquistas | `scripts/test/TesteConquistas.gd` | **47 / 0** |
| Persistência v3 (legado) | `scripts/test/TestePersistenciaV3.gd` | **49 / 0** |
| Persistência v4 (legado, congelado) | `scripts/test/TestePersistenciaV4.gd` | **48 / 0** |
| Evento de bônus 2× | `scripts/test/TesteEventos.gd` | **41 / 0** |
| Chefe final (3 fases, armadura, alternância de eixo) | `scripts/test/TesteChefe.gd` | **37 / 0** |
| Prestígio e Almas | `scripts/test/TestePrestige.gd` | **37 / 0** |
| Integração do prestígio (Main + HUD + painéis) | `scripts/test/TesteIntegracaoPrestige.gd` (roda **como cena**) | **40 / 0** |
| Integração do chefe final e do mini-boss | `scripts/test/TesteIntegracaoMiniBoss.gd` (roda **como cena**) | **37 / 0** |
| Integração do sistema adaptativo | `scripts/test/TesteIntegracaoAdaptacao.gd` (roda **como cena**) | **30 / 0** |
| Performance do loop principal (60 FPS) | `scripts/test/TestePerformance.gd` (roda **como cena**) | **5 / 0** |
| Fluxo de saída do jogo | `scripts/test/TestePersistenciaSaida.gd` | **9 / 0** |
| **TOTAL** | **19 suítes** | **2507 / 0** |

### Comandos

```bash
# Import / refresh do cache de classes globais (obrigatório após criar data/balance_curves.gd)
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --import

# Runner com todas as suítes (uma execução, uma linha de resumo por suíte)
bash "C:/tmp/claude-run/run_tests.sh"

# Suítes unitárias (roda em -s)
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TestePersistencia.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TesteCurvas.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TestePersistenciaSaida.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TesteAdaptacao.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TestePrestige.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TesteMissoes.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TesteConquistas.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TesteOnda2.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TestePersistenciaV3.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TestePersistenciaV4.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TestePersistenciaV5.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TesteZonas.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TesteChefe.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TesteEventos.gd

# Testes de integração — rodam como CENA (ver nota abaixo sobre o modo -s)
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TesteIntegracaoAdaptacao.tscn
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TesteIntegracaoOnda2.tscn
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TesteIntegracaoPrestige.tscn
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TesteIntegracaoMiniBoss.tscn
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TestePerformance.tscn

# Boot headless do jogo (parse + cena principal)
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --quit-after 120

# Build de PC (AC-028): export release para Windows + execução do binário
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --export-release "Windows Desktop" build/windows/GrimorioVivo.exe
./build/windows/GrimorioVivo.exe --headless --quit-after 180
```

> **Nota sobre o modo `-s` (limitação do motor, não do jogo):** scripts carregados
> via `-s`/`--script` são compilados **antes** de o motor registrar os autoloads
> como identificadores globais do GDScript. Qualquer script do jogo que referencie
> `SaveSystem` / `EconomyManager` / `AdaptationManager` por nome (`HUD.gd`,
> `Main.gd`) **não compila** nesse modo — o erro é
> `Compile Error: Identifier not found: AdaptationManager`.
> Consequência prática: as suítes unitárias (`extends SceneTree`) só podem
> carregar scripts que **não** referenciam autoloads por nome; qualquer teste que
> precise da cena real do jogo (Main + HUD) **tem** de rodar como cena
> (`res://scenes/<cena>.tscn`), que é o mesmo modo do jogo de verdade.

---

**Fim do documento.**
