# BRIEF DE DESIGN E IMPLEMENTAÇÃO — RPG Clicker Incremental

> **Este arquivo é um prompt de trabalho.** Cole o conteúdo inteiro no OpenCode (ou em um agente de código) para que ele produza e implemente o design completo do jogo. Ele substitui briefs soltos por um contrato único: contexto verificado → decisões → implementação → verificação.

---

## CONTEXTO VERIFICADO (não re-descubra, não contradiga)

Este projeto **já existe e roda**. Antes de propor qualquer coisa, leia o código: `scripts/`, `scenes/`, `project.godot` e os documentos em `docs/plans/`.

**Fatos confirmados no repositório:**

| Item | Estado real |
|---|---|
| Engine | Godot **4.8 stable** + GDScript |
| Gênero | RPG **Clicker Incremental** (idle) |
| Plataformas | PC (Steam) como prioridade, Android depois |
| Estado do código | MVP funcional: combate por clique, ouro passivo, upgrades, save, offline, evento de 2x |
| Git | `main` no GitHub (`Daniellllllll1/JogoClicker`); commit `e93a56c` |

**Cenas existentes:** `Main.tscn` (raiz + filhos), `Combat.tscn`, `EventManager.tscn`, `HUD.tscn`, `OfflineReward.tscn`, `Upgrades.tscn`.

**Scripts existentes:**
- `scripts/Main.gd` — loop principal (`_process` acumula `ouro_por_segundo` a cada 1 s), orquestra HUD/Combat/Upgrades/SaveSystem, aplica recompensa offline no `_ready`, salva em `NotificationWMCloseRequest`.
- `scripts/game/Combat.gd` — `vida_atual`, `vida_maxima`, `recompensa_base`, `inimigo_numero`, `aplicar_dano()`, `inimigo_derrotado()`, `obter_recompensa()`, `reiniciar_inimigo()`, `calcular_nivel()`.
- `scripts/ui/Upgrades.gd` — `nivel_ops`, `nivel_dano`, `dano_clique`, sinal `upgrade_comprado`.
- `scripts/ui/HUD.gd` — `atualizar_display(ouro, nivel, ouro_por_segundo)`, sinal `ataque_pressionado`.
- `scripts/game/EventManager.gd` — `get_bonus_multiplicador()`; evento 2x de 5 min a cada 30 min.
- `scripts/game/OfflineReward.gd` — `calcular_recompensa(timestamp_saida)`; teto de 24 h a 80%.
- `scripts/autoload/SaveSystem.gd` — autoload com `ouro`, `nivel`, `ouro_por_segundo`, `dano_clique`, `nivel_ops`, `nivel_dano`, `timestamp_saida`, `salvar()`.

**Fórmulas no código hoje (ATENÇÃO: divergem do GDD — resolva isso explicitamente na seção 4):**
- `Combat.reiniciar_inimigo()`: `vida_maxima = 10 + inimigo_numero * 5` e `recompensa_base = 5 + inimigo_numero * 3` (crescimento **linear**).
- O GDD (`docs/plans/2026-12-14-gdd-mvp-jogo-cliker.md`) propõe **exponencial**: vida `10 * 1.25^(n-1)`, recompensa `5 * 1.3^(n-1)`.
- `Upgrades`: custo `base * 1.5^nivel`; `+1` de ouro/s e `+1` de dano por nível.
- `Combat.calcular_nivel()`: `1 + ouro_total // 100`.

**Sistemas de retenção já planejados mas AINDA NÃO implementados:** missões diárias, login streak, prestígio (Almas), conquistas, notificações, Inimigo Chefe, Baú do Tesouro, Duplo Ouro.

**Identidade visual já decidida no GDD (respeite):** paleta `#1A1F2C` (fundo), `#2A3444` (painéis), `#F2B84B` (ouro/destaque), `#3FD18A` (ganho), `#E4584B` (dano/inimigo), `#9B5DE5` (magia/prestígio), `#E8EEF7` (texto), `#8EA0B4` (texto secundário). Tipografia: display em *MedievalSharp* ou *Rubik Gemstones*; UI em *Nunito* ou *Inter*; números em *Share Tech Mono*. Grid de 4 px, radius 8 px, sombra `#00000033` (2 px 4 px), transições 0.15–0.25 s ease-out.

**Documentos existentes (não reescreva do zero, evolua):** `docs/plans/2026-12-14-gdd-mvp-jogo-cliker.md`, `docs/plans/2026-12-14-rpg-cliker-mvp.md`, `docs/plans/2026-12-14-rpg-cliker-mvp-plano-de-testes.md`, `docs/arquitetura_sistemas_resumo.md`, `docs/security/auditoria-seguranca.md`.

**Referência visual:** as imagens anexadas definem o **acabamento** (iluminação, textura, peso da UI, estilo do sprite, atmosfera). Elas **não** definem o gênero — o jogo é um clicker de fantasia RPG, não é terror.

---

# PAPEL

Atue como **diretor de jogo, game designer, level designer, balance designer, artista técnico e programador de gameplay** ao mesmo tempo. Entregue **design + implementação**, coeso e realmente jogável — não ideias soltas.

Princípios inegociáveis:
1. **Coeso e jogável > incompleto e ambicioso.** Toda proposta de sistema precisa de comportamento observável.
2. **Idempotência de escopo:** não invente features "depois". Cada sistema novo entra com regra, fórmula, gatilho, feedback e critério de aceite.
3. **Respeite o que existe.** Você está **evoluindo** um MVP funcional. Nada do que já roda pode quebrar.
4. **Fórmulas explícitas.** Nenhum "balanceie depois". Escreva a fórmula, o valor inicial e por que.
5. **Economia fechada.** Ouro, dano, custo, tempo e multiplier precisam fechar: a progressão é finita em uma hora de jogo e infinita na desejo de jogar.

---

# 1. CONCEITO GERAL DO JOGO

Produza:
- **Resumo em 1 frase** (pitch) e **pitch de 3 frases** para a página da Steam.
- **Proposta de valor:** por que alguém joga isso *em vez de* de outro idle game.
- **Diferencial** (3 a 5 pontos concretos e defensáveis — o que este jogo faz que os outros não).
- **Pilares de design** (3 a 4, cada um com 1 linha de "o que isso significa na prática").
- **Público-alvo** e **promessa de sessão** (quanto tempo por sessão, quantas vezes por dia).
- **Fantasia do jogador:** quem é ele, o que ele "faz" no jogo, por que voltar.

Teste de qualidade: se o diferencial puder ser escrito sem o nome do jogo, não é um diferencial.

---

# 2. GAMEPLAY LOOP

Produza o loop completo em **3 camadas**, porque é isso que sustenta um incremental:

**2.1 Loop ativo (segundos)** — clique → dano → número flutuante → inimigo morre → ouro → feedback sonoro/visual → próximo inimigo.

**2.2 Loop passivo (minutos)** — ouro/s acumula → upgrade fica acessível → upgrade aumenta ouro/s e/ou dano → ciclo se acelera.

**2.3 Loop de longo prazo (dias/semanas)** — missões diárias, streak, evento, chefe, baú, **prestígio/renascimento** (reset com Almas permanentes), conquistas.

Para cada camada, entregue:
- **Gatilho**, **ação**, **recompensa**, **feedback**, **tempo médio até a próxima progressão**, **e o que trava o jogador** (por que ele não sai).
- **Mapa de ritmo de uma sessão de 10 minutos** (cronograma de minuto a minuto: o que acontece em cada minuto).
- **O "cliff" e o "peak"** de cada sessão (onde a empolgação sobe e onde o jogador desiste).
- **Loop de falha/fracasso** e como o loop o captura de volta.

Inclua um diagrama ASCII do loop e a **fórmula do ciclo de feedback** (quanto tempo entre "quero" e "tenho").

---

# 3. MECÂNICAS PRINCIPAIS

Especifique cada mecânica com: **regra, fórmula, valor inicial, gatilho, feedback, estado salvo, critério de aceite**.

**3.1 Combate por clique**
- Dano, alcance (clique no botão vs. clique no inimigo vs. clique em qualquer lugar), cadência, **clicker vs. hold vs. auto-ataque**.
- Deadzone de feedback: o clique sempre precisa ser visível em menos de 100 ms.

**3.2 Ouro passivo**
- Tick de 1 s, comportamento em background, teto por sessão, papel do multiplicador.

**3.3 Upgrades**
- Hierarquia de árvore (não só 2 botões): quantos eixos, custo, curva, **quando cada eixo começa a importar**.
- Defina: `dano_clique`, `ouro_por_segundo`, e os novos eixos que você propor (crítico, doble, produção, custo, auto-ataque, bônus de chefe).
- **Balanceamento de late game:** como o jogo continua progredindo depois do último upgrade "essencial"?

**3.4 Inimigos e tiers**
- Escalonamento por número, por zona, por tier; o que muda visualmente e mecanicamente a cada tier.

**3.5 Sistema de eventos**
- Eventos temporários (2x, Duplo Ouro, Baú do Tesouro) e permanentes (calendário semanal).
- Gatilho, duração, recompensa, **e a regra que impede grindar o evento infinitamente**.

**3.6 Recompensa offline**
- Teto de 24 h, 80% de eficiência (mantenha ou evolua com justificativa), **tela de "voltei"**, e o que acontece com o evento que venceu enquanto o jogador estava fora.

**3.7 Missões diárias**
- 3 missões, reset às 00:00 local, geração (fixas vs. aleatórias ponderadas), recompensa, e **o que acontece se o jogador falhar as 3**.

**3.8 Login streak**
- Dias consecutivos, bônus crescente, limite, e **o que acontece quando o jogador falha um dia** (perdão? escudo? frozen?).

**3.9 Prestígio / Almas**
- Gatilho de reset, o que é resetado e o que **não** é, cálculo de Almas, multiplicador permanente, curva de acúmulo e **quando o próximo prestígio fica atrativo**.
- Prerrequisitos: quantas horas de progressão entre prestígios.

**3.10 Conquistas** — 3 tiers (curto/médio/longo prazo), o que desbloqueiam (cosmético, ouro, mecânica).

**3.11 Inimigo Chefe** — spawn, HP escalado, mecânica única, recompensa, e o que acontece se o jogador não conseguir.

**3.12 Notificações** — push (Android) / Steam: quais eventos, com que antecedência, e como **não virar spam** (frequência máxima por dia).

**3.13 Fail states e recuperação**
- Para incremental não há game over clássico: cubra **perda de progresso**, **softlock** (jogador sem ouro e sem como ganhar), **save corrompido**, **clock manipulado** (fuso horário/data do dispositivo), **queda de energia durante o save**.
- Defina **autosave** (intervalo + eventos) e **backup** de save.

---

# 4. COMPORTAMENTO DE INIMIGOS, CHEFES E ECONOMIA

Esta seção substitui a "IA da criatura" do template de horror: em um incremental, o comportamento do inimigo **é** a curva de dificuldade e o comportamento do chefe **é** a cena de clímax.

**4.1 Resolva a divergência de fórmulas**
- O código usa linear (`vida = 10 + 5n`), o GDD propõe exponencial (`10 * 1.25^(n-1)`).
- **Decida, justifique e implemente.** Justifique pelo *número de cliques para matar* ao longo da progressão (curva alvo: 10–60 cliques no início, 1–3 cliques com dano alto, e o que acontece depois).

**4.2 Comportamento por estado de inimigo**
Defina o comportamento observável de cada **estado** do inimigo, com a mesma lógica de máquina de estados do template original:
- `spawn` (entrada, animação, som), `idle` (espera/animação), `hit` (reação a dano), `death` (morte, recompensa, drop), `respawn`/`next`.
- Para cada estado: **duração, animação, som, o que o jogador pode fazer durante ele**.

**4.3 Agressividade como sistema**
- Um "nível de pressão" que **sobe** enquanto o jogador fica parado no mesmo tier e **cai** quando ele progride (ou o inverso — justifique).
- Como esse número altera: HP, taxa de recompensa, intervalo entre inimigos e número de inimigos simultâneos.

**4.4 Padrões de chefe**
- 3 chefes com **mecânica própria e telegrafada** (ex.: escudo que exige quebrar antes do dano; invulnerabilidade periódica; spawn de auxiliares).
- Ciclo de telegrafia: aviso visual + sonoro → janela de reação → execução → recuperação. Defina os tempos em segundos.

**4.5 Economia fechada**
- Tabela de conversão: clique → dano → kill → ouro → upgrade → multiplicador.
- Onde está o **vazamento** (farming infinito de um ponto) e onde está o **gargalo** (a parede de progressão).
- Simule 3 perfis: jogador casual (5 min/dia), regular (30 min/dia), pesado (3 h/dia) — **quando cada um chega ao primeiro prestígio**.

---

# 5. PROGRESSÃO DE MUNDO E CURVA (equivalente ao level design)

Produza:
- **Mapa de zonas/tiers** (ex.: Zona 1 — *Ruínas de Emberlyn*, Zona 2 — *Cripta de Ferro*, …). Quantas zonas, quantos inimigos por zona, o que cada zona **trocou** (visual, trilha, tipo de inimigo, bônus).
- **Marco de desbloqueio por zona** (ouro, nível, chefe, conquista) e **o que o jogador faz no intervalo** (o "gap" entre marcos não pode ser vazio).
- **Curva de difficulty spikes** (a cada N inimigos, um pico) e **curva de recompensas** (a cada N inimigos, um bônus).
- **Rota de progressão paralela:** o que o jogador faz enquanto espera o próximo marco? (idle passivo, missões, prestige de baixo risco)
- **Mapa de Atalho:** quais saltos de progressão existem (chefe → zona, prestige → tier, evento → missão).
- **Tabela de "perigosidade" equivalente:** em vez de "áreas seguras/perigosas", defina **faixas de risco** por zona para o jogador (ex.: *segura até 15 min de AFK*, *exige atenção*).
- **Onde fica o Difficulty Spike** que faz o jogador voltar ao jogo todo dia.

---

# 6. DIREÇÃO DE ARTE

**A identidade está decidida — evolua, não reinvente.**

Produza:
- **Tema e tom** (fantasia RPG sombria, o espelho "sombrio" do GDD atual).
- **Paleta final** com hex, incluindo **a paleta das referências anexadas** e onde cada cor entra.
- **Tipografia final** (display/UI/números) e **hierarquia** (tamanho, peso, tracking).
- **Materiais e texturas**: pedra, metal, madeira, papel, pano, grama — o que o sprite de fundo toca, com regras de contraste.
- **Iluminação**: direção da luz, sombra, cor da sombra, *rim light*, e como a UI se destaca do fundo sem parecer colada.
- **Silhueta de inimigo** e **legibilidade em 32×32** (o jogador precisa ler "que tipo de inimigo" em 100 ms).
- **Feedback**: número flutuante, flash de dano, shake, hitstop, curva de easing — a tabela "evento → duração → curva → som".
- **Regra de não-UI**: o que nunca pode entrar na tela (ruído, gradiente, borda, sombra dura).
- **Referência traduzida em decisão**: para cada imagem de referência, **qual decisão de arte concreta** sai dela (paleta, luz, composição, material). Cite uma por uma.

---

# 7. LISTA DE ASSETS

Inventário **produzível**, com quantidade, formato e origem de cada item:

**7.1 Cenário modular** — tiles de chão/parede por zona, portais, escadas, props de cenário, variant de cada tile.
**7.2 Props** — o que enche a tela e dá a sensação de lugar (barris, caixotes, fogueiras, placas,-York).
**7.3 Inimigos** — sprite por tipo, variações, frame de hit/death, elites, chefes (com sprites de mecânica especial).
**7.4 Interface** — botões, painéis, barras, ícones (moeda, dano, ticket, chefe, nexus), abas, modal de recompensa offline, modal de evento, tela de prestígio, tela de conquistas, notificações.
**7.5 Itens interativos** — baú, altar, ticket, totem, portal.
**7.6 Tipografia** — arquivos e licenses.
**7.7 Efeitos** — partículas, flash, tremer de tela, hitstop, brilho, marco de zona.
**7.8 Áudio** — lista com "nome do asset → o que ele substitui".

**Formato por item:** `asset_id | tipo | resolução | frames | origem (desenhado / IA / asset store) | prioridade (essencial / pode esperar)`.

Marque explicitamente **o que é essencial para a primeira versão jogável** e **o que pode ser placeholder** (quadrado colorido, texto, barra).

---

# 8. INIMIGOS, CHEFES E ELITES (equivalente ao "design da criatura")

Para **cada** inimigo (mínimo 6 comuns + 2 elites + 2 chefes):
- **Nome, identidade visual, silhueta, paleta.**
- **Atributos:** HP base, recompensa base, velocidade de spawn, dificuldade, fraqueza.
- **Comportamento:** quando aparece, o que faz, como é derrotado.
- **Animação:** lista de animações e o que cada uma comunica.
- **VFX:** partículas, cor, som no impacto.
- **Som:** lista com intenção (identificar, "${}_attack", "${}_hit", "${}_death").
- **Lore de 1 linha** (opcional, flavour).

Escreva também o **roteiro de aparição** — a primeira aparição de cada inimigo/chefe (a primeira aparição é o momento mais importante do design).

---

# 9. IMPLEMENTAÇÃO TÉCNICA (Godot 4.8 + GDScript)

**Implemente de verdade.** Sem código de exemplo em prosa: escreva os arquivos.

**9.1 Estrutura de pastas proposta** (baseada na existente, sem quebrar):
```
scripts/
  autoload/   SaveSystem.gd  EconomyManager.gd  EventManager.gd  OfflineReward.gd  MissionManager.gd  AchievementManager.gd  NotificationManager.gd
  game/       Combat.gd  Enemy.gd  Boss.gd  PrestigeManager.gd
  ui/         HUD.gd  Upgrades.gd  Popups...
scenes/
  Main.tscn  Combat.tscn  HUD.tscn  Upgrades.tscn  ...
data/         balance_curves.gd  (ou .json — curvas em UM lugar só)
```

**9.2 Responsabilidades por sistema** — para cada um: **entrada, saída, quem chama, o que salva, o que falha**.
- `Combat` (dano, vida, recompensa, drop)
- `EconomyManager` (todo cálculo de ouro/dano/custo — **fonte única da verdade**, sem número mágico espalhado)
- `SaveSystem` (schema versionado, autosave, backup, migração de versão)
- `EventManager` (calendário de eventos, multiplicadores, janela de aviso)
- `OfflineReward` (cálculo de ausência, tela de retorno)
- `MissionManager` (missões diárias, streak, conquistas)
- `PrestigeManager` (reset, Almas, multiplicador permanente)
- `Enemy` / `Boss` (máquina de estados)
- `HUD` / `Upgrades` / popups

**9.3 Schema de save** — **campo, tipo, padrão, quando é escrito**. Inclua `versao_do_save` e **como migrar** quando o schema mudar. Todos os campos numéricos com `default` seguro.

**9.4 Fluxos** — **início** (carregar save → aplicar offline → mostrar popup → pronto), **vitória** (prestígio → reset → reapply), **derrota** (softlock, save corrompido, clock rollback), **primeiro lançamento** (tutorial de 30 s).

**9.5 Balanceamento** — **todas as constantes em `data/`**, editáveis sem tocar em lógica. Documente cada constante.

**9.6 Qualidade** — compatibilidade Android (pause, resolução, orientação, armazenamento), Steam (achievements, cloud save), performance (60 FPS, memória, sem alocação por frame no loop), acessibilidade (escala de texto, daltonismo, sem dependência exclusiva de cor, redução de flash/shake).

**9.7 Testes** — testes unitários das funções puras (cálculo de recompensa, custo, offline, prestígio, missões) + testes de integração (save/load round-trip, migração de schema). Use o framework que já existir no projeto ou adicione o padrão do ecossistema Godot.

**9.8 Onde salvar os documentos** — `docs/plans/YYYY-MM-DD-<nome>.md`, seguindo o padrão do repositório.

---

# 10. ROTEIRO DE PRODUÇÃO

Entregue a ordem ideal, em **fases**, com dependências explícitas:

1. **Fundação técnica** — data-driven, schema de save versionado, testes.
2. **Protótipo jogável mínimo** — 1 zona, 1 inimigo, 1 upgrade, 1 evento.
3. **Loop completo** — missões, streak, chefes, prestígio.
4. **Conteúdo** — zonas, inimigos, chefes, eventos.
5. **Arte final** — sprites, UI, efeitos.
6. **Áudio** — música, efeitos, ambiência.
7. **Balanceamento** — curvas, simulação de perfis, ajuste fino.
8. **Polimento** — onboarding, tutorial, settings, analytics.
9. **Plataforma** — Android, Steam, achievements, cloud save, página de loja.
10. **Lançamento** — build, QA, marketing, roadmap pós-lançamento.

Para cada fase: **entregável, dependências, o que está pronto quando ela termina, e o critério de "pronto"**. Marque o que é **paralelizável** (arte enquanto o código anda).

---

# 11. VERSÃO MÍNIMA JOGÁVEL

Defina o **escopo enxuto** de uma versão que se joga de verdade:
- **Essencial** (sem isso não é o jogo): lista com motivo.
- **Importante** (entra na 1ª iteração pública).
- **Depois** (pode esperar) — e o que fica como placeholder.
- **Fora de escopo** (decidido conscientemente).
- **Como testar a versão mínima** em 5 minutos: roteiro de teste passo a passo.

Inclua uma **tabela de esforço** (Horas/Persona-dias) por item e o **número de dias até a primeira build pública**.

---

# CRITÉRIOS DE ACEITE GLOBAIS

Formato obrigatório (o mesmo do `AGENTS.md` do repositório):

```
AC-001: <comportamento observável>
- Scenario: <condição inicial>
- Action: <gatilho único>
- Expected: <resultado observável>
- Must not: <efeito colateral proibido>
- Verification: <método e evidência>
- Priority: Required | Important | Optional
```

Mínimo **12 AC**, cobrindo: clique, recompensa, upgrade persistido, offline, evento, missão, streak, chefe, prestígio, conquistas, save corrompido, performance (60 FPS) e primeiro lançamento.

---

# IMPORTANTE

Quero algo **bem feito, coeso e jogável de verdade** — não uma lista de ideias soltas. Quero um plano sólido **e** a implementação correspondente.

- **Se você puder criar ou estruturar diretamente assets, modelos, layout, lógica e sistemas, faça isso.** Não entregue só um relatório: entregue código rodando no repositório, cenas reais e sistemas testados.
- **Se não puder gerar um asset (sprite, áudio, fonte), entregue a especificação exata** (dimensão, frames, ângulo, tom, formato, nome de arquivo) e um **placeholder funcional** no lugar — nunca deixe um sistema quebrado por falta de arte.
- **Verifique o que você escreveu:** rode o jogo, rode os testes, confira o save abrindo e fechando. Um sistema que você não executou é um sistema não entregue.
- **Não quebre o que já funciona.** O MVP atual (clique, ouro, upgrade, save, offline, evento) precisa continuar funcionando depois de tudo isso.
- **Escopo é lei.** Se algo não couber, **liste como "Fase 2"** em vez de entregar pela metade.
- Escreva em **português do Brasil**. Fórmulas, código, nomes de arquivo e identificadores em inglês; texto de interface e documentação em português.
- **Ao final, entregue um resumo**: o que foi implementado, o que foi verificado (com evidência), o que ficou pendente e o que é o próximo passo de produção.

**Comece lendo o código e os documentos existentes (`docs/plans/`), depois produza o design das seções 1 a 8, implemente a seção 9, e só então escreva o roteiro (10) e o MVP (11).**
