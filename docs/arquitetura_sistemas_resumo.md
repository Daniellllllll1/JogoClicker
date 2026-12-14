# Resumo da Arquitetura de Sistemas — Jogo Clicker RPG

**Projeto:** Jogo cliker (Godot 4.8 + GDScript, Steam/PC)
**Data:** 14/12/2026
**Autor:** Back-end / Game Systems

---

## 1. Visão geral

A arquitetura segue o princípio de **responsabilidade única (SRP)** e separa claramente:

- **Back-end (lógica de jogo):** autoloads/singletons de domínio, cada um dono de um pedaço de estado e exposto apenas por métodos e sinais.
- **Front-end (UI/cenas):** nós de cena que apenas leem estado via getters/sinais e escrevem chamando métodos dos singletons.
- **Orquestração:** `Main.gd` deixa de ser um "God Object" e passa a conectar sinais dos singletons à UI.

---

## 2. Camadas e limites

```
Camada de Persistência (SaveSystem)
       ↑
Camada de Domínio (Economy, Combat, Enemy, Progression, Event, OfflineReward)
       ↑
Camada de Orquestração (Main.gd)
       ↑
Camada de Apresentação (HUD, Upgrades, CombatUI, EventBanner, OfflinePopup)
```

**Regra de ouro:** nenhuma cena UI modifica diretamente variáveis de um singleton. Toda mudança de estado passa por um método (ex: `EconomyManager.gastar_ouro(valor)`), que valida e emite sinal.

---

## 3. Singletons de domínio (autoloads)

| Singleton | Responsabilidade | Estado-chave | Sinais principais |
|---|---|---|---|
| `SaveSystem` | Persistência, versionamento, carga/atualização atômica | `save_version`, dados do jogo | `salvo`, `carregado` |
| `EconomyManager` | Fonte única de verdade de ouro e produção | `ouro`, `ouro_por_segundo` | `ouro_alterado(novo)`, `ouro_insuficiente` |
| `CombatSystem` | Vida do inimigo, dano, recompensa | `vida_atual`, `vida_maxima` | `dano_aplicado`, `inimigo_derrotado(recompensa)` |
| `EnemyManager` | Definições de inimigo (Resource), ondas, escalonamento | `inimigo_atual`, `onda` | `onda_alterada` |
| `ProgressionManager` | XP, nível do jogador, desbloqueios | `xp`, `nivel` | `nivel_alterado(novo)` |
| `EventManager` | Eventos temporários, bônus | `evento_ativo`, `multiplicador` | `evento_iniciado`, `evento_encerrado`, `multiplicador_alterado` |
| `OfflineRewardManager` | Recompensa offline baseada em stats reais | `timestamp_saida` | `recompensa_offline_calculada(valor, tempo_formatado)` |

---

## 4. Interface Back-end ↔ Front-end

**Back-end expõe:**
- Métodos de ação (`ganhar_ouro`, `gastar_ouro`, `aplicar_dano`, `comprar_upgrade`).
- Getters para leitura de estado.
- Sinais para notificar mudanças.

**Front-end faz:**
- Conecta aos sinais em `_ready()`.
- Atualiza labels/barras ao receber sinais.
- Chama métodos dos singletons em resposta a input do usuário.

**Exemplo de fluxo de clique:**
```
Usuário clica → HUD emite ataque_pressionado
  → Main chama CombatSystem.aplicar_dano(dano)
    → CombatSystem emite inimigo_derrotado(recompensa)
      → Main chama EconomyManager.ganhar_ouro(recompensa)
        → EconomyManager emite ouro_alterado(novo_valor)
          → HUD atualiza LabelOuro
```

---

## 5. Persistência

- Save em `user://save.json`.
- Campo `save_version` obrigatório para migração futura.
- Validação de tipos e ranges ao carregar.
- Gravação atômica (arquivo temporário + rename) para evitar corrupção.
- Nenhum segredo/credencial no save.

---

## 6. Próximos passos (cenas .tscn a criar)

| Cena | Tipo raiz | Nós principais | Script |
|---|---|---|---|
| `Main.tscn` | Node2D | HUD, CombatUI, OfflineRewardPopup, EventBanner, UpgradesPanel | Main.gd |
| `HUD.tscn` | Control | LabelOuro, LabelNivel, LabelOuroPS, BotaoAtaque, BarraVidaInimigo | HUD.gd |
| `CombatUI.tscn` | Node2D/Control | SpriteInimigo, LabelNomeInimigo, ProgressBarVida, LabelRecompensa | CombatUI.gd |
| `Upgrades.tscn` | WindowDialog/Control | Labels de custo e nível, Botões de comprar | Upgrades.gd |
| `OfflineRewardPopup.tscn` | WindowDialog | LabelTempoOffline, LabelRecompensa, BotaoReceber | OfflineReward.gd |
| `EventBanner.tscn` | Control | LabelEvento, ProgressBarTempo, LabelMultiplicador | EventManager.gd |
| `MainMenu.tscn` | Control | BotaoNovoJogo, BotaoContinuar, BotaoOpcoes, BotaoSair | MainMenu.gd |

---

## 7. Princípios de design aplicados

- **SRP:** cada singleton faz uma coisa e faz bem.
- **Single source of truth:** `EconomyManager` é o dono do ouro; `SaveSystem` apenas persiste.
- **Reatividade via sinais:** UI não faz polling de estado.
- **Data-driven:** inimigos, upgrades e eventos devem ser `Resource` para balanceamento sem código.
- **Godot 4.8:** tipagem estática, `@onready`, `class_name` para autoloads, `user://` para saves.