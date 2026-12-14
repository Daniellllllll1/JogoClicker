# Relatório de Auditoria de Segurança — Jogo Cliker (RPG Clicker Incremental)

**Projeto:** Jogo Cliker  
**Engine:** Godot 4.8 + GDScript  
**Plataformas alvo:** Windows (Steam/PC) — Android (futuro)  
**Data da auditoria:** 14/12/2026  
**Auditor:** Especialista em Segurança / Auditoria (subagente)  
**Escopo:** 7 scripts GDScript + sistema de save + recomendações Android

---

## 1. Resumo Executivo

Não foram encontrados segredos hardcoded, chaves de API, senhas ou dados pessoais expostos no código. O jogo não utiliza autenticação, API externa nem pagamento — reduzindo significativamente a superfície de ataque.

No entanto, o **sistema de save é o ponto mais crítico**: armazena todo o progresso em `user://save.json` em texto simples (JSON), sem criptografia e sem verificação de integridade. Um jogador com acesso ao arquivo pode editar manualmente ouro, nível, produção por segundo e timestamp de saída, permitindo trapaça (cheating) direta e ilegítima progressão.

**Risco geral do MVP: MÉDIO** (devido ao save não protegido; não expõe dados de terceiros nem permite ataque remoto).

---

## 2. Auditoria dos 7 Scripts GDScript

Abaixo, cada script é analisado com suas vulnerabilidades, nível de risco e mitigação sugerida.

### 2.1 SaveSystem.gd (`scripts/autoload/SaveSystem.gd`)

**Classificação:** Autoload (singleton), responsável por salvar/carregar todo o progresso.

| Item | Observação | Risco | Mitigação |
|------|-----------|-------|-----------|
| **Caminho do save** | `user://save.json` — padrão do Godot, texto simples | **Alto** | Adicionar verificação de integridade (HMAC/checksum) e, opcionalmente, ofuscação/criptografia leve para desktop. |
| **Sem criptografia** | JSON gravado em texto plano via `JSON.stringify` + `store_string` | **Alto** | Qualquer editor de texto pode alterar ouro, nível, etc. Usar criptografia simétrica (ex: chave derivada no jogo) ou assinatura HMAC. |
| **Sem validação de tipos** | `dados.get("ouro", 0)` retornado como Variant; `int()` pode falhar com strings não numéricas | **Médio** | Validar que cada campo é do tipo esperado antes de atribuir. Usar `typeof()` ou `is_instance_of()`. |
| **Sem validação de ranges** | Ouro pode ser negativo, nível pode ser 0 ou 999999, `ouro_por_segundo` pode ser negativo | **Médio** | Impor limites mínimos/máximos ao carregar (ex: ouro >= 0, nível >= 1, ouro_por_segundo > 0). |
| **`resetar()` não remove o arquivo** | Abre em WRITE e fecha sem escrever conteúdo, deixando arquivo vazio ou truncado | **Baixo** | Chamar `DirAccess.remove(SAVE_PATH)` ou gravar estado padrão antes de fechar. |
| **Carregamento automático em `_ready()`** | O save é carregado na inicialização do singleton; falha silenciosa se JSON estiver corrompido | **Médio** | Envolver `JSON.parse_string` em verificação de erro; fallback para valores padrão se parse falhar. |
| **Não há detecção de adulteração** | Nenhum checksum, HMAC ou assinatura para detectar edição manual | **Alto** | Calcular HMAC-SHA256 dos dados com chave embutida (ofuscada) e verificar ao carregar. |

**Veredito:** VULNERÁVEL a edição manual de save. Risco: **ALTO** para integridade do progresso local.

---

### 2.2 Main.gd (`scripts/Main.gd`)

**Classificação:** Cena principal, loop do jogo, coordena entre subsistemas.

| Item | Observação | Risco | Mitigação |
|------|-----------|-------|-----------|
| **Confia cegamente em SaveSystem** | Lê `save.ouro`, `save.nivel`, `save.ouro_por_segundo` sem validação | **Médio** | Validar valores carregados antes de usar (sanity check). |
| **Recompensa offline não sanitizada** | `ouro += int(recompensa_offline)` aceita qualquer valor retornado por `OfflineReward.calcular_recompensa()` | **Médio** | Validar que a recompensa offline está dentro de limites esperados. |
| **Cálculo de nível baseado em ouro manipulável** | `nivel = combat.calcular_nivel(ouro)` — se ouro for inflado via save, nível sobe injustamente | **Médio** | Calcular nível a partir de atributos validados, não diretamente de ouro bruto do save. |
| **Salva no fechamento da janela** | `NotificationWMCloseRequest` grava estado atual no save — comportamento esperado, mas sem integridade | **Baixo** (funcionalmente) | Combinar com integridade do save (ver SaveSystem). |
| **Sincronização de dano_clique** | Lê `upgrades.dano_clique` (não salvo no SaveSystem) — inconsistência de persistência | **Baixo** | Salvar `dano_clique` no SaveSystem ou remover da dependência cruzada. |

**Veredito:** Sem problemas críticos de execução, mas propaga dados não validados do save. Risco: **MÉDIO**.

---

### 2.3 HUD.gd (`scripts/ui/HUD.gd`)

**Classificação:** Interface de usuário, apenas exibe valores.

| Item | Observação | Risco | Mitigação |
|------|-----------|-------|-----------|
| **Apenas exibição** | Não altera estado do jogo; só formata texto para Label | **Baixo** | Nenhuma ação crítica necessária. |
| **Formatação de texto** | `"%d" % ouro`, `"%.1f" % ouro_por_segundo` — se receber valores inesperados (ex: muito grandes), pode afetar layout visual | **Baixo** | Limitar casas decimais e truncar valores exibidos se necessário. |

**Veredito:** Sem problemas críticos. Risco: **BAIXO**.

---

### 2.4 Upgrades.gd (`scripts/ui/Upgrades.gd`)

**Classificação:** Tela de upgrades, modifica `SaveSystem.ouro` diretamente.

| Item | Observação | Risco | Mitigação |
|------|-----------|-------|-----------|
| **Verifica ouro no SaveSystem** | `SaveSystem.ouro >= custo` — se o save foi adulterado com ouro infinito, upgrades são gratuitos | **Médio** | Combinar com integridade do save; validar que ouro não é negativo antes da compra. |
| **Subtração direta de ouro** | `SaveSystem.ouro -= custo` sem checar underflow (ouro não pode ser negativo em jogo legítimo) | **Baixo** | Garantir que `SaveSystem.ouro >= 0` após subtração. |
| **`dano_clique` não é persistido no SaveSystem** | Modificado localmente; Main.gd lê de `upgrades.dano_clique`, não do save — perda de progresso ao recarregar | **Baixo** | Adicionar `dano_clique` ao dicionário de save do SaveSystem. |
| **Custo exponencial não limitado** | `pow(1.5, nivel_ops)` cresce sem limite; em nível muito alto pode overflow de `int` | **Baixo** | Limitar nível máximo de upgrades. |

**Veredito:** Funcional, mas depende de save íntegro. Risco: **MÉDIO**.

---

### 2.5 Combat.gd (`scripts/game/Combat.gd`)

**Classificação:** Lógica de combate por clique e cálculo de nível.

| Item | Observação | Risco | Mitigação |
|------|-----------|-------|-----------|
| **`aplicar_dano(dano)` não valida dano negativo** | Se chamado com `dano < 0`, cura o inimigo (vida aumenta) | **Baixo** | Validar `dano >= 0` antes de subtrair. |
| **`calcular_nivel(ouro_total)`** | Divisão inteira `ouro_total / 100`; ouro negativo resulta em nível 0 ou negativo | **Baixo** | Validar `ouro_total >= 0`; piso de nível mínimo 1. |
| **Escalonamento indefinido** | `inimigo_numero` cresce infinitamente; vida e recompensa escalam linearmente | **Baixo** (jogabilidade, não segurança) | Limitar número máximo de inimigos ou usar escalonamento limitado. |
| **Recompensa base fixa** | `recompensa_base = 5 + (inimigo_numero * 2)` — previsível, sem aleatoriedade | **Baixo** | Não é vulnerabilidade de segurança. |

**Veredito:** Sem problemas críticos de segurança. Risco: **BAIXO**.

---

### 2.6 OfflineReward.gd (`scripts/game/OfflineReward.gd`)

**Classificação:** Calcula recompensa pelo tempo offline.

| Item | Observação | Risco | Mitigação |
|------|-----------|-------|-----------|
| **Confia em `timestamp_saida` do save** | Jogador pode definir timestamp no passado distante para maximizar recompensa offline | **Médio** | Limitar tempo offline máximo (já feito: 86400s), mas também validar que timestamp não é anterior à data de lançamento do jogo / versão. |
| **`ouro_por_segundo_base` hardcoded como 1.0** | Não usa o `ouro_por_segundo` real do jogador — subestima recompensa para jogadores avançados | **Baixo** (balanceamento) | Usar `SaveSystem.ouro_por_segundo` na fórmula. |
| **Não valida se timestamp é futuro** | `agora <= timestamp_saida` retorna 0 — comportamento seguro, mas não loga tentativa | **Baixo** | Opcional: logar timestamps suspeitos para detecção de trapaça. |
| **Conversão `int(recompensa)`** | Trunca casas decimais; sem impacto de segurança | **Baixo** | Nenhuma. |

**Veredito:** Manipulável via save (timestamp). Risco: **MÉDIO**.

---

### 2.7 EventManager.gd (`scripts/game/EventManager.gd`)

**Classificação:** Gerencia evento recorrente de bônus temporário.

| Item | Observação | Risco | Mitigação |
|------|-----------|-------|-----------|
| **Estado puramente local** | `evento_ativo`, `tempo_restante`, `bonus_multiplicador` — não persiste, não afeta save | **Baixo** | Nenhuma ação necessária. |
| **Multiplicador fixo (2.0)** | Aplicado no cálculo de ouro por segundo e dano de clique em Main.gd | **Baixo** | Não é vulnerabilidade. |
| **Sinais para HUD** | Emite `evento_iniciado`, `evento_encerrado`, `tempo_evento_atualizado` | **Baixo** | Nenhuma. |

**Veredito:** Sem problemas críticos. Risco: **BAIXO**.

---

## 3. Análise do Sistema de Save (`user://save.json`)

### 3.1 Estrutura atual

```json
{
  "ouro": 0,
  "nivel": 1,
  "ouro_por_segundo": 1.0,
  "timestamp_saida": 0
}
```

### 3.2 Risco de edição manual pelo jogador

**Risco: ALTO**

O arquivo `user://` no Windows aponta para `%APPDATA%/Godot/app_userdata/<projeto>/save.json`. Qualquer jogador com acesso ao computador pode:

1. Abrir o `save.json` em qualquer editor de texto.
2. Alterar `"ouro"` para um valor muito alto (ex: 999999999).
3. Alterar `"nivel"` para qualquer valor.
4. Alterar `"timestamp_saida"` para um valor antigo para maximizar recompensa offline (limitado a 24h por `SEGUNDOS_MAXIMOS_OFFLINE`, mas ainda assim vantajoso).
5. Salvar e reabrir o jogo — todas as alterações são aceitas sem questionamento.

### 3.3 Impacto

- **Trapaça (cheating):** Ouro infinito, nível máximo instantâneo, upgrades gratuitos.
- **Progresso ilegítimo:** Não afeta outros jogadores (jogo single-player offline), mas compromete a integridade de conquistas, leaderboards locais e eventuais integrações Steam.
- **Não há exposição de dados de terceiros:** O save é local e não contém PII.

### 3.4 Sugestões de mitigação (MVP)

| Prioridade | Medida | Descrição |
|------------|--------|-----------|
| **Obrigatória** | Validação de sanidade ao carregar | No `carregar()`, verificar que `ouro >= 0`, `nivel >= 1`, `ouro_por_segundo > 0`, `timestamp_saida` é um valor razoável. Se inválido, usar valores padrão. |
| **Obrigatória** | Verificação de integridade (HMAC) | Calcular HMAC-SHA256 dos campos com uma chave embutida (ofuscada no código) e armazenar no save. Ao carregar, recalcular e comparar. Se não corresponder, resetar para padrão. |
| **Recomendada** | Ofuscação leve do JSON | Em vez de `JSON.stringify` direto, aplicar transformação reversível simples (ex: base64 ou XOR com chave fixa) para desencorajar edição casual. Não substitui criptografia real. |
| **Opcional (futuro)** | Criptografia simétrica | Para builds de distribuição, criptografar o conteúdo do save com chave derivada em tempo de execução. |
| **Opcional** | Log de adulteração | Se integridade falhar, registrar evento (ex: print no console do editor) para detecção durante desenvolvimento. |

---

## 4. Verificação de Segredos e Exposição de Dados

### 4.1 Busca por segredos hardcoded

Foram examinados os 7 scripts. **Não foram encontrados:**
- Chaves de API
- Senhas
- Tokens de autenticação
- Strings de conexão de banco de dados
- Chaves de criptografia
- Credenciais de Steam/Google Play

### 4.2 Dados sensíveis

**Não há dados pessoais (PII) coletados, armazenados ou transmitidos.** O save contém apenas:
- Ouro (moeda do jogo)
- Nível
- Produção por segundo
- Timestamp de saída

### 4.3 Exposição em rede

O jogo é single-player offline. Não há:
- API externa
- Servidor backend
- Comunicação de rede
- Multiplayer

**Veredito:** Sem problemas de exposição de dados ou segredos. Risco: **BAIXO**.

---

## 5. Riscos de Trapaça (Cheating) via Modificação do Save

### 5.1 Vetores de ataque identificados

| Vetor | Como funciona | Impacto |
|-------|--------------|---------|
| **Edição direta de `user://save.json`** | Jogador altera `"ouro"` para valor alto | Ouro infinito, upgrades gratuitos, nível inflado |
| **Manipulação de `timestamp_saida`** | Jogador define timestamp antigo para ganhar recompensa offline máxima | Ouro offline ilimitado (limitado a 24h, mas ainda assim vantajoso) |
| **Remoção/corrompimento do save** | Jogador deleta o arquivo | Progresso perdido (perda de dados, não trapaça) |

### 5.2 Mitigações recomendadas

#### A curto prazo (MVP — Windows)

1. **Validar campos ao carregar** (`SaveSystem.carregar()`):
   ```gdscript
   func _validar_dados(dados: Dictionary) -> bool:
       if not dados.has("ouro") or not dados.has("nivel"): return false
       if typeof(dados["ouro"]) != TYPE_INT: return false
       if dados["ouro"] < 0: return false
       if dados["nivel"] < 1: return false
       if typeof(dados["ouro_por_segundo"]) != TYPE_FLOAT: return false
       if dados["ouro_por_segundo"] <= 0: return false
       return true
   ```

2. **HMAC de integridade**:
   - Adicionar constante `CHAVE_HMAC` (ofuscada) no SaveSystem.
   - Ao salvar: calcular HMAC dos campos e armazenar `"_hmac"`.
   - Ao carregar: recalcular HMAC e comparar com o armazenado. Se diferente, resetar.

3. **Limitar valores extremos**:
   - Ouro máximo: ex. 10^9
   - Nível máximo: ex. 10.000
   - `ouro_por_segundo` máximo: ex. 10^6

#### B longo prazo (Android + Steam)

4. **Criptografia do save** para builds de distribuição.
5. **Steam Cloud Save** (se distribuído via Steam) — sincronização com validação no lado do cliente Steam.
6. **Assinatura do APK** e obfuscação de código (ver seção 6).

---

## 6. Recomendações para Exportação Android (Futuro)

Quando o suporte a Android for adicionado, o seguinte deve ser implementado:

### 6.1 Keystore e assinatura de APK

| Item | Recomendação |
|------|-------------|
| **Keystore** | Gerar keystore JKS com `keytool` (JDK 25 já disponível). Usar algoritmo RSA-2048 ou EC, validade mínima de 25 anos. |
| **Senha do keystore** | Armazenar em variável de ambiente ou arquivo protegido; **nunca commitar no Git**. |
| **Alias da chave** | Usar alias único para o projeto (ex: `jogocliker`). |
| **Assinatura de APK** | Assinar todo APK de release com a mesma chave. Não usar chaves de debug para release. |
| **Google Play App Signing** | Ativar assinatura gerenciada pelo Google Play para proteger a chave de upload. |

### 6.2 Proteção do save no Android

- No Android, `user://` aponta para o diretório privado do app (`/data/data/<package>/files/`), acessível apenas com root. Em dispositivos rooteados, o save ainda pode ser lido/editado.
- Recomendação: aplicar a mesma verificação de integridade (HMAC) e validação de sanidade usadas no Windows.
- Considerar criptografia do save para builds de release no Android.

### 6.3 Outras boas práticas Android

| Item | Recomendação |
|------|-------------|
| **ProGuard/R8** | Ativar ofuscação de código no build de release (Godot tem suporte limitado; verificar templates de exportação Android). |
| **Não incluir segredos no APK** | Chaves HMAC ou de criptografia não devem estar em texto claro no GDScript compilado. Ofuscar ou derivar em tempo de execução. |
| **Permissões mínimas** | Declarar apenas permissões estritamente necessárias no `AndroidManifest.xml`. |
| **Debug desabilitado** | Desativar depuração remota e logging verbose em builds de release. |

---

## 7. Relatório de Risco por Item

Abaixo, lista consolidada com nível de risco (Baixo / Médio / Alto), impacto e prioridade de correção.

| # | Item | Arquivo(s) | Risco | Impacto | Prioridade |
|---|------|------------|-------|---------|------------|
| R-001 | Save em texto plano sem criptografia | SaveSystem.gd | **ALTO** | Edição manual do save permite trapaça (ouro, nível, upgrades) | Obrigatória (MVP) |
| R-002 | Sem verificação de integridade (checksum/HMAC) | SaveSystem.gd | **ALTO** | Adulteração do save não detectada | Obrigatória (MVP) |
| R-003 | Sem validação de tipos/ranges ao carregar save | SaveSystem.gd, Main.gd | **MÉDIO** | Valores inválidos (negativos, extremos) aceitos silenciosamente | Obrigatória (MVP) |
| R-004 | `timestamp_saida` manipulável para recompensa offline | OfflineReward.gd, SaveSystem.gd | **MÉDIO** | Jogador ganha ouro offline não merecido | Obrigatória (MVP) |
| R-005 | `resetar()` não remove o save corretamente | SaveSystem.gd | **BAIXO** | Arquivo vazio/truncado pode causar comportamento inesperado | Importante |
| R-006 | `dano_clique` não persistido no SaveSystem | Upgrades.gd, Main.gd | **BAIXO** | Perda de progresso de dano de clique ao recarregar | Importante |
| R-007 | `aplicar_dano()` não valida dano negativo | Combat.gd | **BAIXO** | Dano negativo cura o inimigo (exploração menor) | Opcional |
| R-008 | Segredos / dados pessoais expostos | (nenhum) | **BAIXO** | Nenhum encontrado no escopo atual | — |
| R-009 | Exposição em rede / API externa | (nenhum) | **BAIXO** | Jogo é offline single-player | — |
| R-010 | Keystore e assinatura Android ausentes | (futuro) | **MÉDIO** | Quando Android for adicionado, APK precisa de assinatura adequada | Para release Android |

### Legenda de níveis de risco

- **ALTO:** Exploração direta e trivial (edição de arquivo de texto). Compromete integridade do jogo.
- **MÉDIO:** Exploração possível com conhecimento básico; impacto moderado.
- **BAIXO:** Difícil de explorar ou impacto mínimo na jogabilidade/segurança.

---

## 8. Plano de Correção Sugerido (MVP)

### Fase 1 — Correções obrigatórias (antes do build Windows)

1. **SaveSystem.gd:** Adicionar validação de tipos e ranges em `carregar()`.
2. **SaveSystem.gd:** Adicionar HMAC de integridade (salvar + verificar ao carregar).
3. **SaveSystem.gd:** Corrigir `resetar()` para remover ou sobrescrever o arquivo adequadamente.
4. **OfflineReward.gd:** Validar `timestamp_saida` (não futuro, não anterior à versão do jogo).
5. **Main.gd:** Sanity check nos valores carregados do SaveSystem antes de usar.

### Fase 2 — Correções importantes (antes do release)

6. **Upgrades.gd:** Persistir `dano_clique` no SaveSystem.
7. **Combat.gd:** Validar `dano >= 0` em `aplicar_dano()`.
8. **Upgrades.gd:** Limitar nível máximo de upgrades para evitar overflow.

### Fase 3 — Android (futuro)

9. Gerar keystore de assinatura com `keytool`.
10. Configurar exportação Android com APK assinado.
11. Aplicar mesma integridade de save no Android.
12. Revisar permissões do `AndroidManifest.xml`.

---

## 9. Conclusão

O projeto "Jogo cliker" está em estágio inicial e possui uma superfície de ataque reduzida (offline, single-player, sem autenticação, sem API). O principal risco de segurança é o **sistema de save não protegido**, que permite trapaça trivial por edição manual do arquivo JSON.

Para o MVP de Windows, recomenda-se implementar **validação de sanidade** e **verificação de integridade (HMAC)** no SaveSystem antes do build de release. Quando o Android for adicionado, será necessário configurar **keystore de assinatura de APK** e estender as mesmas proteções de save para o ambiente móvel.

Não foram encontrados segredos, chaves de API ou dados pessoais expostos no código auditado.

---

**Fim do relatório.**
