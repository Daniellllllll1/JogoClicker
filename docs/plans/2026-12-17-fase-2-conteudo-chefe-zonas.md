# Fase 2 — Conteúdo, chefe final e build de PC

## Goal
Entregar a primeira **build jogável de PC** do Grimório Vivo com o mapa de zonas, o chefe final "O Arquivista de Cicatrizes" e os mini-bosses visuais, e medir os 60 FPS do loop principal.

## Architecture
O conteúdo continua **data-driven**: as curvas e os catálogos novos vivem em `data/` (fonte única de verdade, como `BalanceCurves`, `MissionCurves`, `Onda2Curves` e `AchievementCurves`), e o código de `scripts/game/` fica sem número mágico de balanceamento. O chefe final é um `Node` de cena (`scripts/game/Boss.gd`) que consome o mesmo `AdaptationManager` do resto do jogo — ele **não** decide punição própria: apenas lê a leitura dos eixos, expõe fases e alterna o eixo mirado. As zonas são uma camada sobre o `Combat` existente (o índice do inimigo passa a ser derivado da zona e do tier), sem reescrever o loop de combate.

## Tech Stack
Godot 4.8 stable + GDScript, `SceneTree` headless para os testes, Git, export preset do Windows (PC/Steam primeiro).

## Responsáveis
Agente: código, testes, evidência, commit e push. Dono do projeto: aprovação de escopo, decisão de merge, arte final (sprites, UI, efeitos), publicação e contas de plataforma.

## Ponto de partida (verificado em 2026-12-17)
- **13 suítes de teste verdes — 1107 asserções, 0 falhas** (`TesteCurvas` 382, `TesteAdaptacao` 198, `TestePersistencia` 93, `TesteOnda2` 67, `TesteMissoes` 53, `TesteIntegracaoOnda2` 54, `TesteConquistas` 47, `TestePersistenciaV4` 48, `TestePrestige` 37, `TesteIntegracaoAdaptacao` 30, `TesteIntegracaoPrestige` 40, `TestePersistenciaV3` 49, `TestePersistenciaSaida` 9).
- Schema do save **v4** vivo, com migração de v1/v2/v3 e HMAC por esquema.
- Sistemas já entregues: loop e economia, offline, sistema adaptativo (3 eixos, telegrafo, punição), Onda 2 (vida/cura/veneno), missões, sequência, conquistas, prestígio e Almas.
- **Falta**: chefe final, mapa dezones/tiers, cena do mini-boss, teste do evento 2×, medição de FPS, export preset e arte final.

## Tarefas

### Onda 3A — Robustez e build (caminho crítico para a build)
1. **Teste do evento de bônus 2×** (AC-019). Criar `scripts/test/TesteEventos.gd` (roda em `-s`) cobrindo: evento ativa, o multiplicador 2× vale durante a janela, o bônus termina no prazo, dois eventos simultâneos não se multiplicam entre si.
   - Comando: `tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s res://scripts/test/TesteEventos.gd` → `Testes passaram: N / Testes falharam: 0`, código 0.
2. **Medição de 60 FPS** (AC-026). Criar `scripts/test/TestePerformance.gd` que mede o tempo do quadro do loop principal com o auto-ataque ligado, 3 600 quadros, e falha se o quadro médio passar de 16,6 ms. Registrar o número medido no doc de evidência.
   - Comando: `tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TestePerformance.tscn` → tempo médio em ms + `Testes falharam: 0`. **Roda como CENA** (precisa da cena real do `Main.tscn` para medir o loop).
3. **Export preset de Windows**. Criar `export_presets.cfg` (perfil Windows Desktop, pasta `build/windows/`), `build/icone.ico` e `project.godot` com `application/config/icon`. Copiar os export templates para `~/.local/share/godot/export_templates/4.8.stable/`.
   - Comando: `tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --export-release "Windows Desktop" build/windows/GrimorioVivo.exe` → arquivo gerado, sem erro.
   - Aceite: o executável roda em modo headless (`--headless --quit-after 120`) sem erro de script.

### Onda 3B — Conteúdo: zonas e chefes
4. **Mapa de zonas/tiers** (AC-027). Criar `data/zone_curves.gd` (curvas de vida, recompensa e bônus por zona/tier) e `scripts/game/ZoneManager.gd` (dono da zona atual, progresso e troca de zona). Integrar em `Combat` (índice do inimigo → zona + tier) e na HUD (nome da zona e do bônus).
   - Comando: `--headless --path . -s res://scripts/test/TesteZonas.gd` → todas as asserções verdes.
5. **Chefe final "O Arquivista de Cicatrizes"** (AC-023). Criar `scripts/game/Boss.gd` + `scenes/Boss.tscn`: 3 fases, reconfiguração da armadura (placas que mudam a silhueta), alternância do eixo mirado e a mesma punição ativa dos mini-bosses (telegrafo antes de punir).
   - Comando: `--headless --path . -s res://scripts/test/TesteChefe.gd` → fases, alternância de eixo, telegrafo e imunidade verdes.
6. **Cena do mini-boss** (AC-022). A *variante* (modificadores, selo de imunidade) já existe em `EnemyVariant`; falta a cena invocada pela punição, com o sprite do mini-boss correspondente ao eixo punido.
   - Comando: `--headless --path . res://scenes/TesteIntegracaoMiniBoss.tscn` → a cena abre, mostra o selo do eixo e fecha ao ser derrotada.

### Onda 3C — Arte (paralela, não bloqueia o código)
7. **Sprites**: os 3 mini-bosses, o Arquivista (3 fases de armadura), 2 inimigos comuns por zona e a tile de fundo por zona.
8. **UI final**: ícones, painel de zona, barra de vida do chefe, tela de prestígio e de conquistas em versão final (hoje são placeholders).
9. **Efeitos**: telegrafo, quebra da armadura e o selo de imunidade como feedback visual do sistema adaptativo.

### Onda 3D — Plataforma (após a build de PC)
10. Export Android, achievements de Steam, cloud save e página de loja. **Fora do escopo desta fase** — depende da build de PC já jogável.

## Critérios de aceite globais

### AC-019: Evento de tempo limitado com bônus 2× na produção
- Scenario: evento ativo, produção normal de 10 ouro/s.
- Action: aguardar a janela do evento.
- Expected: a produção vira 20 ouro/s durante a janela e volta a 10 depois.
- Must not: o bônus não pode ficar além do prazo nem se multiplicar com outro evento.
- Verification: `TesteEventos.gd` — asserções de início, meio, fim e simultaneidade.
- Priority: Required

### AC-022: Mini-bosses invocados pela punição ativa
- Scenario: o chefe adaptativo puniu o eixo DPS (telegrafo disparado).
- Action: a punição entra em vigor.
- Expected: a cena do Quebra-Cadência abre com o selo do eixo e o auto-ataque deixa de ser afetado.
- Must not: o mini-boss não pode serpsumido sem telegrafo.
- Verification: `TesteIntegracaoMiniBoss.tscn` (roda como cena) + `TesteAdaptacao.gd`.
- Priority: Required

### AC-023: Chefe final "O Arquivista de Cicatrizes" com 3 fases
- Scenario: o jogador alcança o chefe final.
- Action: a luta avança e o estilo de jogo muda.
- Expected: o chefe alterna o eixo mirado entre as fases e reconfigura a armadura a cada fase.
- Must not: a troca de eixo não pode ocorrer sem telegrafo; o chefe não pode ficar com dano zero (travar o jogador).
- Verification: `TesteChefe.gd` — fases, alternância, telegrafo e imunidade.
- Priority: Required

### AC-026: 60 FPS estáveis no loop principal
- Scenario: auto-ataque ligado, jogador com upgrades típicos, HUD redesenhando a cada evento.
- Action: 3 600 quadros do loop principal.
- Expected: tempo médio de quadro abaixo de 16,6 ms.
- Must not: nenhuma alocação por quadro no caminho quente.
- Verification: `TestePerformance.gd` — média e pior quadro medidos no motor.
- Priority: Required

### AC-027: Progressão entre zonas (mapa de tiers)
- Scenario: o jogador zera os inimigos de uma zona.
- Action: avançar para a próxima zona.
- Expected: vida e recompensa sobem pela curva da zona e a HUD mostra o nome da zona e o bônus ativo.
- Must not: o índice do inimigo não pode dessincronizar do save (o round-trip v4 → v5 tem de preservar `inimigo_numero` e a zona).
- Verification: `TesteZonas.gd` (curvas e troca) + `TestePersistenciaV5.gd` (migração v4 → v5).
- Priority: Required

### AC-028: A build de PC exporta e roda
- Scenario: projeto exportado em release para Windows.
- Action: executar o binário gerado.
- Expected: o jogo abre na cena principal e o save é criado na pasta do usuário.
- Must not: o export não pode incluir segredos nem arquivos de teste.
- Verification: `tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --export-release "Windows Desktop" build/windows/GrimorioVivo.exe` + execução headless do binário.
- Priority: Required

## Definition of Done
- [x] `TesteEventos.gd`, `TestePerformance.gd`, `TesteZonas.gd`, `TesteChefe.gd` e a cena `TesteIntegracaoMiniBoss.tscn` existem e passam.
- [x] Todas as suítes do runner continuam verdes (13 suítes + as novas) em uma única execução — **19 suítes, PASS 2507 | FAIL 0** (2026-12-18).
- [x] `export_presets.cfg` gera um executável de Windows que roda sem erro — `build/windows/GrimorioVivo.exe` + `.pck`; execução headless do binário com **exit 0** e nenhum erro de script.
- [x] O save migra de v4 para v5 sem perder prestígio, missões, conquistas e estilo — `TestePersistenciaV5.gd` 118/118.
- [x] `docs/plans/2026-12-15-lista-ac-evidencias.md` atualizado com o comando e a saída de cada AC acima.
- [x] Commit com mensagem no formato `<type>: <descrição>` e branch própria.

## Estado em 2026-12-18 (fim da Onda 3A e da 3B de código)
- **19 suítes, 2507 asserções, 0 falhas.** Zona e tier derivados do índice do inimigo; cauda infinita na última zona; bônus de zona no dano e na recompensa, **fora** da telemetria do chefe.
- **Schema v5 vivo** (23 campos, com a zona): v1/v2/v3/v4 continuam congelados e legíveis; a zona persistida é apenas validada — quem manda é o índice do inimigo.
- **Chefe final** com 3 fases, gatilho no primeiro inimigo da última zona (índice 46) e **gatilho exato** (o `>=` anterior ressuscitava o chefe a cada abate).
- **Build de PC exportada e verificada.** O que falta agora é a **arte final** (Onda 3C): sprites definitivos, UI final, efeitos e o ícone do executável.

## Paralelizável
A arte (tarefas 7, 8 e 9) pode começar **enquanto** o código da Onda 3A/3B avança: os placeholders atuais já ocupam o lugar e o comportamento do jogo não depende da arte final.
