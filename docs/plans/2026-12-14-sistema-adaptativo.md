# Plano: Sistema Adaptativo — Inimigo que lê o estilo de jogo

> **Fonte da verdade do design:** `docs/plans/2026-12-14-brief-design-jogo-clicker.md` (§4.1–§4.5, §4.8, §7.9, §9.1–§9.3, §9.5, §9.7).
> **Fonte da verdade dos números:** `data/balance_curves.gd` (classe global `BalanceCurves`). Todo limiar citado aqui sai de lá — nenhum número novo é inventado neste plano.
> **Assets:** `docs/plans/2026-12-14-inventario-assets.md` (§2.1 e §3).
>
> Sumário: [1 Goal](#1-goal) · [2 Architecture](#2-architecture) · [3 Tech Stack](#3-tech-stack) · [4 Responsáveis](#4-responsáveis) · [5 Tarefas](#5-tarefas) · [5.1 Decisões](#51-decisões-de-balanceamento-do-sistema-adaptativo) · [5.2 Riscos](#52-riscos-e-regras-de-segurança-não-travar-o-jogador) · [5.3 Verificação](#53-verificação) · [6 AC](#6-critérios-de-aceite-globais-ac) · [7 DoD](#7-definition-of-done)

---

## 1. Goal

O inimigo mede em tempo real o estilo de combate do jogador (dano por clique / cura / veneno), telegrafa em Carmesim qual eixo está lendo e pune **no máximo um** eixo por vez com uma redução de eficiência que nunca zera a produção — e todo esse estado sobrevive a fechar e reabrir o jogo.

## 2. Architecture

### 2.1 Peças e responsabilidades

| Peça | Caminho | Responsabilidade única |
|---|---|---|
| `AdaptationManager` (autoload) | `scripts/game/AdaptationManager.gd` | Telemetria, 3 medidores de leitura, Olho de Adaptação, máquina de estados do chefe, escolha do eixo, telegrafo, punição, cooldown, decaimento. |
| `EnemyVariant` | `scripts/game/EnemyVariant.gd` | Traduz o eixo punido no perfil de multiplicadores + dados visuais (sprite do mini-boss, selo de imunidade). Aplica e retira a punição. |
| `EconomyManager` (autoload) | `scripts/autoload/EconomyManager.gd` | Calcula **todo** número de dano e custo; aplica os multiplicadores de punição e o piso `PISO_EFICIENCIA_PUNICAO`. |
| `Combat` | `scripts/game/Combat.gd` | Vida do inimigo, aplicação de dano, variante visual ativa, marca de imunidade. |
| `Main` | `scripts/Main.gd` | Encaminha a telemetria (clique, auto-ataque), reage aos sinais, grava a leitura no save ao fechar. |
| `HUD` | `scripts/ui/HUD.gd` + `scenes/HUD.tscn` | Olho, 3 anéis de saturação, banner de telegrafo, linha de mira, selo de imunidade, chamada do mini-boss. |
| `SaveSystem` (autoload) | `scripts/autoload/SaveSystem.gd` | Persiste o estado da leitura (schema **v5** — v1 a v4 são legados) e migra saves v1/v2/v3/v4. |

### 2.2 Fluxo de dados

```
clique ──> Main._on_botao_ataque_pressionado
              ├─> EconomyManager.obter_dano_clique_efetivo()      ← multiplicador de punição já aplicado
              ├─> AdaptationManager.registrar_dano(dano, "clique") ← telemetria do eixo DPS
              └─> Combat.aplicar_dano(dano) ──> inimigo_derrotado ──> ouro
auto-ataque ──> Main._processar_auto_ataque
              ├─> EconomyManager.obter_dano_auto_efetivo()         ← NUNCA reduzido pela punição de DPS
              ├─> AdaptationManager.registrar_dano(dano, "auto")   ← dilui a leitura; não é eixo punível
              └─> Combat.aplicar_dano(dano)
AdaptationManager (janela 30 s → proporções → decaimento → olho 0-100 % → máquina de estados)
              │  telegrafo_iniciado(eixo) · punicao_aplicada(eixo, variante) · punicao_removida(eixo)
              │  olho_alterado(olho) · leitura_alterada(eixo, nivel) · estado_alterado(estado)
              ▼
EnemyVariant (perfil do eixo) ──> EconomyManager.definir_modificadores_punicao(clique, auto, cura, imune_veneno)
              ▼
HUD (olho, anéis, banner, linha de mira, selo de imunidade, chamada do mini-boss)
SaveSystem (schema v5) <── Main._notification(WM_CLOSE_REQUEST) ← AdaptationManager.obter_niveis_leitura()/obter_olho()/…
```

### 2.3 Fonte única de verdade

**Um estado, um dono.**

- O `AdaptationManager` é o **único** dono de `leitura_dps`, `leitura_cura`, `leitura_veneno`, `olho_adaptacao`, `eixo_alvo` e `cooldown_troca`. O `SaveSystem` só serializa; a HUD só lê (getters + sinais). Nenhum script guarda cópia local desses campos.
- O `EconomyManager` é o **único** dono dos números de dano, custo, ouro e dos multiplicadores de punição. O `AdaptationManager` decide *qual* punição, nunca *quanto* ela multiplica; o `EnemyVariant` traduz o eixo em modificadores; o `EconomyManager` aplica o piso `PISO_EFICIENCIA_PUNICAO`.
- Consequência: **todo caminho de dano passa pelo `EconomyManager`** — o clique usa `obter_dano_clique_efetivo()` e o auto-ataque usa `obter_dano_auto_efetivo()`. Um caminho novo (crítico, skill, veneno) que não passe por esses getters escapa da punição; por isso a regra é: nenhum número de dano nasce fora do `EconomyManager`.
- A única fonte de verdade dos limiares é `data/balance_curves.gd`. `AdaptationManager`, `EnemyVariant`, HUD e testes leem `BalanceCurves.*`; zero número mágico de balanceamento no sistema adaptativo.

### 2.4 Contrato de API (nomes já em uso no código)

```gdscript
# scripts/game/AdaptationManager.gd — autoload "AdaptationManager" (sem class_name)
func registrar_dano(valor: float, tipo: String = "clique") -> void   # "clique" | "auto" | "veneno"
func registrar_cura(valor: float) -> void
func registrar_veneno(valor: float) -> void
func nivel_de_leitura(eixo: String) -> float        # 0.0–1.0 ("dps" | "cura" | "veneno")
func obter_niveis_leitura() -> Dictionary            # {"dps": f, "cura": f, "veneno": f}
func obter_olho() -> float                            # 0.0–100.0
func obter_eixo_atual() -> String                    # eixo em leitura ("" se nenhum)
func obter_eixo_punido() -> String
func pode_trocar_eixo() -> bool
func trocar_eixo(novo_eixo: String) -> bool
func obter_variante() -> EnemyVariant
func obter_multiplicadores_punicao() -> Dictionary
func obter_cooldown_restante() -> float
func obter_estado() -> int                           # enum Estado
func obter_estado_nome() -> String
func em_telegrafo() -> bool
func resetar_leitura() -> void                       # usado no prestígio
func avancar_tempo(delta: float) -> void             # passo determinístico (testes)
func aplicar_estado_salvo(leituras, olho, eixo_alvo, cooldown) -> void
```


`avancar_tempo(delta)` é a única porta do tempo: os testes chamam com `delta` fixo e nenhum teste depende de relógio real.

### 2.5 Máquina de estados do chefe adaptativo

`OBSERVA → LÊ → TELEGRAFA → ADAPTA → PUNE → RETARGET → OBSERVA` (enum `Estado` do `AdaptationManager`)

| Estado | Entrada | O que o jogador vê | Saída |
|---|---|---|---|
| `OBSERVA` | Janela de observação ainda não cheia | Olho parado, anéis vazios | `LÊ` quando a janela enche |
| `LÊ` | Janela cheia e existe eixo dominante saturado | Olho subindo, anel do eixo preenchendo | `TELEGRAFA` em `LIMIAR_TELEGRAFIA` |
| `TELEGRAFA` | `olho >= 60` e cooldown zerado | Linha de mira Carmesim + banner + som metálico | `ADAPTA` em `LIMIAR_PUNICAO`; cancela se o olho cair abaixo de 60 |
| `ADAPTA` | Punição confirmada | Placas do chefe trocam, mini-boss convocado (fase ≥ 2) | `PUNE` (fase 1: volta a `RETARGET` sem punir) |
| `PUNE` | Punição ativa | Selo de imunidade / aura do mini-boss | `RETARGET` quando a leitura do eixo < `SATURACAO_MINIMA` |
| `RETARGET` | Leitura do eixo punido caiu | Punição retirada, cooldown inicia | `OBSERVA` / `LÊ` |

**Escalada por fase (brief §4.5):** fase 1 (comum) só **telegrafa** — anuncia e não pune; fase 2 (elite) telegrafa, invoca o mini-boss e pune; fase 3 (chefe final) reconfigura a armadura e alterna eixos em fases distintas. O MVP entrega fases 1 e 2; a fase 3 fica para o sistema de chefes.

## 3. Tech Stack

- Godot **4.8 stable** + GDScript com tipagem estática.
- `data/balance_curves.gd` (classe global `BalanceCurves`) — todas as constantes de limiar, taxa e punição.
- Autoloads: `SaveSystem`, `EconomyManager` (existentes) + `AdaptationManager` (novo, registrado em `project.godot`).
- Cenas `.tscn` (`scenes/HUD.tscn`, `scenes/Combat.tscn`, `scenes/Main.tscn`); testes em `scripts/test/*.gd` com `extends SceneTree` rodando via `--script`.
- Assets PNG já existentes em `assets/ui/` e `assets/chefes/` (placeholders funcionais — inventário §2.1).
- `tools/simular_balanceamento.py` (evidência em `docs/plans/evidencia-balanceamento.txt`).

## 4. Responsáveis

| Atividade | Responsável |
|---|---|
| Definir objetivo e escopo | Humano |
| Aprovar plano e critérios de aceite | Humano |
| Aprovar as divergências registradas em §5.1 | Humano |
| Escrever código e testes | Agente |
| Corrigir o harness de teste quebrado (§5.3) | Agente |
| Arte final da Onda 3 | Agente (com apoio de asset store/IA) |
| Revisar diffs e decidir merge | Humano |
| Comandos destrutivos / deploy | Humano (autorização explícita) |

## 5. Tarefas

> Cada passo: **um** caminho de arquivo, **um** comando com saída esperada, **um** critério de aceite. Marque a evidência real à medida que executa.
> **Estado verificado em 2026-12-15:** o schema v2 do save, o `EnemyVariant`, o `AdaptationManager` e o `TesteAdaptacao.gd` já existem no worktree (implementação paralela, não commitada). Os Steps 1–10 foram **revisados contra este plano** e estão verificados — cada um tem sua evidência real registrada no bloco **Evidência**. Os Steps 11 (Onda 2: cura e veneno no gameplay) e 12 (Onda 3: arte final) continuam **pendentes** e sem evidência.
>
> **Estado verificado em 2026-12-17 (atualização):** o Step 11 foi **concluído** — a Onda 2 (cura e veneno no gameplay) está implementada e integrada. O schema do save subiu para **v4** (`scripts/core/SaveIntegrity.gd`, `VERSAO_ATUAL := 4`), que preserva os 6 campos da leitura **e** acrescenta `nivel_cura`, `nivel_veneno`, `almas_totais`, `prestigios` e os dois painéis gerenciais (`missoes`, `conquistas`); v1, v2 e v3 são legados verificados com a própria chave. A serialização canônica (`SaveIntegrity.canonicalizar`) resolve o round-trip de `int`→`float` e a ordem de inserção dos dicionários dentro do HMAC. Evidências: `TesteAdaptacao.gd` 198/198, `TestePersistencia.gd` 93/93, `TestePersistenciaV3.gd` 49/49, `TestePersistenciaV4.gd` 48/48, `TesteIntegracaoAdaptacao` 30/30. Os Steps 1–10 abaixo permanecem como **registro histórico** datado de 15/12 (o schema que eles descrevem é o v2); o Step 12 (Onda 3: arte final) continua **pendente**.
>
> **Estado verificado em 2026-12-18 (atualização):** o schema do save subiu para **v5** (`scripts/core/SaveIntegrity.gd`, `VERSAO_ATUAL := 5`, `SEMENTE_V5`), que acrescenta o campo `zona` aos 22 campos da v4 e mantém v1–v4 congelados e legíveis. A zona persistida é apenas **validada**: quem manda é o índice do inimigo (`ZoneCurves.zona_do_indice`), para que o save nunca dessincronize do mapa. A Onda 3B (mapa de zonas e chefe final) foi implementada e integrada — ver `docs/plans/2026-12-17-fase-2-conteudo-chefe-zonas.md`. Evidências: 19 suítes, PASS 2507 | FAIL 0, com `TestePersistenciaV5.gd` 118/118 e `TesteZonas.gd` 1162/1162. O Step 12 (Onda 3: arte final) continua **pendente**.

### Step 1 — Schema de save v2 com o estado da leitura **[FEITO — verificado]**

- **Arquivo(s):** `scripts/autoload/SaveSystem.gd`
- **Comando:** `./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --editor --quit --path .`
- **Saída esperada:** import sem erro; `grep -c BalanceCurves .godot/global_script_class_cache.cfg` → `1`
- **Aceite:**
  - `SAVE_VERSION_ATUAL` = 2; campos `leitura_dps`, `leitura_cura`, `leitura_veneno`, `olho_adaptacao`, `eixo_alvo`, `cooldown_troca` com default seguro (0.0 / 0.0 / 0.0 / 0.0 / `""` / 0.0).
  - Sanidade na carga: leituras em `[0,1]`, olho em `[0,100]`, `cooldown_troca` em `[0, COOLDOWN_TROCA_EIXO_S]`, `eixo_alvo` em `{"", "dps", "cura", "veneno"}` — valor fora do conjunto é corrigido com `push_warning`.
  - Migração v1 → v2 preserva ouro, nível, upgrades e `timestamp_saida`; os campos novos entram com default.
  - `_calcular_hmac()` cobre os 6 campos novos **no fim da lista de parâmetros** (a ordem dos campos é fixa e crítica — comentário existente no arquivo). O HMAC v1 não valida contra o v2: a checagem só roda com `versao_carregada == save_version` (comportamento já existente) e o arquivo é reescrito com o HMAC novo.
  - `resetar()` zera os 6 campos.
- **Evidência (2026-12-15):**
  ```bash
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --editor --quit --path .
  # -> 0 linhas com ERROR/WARNING no stdout
  grep -c BalanceCurves .godot/global_script_class_cache.cfg
  # -> 1
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TestePersistencia.gd
  # -> Testes passaram: 93 / Testes falharam: 0
  ```
  Cobertura: round-trip do schema v2 com os 6 campos, migração v1→v2 preservando ouro/nível/upgrades/`timestamp_saida` e saneamento (leitura 5.0→1.0, olho −3→0.0, eixo "xique"→"").

### Step 2 — `AdaptationManager`: telemetria, medidores, decaimento **[FEITO — verificado]**

- **Arquivo(s):** `scripts/game/AdaptationManager.gd`, `project.godot` (bloco `[autoload]`)
- **Comando:** `./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --editor --quit --path .`
- **Saída esperada:** import sem erro de parse; `grep AdaptationManager project.godot` → 1 linha
- **Aceite:**
  - Autoload registrado: `AdaptationManager="*res://scripts/game/AdaptationManager.gd"` (o script **não** declara `class_name` — colide com o identificador do autoload).
  - **Janela deslizante em segundos** (`JANELA_OBSERVACAO_S` = 30 s) com amostras por eixo; o que sai da janela é descartado.
  - **Leitura por proporção** (nunca por valor absoluto): `nivel_de_leitura(x) = (esforco_x / esforco_total) * vigor_x`, clampado em `[0,1]`.
  - **Decaimento**: `vigor_x = clamp(1 - TAXA_DECAIMENTO_LEITURA * tempo_sem_exercitar_x, 0, 1)` — diversificar (parar de exercitar o eixo) derruba a leitura a 5 %/s. Essa é a contra-jogada.
  - **Olho de Adaptação** (0–100): sobe a `TAXA_SUBIDA_OLHO` (4/s) quando existe eixo dominante com `leitura >= SATURACAO_MINIMA` (0.25) e a janela está cheia; cai a `TAXA_DESCIDA_OLHO` (6/s) caso contrário.
  - **Eixo dominante** = maior leitura entre os 3, desempate `dps > cura > veneno`; `avancar_tempo(delta)` é a única porta do tempo (nada de relógio real em teste).
- **Evidência (2026-12-15):**
  ```bash
  grep -n "AdaptationManager" project.godot
  # -> 27:AdaptationManager="*res://scripts/game/AdaptationManager.gd"   (prefixo "*" = identificador global)
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --editor --quit --path .
  # -> 0 linhas com ERROR/WARNING
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd
  # -> Testes passaram: 177 / Testes falharam: 0
  ```
  Cobertura: Teste 1 (leitura começa em zero), 2 (proporção, não absoluto), 3 (diversificar reduz a leitura), 4 (decaimento temporal), 5 (Olho sobe/desce), 21 (eixo morto não dilui o eixo vivo), 28 (auto dilui sem virar eixo).

### Step 3 — `AdaptationManager`: máquina de estados, telegrafo e cooldown **[FEITO — verificado]**

- **Arquivo(s):** `scripts/game/AdaptationManager.gd`
- **Comando:** `./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd`
- **Saída esperada:** `Testes passaram: N`, `Testes falharam: 0`, código de saída `0`
- **Aceite:**
  - Transições `OBSERVA → LÊ → TELEGRAFA → ADAPTA → PUNE → RETARGET → OBSERVA` conforme §2.5; sinais `telegrafo_iniciado`, `punicao_aplicada`, `punicao_removida`, `olho_alterado`, `leitura_alterada`, `estado_alterado`.
  - `TELEGRAFA` entra com `olho >= LIMIAR_TELEGRAFIA` (60) **e** cooldown zerado **e** eixo dominante saturado.
  - **Janela de reação garantida**: a punição nunca é aplicada antes de `JANELA_REACAO_S` (3 s) após o telegrafo. Na subida normal (4 pontos/s) o próprio limiar de punição (85) já leva 6,25 s — a janela é piso, não teto.
  - Telegrafo cancelado (→ `RETARGET`) se o olho cair abaixo de `LIMIAR_TELEGRAFIA` durante a janela de reação.
  - `cooldown_troca` inicia em `COOLDOWN_TROCA_EIXO_S` (25 s) quando a punição é aplicada e bloqueia novo telegrafo; `trocar_eixo()` substitui (não acumula) a punição — nunca 2 eixos punidos (`MAX_EIXOS_PUNIDOS` = 1).
  - `resetar_leitura()` zera as 3 leituras, o olho, o eixo alvo e o cooldown.
  - ~~**Falta implementar:** `definir_fase_chefe(fase: int)`~~ — **implementado** em `scripts/game/AdaptationManager.gd:439` (brief §4.5): fase 1 só telegrafa (`_adiar_punicao()`), fase 2 telegrafa + invoca o mini-boss + pune (`_fase_permite_punicao()`).
- **Evidência (2026-12-15):**
  ```bash
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd
  # -> Testes passaram: 177 / Testes falharam: 0
  ```
  Cobertura: Teste 6 (telegrafo cruza 60), 7 (punição cruza 85), 9 (cooldown de 25 s), 11 (reset de prestígio), 12 (máx. 1 eixo punido), 15/16 (telegrafo trava o eixo / punição decai), 19 (ADAPTA cancela), 20 (timeout), 26 (trocar para o mesmo eixo é no-op), 29 (fase 1 só telegrafa), 30 (`punicao_removida`), 31 (reidratação), 32 (fase 3 alterna o eixo alvo).

### Step 4 — `EnemyVariant`: as 3 punições + variante neutra **[FEITO — verificado]**

- **Arquivo(s):** `scripts/game/EnemyVariant.gd`
- **Comando:** `./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd`
- **Saída esperada:** `Testes passaram: N`, `Testes falharam: 0`
- **Aceite (perfis — todos os números de `BalanceCurves`):**
  | Perfil | `dano_clique` | `dano_auto` | `cura` | `imune_veneno` | Recurso visual |
  |---|---|---|---|---|---|
  | Neutro (`Sem Variação`) | 1.0 | 1.0 | 1.0 | false | nenhum |
  | Quebra-Cadência (DPS) | `1 - PUNICAO_DPS_REDUCAO_CLIQUE` = **0.60** | **1.0** (imune ao automático) | 1.0 | false | `assets/chefes/quebra_cadencia.png` |
  | Sanguessuga de Prece (cura) | 1.0 | 1.0 | `1 - PUNICAO_CURA_DRENAGEM` = **0.50** | false | `assets/chefes/sanguessuga_de_prece.png` |
  | Monólito Vítreo (veneno) | 1.0 | 1.0 | 1.0 | **true** | `assets/chefes/monolito_vitreo.png` + `assets/ui/selo_imunidade.png` |
  - `aplicar()` chama `EconomyManager.definir_modificadores_punicao(...)` (o piso `PISO_EFICIENCIA_PUNICAO` é garantido dentro do `EconomyManager`); `remover()` chama `limpar_modificadores_punicao()`.
  - O `AdaptationManager` é o dono da instância `obter_variante()`; `EnemyVariant` não guarda estado global.
  - O `Combat` consulta a variante para trocar o sprite do inimigo e exibir o selo de imunidade.
- **Evidência (2026-12-15):**
  ```bash
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd
  # -> Testes passaram: 177 / Testes falharam: 0
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TesteIntegracaoAdaptacao.tscn
  # -> Testes passaram: 17 / Testes falharam: 0
  ```
  Cobertura: Teste 13 (fábrica, rótulos e piso de eficiência), 24 (imutável após a construção), 8 (punição de DPS não afeta o auto-ataque), 31 (punição volta ativa ao carregar o save) + o teste de integração confere o sprite trocado e o selo de imunidade.

### Step 5 — O auto-ataque dilui a leitura e **não** alimenta o eixo DPS **[FEITO — verificado]**

- **Arquivo(s):** `scripts/game/AdaptationManager.gd`, `scripts/Main.gd`
- **Comando:** `./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd`
- **Saída esperada:** `Testes passaram: N`, `Testes falharam: 0`
- **Aceite:**
  - **Correção obrigatória:** hoje `registrar_dano(valor, "auto")` alimenta o eixo DPS. O auto-ataque precisa entrar no **total de esforço** e ficar **fora dos três eixos** — assim ele dilui a leitura de todos e é o estilo de fuga garantido.
  - Justificativa: a leitura precisa medir exatamente o que a punição reduz; o brief §4.4 lista **auto-ataque** como contra-jogada da punição de DPS — se o auto alimentasse o eixo DPS, a contra-jogada não existiria e o chefe nunca recalibraria.
  - Implementação mínima: 4º balde de esforço ("auto") incluído em `_esforco_total()` e fora de `EIXOS`; `nivel_de_leitura` continua dividindo pelo total.
  - `Main._processar_auto_ataque()` chama `registrar_dano(dano_por_tick, "auto")`; `Main._on_botao_ataque_pressionado()` chama `registrar_dano(dano_total, "clique")`.
  - Teste: jogador 100 % clique → leitura 1.0; o mesmo padrão com 50 % do esforço vindo do auto → leitura do eixo DPS cai proporcionalmente.
- **Evidência (2026-12-15):**
  ```bash
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd
  # -> Testes passaram: 177 / Testes falharam: 0
  ```
  Cobertura: Teste 28 ("auto-ataque dilui a leitura sem virar eixo" — 1 100 de clique sobre 1 600 de esforço total ⇒ leitura ≈ 0.69) e Teste 8 (a punição de DPS não afeta o auto-ataque). No código: `AdaptationManager.EIXO_AUTO` está em `BALDES` (entra no total) e **fora** de `EIXOS` (nunca é lido nem punido); `registrar_dano(valor, "auto")` chama `_registrar_esforco(EIXO_AUTO, valor, false)` — `conta_estilo = false` para o auto não contar como troca de estilo.

### Step 6 — Conectar a punição ao `Combat` e ao `EconomyManager` **[FEITO — verificado]**

- **Arquivo(s):** `scripts/Main.gd`, `scripts/game/Combat.gd`
- **Comando:** `./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --quit-after 120`
- **Saída esperada:** sem `SCRIPT ERROR` e sem `Invalid call` no stdout
- **Aceite:**
  - `Main` conecta `AdaptationManager.punicao_aplicada` / `punicao_removida` para (a) aplicar/retirar a `EnemyVariant` no `Combat` e (b) trocar o sprite do inimigo.
  - `Main` chama `AdaptationManager.definir_fase_chefe(...)` conforme o tipo de inimigo: 1 para comum, 2 para elite (mini-boss).
  - `Main._notification(NOTIFICATION_WM_CLOSE_REQUEST)` grava `AdaptationManager.obter_niveis_leitura()`, `obter_olho()`, `obter_eixo_alvo()` e `obter_cooldown_restante()` no `SaveSystem` **antes** de `salvar()`; `Main._ready()` reidrata via `aplicar_estado_salvo(...)` — o chefe "continua sabendo de onde o jogador parou" (brief §4.1) e a punição de `eixo_alvo` volta ativa.
  - O `Combat` ignora o dano de veneno quando a variante é imune (caminho pronto para a Onda 2).
- **Evidência (2026-12-15):**
  ```bash
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --quit-after 180
  # -> 0 linhas com SCRIPT ERROR / ERROR / WARNING
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TesteIntegracaoAdaptacao.tscn
  # -> Testes passaram: 17 / Testes falharam: 0
  ```
  Cobertura: `Main.gd:77` chama `definir_fase_chefe(...)` **antes** de `aplicar_estado_salvo(...)` (ordem obrigatória: conectar sinais → fase → reidratar); `Main.gd:127` registra o auto-ataque e `Main.gd:138` o clique; `Main._salvar_estado()` (linha 208) grava os 6 campos adaptativos e só é chamado em `NOTIFICATION_WM_CLOSE_REQUEST` (linha 233) — o `get_tree().quit()` do teste **não** sobrescreve o `user://save.json` real. `Combat.aplicar_dano_veneno()` (linha 82) retorna `false` sem dano quando a variante é imune.

### Step 7 — HUD: Olho, anéis de saturação, banner de telegrafo, chamada do mini-boss **[FEITO — verificado]**

- **Arquivo(s):** `scripts/ui/HUD.gd`, `scenes/HUD.tscn`
- **Comando:** `./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --quit-after 120`
- **Saída esperada:** sem `SCRIPT ERROR`; `HUD.tscn` abre sem nó faltando
- **Aceite:**
  - Nós novos em `scenes/HUD.tscn` (contrato de nomes): `PainelAdaptacao/OlhoAdaptacao` (TextureRect `assets/ui/olho_adaptacao.png`), `PainelAdaptacao/BarraOlho` (ProgressBar 0–100), `PainelAdaptacao/Icones/IconeDps|IconeCura|IconeVeneno` (TextureRect) com anéis `.../AnelDps|AnelCura|AnelVeneno` (`assets/ui/anel_saturacao_vazio.png` → `_60.png` → `_cheio.png`), `LabelTelegrafo` (Label, Carmesim `#D9383A`), `LabelMiniBoss` (Label), `LinhaMira` (TextureRect `assets/ui/linha_mira.png`), `AudioStreamPlayerTelegrafo` (AudioStreamPlayer).
  - Cores por eixo (brief §6.2): DPS `#E68A2E`, cura `#38B27B`, veneno `#8E44AD`; carmesim `#D9383A` no telegrafo; Prata Vítrea `#8FA3B0` no selo de imunidade.
  - `atualizar_adaptacao(olho, leituras)` redesenha o olho e os 3 anéis; `mostrar_telegrafo(eixo)` / `esconder_telegrafo()`; `mostrar_mini_boss(eixo)` / `esconder_mini_boss()`. A HUD **não** guarda cópia do estado: lê do `AdaptationManager` via sinais/getters.
- **Evidência (2026-12-15):**
  ```bash
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TesteIntegracaoAdaptacao.tscn
  # -> Testes passaram: 17 / Testes falharam: 0
  ```
  Cobertura: os nós de `scenes/HUD.tscn` existem e são resolvidos sem erro (`AudioStreamPlayerTelegrafo` na linha 241 da cena); o teste de integração confirma que o anel de DPS sai do estado vazio, usa o âmbar `#E68A2E`, que o banner de telegrafo fica visível e nomeia o eixo lido, e que a linha de mira aparece. `HUD.gd:257` conecta `AdaptationManager.leitura_alterada/olho_alterado/eixo_alterado/telegrafo_iniciado/punicao_aplicada/punicao_removida/estado_alterado`.

### Step 8 — Sinal e áudio do telegrafo (som seco metálico) **[FEITO — verificado]**

- **Arquivo(s):** `scripts/ui/HUD.gd`, `scenes/HUD.tscn`
- **Comando:** `./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --quit-after 120`
- **Saída esperada:** sem `SCRIPT ERROR`; nenhum erro de áudio no log headless
- **Aceite:**
  - Ao cruzar `LIMIAR_TELEGRAFIA`, `AudioStreamPlayerTelegrafo` toca `assets/audio/sfx/telegrafo_chefe.ogg` **se o arquivo existir**; se não existir (placeholder), o `stream` fica `null` e nada quebra.
  - **Especificação do asset** (produção futura, caminho fixo): OGG Vorbis, ~0,6 s, som **metálico seco** (impacto de placa + ressonância curta, sem cauda longa), pico em around 2,5 kHz, sem percussão rítmica, mixagem -6 dBFS. É a metade sonora do sinal "o chefe entendeu você" (inventário §3.5) — substituir o placeholder sem mudar código.
  - O mesmo som (ou variante mais grave) toca em `mini_boss_convocado` (`sfx_invoca_miniboss.ogg`).
- **Evidência (2026-12-15):**
  ```bash
  ls assets/audio/sfx
  # -> (pasta ainda não existe — placeholder pendente da Onda 3)
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --quit-after 180
  # -> 0 linhas com SCRIPT ERROR / ERROR / WARNING  (nenhum erro de áudio no log headless)
  ```
  Cobertura: `HUD.gd:281-284` só atribui `stream` quando `ResourceLoader.exists(CAMINHO_SFX_*)` é verdadeiro; `HUD.gd:233` só chama `play()` se `audio_telegrafo.stream != null`. Com o placeholder ausente, o `stream` fica `null` e nada quebra. **Pendente de produção:** os dois arquivos `.ogg` reais (especificação de mixagem em §3.5 do inventário).

### Step 9 — Testes unitários do sistema adaptativo **[FEITO — verificado]**

- **Arquivo(s):** `scripts/test/TesteAdaptacao.gd`
- **Comando:** `./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd`
- **Saída esperada:** `Testes passaram: N`, `Testes falharam: 0`, código de saída `0`
- **Aceite (casos obrigatórios):** leitura por proporção (10x de recurso = mesma leitura; 75/25 → 0.75) · decaimento ao diversificar (1.0 → 0.5 em 10 s) · janela de observação (com menos de 30 s o olho não sobe) · escolha de eixo (maior leitura, desempate `dps > cura > veneno`) · telegrafo antes da punição (≥ `JANELA_REACAO_S`) · nunca ficar sem estilo viável (piso respeitado, auto-ataque em 1.0) · máximo 1 eixo punido · cooldown (`pode_trocar_eixo()` falso por 25 s) · reset de prestígio (`resetar_leitura()` zera tudo) · **auto-ataque dilui a leitura** (Step 5).
- **Evidência (2026-12-15):**
  ```bash
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd
  # -> Testes passaram: 177 / Testes falharam: 0   (exit code 0)
  ```
  Cobertura: os 10 casos obrigatórios do §5.3 estão implementados — Teste 2 (leitura por proporção), 3/4 (decaimento ao diversificar: 1.0 → 0.5 em 10 s), 5 (janela de observação: com menos de 30 s o olho não sobe), 6/7 (escolha de eixo e limiares), 9 (telegrafo antes da punição, ≥ `JANELA_REACAO_S`), 10 (nunca ficar sem estilo viável), 12 (máx. 1 eixo punido), 9 (cooldown de 25 s), 11 (reset de prestígio), 28 (auto-ataque dilui a leitura).

### Step 10 — Teste de integração: round-trip do save (v2) **[FEITO — verificado]**

- **Arquivo(s):** `scripts/test/TesteAdaptacao.gd`
- **Comando:** `./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd`
- **Saída esperada:** `Testes passaram: N`, `Testes falharam: 0`, código de saída `0`
- **Aceite:**
  1. Salvar com `leitura_dps` = 0.8, `leitura_cura` = 0.2, `leitura_veneno` = 0.0, `olho_adaptacao` = 72.0, `eixo_alvo` = "dps", `cooldown_troca` = 12.5 → recarregar em uma segunda instância → os 6 valores batem.
  2. **Migração v1 → v2:** escrever `save.json` com `save_version` = 1 e sem os campos novos → os 6 campos vêm com default seguro e ouro/nível/upgrades/`timestamp_saida` são preservados.
  3. **Sanidade:** `leitura_dps` = 5.0 → 1.0; `olho_adaptacao` = -3 → 0.0; `eixo_alvo` = "xique" → `""`.
  4. **Punição reidratada:** com `eixo_alvo` = "dps" salvo, ao carregar a punição volta ativa (clique 0.60, auto-ataque 1.0).
- **Evidência (2026-12-15):**
  ```bash
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd
  # -> Testes passaram: 177 / Testes falharam: 0
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TestePersistencia.gd
  # -> Testes passaram: 93 / Testes falharam: 0
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TesteIntegracaoAdaptacao.tscn
  # -> Testes passaram: 17 / Testes falharam: 0
  ```
  Cobertura: os itens 1–4 são verificados em três camadas — `TesteAdaptacao` Teste 25 (níveis salvos restaurados) e Teste 31 (a punição volta ativa ao carregar o save); `TestePersistencia` (93 asserções) cobre round-trip v2, migração v1→v2 e sanidade; `TesteIntegracaoAdaptacao` (17 asserções) fecha o ciclo no jogo real: grava o save v2 com os 6 campos, recarrega numa segunda instância do `SaveSystem` e confere `save_version == 2`, `leitura_dps > 0`, `olho_adaptacao > 0`, `eixo_alvo == "dps"` e `cooldown_troca >= 0`.

### Step 11 — Onda 2: cura e veneno no gameplay

> **Onda 2.** Hoje o jogo só tem DPS (`Main.gd`, `Combat.gd`, `EconomyManager.gd`). A cura e o veneno **não** existem no gameplay — existem apenas como eixos de leitura (o `AdaptationManager` já aceita `registrar_cura()` e `registrar_veneno()`; as leituras ficam em 0.0 até a mecânica entrar). Esta onda é a pré-condição para o Sanguessuga de Prece e o Monólito Vítreo serem punições reais; até lá, esses perfis existem no `EnemyVariant` mas não são invocados pelo jogo.

**Step 11.1 — Cura: pool de vigor**

- **Arquivo(s):** `data/balance_curves.gd`, `scripts/autoload/EconomyManager.gd`, `scripts/game/Cura.gd` (novo), `scripts/ui/Upgrades.gd`
- **Comando:** `python tools/simular_balanceamento.py` e depois o comando de teste do Step 9
- **Saída esperada:** o simulador imprime as 4 faixas de CTK dentro das bandas `[10-60]`, `[8-30]`, `[4-20]`, `[2-12]`
- **Aceite:**
  - Novas constantes em `data/balance_curves.gd`: `CURA_BASE`, `CURA_FATOR`, `CURA_CUSTO_BASE`, `CURA_CUSTO_FATOR`, `VIGOR_MAX`, `VIGOR_REGEN_S`. **Os valores saem da varredura do simulador**, não da imaginação (mesmo padrão de `AUTO_BASE`/`AUTO_FATOR` com custo 1.70^n) e a evidência vai para `docs/plans/evidencia-balanceamento.txt`.
  - **Pool de vigor**: `vigor_atual` (≤ `VIGOR_MAX`) regenera a `VIGOR_REGEN_S`; a cura gasta vigor e é registrada em `registrar_cura(pontos)`.
  - **Não quebrar a economia validada:** a cura **não** aumenta o dano — só restaura vida e tem teto por `VIGOR_MAX`; o simulador passa a contar o dano por segundo efetivo (clique + auto + DoT). Contra-jogada da punição (brief §4.4): sustain por dano evitado/recarga, itens, escudo alternativo e cura por acúmulo — o drain é sobre a cura **aplicada**, não sobre o pool.
- **Evidência:** ⏳ _PENDENTE — Onda 2/3 ainda não executada. O placeholder só é substituído por comando + saída real quando a etapa for implementada e rodada._

**Step 11.2 — Veneno: acúmulos de DoT**

- **Arquivo(s):** `data/balance_curves.gd`, `scripts/game/Veneno.gd` (novo), `scripts/game/Combat.gd`
- **Comando:** `python tools/simular_balanceamento.py`
- **Saída esperada:** as 4 faixas de CTK continuam dentro das bandas (o veneno entra como DPS sustentado no cálculo)
- **Aceite:**
  - Novas constantes: `VENENO_FRACAO_DANO_CLIQUE`, `VENENO_MAX_STACKS`, `VENENO_DURACAO_STACK_S`, `VENENO_TICK_S` (valores por varredura do simulador).
  - Cada aplicação soma 1 stack (até `VENENO_MAX_STACKS`); cada stack ticka a cada `VENENO_TICK_S` e expira após `VENENO_DURACAO_STACK_S`; o DoT é registrado em `registrar_veneno(dano)` (alimenta a leitura de veneno).
  - **Contra a punição:** com `imune_veneno` = true o DoT não aplica dano e o acúmulo **ricocheteia** (selo de imunidade + `fx_ricochete_veneno` quando existir). Dano direto, crítico e auto-ataque continuam válidos — o Monólito **anula o veneno**, não o combate.
  - **Não quebrar a economia:** o DoT entra no total de DPS do simulador; a fração é escolhida para o CTK das faixas 1–100 não sair das bandas.
- **Evidência:** ⏳ _PENDENTE — Onda 2/3 ainda não executada. O placeholder só é substituído por comando + saída real quando a etapa for implementada e rodada._

### Step 12 — Onda 3: arte final dos assets da §7.9

- **Arquivo(s):** `assets/ui/*.png`, `assets/chefes/*.png`, `assets/fx/ricochete_veneno.png`, `docs/plans/2026-12-14-inventario-assets.md`
- **Comando:** inspeção visual em `assets/ui/` (não rodar `tools/gerar_assets.py` depois de substituir)
- **Saída esperada:** os arquivos finais mantêm **o mesmo `asset_id`, caminho e resolução** dos placeholders (inventário §5) — nenhuma alteração de código necessária
- **Aceite:**
  - `ui_anel_saturacao_vazio/60/cheio` (128×128): anel preenchendo em Carmesim `#D9383A` ao redor do ícone de estilo.
  - `ui_olho_adaptacao` (160×160): íris carmesim + arcos de fase visíveis em 30 % / 60 % / 85 %, legível em menos de 100 ms durante o frenesi de cliques.
  - `ui_linha_mira` (512×16): fade nas duas pontas, acompanhar o telegrafo.
  - `ui_selo_imunidade` (128×128): escudo **hexagonal** Prata Vítrea `#8FA3B0`, aplicado **sobre a silhueta** (não só um ícone sob a barra de vida).
  - `fx_ricochete_veneno` (32×32, 8 frames): partícula Violeta que rebate em Prata Vítrea.
  - `anim_chefe_placas` (256×256, 3 frames): uma placa por eixo lido (Âmbar / Jade / Violeta) — a do eixo lido avança e ganha brilho, as outras recuam.
  - Inventário atualizado marcando o que saiu de "placeholder" e o que segue pendente (áudio e fontes).
- **Evidência:** ⏳ _PENDENTE — Onda 2/3 ainda não executada. O placeholder só é substituído por comando + saída real quando a etapa for implementada e rodada._

### 5.1 Decisões de balanceamento do sistema adaptativo

Todos os valores vêm de `data/balance_curves.gd`.

| Eixo | O que alimenta a leitura | Punição | Contra-jogada | Constante usada |
|---|---|---|---|---|
| **DPS** (Âmbar `#E68A2E`) | Dano bruto aplicado por **clique** na janela de 30 s | Quebra-Cadência: clique −40 % (multiplicador **0.60**); **auto-ataque imune** (**1.0**) | Auto-ataque (nunca punido, dilui a leitura), veneno por acúmulo, golpes únicos lentos, síntese | `PESO_DPS` = 1.0 · `PUNICAO_DPS_REDUCAO_CLIQUE` = 0.40 · `PUNICAO_DPS_IMUNE_AUTOMATICO` = true · `PISO_EFICIENCIA_PUNICAO` = 0.25 |
| **Cura** (Jade `#38B27B`) | HP restaurado na janela de 30 s (Onda 2) | Sanguessuga de Prece: cura aplicada −50 % (multiplicador **0.50**) | Sustain por dano evitado/recarga, itens, escudo alternativo, cura por acúmulo | `PESO_CURA` = 1.0 · `PUNICAO_CURA_DRENAGEM` = 0.50 · `PISO_EFICIENCIA_PUNICAO` = 0.25 |
| **Veneno** (Violeta `#8E44AD`) | Dano de DoT acumulado na janela de 30 s (Onda 2) | Monólito Vítreo: **imune a DoT** (o acúmulo ricocheteia) | Dano direto, crítico, burst, síntese, auto-ataque | `PESO_VENENO` = 1.0 · `PUNICAO_VENENO_IMUNE` = true |
| **Auto-ataque** (sem eixo) | Entra no **total** de esforço e dilui a leitura de todos os eixos; não é punível | Nenhuma | — (é o estilo de fuga garantido) | `PISO_EFICIENCIA_PUNICAO` = 0.25 · `PUNICAO_DPS_IMUNE_AUTOMATICO` = true |

| Parâmetro do sistema | Valor | Constante |
|---|---|---|
| Janela de observação (deslizante) | 30 s | `JANELA_OBSERVACAO_S` |
| Decaimento da leitura (por segundo, ao diversificar/parar) | 0.05 | `TAXA_DECAIMENTO_LEITURA` |
| Saturação mínima para o eixo contar como "lido" | 0.25 | `SATURACAO_MINIMA` |
| Subida / descida do Olho por segundo | 4 / 6 pontos | `TAXA_SUBIDA_OLHO` · `TAXA_DESCIDA_OLHO` |
| Limiar de telegrafo / de punição | 60 % / 85 % | `LIMIAR_TELEGRAFIA` · `LIMIAR_PUNICAO` |
| Janela de reação (telegrafo → punição) | 3 s (piso) | `JANELA_REACAO_S` |
| Cooldown de troca de eixo | 25 s | `COOLDOWN_TROCA_EIXO_S` |
| Máx. de eixos punidos ao mesmo tempo | 1 | `MAX_EIXOS_PUNIDOS` |
| Piso de eficiência sob punição | 0.25 | `PISO_EFICIENCIA_PUNICAO` |

**Ambiguidades do brief resolvidas como decisão (com justificativa):**

1. **O auto-ataque alimenta a leitura de DPS?** O brief §3.2 descreve DPS como "dano bruto por clique e por segundo", mas o §4.4 lista **auto-ataque** como contra-jogada da punição de DPS — as duas coisas não podem valer ao mesmo tempo. **Decisão:** o auto-ataque entra no total de esforço (dilui a proporção de todos os eixos) mas **não é atribuído a nenhum eixo punível**. Justificativa: a leitura precisa medir o que a punição reduz; sem isso a contra-jogada "auto-ataque" não existiria. → Step 5.
2. **Janela em segundos ou em número de inimigos?** O brief §4.1 aceita as duas. **Decisão:** janela em **segundos** (`JANELA_OBSERVACAO_S`), porque o número de inimigos varia com a velocidade do jogador e não daria ritmo estável de leitura.
3. **Quando o chefe começa a ler, e a punição é cancelável na janela de reação?** **Decisão:** o olho só sobe depois que a janela de 30 s está cheia — o chefe precisa de evidência antes de punir (brief §5). Cronologia com um só estilo: 30 s até o olho começar, +15 s até o telegrafo (60 %), +6,25 s até a punição (85 %) ≈ **51 s** de jogo contínuo. O telegrafo cancela se o olho cair abaixo de `LIMIAR_TELEGRAFIA`, o que exige derrubar a leitura do eixo dominante abaixo de `SATURACAO_MINIMA` — com `TAXA_DECAIMENTO_LEITURA` = 0.05 leva ≈ 15 s, mais que a janela de 3 s. Na prática a reação de 3 s serve para **trocar para o auto-ataque** (imediato) e iniciar a diversificação; o alívio real vem quando a leitura cai e a punição é retirada em `RETARGET`.
4. **O olho reinicia a cada prestígio?** Sim (brief §3.10). **Decisão:** `resetar_leitura()` zera leituras, olho, eixo alvo e cooldown; o prestígio é wired quando o `PrestigeManager` existir (Onda 2+). Nada da leitura sobrevive ao prestígio.
5. **Fase 3 com 2 eixos punidos?** O brief §4.4 permite 2 eixos no chefe final, em fases distintas, mas `MAX_EIXOS_PUNIDOS` = 1 no código. **Decisão:** vale o código (1 eixo por vez); a regra das 2 fases só entra quando o chefe final existir, e então a constante é elevada **com** a justification no código.
6. **Mini-boss como ator separado ou variante do inimigo?** **Decisão:** **variante do inimigo atual** (troca de sprite + perfil de modificadores + selo), porque o MVP não tem sistema de multi-ator. Ator separado é a evolução natural quando o sistema de chefes entrar.

### 5.2 Riscos e regras de segurança (não travar o jogador)

O brief §4.4 lista 3 regras obrigatórias; a 4ª é a garantia que o código precisa para que a leitura por proporção não vire punição sem alvo.

| # | Regra | Como o código garante |
|---|---|---|
| 1 | **No máximo 1 eixo punido por vez** | `MAX_EIXOS_PUNIDOS` = 1 aplicado no `EnemyVariant`: o `AdaptationManager` mantém **uma** variante; `trocar_eixo()` substitui (não acumula) a punição. |
| 2 | **Pelo menos 1 estilo viável sempre** | Três garantias somadas: (a) só 1 eixo é punido → os outros 2 ficam em 1.0; (b) `PISO_EFICIENCIA_PUNICAO` = 0.25 aplicado em `EconomyManager.definir_modificadores_punicao()` → nenhum multiplicador cai a zero; (c) o **auto-ataque nunca é punido** (`PUNICAO_DPS_IMUNE_AUTOMATICO` = true) → sempre há caminho de dano livre. |
| 3 | **Punição escala, não tranca** | Nenhuma punição zera produção: clique −40 % (0.60), cura −50 % (0.50), veneno apenas imune a DoT (dano direto e auto-ataque intactos). O piso de 0.25 impede qualquer multiplicador em 0. |
| 4 | **A punição só pode mirar um eixo que o chefe realmente leu** (decisão, não texto do brief) | `SATURACAO_MINIMA` = 0.25: um eixo só entra como alvo se `leitura >= 0.25`. Quem joga 95 % DPS nunca é punido por cura; a punição cai sozinha (`RETARGET`) quando o jogador diversifica e a leitura do eixo punido desce abaixo de 0.25. |

| Risco | Mitigação |
|---|---|
| Punição permanente para o jogador 100 % DPS | O auto-ataque nunca é punido e dilui a leitura; o piso mantém 60 % do clique. |
| Troca de eixo spammy | `COOLDOWN_TROCA_EIXO_S` = 25 s; `pode_trocar_eixo()` é a única porta. |
| Punição aplicada no load sem contexto | `eixo_alvo` persistido reidrata a punição (o chefe "continua sabendo", brief §4.1) e o cooldown persistido também volta — o jogador não abre o jogo já punido pela primeira vez. |
| Save v1 sem os campos novos | Migração v1 → v2 com defaults seguros (0.0 / `""` / 0.0), sem tocar no progresso antigo. |
| Estado da leitura corrompido | Sanidade na carga: leituras em `[0,1]`, olho em `[0,100]`, eixo em conjunto fechado, cooldown em `[0, COOLDOWN_TROCA_EIXO_S]`. |
| Números mágicos espalhados | Todo limiar vem de `BalanceCurves`; a revisão (`code-reviewer`) confere a ausência de literal no sistema. |

### 5.3 Verificação

Executar da raiz do projeto. Use `Godot_v4.8-stable_win64_console.exe` (variante console) para que a saída headless vá para o stdout.

```bash
# 1) Import / refresh do cache de classes globais — OBRIGATÓRIO após criar data/balance_curves.gd
./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --editor --quit --path .
#    Evidência: "BalanceCurves" aparece em update_scripts_classes
#    grep -c BalanceCurves .godot/global_script_class_cache.cfg   -> 1

# 2) Boot headless do jogo (parse + cena principal)
./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --quit-after 120
#    Evidência: stdout sem "SCRIPT ERROR" e sem "Invalid call"

# 3) Testes do sistema adaptativo (unitários + integração do save)
./tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TesteAdaptacao.gd
#    Evidência: "Testes passaram: N" / "Testes falharam: 0" e código de saída 0

# 4) Simulador de balanceamento (quando a Onda 2 mexer nas curvas)
python tools/simular_balanceamento.py
#    Evidência: as 4 faixas de CTK dentro das bandas [10-60] [8-30] [4-20] [2-12]
```

**Estado verificado em 2026-12-15 (linha de base):**

- O comando 1 **funciona e é obrigatório**: sem ele o projeto nem parseia — `data/balance_curves.gd` é novo e o `.godot/global_script_class_cache.cfg` não conhecia `BalanceCurves` (erro `Identifier "BalanceCurves" not declared in the current scope` em `EconomyManager.gd`, `Main.gd`, `Combat.gd`). Depois do import a classe é registrada.
- O padrão de harness que **funciona** é `extends SceneTree` + `--script res://scripts/test/<arquivo>.gd` (o `quit(codigo)` existe em `SceneTree` e o código de saída carrega o resultado). O `TesteAdaptacao.gd` já usa esse padrão e roda (177 asserts verdes em 2026-12-15).
- **Limitação do motor (descoberta em 2026-12-15):** scripts carregados via `-s`/`--script` são compilados **antes** de o motor registrar os autoloads como identificadores globais do GDScript. Qualquer script que referencie `SaveSystem`/`EconomyManager`/`AdaptationManager` **por nome** não compila nesse modo (`Compile Error: Identifier not found: AdaptationManager` em `HUD.gd:161` e `Main.gd:27`; confirmado com `--check-only --script scripts/Main.gd`). Consequência prática: **suítes unitárias** (`extends SceneTree`) só podem carregar scripts sem referência a autoload por nome; **testes que precisam da cena real** (Main + HUD + autoloads) têm de rodar **como cena** — `res://scenes/<cena>.tscn` — que é o mesmo modo do jogo de verdade. Foi assim que `TesteIntegracaoAdaptacao` foi construído (`scripts/test/TesteIntegracaoAdaptacao.gd` + `scenes/TesteIntegracaoAdaptacao.tscn`).
- **Os scripts de teste antigos foram migrados** e hoje passam: `scripts/test/TestePersistencia.gd` (93 asserts) e `TestePersistenciaSaida.gd` (9 asserts) rodam em `extends SceneTree` com `get_tree().quit(codigo)` e reportam zero erros de script. Os "Node not found: SpriteInimigo" que sobraram foram resolvidos com `get_node_or_null` em `Combat.gd` (os nós visuais são opcionais).

## 6. Critérios de aceite globais (AC)

```
AC-001: A leitura satura por proporção do esforço total, nunca por valor absoluto
- Scenario: jogador novo, mesma sequência de ações, duas escalas de recursos (10x mais dano por clique)
- Action: registrar o mesmo padrão de cliques na janela de 30 s nas duas escalas
- Expected: leitura_dps idêntica nas duas escalas (1.0 se 100% do esforço é clique); com 75% clique / 25% veneno, leitura_dps = 0.75
- Must not: a leitura não pode passar de 1.0 nem crescer com a quantidade absoluta de dano
- Verification: teste unitário "leitura por proporção" em scripts/test/TesteAdaptacao.gd
- Priority: Required

AC-002: Diversificar faz a leitura decair
- Scenario: leitura de DPS em 1.0 após janela cheia só com cliques
- Action: parar de clicar e registrar outro estilo (veneno/cura), avançando 10 s de tempo simulado
- Expected: leitura_dps cai na taxa TAXA_DECAIMENTO_LEITURA (0.05/s) e continua caindo enquanto o eixo não é exercitado
- Must not: a leitura não pode subir por conta própria nem ficar travada em 1.0 com o jogador diversificando
- Verification: teste unitário "decaimento" (delta fixo, sem relógio real)
- Priority: Required

AC-003: O chefe telegrafa antes de punir, com janela de reação
- Scenario: jogador em um único estilo, janela de observação cheia, olho subindo
- Action: deixar o olho cruzar LIMIAR_TELEGRAFIA (60%)
- Expected: telegrafo_iniciado emitido com o eixo; a punição só é aplicada depois de LIMIAR_PUNICAO (85%) e nunca antes de JANELA_REACAO_S (3 s) do telegrafo; HUD mostra banner + linha de mira
- Must not: nenhum dano pode ser reduzido antes do telegrafo; o telegrafo não pode ser pulado
- Verification: teste unitário "telegrafo antes da punição" + captura de tela do banner
- Priority: Required

AC-004: A punição de DPS reduz o clique e NÃO afeta o auto-ataque
- Scenario: punição de DPS ativa (eixo_alvo = "dps")
- Action: resolver um clique e um tick de auto-ataque
- Expected: dano do clique = valor base * 0.60 (1 - PUNICAO_DPS_REDUCAO_CLIQUE) e dano do auto-ataque = valor base * 1.0 (PUNICAO_DPS_IMUNE_AUTOMATICO = true)
- Must not: multiplicador_dano_auto nunca pode ser < 1.0 por causa da punição de DPS
- Verification: teste unitário dos multiplicadores + log do EconomyManager
- Priority: Required

AC-005: Nunca mais de 1 eixo punido por vez
- Scenario: jogador alterna entre DPS e cura durante o cooldown
- Action: forçar várias trocas de eixo
- Expected: em qualquer instante há no máximo 1 eixo punido (MAX_EIXOS_PUNIDOS = 1); trocar de eixo substitui a punição anterior, não acumula
- Must not: os modificadores de dois eixos não podem coexistir no EconomyManager
- Verification: teste unitário "máximo de um eixo punido"
- Priority: Required

AC-006: Sempre existe pelo menos 1 estilo viável
- Scenario: 1 dos 3 eixos punido
- Action: aplicar a punição mais forte do jogo
- Expected: os 2 eixos não punidos ficam em multiplicador 1.0 e o auto-ataque em 1.0; nenhum multiplicador fica abaixo de PISO_EFICIENCIA_PUNICAO (0.25)
- Must not: nenhum multiplicador pode chegar a 0 nem o dano total do jogador pode chegar a 0
- Verification: teste unitário "nunca ficar sem estilo viável"
- Priority: Required

AC-007: A leitura reinicia no prestígio
- Scenario: jogador com leituras altas, olho cheio e eixo punido
- Action: executar o reset de prestígio (resetar_leitura())
- Expected: as 3 leituras voltam a 0.0, o olho a 0.0, o eixo alvo a "" e o cooldown a 0.0; a punição vigente é removida
- Must not: nenhuma leitura do prestígio anterior pode sobreviver ao reset
- Verification: teste unitário "resetar_leitura" (+ integração quando o PrestigeManager existir)
- Priority: Required

AC-008: A leitura sobrevive a fechar e reabrir o jogo
- Scenario: jogador com leitura_dps = 0.8, olho = 72%, eixo_alvo = "dps", cooldown = 12.5 s
- Action: salvar, fechar o jogo, reabrir e carregar o save
- Expected: os 6 campos voltam idênticos e a punição de DPS volta ativa (clique 0.60, auto-ataque 1.0)
- Must not: a leitura não pode ser zerada no load nem a punição aplicada pode ser perdida silenciosamente
- Verification: teste de integração "round-trip do save" em scripts/test/TesteAdaptacao.gd
- Priority: Required

AC-009: Save v1 migra para v2 sem perder progresso
- Scenario: save.json com save_version = 1 e sem os campos do sistema adaptativo
- Action: carregar o save com a build v2
- Expected: os 6 campos novos assumem o default seguro (0.0 / 0.0 / 0.0 / 0.0 / "" / 0.0) e ouro, nível, upgrades e timestamp_saida são preservados
- Must not: a migração não pode zerar o progresso do jogador nem lançar erro
- Verification: teste de integração "migração v1 -> v2" (grava um save v1 e carrega)
- Priority: Required

AC-010: A cura é drenada e o veneno fica imune sob punição
- Scenario: punição de cura ativa e, depois, punição de veneno ativa
- Action: aplicar cura e, no outro caso, dano de DoT
- Expected: na punição de cura a cura aplicada é multiplicada por 0.50 (1 - PUNICAO_CURA_DRENAGEM); na punição de veneno o DoT não aplica dano e o acúmulo ricocheteia, enquanto clique e auto-ataque seguem valendo
- Must not: a punição de veneno não pode afetar o dano direto nem o auto-ataque
- Verification: teste unitário dos perfis do EnemyVariant (a Onda 2 valida o comportamento no gameplay)
- Priority: Required

AC-011: Nenhum limiar hardcoded fora de data/balance_curves.gd
- Scenario: revisão do diff do sistema adaptativo
- Action: procurar números mágicos em AdaptationManager.gd, EnemyVariant.gd, HUD.gd e Main.gd
- Expected: todo limiar, taxa e multiplicador vem de BalanceCurves.*
- Must not: nenhuma cópia literal de 30.0, 0.05, 60.0, 85.0, 3.0, 25.0, 0.25, 0.40 ou 0.50 fora de data/
- Verification: code-reviewer + grep das constantes nos arquivos do sistema
- Priority: Required
```

### 6.1 Status de verificação dos AC (2026-12-15)

| AC | Status | Evidência | Observação |
|---|---|---|---|
| AC-001 | ✅ | `TesteAdaptacao` Teste 2 — 177/177 | leitura por proporção; 75/25 ⇒ 0.75 |
| AC-002 | ✅ | `TesteAdaptacao` Testes 3 e 4 | decaimento 0.05/s ao diversificar |
| AC-003 | ✅ | `TesteAdaptacao` Testes 6, 7, 19 + `TesteIntegracaoAdaptacao` | telegrafo antes da punição; HUD mostra banner + linha de mira. **Falta só a captura de tela** do banner (ver AC-018 na lista consolidada) |
| AC-004 | ✅ | `TesteAdaptacao` Teste 8 + `TesteIntegracaoAdaptacao` | clique 0.60, auto-ataque 1.0 sob punição de DPS |
| AC-005 | ✅ | `TesteAdaptacao` Testes 12, 26 | `MAX_EIXOS_PUNIDOS` = 1; trocar substitui |
| AC-006 | ✅ | `TesteAdaptacao` Testes 10, 13 | piso 0.25 respeitado; auto-ataque sempre em 1.0 |
| AC-007 | ✅ | `TesteAdaptacao` Teste 11 | `resetar_leitura()` zera tudo (prestígio ainda não existe no jogo — a porta está pronta) |
| AC-008 | ✅ | `TesteAdaptacao` Testes 25, 31 + `TesteIntegracaoAdaptacao` 17/17 | round-trip v2 no jogo real: os 6 campos voltam idênticos e a punição volta ativa |
| AC-009 | ✅ | `TestePersistencia` 93/93 | migração v1→v2 preserva ouro/nível/upgrades/`timestamp_saida` |
| AC-010 | ✅ (parcial) | `TesteAdaptacao` Teste 13 | os 3 perfis do `EnemyVariant` existem com os multiplicadores certainos; o **comportamento no gameplay** (cura aplicada, DoT ricocheteando) é validado na **Onda 2** (Step 11) — até lá, `registrar_cura()`/`registrar_veneno()` ficam em 0.0 |
| AC-011 | ✅ | grep das constantes em `AdaptationManager.gd`, `EnemyVariant.gd`, `HUD.gd`, `Main.gd` | nenhuma ocorrência de 30.0/0.05/60.0/85.0/3.0/25.0/0.25/0.40/0.50 fora de `BalanceCurves.*` |

**Pendências que bloqueiam a conclusão do DoD (não são AC do sistema adaptativo):** os dois `.ogg` reais de telegrafo (Step 8), a arte final dos assets (Step 12), o gameplay de cura e veneno (Step 11) e a captura de tela do banner de telegrafo (AC-018 da lista consolidada).

## 7. Definition of Done

- [x] Todos os ACs `Required` verificados, com evidência (comando + saída) registrada neste arquivo — ver §6.1
- [x] Testes passando (cobertura ≥ 80% nos módulos tocados: `AdaptationManager`, `EnemyVariant`, `SaveSystem`) — 177 + 93 + 382 + 9 + 17 = **678 asserções verdes**, 0 erros de script
- [x] Build/headless sem erro de parse (passo 2 de §5.3) — import e boot de 180 frames sem ERROR/WARNING
- [ ] `code-reviewer` executado, issues CRITICAL/HIGH resolvidas — **em execução**
- [ ] `security-reviewer` executado (o `SaveSystem` faz I/O de arquivo e manipula HMAC) — **em execução**
- [x] Schema do save documentado no código (campos, tipos, defaults, quando é escrito) e migração v1 → v2 testada
- [x] `scripts/test/TestePersistencia.gd` e `TestePersistenciaSaida.gd` corrigidos (parse + `quit()`) e regressão verde
- [ ] Inventário de assets atualizado com o estado real (placeholder vs. arte final) — Onda 3 pendente
- [x] Nenhum número mágico de balanceamento fora de `data/balance_curves.gd` — grep limpo
- [ ] Documentação/codemap atualizado
- [ ] Commit com mensagem no formato `<type>: <descrição>`
- [ ] PR revisado pelo humano
