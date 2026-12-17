# Prestígio e Almas

## Goal
Permitir que o jogador a partir do nível 10 troque o progresso da corrida por Almas permanentes e recomece sem leitura do chefe.

## Architecture
`Prestige` é um `RefCounted` com funções estáticas puras: recebe dados, duplica o estado em profundidade e devolve a transição sem acessar cenas, saves ou autoloads. Conforme o brief §§3.10, 4.5 e 9.4, a integração consome o resultado do prestígio, reinicia a corrida, reaplica o multiplicador do novo saldo e começa com a leitura limpa, seja na fase comum, elite ou Arquivista.

## Tech Stack
Godot 4.8, GDScript, `SceneTree` headless e Git.

## Responsáveis
Agente: módulo, testes, evidência e commit. Dono do projeto: regras, aprovação, integração com Main, SaveSystem e AdaptationManager e decisão de merge.

## Curva e contrato
Nível de jogo = `1 + int(ouro_total / 100.0)`. Primeiro prestígio em 900 de ouro. Ganho bruto = `int(sqrt(ouro_total / 100.0))` para ouro não negativo; mínimo de uma Alma no prestígio válido. O saldo dá `1.0 + 0.05 * almas_totais`. Exemplo partindo de saldo zero:

| Ouro da corrida | Almas | Multiplicador |
|---:|---:|---:|
| 900 | 3 | 1,15× |
| 1.000 | 3 | 1,15× |
| 10.000 | 10 | 1,50× |
| 100.000 | 31 | 2,55× |
| 1.000.000 | 100 | 6,00× |

Para subir de `n` para `n + 1` Almas na prévia, o próximo marco é `100 * (n + 1)²` de ouro. Não há temporizador. `calcular_almas_ganhas` desconta Almas já contabilizadas **sobre o mesmo ouro**, com piso zero. Como o ouro é por corrida, `aplicar_prestigio` soma o ganho da corrida inteira ao saldo histórico. A integração deve substituir o estado pelo retorno: repetir sobre esse retorno paga zero; uma nova corrida pode render o mesmo prêmio.

## Matriz reset/persiste
| Tratamento | Campos | Resultado |
|---|---|---|
| Reset | `ouro`, `ouro_total`, `nivel`, `inimigo_numero` | 0; a integração recalcula o nível inicial 1 |
| Reset | `upgrades` | dicionário vazio |
| Reset | `olho_adaptacao`, `leitura_dps`, `leitura_cura`, `leitura_veneno`, `eixo_alvo`, `cooldown_troca` | 0, eixo sem alvo |
| Persiste | `almas_totais`, `prestigios` | saldo + ganho, contador + 1 |
| Persiste | `conquistas`, demais dados | cópia independente |
| Saída | `almas_ganhas` | ganho da operação ou 0 se bloqueada |

## Tarefas
1. Registrar contrato em `docs/plans/2026-12-16-prestigio-almas.md`. `git status -sb`: branch `opencode/prestigio`, somente arquivos novos.
2. Criar `scripts/test/TestePrestige.gd` e `scripts/game/Prestige.gd`. Executar o comando abaixo: todos os AC passam, código 0.
3. `git add -- docs/plans/2026-12-16-prestigio-almas.md scripts/game/Prestige.gd scripts/test/TestePrestige.gd` e `git diff --cached --check`: nenhuma violação. `git commit -m "feat: modulo de prestigio e almas com testes"`: três arquivos criados.

## Critérios de aceite globais
### AC-001: Elegibilidade
- Scenario: nível abaixo de 10, ouro não positivo ou nível 10 com 900 de ouro.
- Action: aplicar prestígio.
- Expected: cópia com ganho zero nos bloqueios; 3 Almas no limiar.
- Must not: consumir progresso no bloqueio.
- Verification: testes de limites e estado bloqueado.
- Priority: Required

### AC-002: Economia
- Scenario: ouro de 0 a 1 milhão e saldos de 0 a 100.
- Action: calcular curva, delta e bônus.
- Expected: valores da tabela, delta não negativo e 5% por Alma.
- Must not: pagar novamente sem ouro novo.
- Verification: testes de curva, delta, repetição e multiplicador.
- Priority: Required

### AC-003: Reset e leitura
- Scenario: corrida válida com progresso, leituras e conquistas.
- Action: aplicar prestígio.
- Expected: matriz acima, incluindo as seis variáveis de adaptação.
- Must not: descontar o saldo histórico do ganho da corrida.
- Verification: testes de matriz, saldo e contador.
- Priority: Required

### AC-004: Imutabilidade
- Scenario: estado com coleções aninhadas.
- Action: alterar uma conquista na saída.
- Expected: entrada idêntica à cópia de controle.
- Must not: compartilhar coleções mutáveis com a entrada.
- Verification: testes de cópia profunda.
- Priority: Required

## Verificação
```powershell
$env:APPDATA = "$PWD\.godot"
& "C:\Users\Júlia Boelter\Documents\Projeto Padrão\Jogo cliker\.claude\worktrees\quizzical-sammet-1407c2\tools\godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://scripts/test/TestePrestige.gd
```

Godot 4.8.stable.official.6b1d9928d, saída 0: `PASS: 32 | FAIL: 0 | TOTAL: 32`.
AC-001: 10 verificações de limite. AC-002: 14 de economia e 1 de repetição.
AC-003: 6 de transição. AC-004: 1 de cópia profunda, além das verificações nos bloqueios.
Os autoloads existentes falharam ao compilar (`SaveSystem.gd`: APIs antigas de arquivos e bytes; `EconomyManager.gd:102`: operador `/`). O teste executou até o fim sem depender deles. A evidência cobre a lógica isolada, não o build do jogo.

## Definition of Done
- [x] AC-001 a AC-004 verificados em Godot headless (compilação do módulo e testes).
- [x] `git diff --cached --check` sem erros.
- [x] Commit único com os três arquivos.
