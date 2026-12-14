# Plano de Testes e QA — RPG Clicker MVP (Godot 4.8 + GDScript)

> **Projeto:** Jogo cliker — RPG clicker incremental (idle) para PC/Steam com suporte a Android  
> **Engine:** Godot 4.8 stable + GDScript  
> **Plano base:** `docs/plans/2026-12-14-rpg-cliker-mvp.md` (AC-001 a AC-008)  
> **Autor:** Especialista em QA / Testes (subagente)  
> **Data:** 14/12/2026  
> **Status:** Para aprovação do humano antes de execução

---

## 1. Resumo executivo e escopo

Este documento define a estratégia de teste, a matriz de casos por Critério de Aceite (AC-001 a AC-008), a verificação observável passo a passo, o plano de regressão e as ferramentas recomendadas para o MVP do RPG clicker.

**Escopo coberto:** ouro por segundo, combate por clique, save/carregar, recompensa offline, evento recorrente e upgrades.  
**Escopo fora deste plano:** build Android físico (depende de Android SDK não configurado), testes de performance/stress longo, localização/i18n, acessibilidade (a11y), testes de rede/multiplayer (não existem no MVP).

**Scripts GDScript revisados (7):**
| Script | Caminho | Responsabilidade |
|--------|---------|------------------|
| Main.gd | `scripts/Main.gd` | Loop do jogo, _process(delta), clique de ataque, save ao fechar |
| HUD.gd | `scripts/ui/HUD.gd` | Exibição de ouro, nível, ouro/segundo, botão de ataque |
| Upgrades.gd | `scripts/ui/Upgrades.gd` | Compra de upgrades, custo exponencial, sinal upgrade_comprado |
| SaveSystem.gd | `scripts/autoload/SaveSystem.gd` | Persistência JSON em `user://save.json` (singleton autoload) |
| OfflineReward.gd | `scripts/game/OfflineReward.gd` | Cálculo de recompensa por tempo offline |
| EventManager.gd | `scripts/game/EventManager.gd` | Evento recorrente de tempo limitado (2x bônus) |
| Combat.gd | `scripts/game/Combat.gd` | Vida do inimigo, dano, recompensa, cálculo de nível |

---

## 2. Estratégia de teste (manual vs automatizado)

A estratégia segue a pirâmide de testes adaptada a Godot 4.8, onde a maior parte da cobertura é em lógica pura (GDScript unit/integration) e o topo é fluxo E2E manual no editor/build.

### 2.1 Pirâmide adaptada a Godot 4.8

```
          E2E (manual no editor/build)      ~10%
        /                               \
       /  Integração (GDUnit4/GUT)       ~20%
      /  (cenas, sinais, autoloads)        \
     /--------------------------------------\
    /   Unit (lógica pura GDScript)         ~70%
   /   (Combate, OfflineReward, SaveSystem, \
  /   EventManager, Upgrades-custo)           \
 ----------------------------------------------
```

### 2.2 Quando usar automatizado vs manual

| Tipo | Quando usar | Exemplo neste projeto |
|------|-------------|-----------------------|
| **Automatizado (GDUnit4 / GUT)** | Lógica determinística, sem dependência de nós da cena nem tempo real do sistema | Combate.aplicar_dano, Combat.calcular_nivel, SaveSystem.carregar/salvar (arquivo temp), OfflineReward.fórmula com tempo injetado, Upgrades.cálculo de custo, EventManager.get_bonus_multiplicador |
| **Híbrido** | Lógica que toca autoloads + cena leve, com monkeypatch de tempo/arquivo | Main._on_upgrade_comprado (integração SaveSystem + Upgrades), Main._on_botao_ataque_pressionado (Combat + ouro) |
| **Manual (E2E)** | Fluxo completo com interação do usuário, HUD, build, save real via fechar/abrir, exportação | AC-001 (inicia), AC-002 (ouro por segundo aguardando), AC-003 (clique até derrotar), AC-005 (fechar/abrir), AC-008 (build .exe) |

### 2.3 Dados de teste (sintéticos)

- Nunca usar dados reais do jogador.
- Saves de teste gravados em `user://` com arquivos temporários distintos (`save_test_*.json`) para não poluir o save do jogador.
- Timestamps sintéticos para OfflineReward (injeção de dependência ou monkeypatch de `Time.get_unix_time_from_system` quando possível; caso contrário, testar a fórmula isolada).

### 2.4 Regras aplicadas (adaptação do test-guard)

As nove regras do skill `test-guard` foram adaptadas a GDScript/Godot:

1. **Testar comportamento, não implementação.** Assertar retorno e estado observável (ouro, vida do inimigo, HUD atualizado), não afirmar que um método interno foi chamado.
2. **Mock apenas em limites do sistema.** Mockar `FileAccess`/`Time` apenas quando testar persistência/tempo. Nunca mockar classes internas de jogo (Combat, Upgrades).
3. **Um cenário por teste; variantes data-driven.** Usar arrays/tuplas de entrada/saída para custo de upgrade, dano, vida do inimigo.
4. **Cada teste deve justificar sua existência.** Deve responder: "qual bug específico este teste pega que nenhum outro pega?"
5. **Nomear testes pelo cenário:** `test_<cenario>_<resultado_esperado>`.
6. **Testes de regressão de produção são sagrados.** Se um bug real for encontrado, o teste que o reproduz é preservado e referenciado.
7. **Não testar garantias do engine.** Não testar que o Godot dispara `_process` ou que um `Button` emite `pressed`; testar a lógica do projeto acima do engine.
8. **Objetos de estado são reais, nunca mockados.** Instanciar de verdade `Combat`, `OfflineReward`, `SaveSystem` (com arquivo temp).
9. **Infra sob teste recebe infra real.** Quando testar persistência, usar `FileAccess` real em caminho temporário, não mock.

---

## 3. Matriz de testes por AC (AC-001 a AC-008)

Cada AC tem: tipo de execução, casos de teste (CT), prioridade e evidência observável.

| AC | Título | Tipo | Casos de teste | Prioridade |
|----|--------|------|----------------|------------|
| AC-001 | Jogo inicia e exibe tela principal | Manual (E2E) | CT-001, CT-002 | Required |
| AC-002 | Ouro aumenta com o tempo (ouro/segundo) | Manual + Automatizado | CT-003, CT-004, CT-005 | Required |
| AC-003 | Clique causa dano e concede ouro | Manual + Automatizado | CT-006, CT-007, CT-008, CT-009 | Required |
| AC-004 | Comprar upgrade reduz ouro e aumenta atributo | Manual + Automatizado | CT-010, CT-011, CT-012, CT-013 | Required |
| AC-005 | Fechar/reabrir mantém progresso | Manual (E2E real) | CT-014, CT-015 | Required |
| AC-006 | Recompensa proporcional ao tempo offline | Automatizado + Manual | CT-016, CT-017, CT-018, CT-019 | Required |
| AC-007 | Evento recorrente com bônus temporário | Manual + Automatizado | CT-020, CT-021, CT-022, CT-023 | Important |
| AC-008 | Build Windows gera .exe funcional | Manual (build) | CT-024 | Required |

**Total:** 24 casos de teste (16 automatizáveis em parte/total, 8 puramente manuais de build/E2E).

---

### Detalhamento por AC

#### AC-001: O jogo inicia e exibe a tela principal com ouro, nível e botão de ataque.

| CT | Cenário | Ação | Esperado (observável) | Não deve | Verificação | Tipo |
|----|---------|------|-----------------------|----------|-------------|------|
| CT-001 | Jogo iniciado do zero (sem save prévio) | Abrir o projeto no editor Godot (F5) | HUD exibe "Ouro: 0", "Nível: 1", "Ouro por segundo: 1.0" e botão de ataque visível | Travar ou erro no console do Godot | Olhar HUD + aba Depurar/Console do Godot | Manual |
| CT-001b | Mesma cena, instâncias dos nós presentes | Abrir o jogo | Nós HUD, Combat, OfflineReward, EventManager, Upgrades instanciados sem erro de nó não encontrado | `_onready` nulo / "Node not found" | Verificar que não há erros de nó ausente no console | Manual |
| CT-002 | Jogo iniciado com save prévio existente | Abrir o jogo com `user://save.json` populado | Valores do HUD refletem o save (ouro, nível, ouro/segundo salvos) | Valores resetados para 0/1/1.0 ignorando o save | Comparar HUD com conteúdo do `save.json` | Manual |

#### AC-002: O ouro aumenta automaticamente com o tempo (ouro por segundo).

| CT | Cenário | Ação | Esperado | Não deve | Verificação | Tipo |
|----|---------|------|----------|----------|-------------|------|
| CT-003 | Jogo rodando, sem interação do jogador | Aguardar 10 segundos sem clicar | Ouro > 0 e igual a `int(ouro_por_segundo × tempo)` (considerando bônus de evento se ativo) | Ouro permanecer zerado sem interação | Anotar ouro inicial, aguardar 10s, ler HUD | Manual |
| CT-004 | ouro_por_segundo = 1.0, sem evento | Aguardar exatamente 1 segundo | Ouro aumenta em 1 unidade | Ouro aumentar mais ou menos que 1 | Ler HUD antes e depois de 1s | Manual |
| CT-004b (auto) | Lógica de acúmulo por segundo | Chamar equivalente de `_process` com delta acumulado ≥ 1.0 | `ouro += int(ouro_por_segundo × multiplicador)` | `tempo_acumulado` não resetado | Teste unitário GDUnit4 simulando `_process` | Automatizado |
| CT-005 | ouro_por_segundo alterado por upgrade | Comprar upgrade de ouro/segundo, aguardar 1s | Ouro aumenta pelo novo valor (ex: 2.0 → +2 por segundo) | Aumento refletir o valor antigo do upgrade | Comparar taxa antes e depois do upgrade | Manual |

#### AC-003: Clicar no botão de ataque causa dano e concede ouro.

| CT | Cenário | Ação | Esperado | Não deve | Verificação | Tipo |
|----|---------|------|----------|----------|-------------|------|
| CT-006 | Inimigo vivo na tela (vida atual > 0) | Clicar no botão de ataque | Vida do inimigo diminui pelo `dano_total` | Clique não surtir efeito no inimigo | Observar vida do inimigo (se exposto) ou resultado da derrota | Manual + Auto |
| CT-007 | Cliques repetidos até derrotar o inimigo | Clicar até `inimigo_derrotado() == true` | Inimigo derrotado; ouro aumenta pela recompensa; nível recalculado; inimigo reiniciado | Inimigo não derrotado após dano suficiente | Contar cliques necessários e conferir ouro após derrota | Manual |
| CT-007b (auto) | dano_clique = 1, vida do inimigo conhecida | Chamar `aplicar_dano(1)` N vezes | `vida_atual` decrementa e `inimigo_derrotado()` vira true quando vida ≤ 0 | Vida abaixo de zero não clamped | Assert `vida_atual == 0` após dano excessivo | Automatizado |
| CT-008 | Inimigo derrotado | Clicar no botão de ataque | Recompensa adicionada ao ouro; `nivel = 1 + (ouro_total / 100)`; novo inimigo reiniciado | Recompensa não concedida ou nível não atualizado | Conferir HUD ouro e nível após derrota | Manual |
| CT-009 | Evento ativo (multiplicador 2.0) | Clicar durante evento | `dano_total = int(dano_clique × 2.0)`; ouro da recompensa com bônus | Dano ignorar multiplicador do evento | Comparar dano com e sem evento | Manual + Auto |

#### AC-004: Comprar um upgrade reduz o ouro e aumenta o atributo correspondente.

| CT | Cenário | Ação | Esperado | Não deve | Verificação | Tipo |
|----|---------|------|----------|----------|-------------|------|
| CT-010 | Jogador com ouro suficiente para custo_ops | Clicar em "Comprar Ouro por Segundo" | Ouro diminui pelo custo; `ouro_por_segundo` aumenta em 1.0; HUD atualizado | Upgrade aplicar efeito sem cobrar custo | Ler ouro e HUD antes/depois | Manual |
| CT-011 | Jogador com ouro insuficiente | Clicar em upgrade com ouro < custo | Nada acontece; botão fica desabilitado (per HUD) | Ouro ficar negativo ou upgrade aplicar | Verificar botão disabled e ouro inalterado | Manual |
| CT-011b (auto) | Custo = int(10 × 1.5^nível_ops) | Calcular custo para níveis 0,1,2,3 | Custo segue fórmula exponencial | Custo linear ou incorreto | Assert custo esperado vs fórmula | Automatizado |
| CT-012 | Comprar upgrade de dano de clique | Clicar em "Comprar Dano do Clique" | Ouro diminui pelo custo; `dano_clique` aumenta em 1 | Dano não aumentar após compra | Conferir próximo clique causar mais dano | Manual |
| CT-013 | Upgrade integrado ao loop | Após comprar ouro/segundo, aguardar 1s | Taxa de acúmulo reflete o novo `ouro_por_segundo` | Loop continuar com taxa antiga | Medir ouro ganho por segundo antes/depois | Manual |

> **Risco identificado (ver seção 8):** `dano_clique` NÃO é persistido em `SaveSystem`. Fechar e reabrir reseta o dano do clique para 1, violando a expectativa de progressão.

#### AC-005: Ao fechar e reabrir o jogo, o progresso é mantido.

| CT | Cenário | Ação | Esperado | Não deve | Verificação | Tipo |
|----|---------|------|----------|----------|-------------|------|
| CT-014 | Jogo com progresso (ouro, nível, ouro/segundo) | Fechar o jogo (janela) e reabrir | Ouro e nível iguais à última sessão; `user://save.json` contém os valores | Progresso resetado ao reabrir | Fechar, abrir, conferir HUD vs save.json | Manual (E2E real) |
| CT-015 | Save corrompido ou ausente | Deletar `user://save.json` e abrir | Jogo inicia com valores padrão (ouro 0, nível 1, ouro/seg 1.0) sem travar | Travar ou exibir erro não tratado | Remover arquivo e iniciar | Manual |

#### AC-006: Ao retomar após tempo offline, o jogador recebe recompensas proporcionais.

| CT | Cenário | Ação | Esperado | Não deve | Verificação | Tipo |
|----|---------|------|----------|----------|-------------|------|
| CT-016 | Jogo fechado por tempo X conhecido | Definir `timestamp_saida` no passado, abrir | Mensagem de recompensa offline e ouro aumentado proporcionalmente | Pular recompensa ou conceder valor ilimitado | Simular fechamento, abrir, ler notificação/HUD | Manual |
| CT-016b (auto) | `timestamp_saida` = agora - 3600s, ouro/seg base 1.0 | Chamar `OfflineReward.calcular_recompensa(timestamp_saida)` | Retorna `int(1.0 × 3600 × 0.8)` = 2880 | Retornar valor ilimitado ou diferente da fórmula | Assert valor exato | Automatizado |
| CT-017 | Tempo offline > 24h (86400s) | Definir `timestamp_saida` = agora - 100000s | Recompensa limitada a `int(1.0 × 86400 × 0.8)` = 69120 | Recompensa crescer indefinidamente com o tempo offline | Assert teto da recompensa | Automatizado |
| CT-018 | Timestamp futuro ou inválido | `timestamp_saida` >= agora | Retorna 0 | Conceder recompensa retroativa | Assert retorno 0 | Automatizado |
| CT-019 | Recompensa offline aplicada ao carregar | Abrir jogo após tempo offline | `ouro += int(recompensa_offline)` refletido no HUD ao iniciar | Recompensa ignorada no `_ready` de Main | Comparar ouro antes e depois do carregamento | Manual + Auto |

> **Risco identificado (ver seção 8):** `OfflineReward.calcular_recompensa` usa `ouro_por_segundo_base = 1.0` hardcoded, ignorando o `ouro_por_segundo` do jogador. Jogador com upgrade de 5.0 ouro/seg recebe mesma recompensa offline de um jogador sem upgrades.

#### AC-007: Pelo menos um evento recorrente está ativo e oferece bônus temporário.

| CT | Cenário | Ação | Esperado | Não deve | Verificação | Tipo |
|----|---------|------|----------|----------|-------------|------|
| CT-020 | Janela de evento aberta | Jogar durante evento ativo | Bônus aplicado (ouro ×2 e dano ×2); aviso no HUD | Bônus não aplicado durante evento | Conferir HUD e taxa de produção durante evento | Manual |
| CT-021 | Fora da janela do evento | Jogar quando evento inativo | Multiplicador = 1.0 (produção normal) | Bônus persistir após fim do evento | Conferir produção fora do evento | Manual |
| CT-021b (auto) | `evento_ativo = true` / `false` | Chamar `get_bonus_multiplicador()` | Retorna 2.0 se ativo, 1.0 se inativo | Retornar valor fora de {1.0, 2.0} | Assert valores exatos | Automatizado |
| CT-022 | Evento encerra naturalmente | Aguardar `tempo_restante` chegar a 0 | `evento_ativo = false`; multiplicador volta a 1.0; sinal `evento_encerrado` emitido | Evento ficar ativo para sempre | Observar fim do evento e retorno ao normal | Manual |
| CT-023 | Ciclo recorrente | Aguardar intervalo entre eventos (30 min no código; testar com tempo acelerado ou mock) | Novo evento inicia após o intervalo | Evento não se repetir | Verificar recorrência (manual com tempo simulado ou auto com delta manipulado) | Manual + Auto |

> **Nota:** O intervalo real de 30 min é longo para teste manual. Testar recorrência automatizado injetando `delta` grande ou reduzindo `intervalo_entre_eventos` em build de teste.

#### AC-008: Build para Windows gera executável funcional.

| CT | Cenário | Ação | Esperado | Não deve | Verificação | Tipo |
|----|---------|------|----------|----------|-------------|------|
| CT-024 | Projeto pronto e templates presentes | Exportar para Windows Desktop via Godot | `.exe` gerado e abre o jogo (tela principal aparece) | Exportação falhar ou `.exe` não abrir | Executar o `.exe` gerado e confirmar jogo rodando | Manual (build) |

---

## 4. Verificação observável passo a passo de cada AC

Abaixo, o procedimento exato que o humano/agente deve executar para afirmar que o AC foi atingido. Cada passo gera uma evidência observável (valor no HUD, console, arquivo, .exe).

### AC-001 — Jogo inicia e exibe tela principal

1. Abrir o projeto no editor Godot e pressionar "Play this project" (F5).
2. **Evidência:** Janela do jogo abre sem erro na aba "Depurar > Console".
3. **Evidência:** HUD mostra texto "Ouro: 0", "Nível: 1", "Ouro por segundo: 1.0".
4. **Evidência:** Botão de ataque visível e clicável.
5. **Resultado:** PASS se todos os itens acima verdadeiros; FAIL se travar, exibir erro ou algum elemento ausente.

### AC-002 — Ouro aumenta com o tempo

1. Iniciar jogo do zero.
2. Anotar `ouro_inicial` no HUD (deve ser 0).
3. Não interagir (não clicar).
4. Aguardar 10 segundos (usar cronômetro externo).
5. **Evidência:** `ouro_final` no HUD > 0 e próximo de `ouro_por_segundo × 10` (ajustado por bônus de evento se ativo).
6. **Resultado:** PASS se ouro aumentou proporcionalmente; FAIL se permaneceu zerado.

### AC-003 — Clique causa dano e concede ouro

1. Iniciar jogo; garantir inimigo presente (Cena principal instancia Combat).
2. Clicar no botão de ataque.
3. **Evidência:** Vida do inimigo diminui (se exposto no HUD/cena) ou contagem de cliques acumulada.
4. Clicar repetidamente até o inimigo ser derrotado.
5. **Evidência:** Ouro aumenta pela recompensa; `nível` recalculado; novo inimigo aparece/reinicia.
6. **Resultado:** PASS se clique repetido derrota o inimigo e concede ouro; FAIL se clique não surtir efeito.

### AC-004 — Comprar upgrade reduz ouro e aumenta atributo

1. Acumular ouro suficiente (aguardar produção ou clicar).
2. Clicar em "Comprar Ouro por Segundo".
3. **Evidência:** Ouro no HUD diminui exatamente pelo custo do upgrade.
4. **Evidência:** "Ouro por segundo" no HUD aumenta (ex: 1.0 → 2.0).
5. **Evidência:** Botão reflete novo custo (exponencial) e pode ficar desabilitado se ouro insuficiente.
6. Repetir para "Comprar Dano do Clique": ouro diminui e próximo clique causa mais dano.
7. **Resultado:** PASS se compra cobra custo e aumenta atributo; FAIL se efeito sem cobrar ou não aplicar.

### AC-005 — Fechar/reabrir mantém progresso

1. Jogar até acumular ouro e/ou subir de nível.
2. Fechar o jogo pela janela (ação `NotificationWMCloseRequest`).
3. **Evidência:** Arquivo `user://save.json` existe e contém ouro, nível, ouro_por_segundo, timestamp_saida.
4. Reabrir o jogo.
5. **Evidência:** HUD exibe os mesmos valores de ouro e nível da sessão anterior.
6. **Resultado:** PASS se valores persistem; FAIL se resetados.

### AC-006 — Recompensa proporcional ao tempo offline

1. Fechar o jogo anotando o horário de saída (ou definir `timestamp_saida` no save para um tempo no passado).
2. Aguardar tempo X (ex: 1 minuto real, ou manipular save para simular horas).
3. Reabrir o jogo.
4. **Evidência:** Exibição de mensagem de recompensa offline e aumento de ouro proporcional a `tempo_offline × ouro_por_segundo × 0.8`.
5. **Evidência (limite):** Com tempo offline > 24h, recompensa não excede o teto de 86400s.
6. **Resultado:** PASS se recompensa proporcional e limitada; FAIL se pular ou ilimitada.

### AC-007 — Evento recorrente com bônus temporário

1. Aguardar ou forçar o início de um evento (janela de 5 min a cada 30 min no código).
2. **Evidência:** HUD exibe aviso de evento ativo e multiplicador 2.0.
3. Jogar durante o evento: confirmar produção de ouro e dano do clique dobrados.
4. Aguardar fim do evento (ou forçar encerramento).
5. **Evidência:** Após o fim, multiplicador retorna a 1.0; bônus não persiste.
6. **Resultado:** PASS se bônus ativo na janela e inexistente fora dela; FAIL se bônus não aplicar ou persistir.

### AC-008 — Build Windows gera .exe funcional

1. No Godot, abrir "Projeto > Exportar".
2. Selecionar preset Windows Desktop e exportar.
3. **Evidência:** Arquivo `.exe` gerado na pasta de destino.
4. Executar o `.exe`.
5. **Evidência:** O jogo abre e é jogável (tela principal aparece, sem crash).
6. **Resultado:** PASS se .exe gerado e abre; FAIL se exportação falhar ou .exe não abrir.

---

## 5. Casos de teste detalhados por sistema

Cada caso segue o formato: `CT-ID | Cenário | Ação | Esperado | Não deve | Evidência | Prioridade | Tipo`. (Resumo acima na seção 3; aqui detalhado por sistema para execução.)

### 5.1 Ouro por segundo (loop incremental)

| CT | Cenário | Ação | Esperado | Não deve | Evidência | Pri. | Tipo |
|----|---------|------|----------|----------|-----------|------|------|
| CT-002a | ouro_por_segundo = 1.0, sem evento | `_process` com delta acumulado 1.0s | `ouro += 1` | Ouro sem alteração | Valor antes/depois no HUD | Required | Manual |
| CT-002b | ouro_por_segundo = 2.5 (após upgrades) | 1.0s decorrido | `ouro += int(2.5 × mult)` = +2 (truncado) | Acréscimo diferente de int(2.5) | HUD mostra +2 | Required | Manual |
| CT-002c | Evento ativo (mult 2.0), ouro/seg = 1.0 | 1.0s decorrido | `ouro += int(1.0 × 2.0)` = +2 | Ignorar multiplicador | HUD +2 durante evento | Important | Manual |
| CT-002d | delta menor que 1.0 (ex: 0.3s) | `_process(0.3)` | Nenhum ouro concedido; `tempo_acumulado` = 0.3 | Ouro concedido antes de completar 1s | tempo_acumulado não gera ouro prematuro | Required | Auto |

### 5.2 Combate por clique

| CT | Cenário | Ação | Esperado | Não deve | Evidência | Pri. | Tipo |
|----|---------|------|----------|----------|-----------|------|------|
| CT-003a | dano_clique = 1, vida_inimigo = 20 | `aplicar_dano(1)` | `vida_atual = 19` | Vida não alterada | vida_atual após dano | Required | Auto |
| CT-003b | dano excessivo (ex: aplicar_dano(100) com vida 20) | `aplicar_dano(100)` | `vida_atual = 0` (clamped) | Vida negativa | vida_atual == 0 | Required | Auto |
| CT-003c | Vida em 0 | `inimigo_derrotado()` | `true` | Retornar false com vida 0 | Boolean retornado | Required | Auto |
| CT-003d | Inimigo derrotado | `obter_recompensa()` | `recompensa_base × inimigo_numero` | Recompensa zero ou incorreta | Valor inteiro retornado | Required | Auto |
| CT-003e | Após derrota | `reiniciar_inimigo()` | Novo inimigo com vida maior e recompensa maior | Mesmo inimigo / vida não resetada | vida_maxima e recompensa_base aumentados | Required | Auto |
| CT-003f | Nível do jogador | `calcular_nivel(ouro_total)` | `1 + (ouro_total / 100)` | Nível não escalar com ouro | Valor de nível | Required | Auto |

> **Observação:** `calcular_nivel` retorna float em GDScript quando ouro_total não é múltiplo de 100 (ex: ouro 150 → nível 2.5). Verificar se HUD trata níveis não inteiros.

### 5.3 Save / carregar

| CT | Cenário | Ação | Esperado | Não deve | Evidência | Pri. | Tipo |
|----|---------|------|----------|----------|-----------|------|------|
| CT-005a | Save existente com ouro=100, nível=2 | `SaveSystem.carregar()` | `ouro=100, nível=2` | Valores padrão ignorando save | Variáveis do singleton após carregar | Required | Auto |
| CT-005b | Sem arquivo de save | `SaveSystem.carregar()` | `ouro=0, nível=1, ouro/seg=1.0, timestamp=0` | Travar por arquivo ausente | Valores padrão atribuídos | Required | Auto |
| CT-005c | Salvar e ler de volta | `salvar()` depois `carregar()` | Valores idênticos antes e depois | Dados perdidos ou alterados | Conteúdo de `user://save.json` | Required | Auto + Manual |
| CT-005d | `resetar()` | Chamar `resetar()` | `ouro=0, nível=1`, arquivo vazio/recriado | Dados residuais no arquivo | Estado do singleton + arquivo | Required | Auto |

### 5.4 Recompensa offline

| CT | Cenário | Ação | Esperado | Não deve | Evidência | Pri. | Tipo |
|----|---------|------|----------|----------|-----------|------|------|
| CT-006a | timestamp_saida = agora - 3600s | `calcular_recompensa(ts)` | `int(1.0 × 3600 × 0.8)` = 2880 | Valor diferente da fórmula | Retorno inteiro | Required | Auto |
| CT-006b | timestamp_saida = agora - 100000s (>24h) | `calcular_recompensa(ts)` | `int(1.0 × 86400 × 0.8)` = 69120 | Recompensa > teto | Retorno limitado | Required | Auto |
| CT-006c | timestamp_saida >= agora (futuro) | `calcular_recompensa(ts)` | 0 | Recompensa negativa ou retroativa | Retorno 0 | Required | Auto |
| CT-006d | `_ready` de Main com save antigo | Abrir jogo após tempo offline | `ouro += recompensa` refletido | Recompensa ignorada ao carregar | Ouro no HUD após abrir | Required | Manual + Auto |

### 5.5 Evento recorrente

| CT | Cenário | Ação | Esperado | Não deve | Evidência | Pri. | Tipo |
|----|---------|------|----------|----------|-----------|------|------|
| CT-007a | evento_ativo = true | `get_bonus_multiplicador()` | 2.0 | Valor diferente de 2.0 | Retorno float | Important | Auto |
| CT-007b | evento_ativo = false | `get_bonus_multiplicador()` | 1.0 | Bônus sem evento | Retorno float | Important | Auto |
| CT-007c | Evento ativo com tempo_restante > 0 | `_process(delta)` | `tempo_restante` diminui; sinal `tempo_evento_atualizado` emitido | Tempo não regressar | Valor de tempo_restante | Important | Auto |
| CT-007d | tempo_restante <= 0 | `_process` que zera o tempo | `_encerrar_evento()` chamado; `evento_ativo = false` | Evento eterno | Estado após encerrar | Important | Auto |
| CT-007e | Fora do evento, tempo acumulado >= 1800s | `_process` com delta grande | `_iniciar_evento()` chamado; `evento_ativo = true` | Evento não iniciar após intervalo | Estado após iniciar | Important | Auto |

### 5.6 Upgrades

| CT | Cenário | Ação | Esperado | Não deve | Evidência | Pri. | Tipo |
|----|---------|------|----------|----------|-----------|------|------|
| CT-004a | nível_ops = 0 | Custo ops | `int(10 × 1.5^0)` = 10 | Custo diferente de 10 | Valor do custo calculado | Required | Auto |
| CT-004b | nível_ops = 1 | Custo ops | `int(10 × 1.5^1)` = 15 | Custo não exponencial | Valor do custo | Required | Auto |
| CT-004c | Ouro >= custo_ops | `_on_comprar_ops()` | `SaveSystem.ouro -= custo`; `ouro_por_segundo += 1.0`; sinal emitido | Efeito sem cobrar ou ouro negativo | Ouro e ouro/seg após compra | Required | Auto + Manual |
| CT-004d | Ouro < custo_ops | Clicar comprar | Nenhuma alteração; botão disabled | Ouro ficar negativo | Ouro inalterado, botão desabilitado | Required | Manual |
| CT-004e | nível_dano = 0 | Custo dano | `int(15 × 1.5^0)` = 15 | Custo incorreto | Valor do custo | Required | Auto |
| CT-004f | Ouro >= custo_dano | `_on_comprar_dano()` | `dano_clique += 1`; sinal emitido | Dano não aumentar | dano_clique após compra | Required | Auto + Manual |

> **Observação:** `_on_comprar_dano` atualiza `dano_clique` localmente e em `upgrades.dano_clique`, mas **não grava** em `SaveSystem` (campo inexistente). Isso é uma regressão de persistência.

---

## 6. Plano de regressão para futuras iterações

### 6.1 Objetivo
Garantir que mudanças em uma iteração não quebrem comportamento já aceito (ACs anteriores) e que bugs corrigidos não retornem.

### 6.2 Suite de regressão (caminho crítico)
Executar a cada nova iteração / PR / antes de build:

| Suite | Casos | Execução | Tempo estimado |
|-------|-------|----------|----------------|
| Regressão rápida (smoke) | CT-001, CT-003, CT-010, CT-014 | Automatizado + manual rápido | ~5 min |
| Regressão completa (lógica) | Todos os CT automatizados (Combate, SaveSystem, OfflineReward, EventManager, Upgrades-custo) | GDUnit4/GUT no editor ou headless | ~2-3 min |
| Regressão E2E (HUD + build) | CT-001, CT-002, CT-003, CT-004, CT-005, CT-006, CT-007, CT-008 | Manual no editor/build | ~15-20 min |

### 6.3 Quando executar
- Após qualquer alteração em `scripts/`.
- Antes de gerar build Windows (AC-008).
- Antes de marcar um AC como concluído no plano de implementação.
- Semanalmente durante o desenvolvimento ativo.

### 6.4 Critérios de parada / gate
- Todos os testes automatizados da regressão rápida devem passar (bloqueador).
- Nenhum AC marcado como "Required" pode falhar na regressão E2E.
- Se um teste de regressão falhar, abrir issue e não prosseguir para build até corrigir.

### 6.5 Testes de regressão por incidente (regra 6 do test-guard)
Qualquer bug real encontrado em produção/teste gera um teste de regressão nomeado com referência ao incidente (ex: `test_regressao_dano_clique_nao_persistido_issue_001`). Esses testes são sagrados: não são deletados, apenas substituídos por equivalente com mesma referência do incidente.

---

## 7. Ferramentas recomendadas para Godot 4.8

| Categoria | Ferramenta | Uso neste projeto | Observação |
|-----------|-----------|-------------------|------------|
| Test runner GDScript | **GDUnit4** | Testes unitários de lógica pura (Combate, OfflineReward, SaveSystem, EventManager, Upgrades) | Plugin popular para Godot 4.x, roda dentro do editor |
| Test runner GDScript | **GUT (Godot Unit Test)** | Alternativa ao GDUnit4; testes de nós/cenas e integração | Boa para testar instanciamento de cenas e sinais |
| Execução headless | `Godot.exe --headless` | Rodar testes automatizados sem abrir janela gráfica (CI) | Útil para integração contínua |
| Persistência de teste | `FileAccess` real + caminho temp | Testar save/carregar sem poluir `user://save.json` do jogador | Seguir regra 9 do test-guard |
| Build / export | Godot Export Presets (Windows) | Gerar `.exe` para AC-008 | Templates já presentes em `tools/godot/templates` |
| Versionamento | Git local | Commits por tarefa bite-sized | Repositório ainda não iniciado (Fase 0.1) |
| CI (futuro) | GitHub Actions (opcional) | Rodar GDUnit4 headless a cada push | Não configurado ainda; considerar após estabilizar |
| Cobertura | Não há coverage nativo para GDScript | Medir cobertura manualmente (quais scripts/ACs têm teste) | Documentar quais ACs têm automação |

### Recomendação de stack de automação inicial
1. Instalar plugin **GDUnit4** no projeto Godot.
2. Criar pasta `tests/` com cenas de teste e scripts GDUnit4.
3. Testes automatizados iniciais (alta prioridade): `Combat.gd` (todos CT de combate), `OfflineReward.calcular_recompensa`, `SaveSystem.carregar/salvar`, `EventManager.get_bonus_multiplicador`, `Upgrades.cálculo de custo`.
4. Testes manuais (E2E): AC-001, AC-002, AC-003, AC-004, AC-005, AC-006, AC-007, AC-008 executados no editor/build.

---

## 8. Achados de QA / riscos identificados na revisão de código

Durante a revisão dos 7 scripts, identifiquei os seguintes pontos de atenção (alguns são potenciais bugs que os testes devem capturar):

1. **`dano_clique` não é persistido** (`SaveSystem.gd` não tem campo `dano_clique`). Fechar e reabrir reseta o dano do clique para 1, perdendo progresso de upgrades de dano. **Impacto:** AC-005 parcialmente violado para dano.
2. **`OfflineReward.calcular_recompensa` usa `ouro_por_segundo_base = 1.0` hardcoded**, ignorando o `ouro_por_segundo` do jogador. Jogador com upgrades recebe mesma recompensa offline que um jogador novo. **Impacto:** AC-006 impreciso para jogadores progressados.
3. **`Combat.calcular_nivel` retorna float** em GDScript quando ouro não é múltiplo de 100 (ex: 150 → 2.5). O HUD exibe `%d` (inteiro), podendo truncar ou exibir valor inesperado. **Impacto:** exibição de nível.
4. **`Main._ready` lê `SaveSystem.ouro_por_segundo` mas `Upgrades` grava `SaveSystem.ouro_por_segundo`**; consistência OK para ouro/seg, mas `dano_clique` fica fora (ver item 1).
5. **`HUD._ready` chama `atualizar_display(0, 1, 0.0)`** com valores hardcoded antes de `Main` atualizar com os valores reais do save. Pode haver um frame com valores zerados antes de corrigir. **Impacto:** UI inconsistente por um frame (cosmético).
6. **`Upgrades.gd` não lê `SaveSystem` ao iniciar** (`nivel_ops`, `nivel_dano` começam em 0 sempre). Compras de upgrades não persistem entre sessões. **Impacto:** progressão de upgrades perdida ao fechar/reabrir (violaria AC-005 para upgrades).
7. **`OfflineReward` e `EventManager` dependem de `Time.get_unix_time_from_system()`**, dificultando teste automatizado determinístico sem injeção de tempo ou monkeypatch.

**Recomendação:** Antes de marcar o MVP como concluído, decidir se esses itens são corrigidos agora ou documentados como limitações conhecidas do MVP. Os testes automatizados devem cobrir o comportamento atual (mesmo que imperfeito) para servir de baseline de regressão.

---

## 9. Definition of Done para QA

- [ ] Matriz de testes revisada e aprovada pelo humano.
- [ ] Testes automatizados criados para pelo menos: Combate, SaveSystem, OfflineReward, EventManager, Upgrades-custo.
- [ ] Todos os casos automatizados passando (GDUnit4 ou GUT).
- [ ] Casos manuais (AC-001 a AC-008) executados e evidenciados.
- [ ] Testes de regressão para incidentes criados, se houver bugs corrigidos.
- [ ] Achados da seção 8 decididos: corrigir agora ou documentar como limitações conhecidas.
- [ ] Plano de regressão adotado para próximas iterações.
- [ ] Commit dos testes e desta documentação.

---

## 10. Próximos passos

1. Humano aprova este plano de testes.
2. Instalar plugin de testes (GDUnit4 ou GUT) no projeto Godot.
3. Implementar testes automatizados começando por lógica pura (Combate, OfflineReward, SaveSystem).
4. Executar casos manuais dos AC-001 a AC-008 no editor/build.
5. Corrigir ou documentar os achados da seção 8.
6. Marcar o plano de implementação como concluído (Definition of Done global).
