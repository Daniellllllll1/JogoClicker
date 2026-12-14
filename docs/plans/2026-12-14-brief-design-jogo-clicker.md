# BRIEF DE DESIGN E IMPLEMENTAÇÃO — RPG Clicker Incremental: "Grimório Vivo"

> **Este arquivo é um prompt de trabalho.** Cole o conteúdo inteiro no OpenCode (ou em um agente de código) para que ele produza e implemente o design completo do jogo. Contrato único: contexto verificado → decisões → implementação → verificação.

---

## CONTEXTO VERIFICADO (não re-descubra, não contradiga)

Este projeto **já existe e roda**. Antes de propor qualquer coisa, leia o código: `scripts/`, `scenes/`, `project.godot` e `docs/plans/`.

| Item | Estado real |
|---|---|
| Engine | Godot **4.8 stable** + GDScript |
| Gênero | RPG **Clicker Incremental** (idle) com **duelo tático adaptativo** |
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

**Fórmulas no código hoje (divergem do GDD — resolva na seção 4):**
- `Combat.reiniciar_inimigo()`: `vida_maxima = 10 + inimigo_numero * 5` e `recompensa_base = 5 + inimigo_numero * 3` (crescimento **linear**).
- O GDD propõe **exponencial**: vida `10 * 1.25^(n-1)`, recompensa `5 * 1.3^(n-1)`.
- `Upgrades`: custo `base * 1.5^nivel`; `+1` de ouro/s e `+1` de dano por nível.
- `Combat.calcular_nivel()`: `1 + ouro_total // 100`.

**Sistemas de retenção planejados e AINDA NÃO implementados:** missões diárias, login streak, prestígio (Almas), conquistas, notificações, Inimigo Chefe, Baú do Tesouro, Duplo Ouro.

**Documentos existentes (evolua, não reescreva do zero):** `docs/plans/2026-12-14-gdd-mvp-jogo-cliker.md`, `docs/plans/2026-12-14-rpg-cliker-mvp.md`, `docs/plans/2026-12-14-rpg-cliker-mvp-plano-de-testes.md`, `docs/arquitetura_sistemas_resumo.md`, `docs/security/auditoria-seguranca.md`.

**Paleta/tipografia do GDD antigo estão SUPERADAS** pela direção de arte deste brief (seção 6). Não use a paleta antiga; use a nova. O resto do GDD (loop, curvas, retenção) continua válido.

---

# PAPEL

Atue como **diretor de jogo, game designer, level designer, balance designer, artista técnico, programador de gameplay e designer de IA adaptativa** ao mesmo tempo. Entregue **design + implementação**, coeso e realmente jogável — não ideias soltas.

Princípios inegociáveis:
1. **Coeso e jogável > incompleto e ambicioso.** Toda proposta de sistema precisa de comportamento observável.
2. **Escopo fechado.** Cada sistema novo entra com regra, fórmula, gatilho, feedback e critério de aceite.
3. **Respeite o que existe.** Você está **evoluindo** um MVP funcional. Nada do que já roda pode quebrar.
4. **Fórmulas explícitas.** Nenhum "balanceie depois". Escreva fórmula, valor inicial e por quê.
5. **Economia fechada.** Ouro, dano, custo, tempo e multiplier fecham: a progressão é finita em uma hora de jogo e infinita no desejo de jogar.
6. **A mecânica central é o duelo com o inimigo adaptativo.** Tudo que você desenhar — arte, UI, som, progressão — existe para tornar essa leitura/punição **legível em menos de 1 segundo**.

---

# 1. CONCEITO GERAL DO JOGO

- **Pitch de 1 frase** e **pitch de 3 frases** para a Steam.
- **Proposta de valor:** por que jogar isso *em vez de* de outro idle game.
- **Diferencial** (3 a 5 pontos concretos e defensáveis). O principal já está decidido:
  > **O inimigo lê como você joga e pune a sua estratégia favorita.** Quem depende de DPS sofre com o *Quebra-Cadência*; quem depende do curandeiro, com o *Sanguessuga de Prece*; quem aposta em veneno, com o *Monólito Vítreo*. O jogo vira um duelo mental e tático, não um clique repetitivo.
- **Pilares de design** (3 a 4, cada um com 1 linha de "o que isso significa na prática").
- **Público-alvo** e **promessa de sessão** (minutos por sessão, sessões por dia).
- **Fantasia do jogador:** quem é ele, o que ele "faz", por que voltar.
- **O dilema-âncora:** o jogador precisa sentir que **a melhor estratégia é aquela que o inimigo ainda não entendeu** — e que ele está sempre um passo atrás do seu próprio vício.

Teste de qualidade: se o diferencial puder ser escrito sem o nome do jogo, não é um diferencial.

---

# 2. GAMEPLAY LOOP

Produza o loop completo em **3 camadas + 1 camada tática**.

**2.1 Loop ativo (segundos)** — clique → dano → número flutuante → inimigo morre → ouro → feedback sonoro/visual → próximo inimigo.

**2.2 Loop passivo (minutos)** — ouro/s acumula → upgrade fica acessível → upgrade aumenta ouro/s e/ou dano → ciclo se acelera.

**2.3 Loop tático (a novelty — não pula esta camada)** — o jogador investe num **estilo** (DPS / cura / veneno / burst / síntese) → o **Olho de Adaptação** enche (anel de saturação) → o chefe **telegrafa** a leitura (linha carmesim + som metálico) → o jogador **reajusta** o estilo (ou aceita a punição) → o chefe recalibra. É o momento de maior tensão do jogo: jogar "do seu jeito" tem custo.

**2.4 Loop de longo prazo (dias/semanas)** — missões diárias, streak, evento, chefe, baú, **prestígio/renascimento** (reset com Almas permanentes), conquistas.

Para cada camada entregue: **gatilho, ação, recompensa, feedback, tempo médio até a próxima progressão, e o que trava o jogador** (por que ele não sai).
- **Mapa de ritmo de uma sessão de 10 minutos** (cronograma minuto a minuto).
- **"Cliff" e "peak"** de cada sessão (onde a empolgação sobe, onde o jogador desiste).
- **Loop de falha/fracasso** e como o loop o captura de volta.
- **Diagrama ASCII** do loop completo e a **fórmula do ciclo de feedback**.

---

# 3. MECÂNICAS PRINCIPAIS

Especifique cada mecânica com: **regra, fórmula, valor inicial, gatilho, feedback, estado salvo, critério de aceite**.

**3.1 Combate por clique** — dano, alcance (botão vs. inimigo vs. qualquer lugar), cadência, **clicker vs. hold vs. auto-ataque**. O clique precisa ser visível em menos de 100 ms.

**3.2 Estilos de combate (as três leituras)** — o jogo precisa suportar, de forma real e balanceável, **três eixos de estilo** que o inimigo pode ler:
- **DPS / Impacto** (dano bruto por clique e por segundo) — cor de sinalização **Âmbar Forjado `#E68A2E`**.
- **Cura / Sustentação** (regeneração, escudos, cura por segundo) — **Jade Espectral `#38B27B`**.
- **Veneno / Dano Contínuo** (stacks de DoT que escalam com o tempo) — **Violeta Tóxico `#8E44AD`**.
Defina como o jogador **investe** em cada eixo (upgrades, itens, passivas) e **qual é o investimento mínimo** para o inimigo conseguir "ler" aquele estilo (senão a leitura nunca dispara e o sistema não existe).

**3.3 Ouro passivo** — tick de 1 s, comportamento em background, teto por sessão, papel do multiplicador.

**3.4 Upgrades** — hierarquia de árvore (não só 2 botões): quantos eixos, custo, curva, **quando cada eixo começa a importar**. Inclua: `dano_clique`, `ouro_por_segundo` e os eixos de estilo (cura, veneno, crítico, auto-ataque, síntese). **Balanceamento de late game:** como o jogo continua progredindo depois do último upgrade essencial?

**3.5 Inimigos e tiers** — escalonamento por número, zona e tier; o que muda visualmente e mecanicamente a cada tier.

**3.6 Sistema de eventos** — temporários (2x, Duplo Ouro, Baú) e permanentes (calendário semanal). Gatilho, duração, recompensa e **a regra que impede grindar o evento infinitamente**.

**3.7 Recompensa offline** — teto de 24 h a 80% (mantenha ou evolua com justificativa), **tela de "voltei"**, e o que acontece com o evento que venceu enquanto o jogador estava fora.

**3.8 Missões diárias** — 3 missões, reset às 00:00 local, geração (fixas vs. aleatórias ponderadas), recompensa, e **o que acontece se o jogador falhar as 3**.

**3.9 Login streak** — dias consecutivos, bônus crescente, limite, e **o que acontece quando o jogador falha um dia** (perdão? escudo? frozen?).

**3.10 Prestígio / Almas** — gatilho de reset, o que é resetado e o que **não** é, cálculo de Almas, multiplicador permanente, curva de acúmulo e **quando o próximo prestígio fica atrativo**. Prerrequisitos: quantas horas entre prestígios.
> **Requisito novo:** a leitura do inimigo **reinicia a cada prestígio** (o chefe "esquece" seu estilo) — isso transforma o prestígio em uma opportunity de jogador limpo. Especifique o que persiste (e o que não) na leitura.

**3.11 Conquistas** — 3 tiers (curto/médio/longo prazo), o que desbloqueiam (cosmético, ouro, mecânica).

**3.12 Inimigo Chefe** — spawn, HP escalado, mecânica única, recompensa, e o que acontece se o jogador não conseguir.

**3.13 Notificações** — push (Android) / Steam: quais eventos, com que antecedência, e como **não virar spam** (frequência máxima por dia).

**3.14 Fail states e recuperação** — para incremental não há game over clássico: cubra **perda de progresso**, **softlock** (jogador sem ouro e sem como ganhar), **save corrompido**, **clock manipulado** (fuso/data do dispositivo), **queda de energia durante o save**. Defina **autosave** (intervalo + eventos) e **backup** de save.

---

# 4. O INIMIGO ADAPTATIVO, CHEFES E ECONOMIA

Esta é a seção mais importante do documento. O comportamento do inimigo **é** a curva de dificuldade **e** a fonte de tensão.

**4.1 Como o inimigo "lê" o jogador (telemetria)**
Projete e implemente o modelo de leitura. Requisitos:
- **Três medidores de dependência** normalizados `0.0–1.0`: `leitura_dps`, `leitura_cura`, `leitura_veneno`.
- **O que alimenta cada medidor** (ex.: dano bruto acumulado na janela / curas aplicadas / stacks de veneno ativos) e **com que peso**.
- **Janela de observação** (deslizante): últimos N segundos de ação ou últimos M inimigos. Defina qual e por quê.
- **Decaimento**: se o jogador diversifica, a leitura cai. **Isso é o que dá ao jogador a contra-jogada** — defina taxa e tempo de decaimento.
- **Normalização e teto**: como evitar que um jogador com 10x mais recursos sature a leitura trivialmente (usar **proporção** do total, não valor absoluto).
- O estado da leitura **é salvo** no save (o chefe continua "sabendo" de onde o jogador parou).

**4.2 Olho de Adaptação (o medidor do jogador)**
- Medidor global `0–100%` = quanto o chefe já leu o estilo atual.
- **Enchimento**: sobe com a repetição do mesmo estilo; **cai** quando o jogador alterna.
- **Limiares** (ex.: 60% = telegrafia, 85% = punição ativa) — defina os números e o que acontece em cada um.
- **Feedback**: preenchimento do anel de saturação do ícone de estilo (Âmbar/Jade/Violeta) + o medidor central "Olho" + som seco metálico ao cruzar o limiar.

**4.3 Máquina de estados do chefe adaptativo**
Defina **cada estado**, com duração, animação, som e o que o jogador pode fazer durante ele:
`OBSERVA` → `LÊ` (saturação subindo) → `TELEGRAFA` (anuncia o que vai punir) → `ADAPTA` (troca postura/invoca) → `PUNE` (aplica a contra-medida) → `RETARGET` (reavalia) → `OBSERVA`.
- **O que o jogador vê em cada estado** (referência direta às linhas de mira, placas, silhuetas da seção 6).
- **Janela de reação**: quanto tempo entre o telegrafo e a punição (para o jogador poder corrigir).
- **Cooldown de troca**: o chefe **não** pode trocar de alvo tático toda hora (evita frustrating e spam visual).

**4.4 As três contra-medidas (o coração tático)**
Para cada eixo, defina a punição mecânica **e** a contra-jogada do jogador (obrigatória — o jogo não pode travar):

| Eixo lido | Punição do chefe | Contra-jogada disponível |
|---|---|---|
| **DPS** | *Quebra-Cadência*: escudos/espinhos que reduzem dano bruto e punem cadência alta | dano por acúmulo (veneno),Synthesis, golpes únicos lentos, auto-ataque |
| **Cura** | *Sanguessuga de Prece*: drenagem de cura + foco no curandeiro + escudo que consome regeneração | sustain via dano prevented/recarga, itens, escudo alternativo, cura por acúmulo |
| **Veneno** | *Monólito Vítreo*: **imune a DoT** + pouca reação a dano contínuo | dano direto, crítico, burst, síntese |

Regras obrigatórias:
- **No máximo 1 eixo punido por vez** (2 no chefe final, em fases distintas).
- **Pelo menos 1 estilo viável** sempre — o jogo nunca pode deixar o jogador sem caminho.
- **Punição escala, não tranca**: punir não pode zerar a produção do jogador, só reduzir a eficiência do estilo lido.

**4.5 Escalada por fase do chefe**
- **Fase 1 (comum)**: apenas **telegrafa** — avisa, mas não pune. O jogador aprende o sistema.
- **Fase 2 (elite)**: telegrafa e **invoca** um mini-boss com a contra-medida.
- **Fase 3 (chefe final — Arquivista de Cicatrizes)**: **reconfigura a própria armadura** (placas que mudam a silhueta) + invoca + alterna eixos em fases da luta.
- Defina a **sequência de fases do chefe final** (quando muda de eixo, o que muda na luta, como o jogador sabe).

**4.6 Resolva a divergência de fórmulas**
O código usa linear (`vida = 10 + 5n`), o GDD propõe exponencial (`10 * 1.25^(n-1)`). **Decida, justifique e implemente.** Justifique pelo *número de cliques para matar* ao longo da progressão (alvo: 10–60 cliques no início, 1–3 cliques com dano alto, e o que acontece depois).

**4.7 Comportamento por estado de inimigo comum**
`spawn` (entrada, animação, som), `idle`, `hit`, `death` (morte, recompensa, drop), `respawn`/`next`. Para cada: **duração, animação, som, o que o jogador pode fazer durante ele**.

**4.8 Economia fechada**
- Tabela de conversão: clique → dano → kill → ouro → upgrade → multiplicador.
- Onde está o **vazamento** (farming infinito de um ponto) e onde está o **gargalo** (a parede de progressão).
- Simule 3 perfis: casual (5 min/dia), regular (30 min/dia), pesado (3 h/dia) — **quando cada um chega ao primeiro prestígio**.
- **Impacto do sistema adaptativo na economia:** quanto vale investir nos 3 eixos em vez de especializar (o jogo deve *recompensar* a diversidade sem *forçar* — defina os números).

---

# 5. PROGRESSÃO DE MUNDO E CURVA (equivalente ao level design)

- **Mapa de zonas/tiers** (ex.: *Ruínas de Emberlyn*, *Cripta de Ferro*, …). Quantas zonas, quantos inimigos por zona, o que cada zona **trocou** (visual, trilha, tipo de inimigo, bônus).
- **Marco de desbloqueio por zona** (ouro, nível, chefe, conquista) e **o que o jogador faz no intervalo** (o "gap" entre marcos não pode ser vazio).
- **Curva de difficulty spikes** (a cada N inimigos, um pico) e **curva de recompensas** (a cada N inimigos, um bônus).
- **Rota de progressão paralela:** o que o jogador faz enquanto espera o próximo marco? (idle passivo, missões, prestígio de baixo risco).
- **Mapa de Atalho:** quais saltos de progressão existem (chefe → zona, prestígio → tier, evento → missão).
- **Tabela de "perigosidade"** por zona (equivalente às áreas seguras/perigosas): ex.: *segura até 15 min de AFK*, *exige atenção*.
- **Onde fica o Difficulty Spike** que faz o jogador voltar ao jogo todo dia.
- **Curva de leitura:** em que ponto da progressão o inimigo começa a ler de verdade (não antes — o jogador precisa aprender o loop básico antes de ser punido por ele).

---

# 6. DIREÇÃO DE ARTE — "GRIMÓRIO VIVO & AÇO SOMBRIO"

**A identidade está decidida. Não reinvente.**

### 6.1 Pilar de estilo visual
Equilibra **ilustração texturizada** (tinta, pedra, metal gasto) com **elementos gráficos geométricos de "leitura"** (linhas de mira, runas de diagnóstico, selos de imunidade).

- **Traço e silhueta:** contornos externos definidos e irregulares (ilustração à nanquim pesada ou pintura digital estilizada). Silhuetas **assimétricas e distinguíveis em tela pequena**.
- **Hierarquia de detalhe:**
  - **Fundo (cenário):** baixo contraste, pinceladas largas, névoa, profundidade atmosférica. Nunca compete com os personagens.
  - **Primeiro plano (heróis e inimigos):** contraste médio-alto, **iluminação direcional dramática** (luz de cima ou contraluz) para destacar armaduras, armas e expressões.
  - **Camada tática (efeitos e leitura):** brilho limpo e vetorial para foco, bloqueios, imunidades e intenções do chefe.
- **Identidade do inimigo adaptativo:** chefe final e lacaios carregam motivos de **vigilância e cálculo** — olhos gravados em armaduras, astrolábios, correntes geométricas, espelhos quebrados que mudam de forma conforme o estilo do jogador.

### 6.2 Paleta funcional (cores saturadas são EXCLUSIVAS da informação tática)

| Função | Nome | Hex | Aplicação |
|---|---|---|---|
| Fundo e sombras | Ardósia Abissal | `#121417` | Fundo da arena, painéis de interface, vinhetas |
| Estrutura e molduras | Ferro Envelhecido | `#2A2E35` | Bordas de botões, divisórias da HUD, superfícies |
| Luz e texto principal | Pergaminho Pálido | `#E4DEC8` | Tipografia principal, números de dano base, contornos claros |
| Ameaça / foco do chefe | Carmesim de Alvo | `#D9383A` | Linha de mira, marcação no alvo, alertas críticos |
| DPS / impacto físico | Âmbar Forjado | `#E68A2E` | Críticos, barras de ataque, habilidades de dano direto |
| Cura / sustentação | Jade Espectral | `#38B27B` | Efeitos de curandeiro, regeneração, escudos vitais |
| Veneno / dano contínuo | Violeta Tóxico | `#8E44AD` | Acúmulos de veneno, corrosão, maldições |
| Imunidade / anulação | Prata Vítrea | `#8FA3B0` | Carapaças imunes, bloqueios, ricochete de veneno |

> A paleta antiga do GDD (`#1A1F2C`, `#F2B84B`, `#3FD18A`, `#E4584B`, `#9B5DE5`) **está superada**. Faça o mapeamento final e documente a troca.

### 6.3 Princípios de UI/UX para clicker tático
O cursor/foco do jogador ocupa o centro da atenção: a interface informa **sem exigir leitura longa** durante o frenesi de cliques.

**Anatomia da tela em 3 zonas**
- **Zona superior — Telemetria do Chefe:** barra de vida do inimigo, fase atual e o **Olho de Adaptação** (medidor visual de quanto o chefe já leu o estilo atual antes de mudar de tática ou invocar um mini-boss).
- **Zona central — Arena de Combate:** inimigo principal à direita (ou topo), formação/grupo do jogador à esquerda (ou base). É aqui que ocorrem as linhas de mira e as mudanças físicas.
- **Zona inferior — Painel de Ação e Upgrades:** botões grandes de evolução, habilidades ativas e status rápido do grupo, otimizados para cliques rápidos e leitura periférica.

**Regras de feedback visual imediato**
- **Telegraphing de troca de foco:** quando o inimigo decide punir seu ponto forte, uma **linha em Carmesim `#D9383A`** liga olhos/arma do chefe ao alvo focado, com **som metálico seco**.
- **Selos de imunidade na silhueta:** mini-boss imune a veneno recebe **textura em Prata Vítrea `#8FA3B0`** sobre o corpo, e as partículas de veneno **ricocheteiam** ao atingi-lo. Não basta um ícone pequeno sob a barra de vida.
- **Controle de poluição numérica:** agrupe dano repetitivo (ticks de veneno, cliques rápidos) em **números cumulativos próximos ao alvo**; reserve fontes maiores só para críticos e penalidades de adaptação.
- **Indicador de saturação de estratégia:** cada estilo (DPS, cura, veneno) tem um **anel ao redor do ícone**; conforme o jogador abusa da mecânica, o anel preenche em vermelho — avisando que o chefe está prestes a reagir.

### 6.4 Tipografia e iconografia
- **Títulos e nomes de chefes:** fonte serifada gravada em pedra/metal (**Cinzel** ou **Cormorant Garamond**) — peso épico e antigo.
- **Números de dano e UI:** sans-serif condensada e tabular (**Rajdhani** ou **Barlow Condensed**) — números não "tremem" ao mudar.
- **Ícones:** estilo **monolítico** (uma cor sólida sobre fundo escuro), formas geométricas distintas: **triângulo** = ataque/DPS, **cruz/folha** = cura, **gota/espiral** = veneno, **escudo hexagonal** = imunidade.

### 6.5 Moodboard e pesquisa de referência
Produza um **guia de busca de referências** em 4 blocos, com palavras-chave e o que observar em cada um (é o insumo para artistas e para você mesmo):

| Bloco | Palavras-chave | O que observar |
|---|---|---|
| Composição de tela e HUD | `idle rpg ui concept`, `clicker game interface art`, `mobile rpg battle layout`, `dark fantasy game hud` | Onde ficam botão de clique, barras de vida, espaço do inimigo e indicadores de status sem esconder a arte |
| Legibilidade de alvos e intenções | `enemy intent ui game`, `tactical rpg targeting ui`, `boss telegraph visual effects`, `status effect icons rpg` | Como o jogo mostra quem será atacado ou qual efeito está ativo sem depender de parágrafo |
| Inimigos e variantes adaptativas | `boss variants concept art`, `armored monster design`, `golem carapace concept art`, `dark fantasy creature silhouettes` | Como a silhueta muda (blindagem, olhos extras, símbolos, materiais) para indicar resistência/imunidade |
| Estilo visual e iluminação | `dark fantasy 2d game art`, `hand painted rpg background`, `stylized dark rpg characters`, `2d action rpg lighting` | Nível de detalhe do fundo vs. personagens (o fundo precisa ser mais calmo para o alvo se destacar) |

**Regra de organização:** separe referências de **ilustração/conceito** (clima, personagens) das de **UI/UX** (organização de tela, ícones). Misturar tudo num bolo só costuma gerar telas bonitas, mas difíceis de jogar. Entregue o moodboard como **lista com link, autor/fonte e a decisão de arte que sai de cada uma**.

### 6.6 Regras de não-UI
O que nunca pode entrar na tela: ruído, gradiente, borda, sombra dura. Cenário é atmosphere, não é interface.

---

# 7. LISTA DE ASSETS

Inventário **produzível**, com quantidade, formato e origem:

**7.1 Cenário modular** — tiles de chão/parede por zona, portais, escadas, props de cenário, variants.
**7.2 Props** — o que enche a tela e dá sensação de lugar (barris, caixotes, fogueiras, placas).
**7.3 Inimigos** — sprite por tipo, variações, frames de hit/death, elites, chefes (com sprites de mecânica especial).
**7.4 Interface** — botões, painéis, barras, ícones, abas, modal de recompensa offline, modal de evento, tela de prestígio, tela de conquistas, notificações.
**7.5 Itens interativos** — baú, altar, ticket, totem, portal.
**7.6 Tipografia** — arquivos e licenses (Cinzel/Cormorant, Rajdhani/Barlow Condensed, Nunito/Inter).
**7.7 Efeitos** — partículas, flash, tremer de tela, hitstop, brilho, marco de zona.
**7.8 Áudio** — lista com "nome do asset → o que ele substitui".

**7.9 Assets ESPECÍFICOS do sistema adaptativo** (não esqueça — são o diferencial visual):
| Asset | Especificação | Prioridade |
|---|---|---|
| Ícones de estilo (DPS/cura/veneno) | monolíticos, formas geométricas distintas (triângulo/cruz-gota) | essencial |
| Anel de saturação | anel ao redor do ícone de estilo, preenche em Carmesim | essencial |
| Olho de Adaptação | medidor central com fases visíveis | essencial |
| Linha de mira | conector Carmesim do chefe ao alvo, com fade-in | essencial |
| Selo de imunidade | escudo hexagonal Prata Vítrea sobre o alvo | essencial |
| Ricochete de veneno | partícula Violeta que rebate em Prata Vítrea | essencial |
| Placas modulares do chefe | 3+ placas que encaixam/retraem conforme o eixo lido | importante |
| Barra de telegrafia | janela de reação antes da punição | importante |
| Pranchas de concept art | vista frontal 3/4 + **silhueta preenchida em preto sólido** + callouts | importante |

**Formato por item:** `asset_id | tipo | resolução | frames | origem (desenhado / IA / asset store) | prioridade (essencial / pode esperar)`.
Marque explicitamente **o que é essencial para a primeira versão jogável** e **o que pode ser placeholder** (quadrado colorido, texto, barra).

---

# 8. CHEFE ADAPTATIVO E MINI-BOSSES (briefing de concept art)

> Este briefing traduz "Grimório Vivo & Aço Sombrio" em especificações concretas para concept artists. Cada personagem comunica sua função tática pela **silhueta, materialidade e sinais visuais**.

### 8.1 Diretrizes gerais (todos os personagens)
- **Técnica:** pintura digital estilizada, traços de nanquim pesados e irregulares nas bordas, sobre bases em Ardósia Abissal `#121417` e Ferro Envelhecido `#2A2E35`.
- **Iluminação:** direcional forte de cima/lateral, contraste nítido entre corpo e fundo, texto e contornos-chave em Pergaminho Pálido `#E4DEC8`.
- **Regra de cor:** corpos e cenários contidos, para que as cores de mecânica funcionem como leitura imediata.
- **Prancha obrigatória:** cada conceito contém vista frontal/3-4, **silhueta preenchida em preto sólido** e **callouts** (detalhes ampliados) dos pontos de adaptação visual.

### 8.2 Chefe final adaptativo — **O ARQUIVISTA DE CICATRIZES**
**Papel:** observa cada clique, cada cura e cada gota de veneno ao longo da run. Não apenas reage a um estilo: **reconfigura a própria postura e armadura** conforme o jogador insiste.

- **Forma base:** colosso encapuzado e esguio de proporções altas, mantos rasgados em Ferro Envelhecido, **torso vazado** onde flutua um **astrolábio de anéis metálicos**.
- **Cabeça:** **máscara-espelho rachada** com múltiplas lentes ópticas e fendas por onde escapa luz fraca.
- **Braços:** **quatro braços articulados** de comprimentos assimétricos — dois terminam em garras/lâminas longas, os outros manipulam runas e correntes.
- **Callout — O Olho de Leitura (peito):** grande olho mecânico-orgânico no núcleo. Quando o medidor de adaptação sobe, **o anel ao redor do olho gira e projeta uma linha em Carmesim até o sistema/personagem punido**.
- **Callout — Placas Modulares de Resposta:** encaixes na armadura onde surgem placas que imitam ou anulam o estilo do jogador — **espinhos/escudos em Âmbar** (lê alto DPS), **correntes de drenagem em Jade** (lê dependência de cura), **revestimento em Prata Vítrea** (lê acúmulo de veneno).
- **Callout — Ciclo de Mudança:** ao trocar de padrão tático, as placas **se retraem com som de engrenagem** e novas se encaixam, alterando levemente a silhueta.

### 8.3 Mini-boss 1 — **O QUEBRA-CADÊNCIA** (anti-DPS)
**Papel:** invocado quando o jogador concentra força em dano explosivo/rápido. Penaliza cadência e impacto direto, forçando variar o ritmo ou apoiar outras frentes.
- **Forma base:** bruto encouraçado, ombros largos, postura baixa, **fincado no chão como uma bigorna viva**.
- **Superfície:** placas espessas de Ferro Envelhecido rebitadas, com **frestas incandescentes em Âmbar** nas juntas.
- **Armamento:** dois **escudos-martelo frontais** que formam uma parede no modo defensivo/contra-ataque.
- **Sinais de mecânica:** **aura de pressão/contenção** — o peitoral pulsa em Âmbar e projeta ondas/marcas de bloqueio sobre o ritmo de ataque; **linhas de tensão em Carmesim** ligam os olhos/escudos ao indicador de DPS ou ao causador de dano principal.

### 8.4 Mini-boss 2 — **O SANGUESSUGA DE PRECE** (anti-cura)
**Papel:** surge quando a estratégia depende de cura, regeneração ou sustentação contínua. Mira o fluxo vital e pune quem deixa a sobrevivência na mão do curandeiro.
- **Forma base:** criatura esguia, encurvada, multi-articulada — predador de emboscada com manto esfarrapado e coluna alongada.
- **Detalhes:** **tubos, tendões ou correntes finas** que se estendem como raízes/tentáculos a partir do torso e ombros.
- **Sinais de mecânica:** **marca de foco no suporte** — marcador nítido em Carmesim sobre o ícone/posição do curandeiro, com linha de mira contínua; **drenagem e bloqueio** — efeitos em Jade puxados do lado da cura na direção do mini-boss (ou cortados/escurecidos quando a cura é bloqueada).

### 8.5 Mini-boss 3 — **O MONÓLITO VÍTREO** (anti-veneno)
**Papel:** enviado quando o jogador aposta em veneno, acúmulos tóxicos ou dano contínuo (DoT). Rejeita toxinas e obriga a mudar o tipo de dano.
- **Forma base:** **estátua-golem angular e cristalina**, prismas e placas sobrepostas com arestas cortantes, **sem partes moles expostas**.
- **Materialidade:** corpo dominado por **Prata Vítrea** sobre base escura, reflexos duros, facetas geométricas.
- **Sinais de mecânica:** **imunidade ao veneno** — partículas/acúmulos Violeta **não aderem nem espalham fumaça**; ricocheteiam com flashes em Prata Vítrea e surge um selo de imunidade; **postura inabalável** — pouca animação de recuo sob efeitos contínuos.

### 8.6 Quadro comparativo (para o moodboard)

| Personagem | Foco mecânico | Cor dominante do efeito | Gancho visual principal |
|---|---|---|---|
| Arquivista de Cicatrizes | Adaptação contínua ao estilo | Carmesim + placas variáveis | Olho/astrolábio central + placas que mudam de forma |
| Quebra-Cadência | Punição a alto DPS / ritmo agressivo | Âmbar + Carmesim | Silhueta blindada pesada + bloqueio/foco no DPS |
| Sanguessuga de Prece | Foco e pressão sobre cura/sustentação | Jade + Carmesim | Silhueta predatória + mira/drenagem no curandeiro |
| Monólito Vítreo | Imunidade a veneno / DoT | Prata Vítrea vs Violeta | Corpo prismático + veneno ricocheteando |

### 8.7 Roteiro de aparição
Escreva a **primeira aparição** de cada inimigo/chefe (6 comuns + 2 elites + 2 chefes = o catálogo completo, com atributos: HP base, recompensa base, velocidade de spawn, dificuldade, fraqueza; comportamento; animações; VFX; sons com intenção; lore de 1 linha). A primeira aparição é o momento mais importante do design.

---

# 9. IMPLEMENTAÇÃO TÉCNICA (Godot 4.8 + GDScript)

**Implemente de verdade.** Sem código de exemplo em prosa: escreva os arquivos.

**9.1 Estrutura de pastas proposta** (baseada na existente, sem quebrar):
```
scripts/
  autoload/   SaveSystem.gd  EconomyManager.gd  EventManager.gd  OfflineReward.gd  MissionManager.gd  AchievementManager.gd  NotificationManager.gd
  game/       Combat.gd  Enemy.gd  Boss.gd  PrestigeManager.gd  AdaptationManager.gd  EnemyVariant.gd
  ui/         HUD.gd  Upgrades.gd  Popups...
scenes/
  Main.tscn  Combat.tscn  HUD.tscn  Upgrades.tscn  ...
data/         balance_curves.gd  (ou .json — curvas em UM lugar só)
```

**9.2 Responsabilidades por sistema** — para cada um: **entrada, saída, quem chama, o que salva, o que falha**.
- `Combat` (dano, vida, recompensa, drop)
- `EconomyManager` (todo cálculo de ouro/dano/custo — **fonte única da verdade**, sem número mágico espalhado)
- **`AdaptationManager` (NOVO — coração do jogo):** coleta telemetria, mantém os 3 medidores de leitura, calcula o Olho de Adaptação, decide a troca de eixo, telegrafa, invoca o mini-boss correspondente, aplica a punição, gerencia cooldown de troca e decaimento. **API mínima:** `registrar_dano()`, `registrar_cura()`, `registrar_veneno()`, `nivel_de_leitura(eixo)`, `pode_trocar_eixo()`, `trocar_eixo()`, `resetar_leitura()`.
- `EnemyVariant` (variação adaptativa do inimigo: qual eixo está punido, modificadores, imunidades)
- `SaveSystem` (schema versionado, autosave, backup, migração de versão — **inclui o estado da leitura**)
- `EventManager`, `OfflineReward`, `MissionManager`, `PrestigeManager`, `Enemy`/`Boss` (máquina de estados), `HUD`/`Upgrades`/popups

**9.3 Schema de save** — **campo, tipo, padrão, quando é escrito**. Inclua `versao_do_save` e **como migrar** quando o schema mudar. Todos os campos numéricos com `default` seguro. Novos campos do sistema adaptativo (`leitura_dps`, `leitura_cura`, `leitura_veneno`, `olho_adaptacao`, `eixo_alvo`, `cooldown_troca`) entram com default seguro para não quebrar saves antigos.

**9.4 Fluxos** — **início** (carregar save → aplicar offline → mostrar popup → pronto), **vitória** (prestígio → reset → reapply → **leitura reiniciada**), **derrota** (softlock, save corrompido, clock rollback), **primeiro lançamento** (tutorial de 30 s).

**9.5 Balanceamento** — **todas as constantes em `data/`**, editáveis sem tocar em lógica. Documente cada constante (incluindo os limiares de leitura, decaimento e cooldowns).

**9.6 Qualidade** — compatibilidade Android (pause, resolução, orientação, armazenamento), Steam (achievements, cloud save), performance (60 FPS, memória, sem alocação por frame no loop), acessibilidade (escala de texto, daltonismo, sem dependência exclusiva de cor, redução de flash/shake).

**9.7 Testes** — unitários das funções puras (recompensa, custo, offline, prestígio, missões, **leitura e decaimento, escolha de eixo, nunca ficar sem estilo viável**) + integração (save/load round-trip, migração de schema). Use o framework que já existir no projeto ou o padrão do ecossistema Godot.

**9.8 Onde salvar os documentos** — `docs/plans/YYYY-MM-DD-<nome>.md`, seguindo o padrão do repositório.

---

# 10. ROTEIRO DE PRODUÇÃO

1. **Fundação técnica** — data-driven, schema de save versionado, testes.
2. **Protótipo jogável mínimo** — 1 zona, 1 inimigo, 1 upgrade, 1 evento.
3. **Loop completo** — missões, streak, chefes, prestígio.
4. **Sistema adaptativo (fase crítica, fazer antes da arte final)** — telemetria, medidores, telegrafo, punição, 1 mini-boss.
5. **Conteúdo** — zonas, inimigos, chefes, eventos, os 3 mini-bosses.
6. **Arte final** — sprites, UI, efeitos, pranchas de concept art.
7. **Áudio** — música, efeitos, ambiência, som de engrenagem/telegrafo.
8. **Balanceamento** — curvas, simulação de perfis, ajuste fino da leitura.
9. **Polimento** — onboarding, tutorial, settings, analytics.
10. **Plataforma** — Android, Steam, achievements, cloud save, página de loja.
11. **Lançamento** — build, QA, marketing, roadmap pós-lançamento.

Para cada fase: **entregável, dependências, o que está pronto quando ela termina, critério de "pronto"**. Marque o que é **paralelizável** (arte enquanto o código anda).

---

# 11. VERSÃO MÍNIMA JOGÁVEL

- **Essencial** (sem isso não é o jogo): lista com motivo.
- **Importante** (entra na 1ª iteração pública).
- **Depois** (pode esperar) — e o que fica como placeholder.
- **Fora de escopo** (decidido conscientemente).
- **Como testar a versão mínima** em 5 minutos**: roteiro de teste passo a passo.

Inclua uma **tabela de esforço** (Horas/Persona-dias) por item e o **número de dias até a primeira build pública**.

> **Escopo mínimo do sistema adaptativo:** 1 eixo de leitura (DPS), 1 telegrafo, 1 punição e 1 mini-boss (Quebra-Cadência) provam a mecânica. Os outros dois eixos entram na sequência.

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

Mínimo **16 AC**, cobrindo: clique, recompensa, upgrade persistido, offline, evento, missão, streak, chefe, prestígio, conquistas, save corrompido, performance (60 FPS), primeiro lançamento, **leitura do estilo**, **telegrafo da troca de foco**, **contramedida ativa com mini-boss**, **imunidade e contra-jogada (nunca travar o jogador)**.

---

# IMPORTANTE

Quero algo **bem feito, coeso e jogável de verdade** — não uma lista de ideias soltas. Quero um plano sólido **e** a implementação correspondente.

- **Se você puder criar ou estruturar diretamente assets, modelos, layout, lógica e sistemas, faça isso.** Não entregue só um relatório: entregue código rodando no repositório, cenas reais e sistemas testados.
- **Se não puder gerar um asset (sprite, áudio, fonte), entregue a especificação exata** (dimensão, frames, ângulo, tom, formato, nome de arquivo) e um **placeholder funcional** no lugar — nunca deixe um sistema quebrado por falta de arte.
- **Verifique o que você escreveu:** rode o jogo, rode os testes, confira o save abrindo e fechando. Um sistema que você não executou é um sistema não entregue.
- **Não quebre o que já funciona.** O MVP atual (clique, ouro, upgrade, save, offline, evento) precisa continuar funcionando depois de tudo isso.
- **Escopo é lei.** Se algo não couber, **liste como "Fase 2"** em vez de entregar pela metade.
- Escreva em **português do Brasil**. Fórmulas, código, nomes de arquivo e identificadores em inglês; texto de interface e documentação em português.
- **Ao final, entregue um resumo:** o que foi implementado, o que foi verificado (com evidência), o que ficou pendente e o que é o próximo passo de produção.

**Comece lendo o código e os documentos existentes (`docs/plans/`), depois produza o design das seções 1 a 8, implemente a seção 9, e só então escreva o roteiro (10) e o MVP (11).**
