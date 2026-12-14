# GDD — MVP: Jogo Cliker (RPG Clicker Incremental)

**Data:** 2026-12-14  
**Plataforma:** PC (Steam) foco, Android depois  
**Engine:** Godot 4.8 + GDScript  
**Objetivo:** "fazendo a pessoa ficar o dia todo pensando no jogo" — progressão contínua e eventos que incentivem retorno  
**Autor:** Designer / Game Designer

---

## 1. Pitch (uma frase)

RPG clicker incremental onde o jogador clica para derrotar inimigos, ganha ouro, compra upgrades de dano e renda passiva, e retorna ao longo do dia por eventos, recompensas offline e missões diárias.

---

## 2. Core Loop

```
Ação → Feedback → Recompensa → Repetir
  ↓         ↓         ↓           ↓
Clique   Dano no   Ouro por    Ouro compra
         inimigo   derrota e   upgrades
                                  (dano clique /
                                   ouro por segundo)
```

- **Ação:** clicar no botão de Ataque (HUD) ou esperar o ouro passivo (`ouro_por_segundo` a cada 1 s em `Main._process`).
- **Feedback:** dano aplicado ao inimigo (`Combat.aplicar_dano`); vida reduz; número flutuante (floating text); inimigo morre.
- **Recompensa:** ouro por derrota (`Combat.obter_recompensa`) + ouro passivo acumulado.
- **Repetição:** inimigo reinicia com mais vida; ouro compra upgrades; dano e renda crescem; loop recomeça.

---

## 3. Mecânicas do MVP

### Combate e progressão (scripts existentes)
- `Combat.gd`: vida do inimigo, dano aplicado, recompensa por derrota, cálculo de nível.
- `Upgrades.gd`: dois upgrades — ouro por segundo e dano de clique — com custo `base × pow(1.5, nível)`.
- `Main.gd`: loop principal, acumulação de ouro/s, conexão entre HUD, Combate, Upgrades e save.
- `SaveSystem.gd`: persistência JSON em `user://save.json` (ouro, nível, ouro_por_segundo, timestamp_saida).

### Retenção (já implementado)
- `EventManager.gd`: evento de 5 min de 2x produção a cada 30 min.
- `OfflineReward.gd`: recompensa offline de até 24 h a 80% de eficiência.

### Retenção (a implementar no MVP)
1. **Missões diárias** — 3 objetivos que resetam às 00:00 (ex: derrote 5 inimigos, clique 50 vezes, ganhe 1.000 ouro passivo).
2. **Login streak** — bônus crescente por entrada em dias consecutivos (até 7 dias).
3. **Prestígio / Renascimento** — resetar progresso em troca de Almas (moeda permanente com multiplicador de ouro).
4. **Notificações** — aviso de evento prestes a começar e recompensa offline perto do teto (Android push / aviso Steam).
5. **Eventos variados** — Inimigo Chefe, Caixa do Tesouro, Duplo Ouro (gatilho aleatório ponderado, além do fixo de 30 min).
6. **Conquistas** — metas de curto/médio/longo prazo.

---

## 4. Curva de progressão (exemplo ilustrativo MVP)

Princípio: escala exponencial moderada alinhada — vida, recompensa e custos crescem na mesma ordem de grandeza. Tempo de mata entre 10 e 60 cliques na curva inicial.

| Inimigo | Vida (≈) | Recompensa (≈) | Cliques com dano 1 |
|---------|----------|----------------|--------------------|
| 1 | 10 | 5 | 10 |
| 5 | 24 | 14 | 24 |
| 10 | 75 | 53 | 75 |
| 15 | 221 | 197 | 221 |
| 20 | 657 | 731 | 657 |

**Fórmulas sugeridas (GDScript):**
- Vida: `10 * pow(1.25, inimigo_numero - 1)` → arredondado para int
- Recompensa base: `5 * pow(1.3, inimigo_numero - 1)`
- Custo Ouro/s: `10 * pow(1.5, nivel_ops)`
- Custo Dano de clique: `15 * pow(1.5, nivel_dano)`
- Ouro/s por nível: +1,0 por compra
- Dano por clique: +1 por compra
- Evento 2x se aplica a ouro/s e dano de clique durante os 5 min

---

## 5. Identidade visual

**Emoção alvo (arousal-valence):** satisfação + antecipação ao jogar (média-alta arousal, valência positiva); calma + confiança nos momentos ociosos e offline (baixa arousal, valência positiva). Nunca ansiedade ou punição por ausência.

**Paleta de cores:**

| Função | Hex | Uso |
|--------|-----|-----|
| Fundo principal | `#1A1F2C` | Azul-escarro profundo (não cansa em sessões longas) |
| Painéis UI | `#2A3444` | Slate mais claro, hierarquia de profundidade |
| Ouro / destaque | `#F2B84B` | Âmbar — moeda, botões principais, números de ganho |
| Positivo / ganho | `#3FD18A` | Verde esmeralda — ouro ganho, conquistas |
| Dano / inimigo | `#E4584B` | Vermelho queimado — dano aplicado, vida baixa |
| Magia / prestígio | `#9B5DE5` | Roxo — Almas, eventos especiais, renascimento |
| Texto principal | `#E8EEF7` | Quase branco suave |
| Texto secundário | `#8EA0B4` | Labels secundários, dicas |

**Tipografia:**
- Display (títulos, números grandes, dano crítico): *MedievalSharp* ou *Rubik Gemstones* (fantasia legível); alternativa retro: *Press Start 2P*.
- UI / corpo (botões, labels, menus): *Nunito* ou *Inter*.
- Números de ouro e dano: fonte monoespaçada/tabular (*Share Tech Mono*) para não pular ao mudar.

**Estilo e feedback:**
- Sprites 2D simples de inimigos de fantasia (slime, esqueleto, orc, dragão) com silhuetas claras.
- Números flutuantes (floating combat text) ao clicar.
- Screenshake leve (0.05–0.1 s) em clique e dano crítico.
- Botões com hover (scale 1.05) e pressionado (scale 0.95).
- Barra de progresso com preenchimento âmbar (`#F2B84B`) para vida do inimigo e marcos.
- Design tokens: espaçamento em grade de 4 px (4, 8, 12, 16, 24, 32, 48), border-radius 8 px (painéis) / 4 px (botões pequenos), sombra `#00000033` (2 px 4 px), transições 0.15–0.25 s ease-out.

---

## 6. Como o jogo incentiva retorno ao longo do dia

1. Evento recorrente a cada 30 min (5 min de 2x) — aviso 1 min antes.
2. Teto de recompensa offline de 24 h — após isso a produção para de acumular.
3. Missões diárias resetando à 00:00 — motivo para entrar pelo menos uma vez por dia.
4. Login streak — bônus que cresce até 7 dias; jogador não quer perder a sequência.
5. Notificações push (Android) / aviso Steam — evento, recompensa offline, missão diária.
6. Prestígio de longo prazo — meta de renascimento que leva dias/semanas.
7. Conquistas — metas específicas que dão motivos para voltar.

---

## 7. Critérios de aceite do MVP (AC)

- **AC-001:** Clique aplica dano, inimigo morre e gera ouro.
  - Scenario: jogo aberto; Action: clicar ataque; Expected: vida reduz e ouro aumenta; Verification: jogar 1 minuto.
- **AC-002:** Compra de upgrade persiste entre sessões, incluindo dano de clique.
  - Scenario: comprar dano e fechar; Action: reabrir jogo; Expected: dano de clique mantido; Verification: SaveSystem carrega dano_clique.
- **AC-003:** Evento de 2x dura 5 min a cada 30 min.
  - Scenario: jogo aberto; Action: esperar ciclo; Expected: multiplicador ativo por 5 min; Verification: EventManager sinais.
- **AC-004:** Recompensa offline limitada a 24 h a 80%.
  - Scenario: fechar por 30 h; Action: reabrir; Expected: recompensa equivale a 24 h, não 30 h; Verification: OfflineReward.calcular_recompensa.
- **AC-005:** Identidade visual aplicada (cores da paleta e tipografia definidas).
  - Scenario: tela principal; Action: observar HUD e botões; Expected: cores `#1A1F2C`, `#F2B84B`, etc.; Verification: inspeção visual.

## 8. Definition of Done

- [ ] Loop combate → ouro → upgrade funcional e sem bugs de save (incluindo dano_clique persistente).
- [ ] Curva de progressão testada (10–60 cliques por inimigo na curva inicial).
- [ ] Evento de 30 min e offline de 24 h funcionando com notificações de aviso.
- [ ] Estilo visual aplicado (cores, tipografia, feedback de clique, números flutuantes).
- [ ] Build exportável para Windows (Steam) rodando em 60 FPS estável.
