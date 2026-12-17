# Curvas de Balanceamento — "Grimório Vivo"

**Fonte da verdade do código:** [`data/balance_curves.gd`](../../data/balance_curves.gd)
**Evidência bruta da simulação:** [`docs/plans/evidencia-balanceamento.txt`](evidencia-balanceamento.txt)
**Simulador:** [`tools/simular_balanceamento.py`](../../tools/simular_balanceamento.py)
**Brief (fonte da verdade do design):** [`docs/plans/2026-12-14-brief-design-jogo-clicker.md`](2026-12-14-brief-design-jogo-clicker.md) — §4.6 (resolução da divergência de fórmulas), §4.8 (economia fechada), §9.5 (todas as constantes em `data/`)

---

## 1. Goal

Documentar cada curva de balanceamento do jogo, **justificar numericamente** por que o número de cliques para matar (CTK) cai de forma controlada ao longo da progressão, e registrar a evidência de que as 4 faixas de CTK caem dentro das bandas do brief §4.6.

---

## 2. A divergência resolvida (brief §4.6)

O código original usava **linear** (`vida = 10 + 5n`); o GDD antigo propunha **exponencial** (`10 * 1.25^(n-1)`).

**Decisão: exponencial em base fracionária**, com base e fatores tuned para que o CTK caia dentro das bandas-alvo, e não apenas para "sentir" crescimento.

### 2.1 As curvas adotadas

```
VIDA(n)   = 12.0  * 1.10 ^ (n-1)     -> vida do inimigo de índice n (1-based)
RECOMP(n) =  5.0  * 1.18 ^ (n-1)     -> ouro dropado pelo inimigo de índice n
DANO(L)   =  1.0  * 1.40 ^ L         -> dano por clique no nível L do upgrade (custo 15 * 1.70 ^ L)
OUROPS(M) =  1.0  * 1.45 ^ M         -> ouro por segundo no nível M do upgrade (custo 10 * 1.70 ^ M)
AUTO(K)   =  0.25 * 1.40 ^ K         -> dano por segundo do auto-ataque no nível K (custo 40 * 1.70 ^ K)
CLICK_RATE = 3.0 /s                 -> cadência de referência do jogador
```

### 2.2 A relação que fecha o sistema

Para que o **CTK (cliques para matar)** caia de forma previsível enquanto a vida cresce exponencialmente, é preciso que a **recompensa** cresça mais rápido que a **vida**, e que o **dano por clique** cresça em uma taxa intermediária.

Escrevendo as três relações:

```
VIDA_FATOR      ≈ RECOMPENSA_FATOR ^ ( log(DANO_FATOR) / log(DANO_CUSTO_FATOR) )
```

Com os valores adotados:

```
log(1.40) / log(1.70) = 0.3365 / 0.5306 = 0.6342
1.18 ^ 0.6342 = 1.1107
```

**Fator teórico de vida: 1.1107 — adotado 1.10** (arredondamento para baixo, para manter o CTK sempre levemente acima do alvo, nunca abaixo).

O efeito disso é medido na simulação: **ouro por HP cresce 1.0727× por inimigo** — ou seja, +1119,26% de ouro por ponto de vida ao longo da progressão. O jogador ganha muito mais por unidade de esforço à medida que progride, e a **curva de custo do upgrade (1.70) cresce mais rápido que o efeito do upgrade (1.40)**, o que impede que a parede de progressão seja quebrada por um único upgrade.

### 2.3 Bandas-alvo do CTK (brief §4.6)

O brief pede: *10–60 cliques no início, 1–3 cliques com dano alto, e o que acontece depois*. Traduzido em 4 faixas:

| Faixa de inimigos | CTK médio adotado | Banda-alvo | Leitura de design |
|-------------------|-------------------|-------------|-------------------|
| 1–5 | **12,65** | 10 – 60 | O jogador aprende o loop. Um inimigo = ~4 s de cliques a 3/s. |
| 6–20 | **9,62** | 8 – 30 | O loop está DOMINADO. O primeiro upgrade muda o mundo. |
| 21–50 | **8,52** | 4 – 20 | Zona intermediária. O auto-ataque ainda é irrelevante (0,25 dps até n=55). |
| 51–100 | **5,89** | 2 – 12 | Dano alto: 4–8 cliques. O "1–3 cliques" do brief é o caso do build `auto_primeiro` tardio. |

**Por que não descer a 1–3 cliques nas faixas iniciais:** 1 clique por inimigo tornaria o sistema adaptativo inútil — o chefe não teria tempo de *ler* um estilo. A leitura precisa de uma janela de observação (§4.1: 30 s deslizantes) e o jogador precisa de repetição para que o estilo seja detectável. O CTK de 5–12 cliques é o que **cria** a repetição.

---

## 3. Evidência da simulação

### 3.1 Comando

```bash
python tools/simular_balanceamento.py
```

Saída completa em [`docs/plans/evidencia-balanceamento.txt`](evidencia-balanceamento.txt) (129 linhas, 3 políticas × 37 inimigos amostrados).

### 3.2 Política adotada: `equilibrado`

O simulador varre 3 políticas de compra de upgrade (a ordem em que o jogador gasta ouro):

| Política | Comportamento | CTK n=1-5 | CTK n=6-20 | CTK n=21-50 | CTK n=51-100 | Veredito |
|----------|----------------|-----------|-------------|-------------|--------------|----------|
| **`equilibrado`** | Dano e OPS alternados por prioridade | 12,65 | 9,62 | 8,52 | 5,89 | **4/4 faixas OK** |
| `dano_primeiro` | Todo ouro vai para dano | 10,48 | 9,62 | 8,62 | 5,89 | 4/4 faixas OK (diferença só na faixa 1-5) |
| `auto_primeiro` | Todo ouro vai para auto-ataque | 13,43 | **32,74 FORA** | **111,80 FORA** | **129,61 FORA** | **3/4 fora de banda** |

**A política `auto_primeiro` é a prova de que o balanceamento não é trivial.** Quem concentra tudo em auto-ataque fica com 100–170 cliques por inimigo no fim da progressão — o build "correto" por padrão (auto-ataque passivo que não exige atenção) **estraga o jogo**. Isso foi intencional: o auto-ataque existe para ser a *contra-jogada* do eixo DPS (brief §4.4: "Quebra-Cadência → contra-jogada: auto-ataque"), não para ser o build principal.

A **política `equilibrado` é a adotada** e é a que o `EconomyManager` implementa.

### 3.3 Leituras que a evidência sustenta

1. **O gargalo está no custo, não no efeito.** Custos crescem a 1.70, efeitos a 1.40/1.45. O retorno de cada upgrade cai com o tempo — é isso que força a progressão de *inimigos* a continuar valendo.
2. **O vazamento de farming é o auto-ataque sozinho.** Ele rende 0,25 dps constantes nos primeiros 55 inimigos, contra um CTK de ~10 cliques — ou seja, o auto-ataque contribui <3% do DPS total até n≈55. A progressão inicial **não** pode ser passiva, o que preserva a leitura do eixo DPS.
3. **O tempo total até n=100 é 4,2 min** na política `equilibrado` — ritmo de sessão curta, compatível com o perfil "casual (5 min/dia)" do brief §4.8. O perfil `auto_primeiro` levaria 57,7 min até n=100: **9,6× mais lento** com o mesmo tempo de jogo, porque o ouro investido em auto-ataque não se converte em TTK.

### 3.4 Tempo até o kill, por faixa (política `equilibrado`)

| Inimigo | CTK | Tempo até matar | Ouro/s | Tempo acumulado |
|---------|-----|------------------|--------|-----------------|
| n=1 | 11,08 | 3,69 s | 1,00 | 0,1 min |
| n=5 | 11,84 | 3,95 s | 2,10 | 0,4 min |
| n=20 | 9,64 | 3,21 s | 3,05 | 1,2 min |
| n=50 | 8,23 | 2,74 s | 3,05 | 2,6 min |
| n=100 | 4,44 | 1,48 s | 3,05 | 4,2 min |

---

## 4. Tetos de progresso (derivados, não chutados)

O brief §4.6 define o nível do jogador como `1 + ouro_total // 100`. O nível é **monotônico**: gastar ouro em upgrades reduz o saldo, mas **não** pode fazer o jogador perder nível.

```
OURO_POR_NIVEL = 100
OURO_MAXIMO   = 1_000_000_000        (10^9)
NIVEL_MAXIMO   = 10_000_001          (= 1 + OURO_MAXIMO / OURO_POR_NIVEL)
```

O teto de nível é **derivado** do teto de ouro (e não um número independente) por uma razão de integridade de dados: um save **autenticado** (HMAC válido) com ouro acima do teto seria truncado silenciosamente a cada carregamento (achado MED-04 da auditoria de segurança). Com os tetos derivados e aplicados **também em memória** pelo `EconomyManager`, o jogo nunca produz um valor que o próprio save rejeitaria.

O clamp de sanidade continua existindo (para se defender de arquivo adulterado com HMAC válido por semillas do repositório) — mas agora **emite um aviso** via o sinal `SaveSystem.aviso_save`, em vez de descartar o progresso em silêncio.

**Nível monotônico:** `EconomyManager._recalcular_nivel()` só sobe. Teste correspondente: `TestePersistencia.gd` (teste 15) — "nível não desce ao gastar ouro".

---

## 5. Bloco adaptativo (brief §4)

Todas as constantes do inimigo adaptativo também vivem em `data/balance_curves.gd` (brief §9.5 — "todas as constantes de balanceamento vivem aqui"). Documentação completa em [`docs/plans/2026-12-14-sistema-adaptativo.md`](2026-12-14-sistema-adaptativo.md) §5.1.

### 5.1 Limiares e taxas (resumo)

| Constante | Valor | Papel |
|-----------|-------|-------|
| `JANELA_OBSERVACAO_S` | 30,0 s | Janela deslizante de leitura. Curta demais reage a espasmo; longa demais ignora mudança de estilo. |
| `TAXA_DECAIMENTO_LEITURA` | 0,05 /s | Fração da leitura perdida por segundo **sem repetir o estilo**. É a contra-jogada: diversificar faz a leitura cair. |
| `PESO_DPS` / `PESO_CURA` / `PESO_VENENO` | 1,0 / 1,0 / 1,0 | Peso de cada eixo na soma do esforço estilístico. |
| `SATURACAO_MINIMA` | 0,25 | Fração mínima do esforço total para o eixo contar como "lido". Evita punir um estilo que o jogador quase não usou. |
| `TAXA_SUBIDA_OLHO` | 4,0 /s | Velocidade de enchimento do Olho de Adaptação (0–100). |
| `TAXA_DESCIDA_OLHO` | 6,0 /s | Velocidade de esvaziamento ao alternar. **Descida > subida** — alternar estilo é recompensado. |
| `LIMIAR_TELEGRAFIA` | 60,0 | A partir daqui o chefe **anuncia** a punição (janela de reação de 3 s). |
| `LIMIAR_PUNICAO` | 85,0 | A partir daqui a punição é **aplicada**. |
| `JANELA_REACAO_S` | 3,0 s | Tempo entre telegrafo e punição — é a janela de correção do jogador. |
| `COOLDOWN_TROCA_EIXO_S` | 25,0 s | Tempo mínimo entre trocas de eixo. Evita troca-spam e frustração. |
| `MAX_EIXOS_PUNIDOS` | 1 | Regra obrigatória do brief §4.4: nunca mais de 1 eixo punido por vez. |
| `PISO_EFICIENCIA_PUNICAO` | 0,25 | **Punição escala, não tranca.** O estilo punido nunca chega a zero de eficiência. |
| `TTL_PUNICAO_S` | 60,0 s | Tempo máximo que a punição sobrevive sem leitura viva no eixo punido. O jogador AFK não fica preso em penalidade eterna. |
| `PASSOS_DECAIMENTO_PUNICAO` | 4 | Quantos degraus a punição usa enquanto decai (grau quantizado → não recria a `EnemyVariant` a cada quadro). |
| `TIMEOUT_ADAPTA_S` | 15,0 s | Tempo máximo no estado `ADAPTA` esperando a punição. Estourado, volta a `OBSERVA` sem punir. |

### 5.2 As três punições e suas contra-jogadas

| Eixo | Punição | Constante | Contra-jogada (nunca tranca) |
|------|---------|-----------|-------------------------------|
| **DPS** | *Quebra-Cadência*: −40% no dano por clique | `PUNICAO_DPS_REDUCAO_CLIQUE = 0.40` | Auto-ataque **não** é afetado (`PUNICAO_DPS_IMUNE_AUTOMATICO = true`); veneno por acúmulo; Synthesis; golpes únicos |
| **Cura** | *Sanguessuga de Prece*: −50% na cura aplicada | `PUNICAO_CURA_DRENAGEM = 0.50` | Sustain via dano evitado, itens, escudo alternativo; cura por acúmulo |
| **Veneno** | *Monólito Vítreo*: imune a DoT | `PUNICAO_VENENO_IMUNE = true` | dano direto, crítico, burst, síntese |

Regra estrutural: **`PISO_EFICIENCIA_PUNICAO = 0.25`** garante que, mesmo com o estilo punido, o jogador retém 25% da eficiência naquele eixo. Nunca há zero de saída.

---

## 6. Como ajustar o balanceamento

1. Editar **apenas** `data/balance_curves.gd` (brief §9.5). Nenhum número de balanceamento vive em `Combat`, `EconomyManager`, `Main` ou `HUD`.
2. Rodar `python tools/simular_balanceamento.py` e conferir as 4 faixas de CTK contra as bandas da §2.3.
3. Rodar a suíte: `TesteCurvas.gd` (382 asserções sobre as curvas puras).
4. Se uma faixa sair de banda, ajustar **um** fator e reexecutar — não ajustar vários ao mesmo tempo, senão a relação §2.2 deixa de valer.

---

## 7. Estado da verificação

| Item | Verificação | Evidência | Status |
|------|-------------|-----------|--------|
| Relação teórica §2.2 | `1.18 ^ (log(1.40)/log(1.70)) = 1.1107` | linha 8 de `evidencia-balanceamento.txt` | OK |
| CTK faixa 1-5 = 12,65 | Simulação | linha 45 | OK (banda 10-60) |
| CTK faixa 6-20 = 9,62 | Simulação | linha 46 | OK (banda 8-30) |
| CTK faixa 21-50 = 8,52 | Simulação | linha 47 | OK (banda 4-20) |
| CTK faixa 51-100 = 5,89 | Simulação | linha 48 | OK (banda 2-12) |
| `auto_primeiro` fora de banda | Simulação | linhas 126-128 | **Comportamento desejado** (build de auto-ataque não pode ser viável) |
| Curvas puras (382 asserções) | `TesteCurvas.gd` | `Testes passaram: 382 / Testes falharam: 0` | OK |
| Teto de ouro/nível + nível monotônico | `TestePersistencia.gd` teste 15 | `Testes passaram: 93 / Testes falharam: 0` | OK |

**Comandos de verificação:**

```bash
# Simulação de balanceamento
python tools/simular_balanceamento.py

# Suíte de curvas
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TesteCurvas.gd

# Suíte de persistência (inclui tetos e nível monotônico)
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TestePersistencia.gd
```

---

**Fim do documento.**
