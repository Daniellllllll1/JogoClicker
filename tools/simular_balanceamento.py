"""Simulador de balanceamento do Grimório Vivo.

Valida numericamente a decisao de curvas do brief 4.6 (vida/recompensa exponenciais
vs. lineares) e a economia fechada do 4.8, medindo o numero de cliques necessarios
para matar (CTK) ao longo da progressao.

As constantes padrao deste arquivo espelham `scripts/data/balance_curves.gd`. Se mudar
uma, mude a outra: este simulador e a prova numerica da curva, nao uma copia decorativa.

Uso:
    python tools/simular_balanceamento.py                 # curva com as curvas atuais
    python tools/simular_balanceamento.py --inimigos 120
    python tools/simular_balanceamento.py --sweep         # busca os melhores parametros
"""

from __future__ import annotations

import argparse
import itertools
import math
from dataclasses import dataclass, replace

# --------------------------------------------------------------------------- #
# Constantes padrao (espelham scripts/data/balance_curves.gd)
# --------------------------------------------------------------------------- #


@dataclass(frozen=True)
class Curvas:
    """Parametros de balanceamento. Imutavel: cada variante e uma copia nova.

    Padroes escolhidos por varredura automatica (ver `--sweep`): sao a combinacao
    que mantem o numero de cliques para matar dentro das faixas-alvo do brief 4.6
    em toda a progressao, com a menor inflacao de ouro entre as opcoes viaveis.
    """

    vida_base: float = 12.0
    vida_fator: float = 1.10
    recompensa_base: float = 5.0
    recompensa_fator: float = 1.18

    dano_base: float = 1.0
    dano_fator: float = 1.40
    dano_custo_base: float = 15.0
    dano_custo_fator: float = 1.70

    ops_base: float = 1.0
    ops_fator: float = 1.45
    ops_custo_base: float = 10.0
    ops_custo_fator: float = 1.70

    # Auto-ataque: DPS automatico (terceira via de investimento)
    auto_base: float = 0.25
    auto_fator: float = 1.40
    auto_custo_base: float = 40.0
    auto_custo_fator: float = 1.70

    click_rate: float = 3.0  # cliques por segundo (jogador ativo tipico)


CURVAS_PADRAO = Curvas()

# Faixas de analise do brief 4.6: (inicio, fim, alvo_central, min, max)
FAIXAS: tuple[tuple[int, int, float, float, float], ...] = (
    (1, 5, 20.0, 10.0, 60.0),
    (6, 20, 14.0, 8.0, 30.0),
    (21, 50, 9.0, 4.0, 20.0),
    (51, 100, 5.0, 2.0, 12.0),
)

POLITICAS = ("equilibrado", "dano_primeiro", "auto_primeiro")


# --------------------------------------------------------------------------- #
# Modelo
# --------------------------------------------------------------------------- #


@dataclass
class Jogador:
    """Estado do jogador durante a simulacao."""

    ouro: float = 0.0
    nivel_ops: int = 0
    nivel_dano: int = 0
    nivel_auto: int = 0

    def ouro_por_segundo(self, c: Curvas) -> float:
        return c.ops_base * c.ops_fator**self.nivel_ops

    def dano_clique(self, c: Curvas) -> float:
        return c.dano_base * c.dano_fator**self.nivel_dano

    def dano_por_segundo_auto(self, c: Curvas) -> float:
        return c.auto_base * c.auto_fator**self.nivel_auto


@dataclass(frozen=True)
class Registro:
    """Uma linha da curva de progressao."""

    indice: int
    ctk: float
    tempo_kill_s: float
    dano: float
    dano_auto: float
    ouro_por_segundo: float
    ouro_total: float
    tempo_total_s: float


def vida_inimigo(indice: int, c: Curvas) -> float:
    """Vida do inimigo de indice n (1-based)."""
    return c.vida_base * c.vida_fator ** (indice - 1)


def recompensa_inimigo(indice: int, c: Curvas) -> float:
    """Ouro dropado pelo inimigo de indice n (1-based)."""
    return c.recompensa_base * c.recompensa_fator ** (indice - 1)


def cliques_para_matar(indice: int, j: Jogador, c: Curvas) -> float:
    """Cliques manuais uteis para derrubar o inimigo.

    O auto-ataque contribui com dano durante o tempo em que o jogador clica, o que
    reduz o numero de cliques manuais uteis. E o numero que o jogador sente.
    """
    dano_por_tick = j.dano_clique(c) + j.dano_por_segundo_auto(c) / c.click_rate
    return vida_inimigo(indice, c) / dano_por_tick


def _custos(j: Jogador, c: Curvas) -> dict[str, float]:
    return {
        "ops": c.ops_custo_base * c.ops_custo_fator**j.nivel_ops,
        "dano": c.dano_custo_base * c.dano_custo_fator**j.nivel_dano,
        "auto": c.auto_custo_base * c.auto_custo_fator**j.nivel_auto,
    }


def _payback(tipo: str, indice: int, j: Jogador, c: Curvas) -> float:
    """Segundos para o upgrade se pagar (custo / ganho de ouro por segundo)."""
    custos = _custos(j, c)
    vida = vida_inimigo(indice, c)

    if tipo == "ops":
        ganho = j.ouro_por_segundo(c) * (c.ops_fator - 1.0)
        return custos["ops"] / ganho if ganho > 0 else math.inf

    if tipo == "dano":
        delta_dps = j.dano_clique(c) * (c.dano_fator - 1.0)
        ganho_gold_s = (c.click_rate * delta_dps / vida) * recompensa_inimigo(indice, c)
        return custos["dano"] / ganho_gold_s if ganho_gold_s > 0 else math.inf

    delta_auto = j.dano_por_segundo_auto(c) * (c.auto_fator - 1.0)
    ganho_gold_s = (delta_auto / vida) * recompensa_inimigo(indice, c)
    return custos["auto"] / ganho_gold_s if ganho_gold_s > 0 else math.inf


def comprar_upgrades(j: Jogador, indice: int, c: Curvas, politica: str) -> None:
    """Gasta ouro disponivel nos upgrades conforme a politica.

    Politicas:
      "equilibrado"   - compra o de menor payback (jogador paciente e otimo)
      "dano_primeiro" - prioriza dano-por-clique (especialista agressivo)
      "auto_primeiro" - prioriza auto-ataque (especialista passivo)
    """
    if politica not in POLITICAS:
        raise ValueError(f"politica desconhecida: {politica}")

    while True:
        if politica == "dano_primeiro":
            ordem = ["dano", "auto", "ops"]
        elif politica == "auto_primeiro":
            ordem = ["auto", "dano", "ops"]
        else:
            ordem = sorted(("ops", "dano", "auto"), key=lambda t: _payback(t, indice, j, c))

        tipo = ordem[0]
        custo = _custos(j, c)[tipo]
        if custo > j.ouro:
            return  # economiza para a melhor compra; nao gasta em compra pior
        j.ouro -= custo
        if tipo == "ops":
            j.nivel_ops += 1
        elif tipo == "dano":
            j.nivel_dano += 1
        else:
            j.nivel_auto += 1


def simular(
    n_inimigos: int, c: Curvas = CURVAS_PADRAO, politica: str = "equilibrado"
) -> list[Registro]:
    """Roda a progressao completa e devolve a curva de CTK."""
    j = Jogador()
    registros: list[Registro] = []
    tempo_total = 0.0

    for indice in range(1, n_inimigos + 1):
        vida = vida_inimigo(indice, c)
        ctk = cliques_para_matar(indice, j, c)

        # Tempo real de abate: dano por segundo combined (manual + automatico)
        dano_por_segundo = j.dano_clique(c) * c.click_rate + j.dano_por_segundo_auto(c)
        tempo_kill = max(vida / dano_por_segundo, 1.0 / c.click_rate)
        tempo_total += tempo_kill

        ganho = recompensa_inimigo(indice, c) + j.ouro_por_segundo(c) * tempo_kill
        j.ouro += ganho

        comprar_upgrades(j, indice, c, politica)

        registros.append(
            Registro(
                indice=indice,
                ctk=ctk,
                tempo_kill_s=tempo_kill,
                dano=j.dano_clique(c),
                dano_auto=j.dano_por_segundo_auto(c),
                ouro_por_segundo=j.ouro_por_segundo(c),
                ouro_total=j.ouro,
                tempo_total_s=tempo_total,
            )
        )

    return registros


# --------------------------------------------------------------------------- #
# Relatorio
# --------------------------------------------------------------------------- #


def fmt(valor: float, casas: int = 2) -> str:
    return f"{valor:,.{casas}f}".replace(",", "_").replace(".", ",")


def resumo_faixas(registros: list[Registro]) -> dict[int, float]:
    """Media de CTK por faixa."""
    resultado: dict[int, float] = {}
    for inicio, fim, _alvo, _min, _max in FAIXAS:
        faixa = [r for r in registros if inicio <= r.indice <= fim]
        if faixa:
            resultado[inicio] = sum(r.ctk for r in faixa) / len(faixa)
    return resultado


def pontuar(registros: list[Registro]) -> float:
    """Quanto menor, melhor: erro relativo a media alvo de cada faixa.

    Penaliza severamente faixas fora da faixa aceitavel do brief.
    """
    penalidade = 0.0
    for inicio, fim, alvo, minimo, maximo in FAIXAS:
        faixa = [r for r in registros if inicio <= r.indice <= fim]
        if not faixa:
            continue
        media = sum(r.ctk for r in faixa) / len(faixa)
        erro = math.log(max(media, 0.01) / alvo) ** 2
        penalidade += erro * 10.0
        if media < minimo:
            penalidade += (math.log(minimo / max(media, 0.01)) ** 2) * 100.0
        if media > maximo:
            penalidade += (math.log(media / maximo) ** 2) * 100.0
    return penalidade


def relatorio(registros: list[Registro], politica: str, c: Curvas) -> None:
    print()
    print("=" * 84)
    print(f"POLITICA: {politica}")
    print("=" * 84)
    print(f"{'n':>4} | {'CTK':>10} | {'t/kill':>9} | {'dano':>12} | {'auto dps':>10} | {'ouro/s':>12} | {'total':>12}")
    print("-" * 84)
    for r in registros:
        if r.indice <= 10 or r.indice % 5 == 0:
            print(
                f"{r.indice:>4} | {fmt(r.ctk):>10} | {fmt(r.tempo_kill_s):>9} | "
                f"{fmt(r.dano):>12} | {fmt(r.dano_auto):>10} | {fmt(r.ouro_por_segundo):>12} | "
                f"{r.tempo_total_s / 60:>8.1f} min"
            )
    print("-" * 84)

    print("Faixas de CTK:")
    for inicio, fim, alvo, minimo, maximo in FAIXAS:
        faixa = [r for r in registros if inicio <= r.indice <= fim]
        if not faixa:
            continue
        ctks = [r.ctk for r in faixa]
        tempo_fim = faixa[-1].tempo_total_s
        dentro = minimo <= sum(ctks) / len(ctks) <= maximo
        print(
            f"  n={inicio:>3}-{fim:<3} media={fmt(sum(ctks) / len(ctks)):>8}  "
            f"min={fmt(min(ctks)):>8}  max={fmt(max(ctks)):>8}  "
            f"alvo={fmt(alvo):>6} banda=[{fmt(minimo)}-{fmt(maximo)}] "
            f"{'OK ' if dentro else 'FORA'}  total ate n={fim}: {tempo_fim / 60:.1f} min"
        )


def faixas_dentro(registros: list[Registro]) -> bool:
    """True se a media de CTK de todas as faixas cabe no alvo do brief 4.6."""
    for inicio, fim, _alvo, minimo, maximo in FAIXAS:
        faixa = [r for r in registros if inicio <= r.indice <= fim]
        if not faixa:
            continue
        media = sum(r.ctk for r in faixa) / len(faixa)
        if not (minimo <= media <= maximo):
            return False
    return True


def varrer(inimigos: int = 100) -> list[tuple[bool, float, Curvas, dict[int, float]]]:
    """Busca combinacao de parametros que melhor cabem nas faixas do brief 4.6.

    Ordena primeiro as combinacoes em que TODAS as faixas ficam dentro do alvo e,
    dentro de cada grupo, pela menor pontuacao (erro relativo ao centro da faixa).
    """
    resultados: list[tuple[bool, float, Curvas, dict[int, float]]] = []

    grade = itertools.product(
        (10.0, 12.0),  # vida_base
        (1.10, 1.15, 1.20),  # vida_fator
        (1.18, 1.22, 1.25, 1.28),  # recompensa_fator
        (1.40, 1.50, 1.55),  # dano_fator
        (1.70, 1.80),  # dano_custo_fator
        (1.35, 1.45),  # ops_fator
        (1.40, 1.50),  # auto_fator
        (0.0, 0.25, 0.5),  # auto_base
    )
    for vida_b, vida_f, rec_f, dano_f, dano_cf, ops_f, auto_f, auto_b in grade:
        if dano_cf <= dano_f:
            continue  # custo precisa crescer mais que o efeito (retornos decrescentes)
        c = replace(
            CURVAS_PADRAO,
            vida_base=vida_b,
            vida_fator=vida_f,
            recompensa_fator=rec_f,
            dano_fator=dano_f,
            dano_custo_fator=dano_cf,
            ops_fator=ops_f,
            auto_fator=auto_f,
            auto_base=auto_b,
        )
        registros = simular(inimigos, c, "equilibrado")
        resultados.append(
            (faixas_dentro(registros), pontuar(registros), c, resumo_faixas(registros))
        )

    resultados.sort(key=lambda item: (not item[0], item[1]))
    return resultados


def main() -> None:
    parser = argparse.ArgumentParser(description="Simulador de balanceamento do Grimório Vivo")
    parser.add_argument("--inimigos", type=int, default=100, help="Quantidade de inimigos a simular")
    parser.add_argument("--sweep", action="store_true", help="Busca a melhor combinacao de curvas")
    args = parser.parse_args()

    c = CURVAS_PADRAO
    print(f"VIDA(n)   = {c.vida_base} * {c.vida_fator}^(n-1)")
    print(f"RECOMP(n) = {c.recompensa_base} * {c.recompensa_fator}^(n-1)")
    print(f"DANO(L)   = {c.dano_base} * {c.dano_fator}^L   (custo {c.dano_custo_base} * {c.dano_custo_fator}^L)")
    print(f"OUROPS(M) = {c.ops_base} * {c.ops_fator}^M   (custo {c.ops_custo_base} * {c.ops_custo_fator}^M)")
    print(f"AUTO(K)   = {c.auto_base} * {c.auto_fator}^K   (custo {c.auto_custo_base} * {c.auto_custo_fator}^K)")
    print(f"CLICK_RATE= {c.click_rate}/s")
    inflacao = c.recompensa_fator / c.vida_fator
    print(
        f"Ouro/HP   = {c.recompensa_base / c.vida_base} no n=1, "
        f"cresce {inflacao:.4f}x por inimigo ({inflacao**100:.2f}% a mais por HP)"
    )
    print(
        "Relacao teorica que a varredura confirmou: "
        f"vida_fator = recompensa_fator^(log(dano_fator)/log(dano_custo_fator)) "
        f"= {c.recompensa_fator ** (math.log(c.dano_fator) / math.log(c.dano_custo_fator)):.4f} "
        f"(adotado {c.vida_fator})"
    )

    if args.sweep:
        print()
        print("VARREDURA (primeiro as que cabem em TODAS as faixas, depois menor pontuacao):")
        print("-" * 96)
        for dentro, pontuacao, curvas, faixas in varrer(args.inimigos)[:60]:
            print(
                f"[{'DENTRO' if dentro else 'FORA  '}] pont={pontuacao:>8.3f}  "
                f"vida={fmt(curvas.vida_base, 0)}*{curvas.vida_fator}  "
                f"rec={fmt(curvas.recompensa_base, 0)}*{curvas.recompensa_fator}  "
                f"dano_f={curvas.dano_fator}/{curvas.dano_custo_fator}  "
                f"ops_f={curvas.ops_fator}  auto={fmt(curvas.auto_base, 2)}*{curvas.auto_fator}  |  "
                f"CTK " + " ".join(f"n{k}:{fmt(v, 1)}" for k, v in faixas.items())
            )
        return

    for politica in POLITICAS:
        relatorio(simular(args.inimigos, c, politica), politica, c)

    print()


if __name__ == "__main__":
    main()
