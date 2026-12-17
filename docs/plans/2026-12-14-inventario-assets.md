# Inventário de Assets — "Grimório Vivo & Aço Sombrio"

> Fonte da verdade: `docs/plans/2026-12-14-brief-design-jogo-clicker.md` (seções 6 e 7).
> Este documento é o contrato entre o código e a arte. Todo asset que o jogo referenciar
> precisa existir aqui com `asset_id`, tipo, resolução, frames, origem e prioridade.
>
> **Regra do brief:** *"Se você não puder gerar um asset (sprite, áudio, fonte), entregue a
> especificação exata (dimensão, frames, ângulo, tom, formato, nome de arquivo) e um
> placeholder funcional no lugar — nunca deixe um sistema quebrado por falta de arte."*

---

## 1. Estado atual

Os placeholders **funcionais** abaixo já existem no repositório e são gerados por
`tools/gerar_assets.py` (Pillow 13, supersampling 4×). São silhuetas geométricas
legíveis, não arte final — mas **nenhum sistema fica quebrado por falta delas**.

Regenerar tudo:

```bash
python tools/gerar_assets.py
```

**Paleta funcional usada** (brief 6.2 — cores saturadas são EXCLUSIVAS da informação tática):

| Função | Nome | Hex |
|---|---|---|
| Fundo e sombras | Ardósia Abissal | `#121417` |
| Estrutura e molduras | Ferro Envelhecido | `#2A2E35` |
| Luz e texto principal | Pergaminho Pálido | `#E4DEC8` |
| Ameaça / foco do chefe | Carmesim de Alvo | `#D9383A` |
| DPS / impacto físico | Âmbar Forjado | `#E68A2E` |
| Cura / sustentação | Jade Espectral | `#38B27B` |
| Veneno / dano contínuo | Violeta Tóxico | `#8E44AD` |
| Imunidade / anulação | Prata Vítrea | `#8FA3B0` |

---

## 2. Assets já implementados (placeholder funcional, pronto para substituir)

Formato: `asset_id | tipo | resolução | frames | origem | prioridade`

### 2.1 Interface — sistema adaptativo (essencial)

| asset_id | tipo | resolução | frames | origem | prioridade | arquivo |
|---|---|---|---|---|---|---|
| `ui_icone_dps` | PNG RGBA | 128×128 | 1 | gerado (placeholder) | essencial | `assets/ui/icone_dps.png` |
| `ui_icone_cura` | PNG RGBA | 128×128 | 1 | gerado (placeholder) | essencial | `assets/ui/icone_cura.png` |
| `ui_icone_veneno` | PNG RGBA | 128×128 | 1 | gerado (placeholder) | essencial | `assets/ui/icone_veneno.png` |
| `ui_selo_imunidade` | PNG RGBA | 128×128 | 1 | gerado (placeholder) | essencial | `assets/ui/selo_imunidade.png` |
| `ui_anel_saturacao_vazio` | PNG RGBA | 128×128 | 1 | gerado (placeholder) | essencial | `assets/ui/anel_saturacao_vazio.png` |
| `ui_anel_saturacao_60` | PNG RGBA | 128×128 | 1 | gerado (placeholder) | essencial | `assets/ui/anel_saturacao_60.png` |
| `ui_anel_saturacao_cheio` | PNG RGBA | 128×128 | 1 | gerado (placeholder) | essencial | `assets/ui/anel_saturacao_cheio.png` |
| `ui_olho_adaptacao` | PNG RGBA | 160×160 | 1 | gerado (placeholder) | essencial | `assets/ui/olho_adaptacao.png` |
| `ui_linha_mira` | PNG RGBA | 512×16 | 1 | gerado (placeholder) | essencial | `assets/ui/linha_mira.png` |
| `ui_moldura_painel` | PNG RGBA | 256×128 | 1 | gerado (placeholder) | essencial | `assets/ui/moldura_painel.png` |

**Semântica de leitura (obrigatória na arte final):**
- `ui_icone_dps` — triângulo sólido âmbar (ataque/dano direto).
- `ui_icone_cura` — cruz sólida jade (regeneração/escudo).
- `ui_icone_veneno` — gota sólida violeta (stacks de DoT).
- `ui_selo_imunidade` — escudo **hexagonal** prata vítrea, aplicado **sobre a silhueta**
  (o brief 6.3 exige que a imunidade não seja só um ícone sob a barra de vida).
- `ui_anel_saturacao_*` — anel ao redor do ícone de estilo; o preenchimento em carmesim
  cresce conforme o chefe satura a leitura daquele eixo.
- `ui_olho_adaptacao` — medidor central; a íris em carmesim e os três arcos de fase
  (30% / 60% / 85%) precisam ser lidos em menos de 100 ms durante o frenesi de cliques.
- `ui_linha_mira` — conector carmesim do chefe ao alvo focado, **fade nas duas pontas**;
  acompanha o telegrafo da troca de eixo.

### 2.2 Cenário modular

| asset_id | tipo | resolução | frames | origem | prioridade | arquivo |
|---|---|---|---|---|---|---|
| `cen_chao_ardosia` | PNG RGBA tileable | 256×256 | 1 | gerado (placeholder) | essencial | `assets/cenario/chao_ardosia.png` |
| `cen_chao_ardosia_var2` | PNG RGBA tileable | 256×256 | 1 | gerado (placeholder) | essencial | `assets/cenario/chao_ardosia_var2.png` |
| `cen_parede_ferro` | PNG RGBA tileable | 256×256 | 1 | gerado (placeholder) | importante | `assets/cenario/parede_ferro.png` |

Tiles precisam ser **tileable** (sem costura visível) e de baixo contraste — nunca competem
com o personagem (brief 6.1).

### 2.3 Inimigos e chefes

| asset_id | tipo | resolução | frames | origem | prioridade | arquivo |
|---|---|---|---|---|---|---|
| `inim_blob` | PNG RGBA | 96×96 | 1 (hit/death pendentes) | gerado (placeholder) | essencial | `assets/inimigos/blob.png` |
| `inim_brutamontes` | PNG RGBA | 96×96 | 1 | gerado (placeholder) | essencial | `assets/inimigos/brutamontes.png` |
| `inim_elite` | PNG RGBA | 112×112 | 1 | gerado (placeholder) | importante | `assets/inimigos/elite.png` |
| `chefe_arquivista` | PNG RGBA | 256×256 | 1 | gerado (placeholder) | essencial | `assets/chefes/arquivista_de_cicatrizes.png` |
| `mini_quebra_cadencia` | PNG RGBA | 160×160 | 1 | gerado (placeholder) | essencial | `assets/chefes/quebra_cadencia.png` |
| `mini_sanguessuga_prece` | PNG RGBA | 160×160 | 1 | gerado (placeholder) | essencial | `assets/chefes/sanguessuga_de_prece.png` |
| `mini_monolito_vitreo` | PNG RGBA | 160×160 | 1 | gerado (placeholder) | essencial | `assets/chefes/monolito_vitreo.png` |

**Chave de leitura do chefe adaptativo:** `chefe_arquivista` carrega **três placas
verticais** — âmbar (DPS), jade (cura), violeta (veneno). A placa do eixo lido **avança
e ganha brilho**; as outras recuam. Essa é a informação que o jogador lê para decidir
a contra-jogada, e por isso o código precisa conseguir trocar a placa a qualquer momento.

---

## 3. Assets pendentes — especificação exata (arte final)

Nenhum destes bloqueia a versão mínima jogável. Cada um tem a especificação pronta para
quem for produzir (ou por IA) sem precisar inventar formato.

### 3.1 Sprites de animação de inimigos

| asset_id | tipo | resolução | frames | origem | prioridade |
|---|---|---|---|---|---|
| `anim_inim_hit` | PNG RGBA | 96×96 | 4 (hit flash) | desenhado / IA | importante |
| `anim_inim_death` | PNG RGBA | 96×96 | 6 | desenhado / IA | importante |
| `anim_inim_spawn` | PNG RGBA | 96×96 | 5 | desenhado / IA | importante |
| `anim_chefe_placas` | PNG RGBA | 256×256 | 3 (uma por eixo lido) | desenhado / IA | essencial |

### 3.2 Efeitos e partículas

| asset_id | tipo | resolução | frames | origem | prioridade |
|---|---|---|---|---|---|
| `fx_ricochete_veneno` | PNG RGBA | 32×32 | 8 | desenhado / IA | essencial |
| `fx_hit_sparks` | PNG RGBA | 48×48 | 10 | desenhado / IA | importante |
| `fx_anel_satura_pulse` | PNG RGBA | 160×160 | 8 | desenhado / IA | importante |
| `fx_flash_telegrafo` | PNG RGBA | 512×64 | 6 | desenhado / IA | importante |

O `fx_ricochete_veneno` é o par visual da `ui_selo_imunidade`: a partícula violeta
**rebate** na cor prata vítrea ao tocar o Monólito Vítreo. Sem ele, a imunidade é
invisível no frenesi de cliques.

### 3.3 Tipografia

| asset_id | arquivo | origem | licença | prioridade |
|---|---|---|---|---|
| `fonte_titulo` | `assets/fontes/Cinzel-Regular.ttf` | Google Fonts (OFL) | OFL 1.1 | essencial |
| `fonte_titulo_bold` | `assets/fontes/Cinzel-Bold.ttf` | Google Fonts (OFL) | OFL 1.1 | essencial |
| `fonte_numero` | `assets/fontes/Rajdhani-SemiBold.ttf` | Google Fonts (OFL) | OFL 1.1 | essencial |
| `fonte_corpo` | `assets/fontes/Inter-Regular.ttf` | Google Fonts (OFL) | OFL 1.1 | importante |

- Títulos e nomes de chefes: serifada gravada em pedra/metal (**Cinzel** ou **Cormorant Garamond**).
- Números de dano e UI: sans-serif condensada e tabular (**Rajdhani** ou **Barlow Condensed**) —
  os números **não podem tremer** ao mudar.
- Fallback atual enquanto as fontes não entram: `Serif` para títulos, `Sans-Serif` para números.
  O `project.godot` ainda não define tema de fonte — item da Onda 2.

### 3.4 Interface restante

| asset_id | tipo | resolução | frames | origem | prioridade |
|---|---|---|---|---|---|
| `ui_barra_vida_chefe` | NinePatch / StyleBox | 512×24 | 1 | desenhado | essencial |
| `ui_anel_olho_barra` | PNG RGBA | 64×64 | 1 | desenhado | essencial |
| `ui_modal_offline` | StyleBoxFlat | 480×320 | 1 | desenhado | importante |
| `ui_modal_evento` | StyleBoxFlat | 480×320 | 1 | desenhado | importante |
| `ui_abas` | PNG RGBA | 256×48 | 1 | desenhado | pode esperar |
| `ui_botao_padrao` | StyleBoxFlat | 220×80 | 3 (normal/hover/pressed) | desenhado | essencial |
| `ui_notificacao` | StyleBoxFlat | 320×72 | 1 | desenhado | pode esperar |

### 3.5 Áudio

Nenhum áudio existe. Especificação (caminho → descrição):

| asset_id | caminho | descrição | prioridade |
|---|---|---|---|
| `sfx_clique_impacto` | `assets/audio/sfx/clique_impacto.ogg` | impacto seco, pitch variando ±8% por clique | essencial |
| `sfx_clique_critico` | `assets/audio/sfx/clique_critico.ogg` | impacto mais grave + camada metálica | importante |
| `sfx_telegrafo_chefe` | `assets/audio/sfx/telegrafo_chefe.ogg` | **som metálico seco** do brief 6.3 — dispara ao cruzar o limiar | essencial |
| `sfx_invoca_miniboss` | `assets/audio/sfx/invoca_miniboss.ogg` | impacto grave + arrasto de corrente | essencial |
| `sfx_ricochete_imune` | `assets/audio/sfx/ricochete_imune.ogg` | som vítreo, "vidro que nega" | importante |
| `sfx_compra_upgrade` | `assets/audio/sfx/compra_upgrade.ogg` | engrenagem curta, ascendente | importante |
| `sfx_evento_inicia` | `assets/audio/sfx/evento_inicia.ogg` | badal grave de sinos de pedra | importante |
| `sfx_derrota_inimigo` | `assets/audio/sfx/derrota_inimigo.ogg` | ruído de pedra desabando | importante |
| `amb_arena` | `assets/audio/amb/arena.ogg` | loop de ambiente: pedra, brasa, correntes | importante |
| `mus_tema_tatico` | `assets/audio/mus/tema_tatico.ogg` | tema que entra quando o telegrafo dispara | pode esperar |

`sfx_telegrafo_chefe` é o asset de áudio mais importante do jogo inteiro: ele é a
metade sonora do sinal de "o chefe entendeu você".

### 3.6 Pranchas de concept art

| asset_id | tipo | resolução | frames | origem | prioridade |
|---|---|---|---|---|---|
| `concept_arquivista` | PNG RGBA | 2048×2048 | 1 | desenhado / IA | importante |
| `concept_arquivista_silhueta` | PNG RGBA | 2048×2048 | 1 | desenhado / IA | importante |
| `concept_quebra_cadencia` | PNG RGBA | 1024×1024 | 1 | desenhado / IA | importante |
| `concept_sanguessuga_prece` | PNG RGBA | 1024×1024 | 1 | desenhado / IA | importante |
| `concept_monolito_vitreo` | PNG RGBA | 1024×1024 | 1 | desenhado / IA | importante |

Cada prancha de chefe (brief 8.1) precisa de: **vista frontal 3/4**, **silhueta
preenchida em preto sólido** e **callouts** com a anatomia da mecânica
(qual placa abre, qual parte drena, qual área fica imune).

---

## 4. O que é essencial para a primeira versão jogável

**Já coberto (pronto):** ícones de estilo, anel de saturação, olho de adaptação, linha de
mira, selo de imunidade, moldura de painel, tiles de cenário, 3 inimigos, chefe final e
3 mini-bosses.

**Falta para o jogo rodar bonito, mas não quebra:** fontes, áudio, animações de hit/death,
efeitos de partícula, modais.

---

## 5. Regra de substituição

Todo asset placeholder tem **o mesmo `asset_id` e o mesmo caminho** do asset final.
Substituir é sobrescrever o arquivo PNG no mesmo diretório — **nenhuma alteração de
código é necessária**, desde que a resolução final seja idêntica. Se a resolução mudar,
atualize também esta tabela e o `ext_resource` correspondente na cena.
