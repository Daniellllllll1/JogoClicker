# Plano de implementação — Economia centralizada (EconomyManager)

## Goal
Criar um singleton `EconomyManager` como fonte única de verdade para ouro, ouro_por_segundo, dano_clique, nivel e custos de upgrade, delegando persistência ao `SaveSystem` existente, e integrá-lo em `Main.gd` e `Upgrades.gd` sem quebrar sinais existentes.

## Architecture
- `scripts/autoload/EconomyManager.gd`: novo autoload (`class_name EconomyManager`) com estado privado e apenas getters como acesso leitura. Expõe `ganhar_ouro`, `gastar_ouro`, `comprar_upgrade_ops`, `comprar_upgrade_dano` e os sinais `ouro_alterado`, `nivel_alterado`, `ouro_por_segundo_alterado`, `dano_clique_alterado`. Não salva/carrega disco; recebe o estado via `carregar_do_salve()` injetado por `Main.gd`.
- `scripts/Main.gd`: remove estado duplicado (`ouro`, `nivel`, `ouro_por_segundo`, `dano_clique`). `_ready` injeta o save no `EconomyManager` e conecta seus sinais ao HUD. `_process` e ataque usam getters + `ganhar_ouro`. `_notification(WMCloseRequest)` lê do `EconomyManager` e grava no `SaveSystem`.
- `scripts/ui/Upgrades.gd`: remove estado local e acesso direto a `SaveSystem`. Compra upgrades via `EconomyManager.comprar_upgrade_ops()` / `comprar_upgrade_dano()`. Mantém sinal `upgrade_comprado`. `atualizar_display()` lê do `EconomyManager`.

## Tech Stack
Godot 4.8, GDScript com tipagem estática.

## Responsáveis
- Humano: define objetivo, aprova plano e AC.
- Agente: escreve código, testes manuais descritos, commita.

## Tarefas
1. Criar `scripts/autoload/EconomyManager.gd` com estado, getters, métodos e sinais. (Arquivo novo)
2. Registrar `EconomyManager` como autoload em `project.godot`. (Edição)
3. Refatorar `scripts/Main.gd`: remover estado duplicado, conectar sinais do EconomyManager ao HUD, salvar via EconomyManager no WMCloseRequest. (Edição)
4. Refatorar `scripts/ui/Upgrades.gd`: comprar via EconomyManager, atualizar_display lendo do EconomyManager, manter `upgrade_comprado`. (Edição)
5. Verificar: ganhar_ouro aumenta ouro e emite sinal; gastar_ouro retorna false se insuficiente; comprar upgrades desconta ouro e aumenta atributos. (Verificação manual/revisão de código)

## Critérios de aceite globais (AC)
- AC-001: `EconomyManager` está registrado como autoload em `project.godot` (caminho `res://scripts/autoload/EconomyManager.gd`, nome `EconomyManager`).
- AC-002: `SaveSystem` permanece como autoload e continua responsável por persistência (salvar/carregar arquivo).
- AC-003: `EconomyManager` expõe `ganhar_ouro(valor: int)`, `gastar_ouro(valor: int) -> bool`, `comprar_upgrade_ops()`, `comprar_upgrade_dano()` e os quatro sinais listados.
- AC-004: `Main.gd` não declara mais `ouro`, `nivel`, `ouro_por_segundo`, `dano_clique` como variáveis próprias.
- AC-005: `Upgrades.gd` não modifica `SaveSystem.ouro` diretamente nem mantém variáveis locais de `ouro_por_segundo`/`dano_clique`.
- AC-006: Sinais existentes preservados: `upgrade_comprado` (Upgrades) e `ataque_pressionado` (HUD).
- AC-007: GDScript com tipagem estática e comentários em português.
- AC-008: Teste comportamental: `ganhar_ouro` aumenta ouro e emite `ouro_alterado`; `gastar_ouro` retorna false com saldo insuficiente; comprar upgrades desconta ouro e aumenta `ouro_por_segundo`/`dano_clique`.

## Definition of Done
- Código escrito com tipagem estática.
- `project.godot` atualizado com o autoload.
- Nenhum outro arquivo do projeto modificado.
- Revisão de código confirma que os ACs são atendidos.
