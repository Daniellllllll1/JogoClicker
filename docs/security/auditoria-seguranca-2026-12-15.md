# Relatório de Auditoria de Segurança — Jogo Cliker (RPG Clicker Incremental)

**Projeto:** Jogo Cliker
**Engine:** Godot 4.8 stable (6b1d9928d) + GDScript
**Plataformas alvo:** Windows (Steam/PC) — Android (futuro)
**Data da auditoria:** 15/12/2026
**Auditor:** Especialista em Segurança / Auditoria (subagente)
**Escopo:** persistência do save (`scripts/autoload/SaveSystem.gd`), economia (`scripts/autoload/EconomyManager.gd`), recompensa offline (`scripts/game/OfflineReward.gd`), combate (`scripts/game/Combat.gd`) e os dois testes de persistência
**Auditoria anterior:** `docs/security/auditoria-seguranca.md` (14/12/2026) — **não foi sobrescrita**

---

> ## ⚠️ STATUS ATUALIZADO — 15/12/2026, pós-correção
>
> **Todos os achados de severidade CRÍTICA, ALTA e MÉDIA foram corrigidos e verificados
> por execução.** Este relatório não foi reescrito: os achados originais permanecem como
> registro do defeito (eles existiram e eram exploráveis), e a **correção de cada um** está
> documentada na **seção 3.16**.
>
> | Achado | Severidade | Status após a correção | Evidência |
> |--------|------------|------------------------|-----------|
> | CRIT-01 | CRÍTICO | ✅ CORRIGIDO (snapshot B) | HMAC idêntico ao cálculo em Python |
> | CRIT-02 | CRÍTICO | ✅ **CORRIGIDO** | `TestePersistencia.gd` testes 4, 5, 6 — HMAC ausente/malformado = adulteração |
> | CRIT-03 | CRÍTICO | ✅ CORRIGIDO (snapshot B) | save legítimo preservado |
> | HIGH-01 | ALTO | ✅ **CORRIGIDO** | `TestePersistencia.gd` teste 7 — `save_version` rebaixado **não** desliga a verificação |
> | HIGH-02 | ALTO | ✅ **CORRIGIDO** | `TestePersistencia.gd` teste 9 — `.bak` lido e promovido |
> | MED-01 | MÉDIO | ✅ CORRIGIDO (snapshot B) | piso de produção/dano = 1.0 |
> | MED-02 | MÉDIO | ⏳ VIGENTE (ofuscação, não segurança — **decisão consciente**, ver 3.16.8) | — |
> | MED-03 | MÉDIO | ✅ **CORRIGIDO** | `TestePersistencia.gd` teste 10 — arquivo de 128 KiB ignorado |
> | MED-04 | MÉDIO | ✅ **CORRIGIDO** | `TestePersistencia.gd` teste 11 — truncamento com aviso via `SaveSystem.aviso_save` |
> | LOW-01 | BAIXO | ⏳ VIGENTE (inerente a jogo offline — **decisão consciente**) | — |
> | LOW-02 | BAIXO | ✅ **CORRIGIDO** | comparação constant-time em `_comparar_hmac` |
> | LOW-03 | BAIXO | ✅ **CORRIGIDO** | `TestePersistencia.gd` teste 15 — teto em memória + nível derivado de `BalanceCurves` |
> | LOW-04 | BAIXO | ✅ **CORRIGIDO** | `TestePersistencia.gd` teste 14 — `aplicar_dano` ignora ≤ 0 e NaN |
>
> **Suítes de verificação (Godot 4.8 headless, worktree do projeto):**
>
> | Suíte | Resultado |
> |-------|-----------|
> | `scripts/test/TestePersistencia.gd` | **Testes passaram: 93 / Testes falharam: 0** |
> | `scripts/test/TesteCurvas.gd` | **Testes passaram: 382 / Testes falharam: 0** |
> | `scripts/test/TestePersistenciaSaida.gd` | **Testes passaram: 9 / Testes falharam: 0** |
>
> O detalhamento de cada correção está na **seção 3.16**. As seções 3.1 a 3.15 mantêm o
> texto original da auditoria, sem alterações.

---

> **Nota de versão — os arquivos mudaram durante a auditoria.**
> Enquanto esta auditoria rodava, outra sessão reescreveu `SaveSystem.gd` **duas vezes**.
> O relatório cobre os **dois snapshots**, e cada achado traz o status vigente:
>
> | Snapshot | Horário | `SaveSystem.gd` (md5) | Estado |
> |----------|---------|------------------------|--------|
> | **A** | 15/12 16:13:52 | `6c68fc71a31dd508a9e0d800e1ba0fc7` | Base da auditoria — HMAC inoperante |
> | **B (vigente)** | 15/12 16:42:14 | `c72b4b6d1e8299c11fd9f392b3c6d8dc` | HMAC corrigido, HMAC antes dos clamps |
>
> Arquivos inalterados entre os dois snapshots: `EconomyManager.gd`
> (`70c9e26cccdc7d2c35182f16e764f151`), `OfflineReward.gd`
> (`eb6a244a76554df984b5bf05e061c16f`), `Combat.gd`
> (`b3c78607bfea55b48c9bbb827b98464a`), `data/balance_curves.gd`
> (`910b0d0626eab90ca32117b065e43d87`).
> **Três achados foram corrigidos pela outra sessão no meio da auditoria** (CRIT-01,
> CRIT-03 e MED-01) — ver seção 3.14. Todos os achados marcados como "vigente" foram
> **reverificados por execução** contra o snapshot B.

---

## 1. Resumo Executivo

A auditoria de 14/12 pedia três correções no sistema de save: validação de sanidade,
verificação de integridade (HMAC) e escrita atômica. **As três foram implementadas**,
mas duas delas tinham defeitos que só a **execução real** do jogo revelou:

- A **validação de tipo e faixa** (`_ler_int`/`_ler_float`) estava correta desde 14/12.
- O **HMAC chamava uma API inexistente no Godot 4** (`Crypto.hash_sha256`, que era Godot 3):
  a função abortava com erro de script e devolvia string vazia → o campo `hmac` era sempre
  gravado como `""` → a verificação de integridade **nunca era executada** (snapshot A).
- A **ordem de verificação** era o inverso do ideal: os clamps eram aplicados *antes* do
  HMAC, o que fazia o HMAC ser conferido sobre valores já alterados — com o risco de
  **apagar o save de um jogador legítimo** assim que o HMAC passasse a funcionar.

O snapshot B (vigente) já corrige os dois defeitos. O quadro abaixo é o estado **atual**,
verificado por execução contra o snapshot B:

| Critério | Situação vigente (15/12 16:42) | Nota |
|----------|----------------------------------|------|
| Segredos / credenciais de produção | **Nenhum encontrado** | OK |
| Path traversal / escrita fora de `user://` | **Não possível** | OK |
| JSON malformado / tipo errado / NaN / Inf | **Rejeitado corretamente** | OK |
| Clamps de sanidade em todos os campos | **Aplicados, após a verificação de integridade** | OK |
| HMAC de integridade | **Funciona** (RFC 2104, conferido contra o Python) | OK |
| Detecção de adulteração | **Ineficaz** — bypass por `hmac` vazio e por `save_version` | **CRÍTICO / ALTO** |
| Escrita atômica | **Melhorada, mas ainda há perda de progresso** | **ALTO** |
| Risco remoto / ataque online | **Inexistente** (jogo offline, single-player) | — |

**Risco geral do MVP: MÉDIO** — não há superfície de ataque remoto, exposição de dados de
terceiros nem segredo exposto. O risco relevante é **integridade do progresso local**
(trapaça) e **perda de progresso do jogador legítimo**.

> **Resumo em uma frase:** a criptografia está correta e a validação de entrada está
> sólida; o que ainda falha são as **condições de contorno** da verificação (o HMAC é
> pulado quando o campo está vazio ou quando a versão é adulterada) e a **recuperação do
> backup**, que nunca é lido.

---

## 2. Metodologia

Toda a análise foi feita por **execução real**, não por leitura. Foi criado um projeto
Godot isolado em `%TEMP%/audit_probe_2026/probe` (nome de app `AuditProbe`, para não tocar
no `user://` do jogo real), com **cópias** dos scripts auditados e um *snapshot* congelado
em disco. Nenhum arquivo de código-fonte do repositório foi modificado.

Comandos de verificação usados:

```bash
# Execução headless dos cenários de ataque (Godot 4.8 do próprio projeto)
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --quit-after 5000 \
    --path %TEMP%/audit_probe_2026/probe -s probe8.gd

# Referência criptográfica independente (módulo hmac do Python)
python -c "import hmac,hashlib; print(hmac.new(chave,msg,hashlib.sha256).hexdigest())"

# Estado das APIs disponíveis na classe Crypto (Godot 4.8)
crypto.has_method("hash_sha256")  -> false
crypto.has_method("hmac_digest")  -> true
```

**Não foram alterados arquivos de código-fonte do repositório.** O único arquivo criado
por esta auditoria é este relatório.

---

## 3. Achados

Severidades usadas: **CRÍTICO** (bloqueia release), **ALTO** (corrigir antes do release),
**MÉDIO** (corrigir no ciclo seguinte), **BAIXO** (melhoria/registro), **INFO** (observação).

Cada achado traz o **status vigente** no snapshot B (15/12 16:42):
**VIGENTE** = continua valendo e foi reverificado por execução;
**CORRIGIDO** = foi corrigido pela outra sessão durante a auditoria (mantido como registro
do defeito e da verificação da correção).

---

### 3.1 CRÍTICO (CORRIGIDO durante a auditoria) — O HMAC nunca era calculado: API inexistente no Godot 4

| Campo | Valor |
|-------|-------|
| **ID** | CRIT-01 |
| **Arquivo:linha** | snapshot A: `scripts/autoload/SaveSystem.gd:435`, `:439`, `:472`, `:478` · snapshot B: corrigido em `_hmac_sha256()` (`:478-506`) e `_sha256()` (`:508-513`) |
| **Severidade** | CRÍTICO (no snapshot A) |
| **Status** | **CORRIGIDO** no snapshot B — reverificado |
| **Categoria** | Criptografia quebrada / controle de integridade inoperante |

**O que acontecia (snapshot A)**

`_calcular_hmac_com()` montava o HMAC à mão (RFC 2104) e chamava `crypto.hash_sha256(...)`.
Esse método **não existe na classe `Crypto` do Godot 4.8** (era API do Godot 3). A chamada
abortava a função com `SCRIPT ERROR: Invalid call. Nonexistent function 'hash_sha256' in
base 'Crypto'` e a função devolvia **string vazia**.

Consequência em cadeia (verificada empiricamente no snapshot A):

1. `salvar()` gravava sempre `"hmac":""` no arquivo.
2. `carregar()` só entrava no bloco de verificação se `hmac_carregado != ""`.
   Como o campo gravado era vazio, **a verificação de integridade nunca rodava**.
3. Todo `salvar()` voltava a gravar `""`.

Resultado: **qualquer edição manual do `save.json` era aceita**, sem qualquer aviso.

```
-> ouro=999999 nivel=16   ADULTERACAO ACEITA? true
```

**Correção aplicada pela outra sessão (snapshot B)**

`_hmac_sha256()` / `_sha256()` reimplementam a mesma construção RFC 2104 usando
`HashingContext.start(HashingContext.HASH_SHA256)`, que é a API correta do Godot 4.

**Verificação da correção (snapshot B, execução real)**

```
R1: save.json = {..., "hmac":"f6e8e7ce5661665517fcf93d0e9447fc4a31e0f68f8170c412f2abd7308b84d2", ...}
    campo hmac gravado esta vazio? false
R3: adulteracao IN-RANGE com hmac ERRADO -> ouro=0   detectada? true
```

O valor `f6e8e7ce…` é **byte a byte idêntico** ao calculado de forma independente pelo
módulo `hmac` do Python para a mesma chave e a mesma mensagem. A correção está **correta e
completa** — inclusive o branch de chave maior que o bloco, que agora usa `_sha256(k)`.

**Observação honesta e importante:** o **algoritmo** já estava certo no snapshot A. O
padding da chave (32 bytes → 64 com zeros), as máscaras `ipad`/`opad`, a ordem fixa dos
campos, o separador `"|"` e o encoding UTF-8 seguiam a RFC 2104. O defeito era
exclusivamente o nome da API chamada. Não foi preciso redesenhar a criptografia.

---

### 3.2 CRÍTICO (VIGENTE) — Bypass por `hmac` vazio/ausente (*fail-open*)

| Campo | Valor |
|-------|-------|
| **ID** | CRIT-02 |
| **Arquivo:linha** | `scripts/autoload/SaveSystem.gd:235` (snapshot B) |
| **Severidade** | CRÍTICO |
| **Status** | **VIGENTE** — reverificado no snapshot B |
| **Categoria** | Controle de integridade que falha para o lado permissivo |

**O que acontece**

```gdscript
var integridade_ok: bool = true
if versao_carregada == SAVE_VERSION_ATUAL and hmac_carregado != "":
```

A verificação só é executada se o campo `hmac` **for não-vazio**. Ou seja, **basta o
atacante apagar o campo `hmac` do JSON (ou deixá-lo vazio) para que a integridade nunca
seja verificada.** O código assume que `hmac` vazio significa "save antigo sem HMAC", mas
nada distingue "save antigo" de "atacante removeu o campo".

**Cenário concreto de falha (snapshot B, execução real)**

```
R2: adulteracao IN-RANGE com hmac VAZIO -> ouro=999999   ACEITA? true
R3: adulteracao IN-RANGE com hmac ERRADO -> ouro=0        detectada? true
```

O mecanismo funciona quando o HMAC está presente e é **errado** (bom), mas **falha
aberto** quando está ausente (ruim). O vetor mais fácil para o jogador é justamente o mais
óbvio: apagar uma chave do JSON — e o save gerado pelo jogo tem 16 chaves, das quais uma
só precisa sumir.

**Correção sugerida**

Tratar "HMAC ausente ou malformado em um save de versão atual" como adulteração, e não
como ausência de proteção:

```gdscript
if versao_carregada == SAVE_VERSION_ATUAL:
	if not dados.has("hmac") or hmac_carregado.length() != 64:
		integridade_ok = false
	else:
		integridade_ok = (hmac_carregado == hmac_esperado)
```

O caminho de migração (save v1 → v2) deve ser tratado como um caso **explícito e
separado**, não como um atalho para desligar a verificação.

---

### 3.3 CRÍTICO (CORRIGIDO durante a auditoria) — HMAC verificado sobre valores já sanitizados

| Campo | Valor |
|-------|-------|
| **ID** | CRIT-03 |
| **Arquivo:linha** | snapshot A: `SaveSystem.gd:194-201` (clamps na leitura) e `:228-263` (reset total) · snapshot B: corrigido em `:196-208` (leitura bruta) + `:272-290` (clamps depois do HMAC) |
| **Severidade** | CRÍTICO (no snapshot A) |
| **Status** | **CORRIGIDO** no snapshot B — reverificado |
| **Categoria** | Ordem de verificação / perda de dados |

**O que acontecia (snapshot A)**

Este era o ponto que a auditoria de 14/12 não alcançava, porque a versão anterior aplicava
os clamps **depois** do HMAC. O snapshot A inverteu a ordem: os valores eram lidos já
sanitizados por `_ler_int()`/`_ler_float()`, e **o HMAC era calculado sobre os valores
sanitizados** e comparado com o HMAC gravado.

Consequência: se um clamp alterasse um valor **legítimo** (por estar fora da faixa), o
HMAC esperado era calculado sobre o valor **alterado**, enquanto o HMAC gravado tinha sido
calculado sobre o valor **original**. Os dois divergiam → o reset total (`:248-263`) era
disparado → **o save do jogador legítimo era apagado**.

O caso concreto e grave era a inconsistência entre `MAX_NIVEL` e a fórmula de nível:

- `SaveSystem.gd:35` → `MAX_NIVEL := 10_000`
- `EconomyManager.gd:139` → `var novo_nivel: int = 1 + int(ouro / 100)`

Com **999.900 de ouro** o nível passa a `10.001` — acima do teto. No load, o clamp cortava
o nível para `10.000`, o HMAC divergia, e **o save inteiro era zerado**.

**Simulação com as curvas reais de `data/balance_curves.gd`** (compra gulosa, 3 cliques/s):

```
prioridade [auto, ops, dano] -> ouro 999.900 em 6min04s
prioridade [ops, auto, dano] -> ouro 999.900 em 5min59s
prioridade [dano, ops, auto] -> ouro 999.900 em 5min03s
```

**Cerca de 5 a 6 minutos de jogo** o jogador legítimo ultrapassava o limiar. Com o HMAC
funcionando (snapshot A + API corrigida em teste), o resultado era:

```
Q1c: save LEGITIMO com ouro=2.000.000 (nivel 20001 > MAX_NIVEL 10000)
     -> apos carregar(): ouro=0 nivel=1   <-- SAVE LEGITIMO FOI APAGADO? true
Q1d: save legitimo com ouro=500.000 (nivel 5001, dentro do teto)
     -> ouro=500000 nivel=5001   preservado? true
```

> **Este era o achado mais perigoso da auditoria:** a correção "óbvia" do HMAC (CRIT-01)
> sozinha transformava "save trivialmente adulterável" em "save de todo jogador apagado
> em ~6 minutos de jogo". Foi exatamente o que a outra sessão evitou, corrigindo as duas
> coisas juntas.

**Correção aplicada pela outra sessão (snapshot B)**

Os valores agora são lidos **sem clamp** (`_ler_bruto_int` / `_ler_bruto_float`, que
validam apenas o tipo e rejeitam NaN/Inf), o HMAC é conferido sobre esses valores
brutos, e **só depois** os clamps são aplicados (`:272-290`). O eixo inválido também é
normalizado depois da verificação, com o bruto entrando no HMAC.

**Verificação da correção (snapshot B, execução real)**

```
R5: save LEGITIMO com nivel acima do teto -> ouro=2000000 nivel=10000  PRESERVADO (sem wipe)? true
```

O save legítimo sobrevive. **Correção validada.**

> **Resíduo da correção:** o clamp continua truncando valores **autenticados** acima do
> teto (ver MED-04).

---

### 3.4 ALTO (VIGENTE) — Bypass pela versão do save

| Campo | Valor |
|-------|-------|
| **ID** | HIGH-01 |
| **Arquivo:linha** | `scripts/autoload/SaveSystem.gd:235` (snapshot B; a condição `versao_carregada == SAVE_VERSION_ATUAL` não mudou) |
| **Severidade** | ALTO |
| **Status** | **VIGENTE** — reverificado no snapshot B |
| **Categoria** | Controle de integridade que falha para o lado permissivo |

**O que acontece**

A verificação do HMAC está condicionada a `versao_carregada == SAVE_VERSION_ATUAL`
(`:235`). Como `save_version` é um campo **do próprio arquivo**, o atacante escreve
`"save_version":1` (ou `0`) e o bloco de verificação inteiro é pulado. A justificativa em
`:232-233` é legítima — saves v1 não têm HMAC sobre o conjunto novo de campos —, mas a
condição é ampla demais: **qualquer** versão diferente da atual desliga a proteção, para
sempre.

**Cenário concreto de falha (snapshot B, execução real)**

```
R4: adulteracao com save_version=1 -> ouro=777777   ACEITA (bypass)? true
```

**Correção sugerida**

Separar o caminho de migração do caminho de verificação:

- Para `versao_carregada == SAVE_VERSION_ATUAL` → verificação obrigatória (e HMAC ausente
  = adulteração, ver CRIT-02).
- Para `versao_carregada < SAVE_VERSION_ATUAL` → verificar o HMAC **com o esquema da
  versão antiga** (ou gravar, na migração, um HMAC novo válido sobre o estado migrado e
  regravá-lo em disco).

---

### 3.5 ALTO (VIGENTE) — O "backup" da escrita atômica nunca é lido: a janela de perda continua existindo

| Campo | Valor |
|-------|-------|
| **ID** | HIGH-02 |
| **Arquivo:linha** | `scripts/autoload/SaveSystem.gd:106-143` (escrita) e `:180-184` (leitura) |
| **Severidade** | ALTO |
| **Status** | **VIGENTE** — reverificado no snapshot B |
| **Categoria** | Integridade de dados / perda de progresso |

**O que acontece**

A escrita atual usa três passos: grava `.tmp`, renomeia `save.json` → `save.json.bak`,
renomeia `.tmp` → `save.json`, restaurando o backup se o último passo falhar. O problema:
**`carregar()` só abre `caminho_save`** (`:181`). O arquivo `.bak` — que contém o progresso
inteiro do jogador — **nunca é consultado**. Se a energia acabar entre o passo 1 e o
passo 2, o próximo arranque carrega os valores padrão e o progresso fica órfão num arquivo
que o jogo ignora.

**Cenário concreto de falha** (simulação de queda de energia entre os dois renomeações,
snapshot B, execução real):

```
SIMULADO crash: save.json existe=false .bak existe=true
-> apos carregar(): ouro=0 nivel=1   (backup recuperado? NAO)
```

O jogador perdeu o progresso que **continua no disco**, a 2 linhas de distância de ser
recuperado.

**Correção sugerida**

Duas opções, ambas válidas:

1. **A mais simples e a melhor:** em Godot 4.8/Windows, `DirAccess.rename()` **sobrescreve
   o destino existente** — verificado: `rename(tmp -> destino existente) err=0 (OK)` e o
   conteúdo do destino foi substituído. Portanto **não é necessário remover o destino
   antes**, e um único `dir.rename(_caminho_temp(), caminho_save)` é atômico e **não tem
   janela**. (Esta constatação também vale para a versão anterior do código, que removia
   o `save.json` antes de renomear.)
2. **Mantendo o backup:** fazer `carregar()` recorrer a `_caminho_backup()` quando
   `caminho_save` não existir, e promover o `.bak` de volta a `save.json`.

---

### 3.6 MÉDIO (CORRIGIDO durante a auditoria) — Piso de sanitização `0.0` permitia um save injogável

| Campo | Valor |
|-------|-------|
| **ID** | MED-01 |
| **Arquivo:linha** | snapshot A: `SaveSystem.gd:196`, `:198` e `_ler_float()` (`:345-354`) · snapshot B: corrigido em `:277` e `:279` |
| **Severidade** | MÉDIO (no snapshot A) |
| **Status** | **CORRIGIDO** no snapshot B — reverificado |
| **Categoria** | Validação de entrada / negação de serviço local |

**O que acontecia (snapshot A)**

`_ler_float()` usava piso `0.0` para `ouro_por_segundo` e `dano_clique`. Verificado:
`{"ouro_por_segundo":-5}` → resultado `0.0`. Mas `0.0` **não é um valor legítimo** —
`BalanceCurves.ouro_por_segundo(n)` e `dano_clique(n)` partem de `1.0` e só crescem. Com
produção passiva zerada **e** dano zerado, o jogador não ganha ouro, não mata inimigo e
não tem como comprar upgrade: o save ficava **travado**, sem caminho de recuperação dentro
do jogo (a única saída é apagar o arquivo).

**Correção aplicada pela outra sessão (snapshot B)**

```gdscript
ops_carregado = clampf(ops_carregado, BalanceCurves.OPS_BASE, MAX_OURO_POR_SEGUNDO)
dano_carregado = clampf(dano_carregado, BalanceCurves.DANO_BASE, MAX_DANO_CLIQUE)
```

**Verificação da correção (snapshot B, execução real)**

```
R7: {"ouro_por_segundo":-5,"dano_clique":0} -> ops/s=1.0 dano=1.0   (piso correto: 1.0 / 1.0)
```

**Correção validada.**

---

### 3.7 MÉDIO (VIGENTE) — A chave do HMAC está no código-fonte: ofuscação, não segurança

| Campo | Valor |
|-------|-------|
| **ID** | MED-02 |
| **Arquivo:linha** | `scripts/autoload/SaveSystem.gd:51` e `_derivar_chave_hmac()` em `:401-408` (snapshot B) |
| **Severidade** | MÉDIO (no contexto offline) |
| **Status** | **VIGENTE** — reverificado no snapshot B |
| **Categoria** | Gestão de segredos |

**O que acontece**

`CHAVE_BASE_HMAC := "cliker_save_v2_semente_9f3a_k7m2"` está no repositório, e a
"derivação" é um XOR reversível com a posição (`:406-407`). Qualquer pessoa com o binário
do jogo extrai a chave e forja qualquer save — **sem nenhuma dificuldade real**. Isso foi
verificado: com a chave extraída, um save **totalmente forjado** dentro dos tetos é aceito
com HMAC válido:

```
Q1f: ouro forjado=999900 nivel=10000 -> carregado ouro=999900 nivel=10000  FORJA ACEITA? true
```

O próprio código está correto ao documentar isso (`:43-51` e `:396-400`): é uma semente de
**desenvolvimento**, declarada como tal.

**Avaliação honesta do impacto real**

Num jogo **single-player, offline, sem leaderboard e sem economia compartilhada**, isso
**não é uma fronteira de segurança**: o jogador que adultera o próprio save só está
prejudicando a si mesmo (e, no máximo, o próprio placar local). Não existe atacante remoto,
não existe dado de terceiro em risco, e não existe ganho financeiro. O valor do HMAC aqui é
**detectar avarias e savescrokes acidentais**, não impedir trapaça deliberada — e é
legítimo que um cliente não precise se defender contra o próprio usuário. Inflar isso como
"vulnerabilidade crítica" seria exagero.

**Correção sugerida**

- Para o MVP offline: manter como está, com o comentário explícito de que é ofuscação.
- Se houver **Steam Cloud, leaderboard ou economia competitiva** no roadmap: gerar a
  semente por máquina no build (`OS.get_environment()` + fallback), nunca no repositório.
  Mesmo assim, avalie honestamente o custo/benefício: sem servidor autoritativo, a
  proteção real de leaderboard continua sendo do lado do servidor.

---

### 3.8 MÉDIO (VIGENTE) — Leitura do arquivo de save sem limite de tamanho

| Campo | Valor |
|-------|-------|
| **ID** | MED-03 |
| **Arquivo:linha** | `scripts/autoload/SaveSystem.gd:186` (snapshot B) |
| **Severidade** | MÉDIO (impacto local e auto-infligido) |
| **Status** | **VIGENTE** |
| **Categoria** | Validação de entrada / consumo de recursos |

**O que acontece**

`var conteudo = arquivo.get_as_text()` (`:186`) carrega o arquivo inteiro na memória, sem
verificar o tamanho. Um `save.json` de centenas de MB (por erro de disco, por ferramenta
de terceiros ou por manipulação) faz o processo alocar a mesma quantidade.

**Correção sugerida**

```gdscript
if arquivo.get_length() > 64 * 1024:   # 64 KiB é muito mais que o save real
	push_warning("SaveSystem: arquivo de save grande demais, ignorado")
	arquivo.close()
	return
```

---

### 3.9 MÉDIO (VIGENTE, NOVO) — Clamp trunca valores **autenticados** acima do teto, sem aviso

| Campo | Valor |
|-------|-------|
| **ID** | MED-04 |
| **Arquivo:linha** | `scripts/autoload/SaveSystem.gd:275-282` (snapshot B) + `scripts/autoload/EconomyManager.gd:131-142` |
| **Severidade** | MÉDIO |
| **Status** | **VIGENTE** — reverificado no snapshot B |
| **Categoria** | Integridade de dados / consistência de estado |

**O que acontece**

A correção do CRIT-03 (clamp **depois** da verificação) removeu o risco de *apagar* o
save, mas deixou o outro lado da moeda: um valor **autêntico** (HMAC válido) mas acima do
teto é **truncado silenciosamente** a cada carregamento, sem nenhum aviso ao jogador.

O caso do ouro é o mais grave, porque `ouro` **não é limitado em memória**:
`EconomyManager.ganhar_ouro()` (`:131-142`) só faz `ouro += valor`. Nada impede o jogador
de passar de `MAX_OURO` (10⁹) — e o `nivel` derivado (`1 + int(ouro/100)`) chega a 10⁷,
contra um `MAX_NIVEL` de 10⁴.

**Cenário concreto de falha (snapshot B, execução real)**

```
R6: save legitimo com ouro=2.000.000.000 (HMAC válido)
    -> ouro original=2000000000   carregado=1000000000   nivel=10000   truncado? true
```

Ou seja: o jogador tem 2 bilhões de ouro, o save é **autêntico** (HMAC confere), e mesmo
assim **1 bilhão de ouro e todo o nível acima de 10.000 são descartados** — a cada
carregamento, sem mensagem.

**Correção sugerida**

- Limitar `ouro` e `nivel` em memória (`EconomyManager.ganhar_ouro()`) com os mesmos tetos
  do save — assim o teto nunca é ultrapassado em jogo normal; **ou**
- derivar `MAX_NIVEL` da mesma curva do nível real (`BalanceCurves`), e garantir que
  `MAX_OURO` seja maior do que o jogo consegue produzir;
- e, em qualquer caso, **avisar o jogador** quando um valor autenticado for truncado
  (`push_warning` já existe no padrão do arquivo) em vez de sumir com o progresso.

---

### 3.10 BAIXO (VIGENTE) — Manipulação do relógio do sistema (recompensa offline)

| Campo | Valor |
|-------|-------|
| **ID** | LOW-01 |
| **Arquivo:linha** | `scripts/game/OfflineReward.gd:16-33`, `scripts/autoload/SaveSystem.gd:205` e `:292-295` |
| **Severidade** | BAIXO |
| **Status** | **VIGENTE** |
| **Categoria** | Trapaça local |

**O que acontece e o que NÃO acontece**

O jogador controla o relógio do sistema, e portanto o `timestamp_saida` efetivo. O que
foi verificado:

- **Não há recompensa infinita por ajuste de relógio.** `OfflineReward` limita o tempo
  offline a `SEGUNDOS_MAXIMOS_OFFLINE = 86400` (24 h) **por cálculo** (`:27-28`), e o
  `timestamp_saida` só é reescrito na saída do jogo (`Main.gd:112`). Mudar o relógio não
  acumula saldo: cada ciclo manual renderiza no máximo 24 h.
- **Timestamp no futuro é tratado corretamente.** `OfflineReward` devolve `0`
  (`:21-22`) e `SaveSystem:292-295` corrige o timestamp futuro para "agora".
- **O teto de 24 h é o controle de risco real** e está implementado.

**Cenário concreto (impacto real)**

Um jogador que rebobina o relógio do sistema obtém 24 h de recompensa por ciclo. Com
`ouro_por_segundo` no teto de 999.900, isso dá **69.113.088.000 de ouro** por ciclo:

```
24h offline com ouro_por_segundo=999900 (max) -> 69113088000
```

O impacto é **exclusivamente local**: trapaça do jogador contra si mesmo, sem vetor remoto,
sem afetar outros jogadores e sem nenhum componente competitivo no MVP. Atribuir severity
alta a isso seria inflar o relatório.

**Correção sugerida**

Nenhuma obrigatória. Se houver leaderboard no futuro, a única correção real é um tempo
autoritativo do servidor. Opcionalmente, registrar o evento para detecção.

---

### 3.11 BAIXO (VIGENTE) — Comparação do HMAC não é de tempo constante

| Campo | Valor |
|-------|-------|
| **ID** | LOW-02 |
| **Arquivo:linha** | `scripts/autoload/SaveSystem.gd:253` (snapshot B) |
| **Severidade** | BAIXO |
| **Status** | **VIGENTE** |
| **Categoria** | Prática criptográfica |

`hmac_carregado == hmac_esperado` (`:253`) é comparação de string byte a byte, com
timing dependente do primeiro byte diferente. **Não há exploração prática aqui**: não
existe oráculo de tempo remoto, o atacante tem o arquivo em mãos e o HMAC, além disso, é
público (a chave está no binário). Registrado apenas para completude.

**Correção sugerida** (opcional): comparar os buffers com comparação constante, ou
`HashingContext`/`Crypto` com `verify`. Impacto prático: nulo.

---

### 3.12 BAIXO (VIGENTE) — Nível não é limitado em memória

| Campo | Valor |
|-------|-------|
| **ID** | LOW-03 |
| **Arquivo:linha** | `scripts/autoload/EconomyManager.gd:131-142` (`ganhar_ouro`) e `:139` (fórmula do nível) |
| **Severidade** | BAIXO |
| **Status** | **VIGENTE** — é a causa raiz do MED-04 |
| **Categoria** | Consistência de estado |

**O que acontece**

`ganhar_ouro()` apenas soma (`ouro += valor`), sem teto. O nível é recalculado como
`1 + int(ouro / 100)`, também sem teto. O estado **em memória** pode, portanto, ter um
nível muito acima de `MAX_NIVEL` (10⁴) e um ouro acima de `MAX_OURO` (10⁹), enquanto o
save, ao ser lido, é truncado (MED-04). O nível em jogo (10.000.001) e o nível recarregado
(10.000) nunca coincidem.

**Correção sugerida**: limitar `ouro` e `nivel` em memória com os mesmos tetos do save
(ou, melhor, derivar o nível de uma curva de balanceamento em `BalanceCurves`, como o resto
do jogo já faz).

---

### 3.13 BAIXO (VIGENTE) — `aplicar_dano()` ainda não valida dano negativo

| Campo | Valor |
|-------|-------|
| **ID** | LOW-04 |
| **Arquivo:linha** | `scripts/game/Combat.gd:40-47` |
| **Severidade** | BAIXO |
| **Status** | **VIGENTE** |
| **Categoria** | Validação de entrada |

**O que acontece**

`vida_atual -= dano` (`:41`) — com `dano` negativo, a vida do inimigo **aumenta** (cura).
É o item R-007 da auditoria de 14/12, ainda aberto. Na prática não é alcançável hoje: o
dano vem de `BalanceCurves.dano_clique(n)` (≥ 1.0) multiplicado pelo modificador de punição,
que tem piso `PISO_EFICIENCIA_PUNICAO = 0.25` (`EconomyManager.gd:194`). Mantido como
registro, porque `dano_clique` agora é `float` e a função não tem mais o `int` como trava
implícita.

**Correção sugerida**: `if dano <= 0.0: return` no início de `aplicar_dano()`.

---

### 3.14 INFO — Correções aplicadas pela outra sessão durante esta auditoria

Três dos achados foram corrigidos entre os snapshots A e B. O registro fica aqui porque
**os achados originais não devem ser perdidos** (o defeito existiu e foi explorável) e
porque a validação das correções faz parte do trabalho:

| Achado | Correção no snapshot B | Verificação |
|--------|------------------------|-------------|
| CRIT-01 — HMAC inoperante | `_hmac_sha256()` + `_sha256()` com `HashingContext` | HMAC gravado não-vazio e **idêntico** ao cálculo independente em Python; adulteração com HMAC errado é detectada (R1, R3) |
| CRIT-03 — HMAC sobre valores sanitizados | leitura bruta → verificação → clamps (`:196-290`) | save legítimo com nível acima do teto é **preservado** (R5) |
| MED-01 — piso `0.0` | `clampf(..., BalanceCurves.OPS_BASE, ...)` | produção e dano nunca ficam em zero (R7) |

O snapshot B também introduziu `caminho_save` configurável por instância
(`SAVE_PATH_PADRAO` + `var caminho_save`), para que a suíte de testes não sobrescreva o
save real do jogador. **Isso é uma boa prática** e removes uma fonte de-incidente de
teste. Observação: `caminho_save` é uma `var` pública — qualquer script pode apontá-la
para outro caminho; num jogo local isso é irrelevante, mas vale saber que o save não
está mais ancorado em uma constante.

**Observação sobre o padrão de trabalho:** as três correções fez exatamente o que esta
auditoria recomenda — corrigir o HMAC **junto** com a ordem de verificação e os pisos, e
não isoladamente. Isso evitou o pior cenário possível (wipe de save após ~6 min de jogo).

---

### 3.15 INFO — Ordem das chaves no JSON gravado

O arquivo é gravado com as chaves em **ordem alfabética** (`cooldown_troca`, `dano_clique`,
`eixo_alvo`, `hmac`, …), e não na ordem de `_montar_dados()` — o Godot 4.8 ordena as
chaves do `Dictionary` no `JSON.stringify`. **Sem impacto**: o HMAC é calculado sobre a
ordem fixa dos argumentos, não sobre o texto do JSON. Registrado apenas para que ninguém
"corrija" a ordem do dicionário achando que isso invalida saves.

---

### 3.16 INFO — Correções aplicadas após a auditoria (15/12/2026, sessão de correção)

Esta seção registra **o que foi feito** para cada achado aberto. As seções 3.1 a 3.15
mantêm o defeito original como registro histórico — ele existiu e era explorável.

Todas as correções foram verificadas **por execução**, com o Godot 4.8 do próprio projeto
em modo headless, no worktree do projeto. A suíte `scripts/test/TestePersistencia.gd` foi
**reescrita** (17 testes, 93 asserções) para cobrir cada achado com um cenário de ataque
explícito.

**Comandos de verificação:**

```bash
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --import
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TestePersistencia.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TesteCurvas.gd
tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s scripts/test/TestePersistenciaSaida.gd
```

**Resultado:** `Testes passaram: 93 / Testes falharam: 0` · `382/382` · `9/9`.

---

#### 3.16.1 CRIT-02 — HMAC ausente/malformado = adulteração ✅ CORRIGIDO

**Correção.** `_hmac_bem_formado()` exige exatamente 64 caracteres hexadecimais. Um save de
versão atual **sem** o campo `hmac`, com `hmac` vazio ou com `hmac` malformado é tratado
como **adulteração** — o estado volta ao padrão e `aviso_save` é emitido. Não existe mais
o caminho "fail-open".

**Verificação.** `TestePersistencia.gd`:
- teste 4 — adulteração com HMAC errado → reset;
- teste 5 — save v2 **sem** o campo `hmac` → reset;
- teste 6 — HMAC malformado (não-hex, tamanho errado) → reset.

---

#### 3.16.2 HIGH-01 — Caminho de migração v1 separado do caminho de verificação ✅ CORRIGIDO

**Correção.** O esquema HMAC v1 **legado** foi implementado à parte
(`_calcular_hmac_legada()`, `_derivar_chave_hmac_legada()`, semente
`cliker_save_v1_semente_9f3a_k7m2`, mensagem de **8 campos** na ordem
`ouro|nivel|ouro_por_segundo|dano_clique|nivel_ops|nivel_dano|timestamp_saida|save_version`).
O esquema v1 real foi extraído do histórico do repositório
(`git show ec2f2b6:scripts/autoload/SaveSystem.gd`) — não foi inventado.

`_verificar_integridade()` decide por **esquema**, não por "a versão é diferente":

| `save_version` | Esquema HMAC aplicado | Resultado |
|----------------|------------------------|-----------|
| 2 (atual) | v2 (15 campos) | obrigatório |
| 1 (legado) | v1 (8 campos) | obrigatório, com a chave da v1 |
| qualquer outra (0, 3, 99…) | — | **falha** → reset |

**Consequência que fecha o bypass:** rebaixar `save_version` para 1 **não** desliga a
verificação — o HMAC passa a ser conferido contra o esquema v1, com a chave v1. Um save v2
 adulterado e rebaixado para v1 tem HMAC v2 gravado, que **não** confere com o HMAC v1
esperado → reset.

**Verificação.** `TestePersistencia.gd`:
- teste 2 — migração v1→v2 com **HMAC v1 real** (valor congelado no teste:
  `56e145d2067c81ef6ee61a3205ec670bff19c909c67d61197c0bc9723993b42b`, conferido contra o
  módulo `hmac` do Python) → progresso preservado e save regravado em v2;
- teste 3 — v1 com HMAC v1 **errado** → reset;
- teste 7 — save v2 adulterado **com** `save_version` rebaixado para 1 → reset (o bypass
  do achado não abre mais);
- teste 8 — `save_version = 99` → reset.

---

#### 3.16.3 HIGH-02 — O backup é lido e promovido ✅ CORRIGIDO

**Correção.** `carregar()` agora recorre a `_caminho_backup()` quando o arquivo principal
não existe, não pode ser lido, é JSON inválido, **ou é um JSON válido que não é um save**
(sem o campo `save_version` — todos os formatos de save o gravam, verificado em
`git show e93a56c:scripts/autoload/SaveSystem.gd`). O backup recuperado é **promovido** de
volta para `save.json` (`_promover_backup()`), para que a próxima escrita não parta de um
estado inconsistente.

**Verificação.** `TestePersistencia.gd`:
- teste 9 — `save.json` substituído por `{"lixo": true}` (JSON **válido**, mas não é um
  save) + `.bak` íntegro com 1.111 de ouro → ouro restaurado em 1.111 **e** backup promovido.

---

#### 3.16.4 MED-03 — Limite de tamanho do arquivo de save ✅ CORRIGIDO

**Correção.** `TAMANHO_MAX_ARQUIVO := 65_536` (64 KiB — muito acima do save real, que tem
dezenas de campos). Arquivos maiores são ignorados com `push_warning`, **antes** de
`get_as_text()`.

**Verificação.** `TestePersistencia.gd` teste 10 — arquivo de 128 KiB é ignorado; o estado
resultante é o padrão (o `.bak` residual do teste anterior é limpo no início do teste, o
que também valida o isolamento entre cenários).

---

#### 3.16.5 MED-04 — Teto de ouro/nível + aviso ao jogador ✅ CORRIGIDO

**Correção (duas frentes).**

1. **Tetos derivados, não independentes.** `MAX_OURO`/`MAX_NIVEL` saíram do `SaveSystem` e
   passaram a vir de `BalanceCurves.OURO_MAXIMO` / `BalanceCurves.NIVEL_MAXIMO`, com
   `NIVEL_MAXIMO = 1 + OURO_MAXIMO / OURO_POR_NIVEL`. Como o nível real do jogo é
   `1 + int(ouro / 100)` (brief §4.6), o teto de nível agora é **exatamente** o nível
   correspondente ao teto de ouro — não há mais a inconsistência entre `MAX_NIVEL = 10_000`
   e o `1 + int(ouro/100)` que produzia nível 10.001.
2. **Teto aplicado também em memória.** `EconomyManager.ganhar_ouro()` limita o ouro a
   `BalanceCurves.OURO_MAXIMO`, e `_recalcular_nivel()` deriva o nível de
   `BalanceCurves.nivel_por_ouro()` — o jogo nunca produz um valor que o próprio save
   rejeitaria.
3. **Aviso ao jogador.** O sinal `SaveSystem.aviso_save(mensagem: String)` foi criado; todo
   clamp que altera um valor emite `push_warning` **e** o aviso. A HUD consome esse sinal.

**Bônus de gameplay (corrigido junto).** O nível do jogador passou a ser **monotônico**:
`_recalcular_nivel()` só sobe. Gastar ouro em upgrades reduz o saldo mas **não** faz o
jogador perder nível — como manda o brief §4.6 (o nível é sobre o ouro **total acumulado**).

**Verificação.** `TestePersistencia.gd`:
- teste 11 — save **autenticado** acima do teto → truncado **com aviso capturado** (o
  `aviso_save` foi conectado e o texto verificado), e o save **não** foi apagado;
- teste 15 — teto de ouro e de nível na economia + monotonicidade do nível (não desce ao
  gastar; sobe ao ganhar).

---

#### 3.16.6 LOW-02 — Comparação do HMAC em tempo constante ✅ CORRIGIDO

**Correção.** `_comparar_hmac(a, b)` percorre **todos** os bytes acumulando
`diferenca |= byte_a ^ byte_b` e só então decide — não sai no primeiro byte diferente.

**Nota de honestidade.** O achado original já dizia que o impacto prático era nulo (sem
oráculo de tempo remoto, chave no binário). A correção foi feita mesmo assim porque o
custo é de ~10 linhas e removes a classe inteira de erro.

**Verificação.** Coberto indiretamente pelos testes 4 e 6 (comparação de HMAC válido vs
inválido e malformado). Não há teste de timing — nem seria útil medir em máquina local.

---

#### 3.16.7 LOW-03 e LOW-04 — Limites em memória e validação de dano ✅ CORRIGIDOS

**LOW-03.** Teto de ouro em memória (`ganhar_ouro`) e nível derivado de
`BalanceCurves.nivel_por_ouro()` — detalhado em 3.16.5. Verificado no teste 15.

**LOW-04.** `Combat.aplicar_dano()` agora ignora dano não-positivo e não-finito:

```gdscript
if dano <= 0.0 or not is_finite(dano):
    return
```

Sem isso, dano negativo "curaria" o inimigo e dano zero reemitiria o sinal de derrota.
Verificado no `TestePersistencia.gd` teste 14.

---

#### 3.16.8 MED-02 e LOW-01 — Decisões conscientes de NÃO corrigir

**MED-02 (chave do HMAC no repositório).** **Mantido.** A chave é uma semente de
desenvolvimento declarada como tal no código. Num jogo single-player, offline, sem
leaderboard e sem economia compartilhada, o valor do HMAC é **detectar avarias e savescrokes
acidentais** — não impedir trapaça deliberada pelo dono do próprio save. Se houver Steam
Cloud, leaderboard ou economia competitiva, a semente passa a ser gerada por máquina no
build, e a proteção de leaderboard fica no lado do servidor de qualquer forma.

**LOW-01 (relógio do sistema).** **Mantido.** O teto de 24 h por ciclo já está implementado
(`SEGUNDOS_MAXIMOS_OFFLINE = 86400`) e o timestamp no futuro é neutralizado. O controle de
risco real — tempo autoritativo do servidor — só existe com servidor, e o MVP é offline.

**Documentar uma decisão de não corrigir é tão importante quanto corrigir:** estes dois achados
permanecem **abertos de forma consciente**, não esquecidos.

---

#### 3.16.9 Achados adicionais corrigidos durante a sessão

Não vinham do relatório do auditor, mas foram encontrados pelos testes reescritos:

| Achado | Correção | Verificação |
|--------|----------|-------------|
| Primeiro lançamento concedia **24 h de ouro grátis** (timestamp zero → `OfflineReward` interpretava como 24 h offline) | `SaveSystem.carregar()` grava `timestamp_saida = Time.get_unix_time_from_system()` quando **não há save nenhum** | `TestePersistencia.gd` teste 12 |
| Um JSON válido que **não é um save** era aceito como save | `_ler_dados_do_arquivo()` exige o campo `save_version` (todos os formatos de save o gravam) | `TestePersistencia.gd` teste 9 |
| Round-trip de float no JSON com `str()` — hipótese de falso positivo de adulteração | **Hipótese testada com amostra insuficiente: a REJEIÇÃO PRECISAVA SER CORRIGIDA.** O probe original (`TesteProbeFloat.gd`, removido após a verificação) mediu **0 divergências em 12 valores** e conclui que o HMAC v2 sobre floats era seguro. A medição real no motor (Godot 4.8, **50 000 amostras do range real do jogo**) encontrou **422 instabilidades (0,844%)**: o `str()` imprime 14 dígitos significativos e o JSON grava 15, então o round-trip devolvia um double vizinho e invalidava o HMAC de saves **legítimos**. A correção definitiva é a **quantização** (`snappedf(1e-6)`) aplicada **antes de gravar e antes de assinar** — 0 instabilidades na mesma amostra | `scripts/core/SaveIntegrity.gd:78` (`:100` `quantizar`), `:194` (`calcular_hmac_v4`) · suites `TestePersistencia.gd` (v3) e `TestePersistenciaV4.gd` |

---

## 4. O que foi verificado como **correto**

Esta seção é tão importante quanto a anterior: evita retrabalho e evita "corrigir" o que
já está certo. Tudo aqui foi verificado **por execução** no snapshot B.

| Item | Arquivo:linha | Verificação |
|------|----------------|-------------|
| JSON que não é objeto é rejeitado | `SaveSystem.gd:190` | `dados == null or typeof(dados) != TYPE_DICTIONARY` → lista `[1,2,3]`, número `123`, string `"abc"` e `null` caem no caminho seguro. A versão anterior (`if dados and ...`) rejeitava também `{}`; a atual aceita `{}` e usa os defaults — **correto**. |
| Tipos são validados (sem coerção silenciosa) | `SaveSystem.gd:355-370` | `_ler_bruto_int`/`_ler_bruto_float` aceitam apenas `TYPE_INT`/`TYPE_FLOAT`. `"abc"` → default (não 0 silencioso); `"12abc"` → default; `true` → default. |
| Faixas são aplicadas a **todos** os campos | `SaveSystem.gd:275-287` | `ouro`, `nivel`, `ouro_por_segundo`, `timestamp_saida`, `dano_clique`, `nivel_ops`, `nivel_dano`, `nivel_auto`, `leitura_*`, `olho_adaptacao`, `cooldown_troca` — todos com clamp. **Os campos que faltavam clamp na v1 (`nivel_ops`, `nivel_dano`) agora têm teto (`MAX_NIVEL_UPGRADE = 5000`)** — corrigido desde 14/12. |
| Ordem correta: **autenticar → depois sanitizar** | `SaveSystem.gd:231-290` | O HMAC é conferido sobre os valores brutos; os clamps vêm depois. Evita o falso positivo que apagaria o save de jogador legítimo (CRIT-03). **Confirmado por R5.** |
| NaN e Inf são rejeitados | `SaveSystem.gd:373-374` | `is_finite(valor)` → default. **Não há caminho para NaN**: o parser JSON do Godot **rejeita** os literais `NaN`/`Infinity` (verificado: `Parse JSON failed`) e `float("nan")`/`float("inf")` devolvem `0.0`. |
| `1e999` não corrompe a economia | `SaveSystem.gd:362`, `:373` | `JSON.parse_string("1e999")` → `inf`. Em `_ler_bruto_int`: `int(inf)` → `INT64_MIN` → clamp → 0. Em `_ler_bruto_float`: `is_finite(inf)` → falso → default. **Verificado: `{"ouro":1e999}` → 0, `{"ouro_por_segundo":1e999}` → default.** |
| `eixo_alvo` é validado contra allow-list | `SaveSystem.gd:290` | Valor fora de `["dps","cura","veneno"]` → `""`. Sem injeção de string em decisões do sistema adaptativo. |
| Timestamp no futuro é neutralizado | `SaveSystem.gd:292-295` + `OfflineReward.gd:21-22` | Corrigido para "agora" e recompensa zero. |
| Construção do HMAC segue a RFC 2104 | `SaveSystem.gd:478-513` | Padding da chave (32→64 bytes), `ipad`/`opad`, hash duplo e ordem fixa — **o valor gravado no jogo coincide byte a byte com o módulo `hmac` do Python**. |
| Ordem dos campos na mensagem é fixa e sem ambiguidade | `SaveSystem.gd:460-475` | Separador pipe e campos numéricos: não há colisão de parsing entre campos. |
| `flush()` antes de fechar | `SaveSystem.gd:115-117` | `store_string` → `flush` → `close`: o conteúdo chega ao disco antes do rename. |
| Temporário limpo em todos os erros | `SaveSystem.gd:122`, `:131`, `:143` | `_remover(_caminho_temp())` nos três caminhos de erro. Um `.tmp` órfão de uma queda de energia é sobrescrito no próximo save (sem impacto). |
| `resetar()` remove tudo | `SaveSystem.gd:349-353` | Remove `save.json`, `.tmp` e `.bak`. **Corrigido desde 14/12** (R-005). |
| `dano_clique` agora é persistido | `SaveSystem.gd:205` | **Corrigido desde 14/12** (R-006). |
| **Path traversal: impossível** | `SaveSystem.gd:15-20` | `SAVE_PATH_PADRAO` é constante e `caminho_save` só é alterado por código do próprio jogo — nenhum dado lido do save entra na construção de um caminho de arquivo. Não há escrita fora de `user://`. |
| Round-trip de float **estabilizado por quantização** (não por acaso do `str()`) | `scripts/core/SaveIntegrity.gd:78` (`:100` `quantizar`), `:194` (`calcular_hmac_v4`) | O `str()` do Godot imprime 14 dígitos e o JSON grava 15: o round-trip devolvia um double vizinho em ~0,844% das amostras (422 de 50 000) e invalidava o HMAC de saves legítimos. O valor persistido é **quantizado com `snappedf(1e-6)` antes de gravar e antes de assinar** — 0 instabilidades na mesma amostra. Na v4, os dicionários aninhados (missões/conquistas) passam pela **serialização canônica** (`canonicalizar`), que ordena as chaves e normaliza int/float, para que nem a ordem de inserção nem o round-trip do JSON mudem o hash. |
| Sem segredo de produção no repositório | — | Varredura em todo o repositório: apenas `CHAVE_BASE_HMAC` (semente de desenvolvimento, documentada como tal). Nenhuma chave de API, token, senha, credencial de Steam/Google Play ou string de conexão. |

---

## 5. Verificação de segredos e exposição de dados

### 5.1 Segredos hardcoded

**Nenhum segredo real encontrado.** Varredura por `api_key`, `secret`, `token`, `password`,
`senha`, `credential`, `private_key` e `BEGIN ... PRIVATE KEY` em todos os `.gd`, `.py`,
`.json`, `.godot`, `.tscn` e `.md` do repositório: os únicos achados são referências
documentais ao *Telegram bridge* do template de projeto (que não faz parte do jogo) e a
semente de desenvolvimento `CHAVE_BASE_HMAC` (MED-02).

### 5.2 Dados pessoais

**Nenhum dado pessoal (PII) é coletado, armazenado ou transmitido.** O save contém apenas
estado de jogo: ouro, nível, produção, níveis de upgrade, timestamps e os medidores do
sistema adaptativo.

### 5.3 Exposição em rede

**Nenhuma.** O jogo é single-player offline: sem API, sem servidor, sem multiplayer, sem
pagamento. **Não existe vetor de ataque remoto.** Isso reduz a quase todos os achados acima
a "integridade local", com exceção do MED-04 (perda silenciosa de progresso), que é um
problema de **disponibilidade** e atinge o jogador honesto.

---

## 6. Vetores de trapaça (resumo) — situação vigente

| Vetor | Como funciona | Impacto real | Situação |
|-------|---------------|---------------|----------|
| Edição direta de `save.json` | Altera qualquer campo | Trapaça local | **Fechado** — HMAC detecta a alteração e o estado volta ao padrão (CRIT-01/02) |
| Remover o campo `hmac` | Uma linha no editor de texto | Trapaça local | **Fechado** — HMAC ausente/malformado = adulteração (CRIT-02) |
| Reclamar `save_version: 1` | Uma linha no editor de texto | Trapaça local | **Fechado** — a v1 tem **o seu próprio** esquema de HMAC; rebaixar não desliga a verificação (HIGH-01) |
| Forjar save com a chave extraída do binário | Reimplementa o HMAC | Trapaça local | **Aberto e inevitável** — ofuscação, não segurança (MED-02, decisão consciente) |
| Rebobinar o relógio do sistema | 24 h de recompensa por ciclo | Trapaça local | **Limitado** a 24 h/ciclo (LOW-01, decisão consciente) |
| Apagar o `save.json` | Perde o progresso | Perda de dados | **Esperado** (jogador pode querer recomeçar) |
| **Salvar legítimo acima do teto** | Jogo normal, > 10⁹ de ouro | **Perda silenciosa de progresso** | **Fechado** — valor truncado no teto e **aviso explícito** ao jogador via `SaveSystem.aviso_save` (MED-04) |
| **Queda de energia na janela de escrita** | Entre os dois renomeações | **Perda total do save** | **Fechado** — fallback para `.bak` com promoção de volta para `save.json` (HIGH-02) |

---

## 7. Plano de correção — EXECUTADO (15/12/2026)

### Fase 0 — Antes do release — ✅ CONCLUÍDA

1. **CRIT-02** — ✅ em `SaveSystem.gd`: HMAC ausente ou malformado (≠ 64 hex) em save de
   versão atual é tratado como **adulteração**; o estado volta ao padrão.
2. **HIGH-01** — ✅ caminho de migração (v1 → v2) separado do caminho de verificação; a v1
   tem **esquema de HMAC próprio** (`_calcular_hmac_legada`), então rebaixar `save_version`
   **não** desliga a proteção.
3. **HIGH-02** — ✅ `carregar()` recorre ao `.bak` quando o `save.json` não existe ou está
   corrompido, e promove o backup de volta para `save.json`.
4. **MED-04 / LOW-03** — ✅ tetos alinhados entre memória e disco a partir de
   `BalanceCurves` (`OURO_MAXIMO`, `NIVEL_MAXIMO`, `nivel_por_ouro()`), e truncamento
   autenticado é comunicado ao jogador via o sinal `SaveSystem.aviso_save`.

> **1 e 2 foram feitos juntos** — o bypass de rebaixar a versão está fechado nos dois lados.

### Fase 1 — Ciclo seguinte — ✅ CONCLUÍDA

5. **MED-01** — ✅ resolvido (ver 3.6).
6. **MED-03** — ✅ limite de 64 KiB na leitura do save (`arquivo.get_length()`).
7. **MED-02** — ✅ mantida como **decisão consciente**: a semente embutida é ofuscação, não
   segurança; o checklist pede gerar por máquina apenas se existir Steam Cloud/leaderboard,
   com validação do lado do servidor (fora do escopo do jogo local).
8. **LOW-04** — ✅ `aplicar_dano()` ignora `dano <= 0.0` e valores não finitos.
9. **LOW-02** — ✅ comparação do HMAC em tempo constante (acumula o XOR de todos os bytes
   sem sair no primeiro comando).

### Fase 2 — Testes — ✅ CONCLUÍDA

Os dois arquivos de teste (`scripts/test/TestePersistencia.gd` e
`scripts/test/TestePersistenciaSaida.gd`) **passavam com o HMAC quebrado**, porque gravavam
e liam o mesmo valor vazio — o teste só provava que o round-trip funciona, não que a
integridade era detectada. (O snapshot B introduziu `caminho_save` configurável, o que
resolve o risco de a suíte sobrescrever o save real — mas a lacuna de cobertura permanecia.)

Todos os casos sugeridos foram implementados e **verificados em runtime**:

| Caso sugerido | Teste correspondente | Resultado |
|---|---|---|
| save adulterado **com** HMAC errado | `TestePersistencia.gd` — teste de adulteração | ✅ campos voltam ao padrão |
| save adulterado **sem** o campo `hmac` | `TestePersistencia.gd` — HMAC ausente | ✅ campos voltam ao padrão |
| save com `save_version` adulterada | `TestePersistencia.gd` — downgrade de versão | ✅ verificado com o esquema legado |
| save **legítimo** com `nivel` acima do teto | `TestePersistencia.gd` — teto de nível | ✅ preservado conforme o teto derivado |
| save **legítimo** com `ouro` acima do teto | `TestePersistencia.gd` — teto de ouro | ✅ truncado **com aviso** (sem perda silenciosa) |
| save com tipo errado (`"ouro":"abc"`) | `TestePersistencia.gd` — tipos inválidos | ✅ default |
| save com `1e999` | `TestePersistencia.gd` — saneamento de NaN/Inf | ✅ valor saneado |
| queda de energia entre os dois renomeações | `TestePersistencia.gd` — recuperação do `.bak` | ✅ progresso do backup recuperado |
| HMAC ausente + JSON válido | `TestePersistencia.gd` — detecção de adulteração | ✅ rejeitado |
| JSON inválido | `TestePersistencia.gd` — fallback para `.bak` | ✅ recuperado |

**Evidência de execução (15/12/2026):**

| Suíte | Resultado |
|---|---|
| `scripts/test/TestePersistencia.gd` | **93 ✅ / 0 ❌** |
| `scripts/test/TesteCurvas.gd` | **382 ✅ / 0 ❌** |
| `scripts/test/TestePersistenciaSaida.gd` | **9 ✅ / 0 ❌** |

### Fase 1 — Ciclo seguinte

5. **MED-01** — resolvido (ver 3.6).
6. **MED-03** — limite de tamanho na leitura do save (`arquivo.get_length()`).
7. **MED-02** — manter a semente como ofuscação; gerar por máquina **apenas** se existir
   Steam Cloud/leaderboard, e ainda assim com validação do lado do servidor.
8. **LOW-04** — `aplicar_dano()`: ignorar `dano <= 0.0`.
9. **LOW-02** — comparação constante do HMAC (opcional, sem impacto prático).

### Fase 2 — Testes (hoje não há cobertura para nada disso)

Os dois arquivos de teste (`scripts/test/TestePersistencia.gd` e
`scripts/test/TestePersistenciaSaida.gd`) **passavam com o HMAC quebrado**, porque gravavam
e liam o mesmo valor vazio — o teste só provava que o round-trip funciona, não que a
integridade era detectada. (O snapshot B introduziu `caminho_save` configurável, o que
resolve o risco de a suíte sobrescrever o save real — mas a lacuna de cobertura permanece.)
Casos necessários:

- save adulterado **com** HMAC errado → os campos voltam ao padrão;
- save adulterado **sem** o campo `hmac` → os campos voltam ao padrão;
- save com `save_version` adulterada → os campos voltam ao padrão;
- save **legítimo** com `nivel` acima de `MAX_NIVEL` → **preservado** (regressão do
  CRIT-03);
- save **legítimo** com `ouro` acima de `MAX_OURO` → comportamento definido (nada de
  truncamento silencioso — MED-04);
- save com tipo errado (`"ouro":"abc"`) → default;
- save com `1e999` → valor saneado, sem NaN/Inf;
- queda de energia entre os dois renomeações → o progresso do `.bak` é recuperado.

---

## 8. Comparação com a auditoria de 14/12

| # | Item da auditoria de 14/12 | Situação em 15/12 |
|---|---------------------------|-------------------|
| R-001 | Save em texto plano sem criptografia | **Mantido (e irrelevante)** — em jogo local, o que importa é a *integridade*, não a *confidencialidade*. O HMAC cobre a integridade. |
| R-002 | Sem verificação de integridade (HMAC) | **Implementado** — e **corrigido durante esta auditoria** (CRIT-01 → OK). Restam os bypasses CRIT-02 e HIGH-01. |
| R-003 | Sem validação de tipos/ranges | **CORRIGIDO** — `_ler_bruto_int`/`_ler_bruto_float` + clamps posteriores (`:194-290`). Piso mínimo corrigido no meio da auditoria (MED-01). |
| R-004 | `timestamp_saida` manipulável | **Parcialmente** — futuro é neutralizado; passado depende do relógio do jogador (LOW-01, inerente a jogo offline). |
| R-005 | `resetar()` não remove o save | **CORRIGIDO** (`:349-353`) |
| R-006 | `dano_clique` não persistido | **CORRIGIDO** (`:205`) |
| R-007 | `aplicar_dano()` sem validar dano negativo | **Ainda aberto** (LOW-04) |
| R-008 | Segredos expostos | **OK** — nenhum encontrado |
| R-009 | Exposição em rede | **OK** — nenhuma |
| R-010 | Keystore Android | Fora do escopo desta auditoria |

---

## 9. Conclusão

O projeto evoluiu muito desde 14/12: a validação de tipo e faixa do save, a escrita em
arquivo temporário, a persistência de `dano_clique`, a remoção correta no reset, a
neutralização de timestamp futuro e — no meio desta auditoria — **o HMAC funcionando e a
ordem de verificação correta**.

**A criptografia está certa.** O HMAC gravado pelo jogo coincide byte a byte com o cálculo
independente do módulo `hmac` do Python, e a adulteração com HMAC errado é detectada. O
que resta não são falhas de criptografia, são **falhas de contorno da verificação**: a
condição única em `SaveSystem.gd:235` permite desligar a checagem de duas maneiras
trivais (campo `hmac` vazio e `save_version` adulterada). Uma linha de código, dois
bypasses.

E há dois problemas que **não são de segurança clássica, mas são os que machucam o
jogador honesto**:

- **MED-04**: valores autenticados acima do teto são truncados silenciosamente a cada
  carregamento, porque o ouro não é limitado em memória;
- **HIGH-02**: a queda de energia entre os dois renomeações deixa o progresso intacto no
  `.bak` — que o jogo nunca lê.

A honestidade do relatório é o ponto principal dele: **nenhum achado envolve rede,
servidor, dados de terceiros ou credenciais.** O jogo permanece com superfície de ataque
quase nula. A proteção de integridade do save é ofuscação, não segurança — e está
documentada como tal no código. O trabalho de segurança que realmente importa aqui é
**não quebrar o jogador legítimo** e **fechar os dois bypasses de uma linha**.

---

**Fim do relatório.**
