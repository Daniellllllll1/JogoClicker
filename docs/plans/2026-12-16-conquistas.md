# Conquistas permanentes

## Goal
Registrar o progresso vitalício de 20 conquistas, sinalizar cada prêmio uma única vez e fornecer os IDs desbloqueados para a Steam.

## Architecture
`AchievementCurves` concentra o catálogo, os valores iniciais e o formato dos IDs. `AchievementManager` recebe eventos positivos e o nível derivado do ouro, substitui os dicionários de estado e registra todos os desbloqueios antes de emitir sinais. Funciona por evento, sem processamento por frame, dependência de outro autoload, pagamento direto ou acesso à rede (brief §§9.2 e 9.5–9.7).

## Tech Stack
Godot 4.8, GDScript, SceneTree headless, JSON e Git.

## Responsáveis
Agente: catálogo, lógica, testes e evidências. Dono do projeto: aprovação, registro do autoload, envio dos eventos, pagamento pelo EconomyManager, persistência pelo SaveSystem, integração Steam e merge.

## Contrato de integração
- `CATALOGO`: id estável, título, descrição, tipo, alvo vitalício e prêmio em ouro. A ordem define a listagem, os desbloqueios simultâneos e a exportação. `PREFIXO_STEAM` = `ACH_`; sufixos em maiúsculas com sublinhados.
- `registrar_evento` recebe incrementos de cliques, abates, ouro, curas, veneno, chefe, prestígio, almas e punição. Para prestígio, registrar o evento sem limpar o estado. Contadores começam em zero e saturam apenas no limite de `int` (`MAX_CONTADOR`).
- `definir_nivel` recebe o nível calculado pelo jogo. `NIVEL_INICIAL` = 1; o maior nível atingido é preservado. O progresso exibido é limitado ao alvo, inclusive quando um ID permanente foi recuperado sem contador.
- `conquista_desbloqueada(id, titulo, recompensa_ouro)` informa o prêmio à integração. A consulta devolve cópias com `progresso` e `desbloqueada`. `para_steam()` só converte IDs; não envia dados.
- `VERSAO` = 1. Salvar `versao`, `contadores`, `desbloqueadas` e `nivel`. A carga substitui o estado, aceita números inteiros do JSON, ignora campos e IDs desconhecidos e combina IDs válidos com marcos alcançados, sem emitir sinais. Valores inválidos voltam aos padrões.

## Tarefas
1. Criar `data/achievement_curves.gd`. Validar catálogo e IDs com AC-001.
2. Criar `scripts/autoload/AchievementManager.gd`. Validar eventos e restauração com AC-002 e AC-003.
3. Criar `scripts/test/TesteConquistas.gd`. Executar o comando de verificação abaixo: pelo menos 25 PASS e zero FAIL. Registrar evidência em `docs/plans/2026-12-16-conquistas.md`.
4. `git diff --cached --check`: sem erros. `git commit -m "feat: sistema de conquistas permanentes com catalogo e api steam"`: quatro arquivos novos.

## Critérios de aceite globais
### AC-001: Catálogo e Steam
- Scenario: carreira nova e desbloqueios em ordem diferente do catálogo.
- Action: consultar catálogo e IDs Steam.
- Expected: 20 IDs únicos; exportação determinística apenas dos obtidos.
- Must not: expor referências internas.
- Verification: suíte de catálogo, cópias e formatação.
- Priority: Required

### AC-002: Progresso permanente
- Scenario: eventos válidos e inválidos, múltiplos alvos e prestígio.
- Action: registrar evento ou informar nível.
- Expected: contagem vitalícia, progresso limitado e um sinal por novo marco.
- Must not: repetir prêmio, pagar ouro ou perder conquistas no prestígio.
- Verification: suíte de eventos, nível, reentrada e sinais.
- Priority: Required

### AC-003: Save
- Scenario: dados completos, parciais, inconsistentes ou corrompidos.
- Action: aplicar estado salvo.
- Expected: round-trip idêntico para estado válido; recuperar marcos atingidos e normalizar entradas inválidas.
- Must not: alterar a entrada nem emitir prêmio ao carregar.
- Verification: suíte de JSON, validação e carga silenciosa.
- Priority: Required

## Verificação
```powershell
& "C:\Users\Júlia Boelter\Documents\Projeto Padrão\Jogo cliker\tools\godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://scripts/test/TesteConquistas.gd
```

Godot 4.8.stable.official.6b1d9928d, código 0: `PASS: 47 | FAIL: 0 | TOTAL: 47`.
AC-001: catálogo, cópias e ordem Steam. AC-002: sinais únicos inclusive com
eventos durante o pagamento, nível e prestígio. AC-003: round-trip JSON,
validação e recuperação silenciosa de marcos. A suíte rodou independentemente
dos erros de compilação de SaveSystem e EconomyManager no commit base.

## Definition of Done
- [x] AC-001 a AC-003 verificados; catálogo e módulo compilados na suíte.
- [x] Diff sem erros e commit único com os quatro arquivos novos.
