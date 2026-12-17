# Plano: <Nome da Feature>

> Preencha este arquivo para toda feature nova. Substitua os campos entre `< >`.
> A fonte da verdade do design do jogo é `docs/plans/2026-12-14-brief-design-jogo-clicker.md` —
> este plano não pode contradizê-lo sem justificação explícita.

## 1. Goal

<Uma frase com o resultado observável ao final da feature.>

## 2. Architecture

<2–3 frases sobre a abordagem: quais sistemas mudam, quais são criados, como o dado
flui e onde a responsabilidade mora. Cite os caminhos exatos dos arquivos.>

## 3. Tech Stack

- Godot 4.8 stable + GDScript
- <demais libs / ferramentas usadas>

## 4. Responsáveis

| Atividade | Responsável |
|---|---|
| Definir objetivo e escopo | Humano |
| Aprovar plano e critérios de aceite | Humano |
| Escrever código e testes | Agente |
| Revisar diffs e decidir merge | Humano |
| Comandos destrutivos / deploy | Humano (autorização explícita) |

## 5. Tarefas

> Divida em etapas de 2–5 min. Cada etapa: **um** caminho de arquivo, **um** comando
> com saída esperada, **um** critério de aceite. Marque a evidência real à medida que
> executa — não no final.

### Step 1 — <Nome da ação>

- **Arquivo(s):** `<caminho/exato>`
- **Comando:** `<comando>`
- **Saída esperada:** `<saída literal>`
- **Aceite:** <condição verificável>
- **Evidência:** _(preencher após executar)_

### Step 2 — <Próxima ação>

- **Arquivo(s):** `<caminho/exato>`
- **Comando:** `<comando>`
- **Saída esperada:** `<saída literal>`
- **Aceite:** <condição verificável>
- **Evidência:** _(preencher após executar)_

## 6. Critérios de aceite globais (AC)

> Formato obrigatório do AGENTS.md §6. Cada AC precisa de cenário, ação, resultado
> esperado, efeito colateral proibido, método de verificação e prioridade.

```
AC-001: <comportamento observável>
- Scenario: <condição inicial>
- Action: <gatilho único>
- Expected: <resultado observável>
- Must not: <efeito colateral proibido, se aplicável>
- Verification: <método e evidência>
- Priority: Required | Important | Optional
```

## 7. Definition of Done

- [ ] Todos os ACs `Required` verificados, com evidência (comando + saída) registrada
- [ ] Testes passando (cobertura ≥ 80% nos módulos tocados)
- [ ] Build/headless sem erro de parse
- [ ] `code-reviewer` executado, issues CRITICAL/HIGH resolvidas
- [ ] `security-reviewer` executado se houve I/O de arquivo, input externo ou crypto
- [ ] Documentação/codemap atualizado
- [ ] Commit com mensagem no formato `<type>: <descrição>`
- [ ] PR revisado pelo humano
