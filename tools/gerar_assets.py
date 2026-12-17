#!/usr/bin/env python3
"""
Gera os placeholders de arte do jogo "Grimório Vivo" usando a paleta funcional
definida no brief de design (docs/plans/2026-12-14-brief-design-jogo-clicker.md,
secao 6.2 - "Grimorio Vivo & Aco Sombrio").

Regra do brief (secao 7): nenhum sistema pode ficar quebrado por falta de arte.
Aqui produzimos placeholders FUNCIONAIS: silhuetas geometricas legiveis, com a
cor saturada reservada a informacao taca (DPS / cura / veneno / imunidade).

Uso:
    python tools/gerar_assets.py
Saida:
    assets/**/*.png (RGBA, antialias por supersampling 4x)
"""

from __future__ import annotations

import math
import os
import random

from PIL import Image, ImageDraw

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(RAIZ, "assets")

SS = 4  # supersampling

PALETA = {
    "ardosia": "#121417",   # fundo e sombras
    "ferro": "#2A2E35",     # estrutura e molduras
    "pergaminho": "#E4DEC8",  # luz e texto principal
    "carmesim": "#D9383A",  # ameaca / foco do chefe
    "ambar": "#E68A2E",     # DPS / impacto fisico
    "jade": "#38B27B",      # cura / sustentacao
    "violeta": "#8E44AD",   # veneno / dano continuo
    "prata": "#8FA3B0",     # imunidade / anulacao
}


def rgb(nome: str) -> tuple[int, int, int]:
    h = PALETA[nome].lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def rgba(nome: str, alpha: int = 255) -> tuple[int, int, int, int]:
    r, g, b = rgb(nome)
    return (r, g, b, alpha)


def canvas(w: int, h: int) -> Image.Image:
    return Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))


def salvar(img: Image.Image, caminho_rel: str, w: int, h: int) -> None:
    destino = os.path.join(OUT, caminho_rel)
    os.makedirs(os.path.dirname(destino), exist_ok=True)
    img = img.resize((w, h), Image.LANCZOS)
    img.save(destino)
    print(f"  {caminho_rel}  ({w}x{h})")


def contorno(draw: ImageDraw.ImageDraw, pontos, cor, largura: int) -> None:
    draw.line(list(pontos) + [pontos[0]], fill=cor, width=largura, joint="curve")


# ---------------------------------------------------------------------------
# Interface: icones monoliticos de estilo (secao 6.4)
# ---------------------------------------------------------------------------

def icone_dps(lado: int) -> Image.Image:
    """Triangulo = ataque / dano direto. Ambar Forjado."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    p = [(m * 0.5, m * 0.14), (m * 0.90, m * 0.84), (m * 0.10, m * 0.84)]
    contorno(d, p, rgba("ardosia"), int(m * 0.09))
    d.polygon(p, fill=rgba("ambar"))
    # barra de corte interna, reforca a leitura de "impacto"
    d.polygon([(m * 0.5, m * 0.34), (m * 0.68, m * 0.66), (m * 0.32, m * 0.66)],
              fill=rgba("ardosia"))
    return img


def icone_cura(lado: int) -> Image.Image:
    """Cruz / folha = cura e sustentacao. Jade Espectral."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    w = m * 0.20
    d.rounded_rectangle(
        [m * 0.5 - w / 2, m * 0.12, m * 0.5 + w / 2, m * 0.88],
        radius=int(w * 0.30), fill=rgba("ardosia"))
    d.rounded_rectangle(
        [m * 0.12, m * 0.5 - w / 2, m * 0.88, m * 0.5 + w / 2],
        radius=int(w * 0.30), fill=rgba("ardosia"))
    w2 = w * 0.74
    d.rounded_rectangle(
        [m * 0.5 - w2 / 2, m * 0.12, m * 0.5 + w2 / 2, m * 0.88],
        radius=int(w2 * 0.30), fill=rgba("jade"))
    d.rounded_rectangle(
        [m * 0.12, m * 0.5 - w2 / 2, m * 0.88, m * 0.5 + w2 / 2],
        radius=int(w2 * 0.30), fill=rgba("jade"))
    return img


def icone_veneno(lado: int) -> Image.Image:
    """Gota = veneno / dano continuo. Violeta Toxico."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    # contorno grosso: gota = circulo embaixo + ponta em cima
    d.ellipse([m * 0.18, m * 0.40, m * 0.82, m * 0.90], fill=rgba("ardosia"))
    d.polygon([(m * 0.28, m * 0.58), (m * 0.5, m * 0.08), (m * 0.72, m * 0.58)],
              fill=rgba("ardosia"))
    d.ellipse([m * 0.26, m * 0.46, m * 0.74, m * 0.84], fill=rgba("violeta"))
    d.polygon([(m * 0.36, m * 0.58), (m * 0.5, m * 0.20), (m * 0.64, m * 0.58)],
              fill=rgba("violeta"))
    return img


def selo_imunidade(lado: int) -> Image.Image:
    """Escudo hexagonal = imunidade / anulacao. Prata Vitrea."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    r = m * 0.42
    cx = cy = m * 0.5
    hexa = []
    for i in range(6):
        a = math.radians(60 * i - 90)
        hexa.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    d.polygon(hexa, fill=rgba("ardosia"))
    r2 = r * 0.78
    hexa2 = []
    for i in range(6):
        a = math.radians(60 * i - 90)
        hexa2.append((cx + r2 * math.cos(a), cy + r2 * math.sin(a)))
    d.polygon(hexa2, fill=rgba("prata"))
    # barra horizontal de "bloqueio"
    d.rectangle([cx - r2 * 0.52, cy - m * 0.035, cx + r2 * 0.52, cy + m * 0.035],
                fill=rgba("ardosia"))
    return img


def anel_saturacao(lado: int, preenchido: float, cor: str) -> Image.Image:
    """Anel de saturacao de estrategia. `preenchido` = 0..1 do arco em Carmesim."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    cx = cy = m * 0.5
    r = m * 0.40
    esp = int(m * 0.085)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=rgba("ferro"), width=esp)
    if preenchido > 0:
        d.arc([cx - r, cy - r, cx + r, cy + r], start=-90,
              end=-90 + 360 * preenchido, fill=rgba(cor), width=esp)
    return img


def olho_adaptacao(lado: int) -> Image.Image:
    """Olho de Adaptacao: medidor central com fases visiveis."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    cx = cy = m * 0.5
    # almond do olho
    d.ellipse([m * 0.08, m * 0.30, m * 0.92, m * 0.70], fill=rgba("ardosia"))
    d.ellipse([m * 0.14, m * 0.35, m * 0.86, m * 0.65], outline=rgba("pergaminho"),
              width=int(m * 0.035))
    # iris carmesim
    r = m * 0.16
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=rgba("carmesim"))
    r2 = m * 0.07
    d.ellipse([cx - r2, cy - r2, cx + r2, cy + r2], fill=rgba("ardosia"))
    # arco de leitura (fases do olho)
    R = m * 0.44
    for frac in (0.30, 0.60, 0.85):
        d.arc([cx - R, cy - R, cx + R, cy + R], start=-90 + 360 * frac - 0.06,
              end=-90 + 360 * frac + 0.06, fill=rgba("pergaminho"), width=int(m * 0.02))
    return img


def linha_mira(w: int, h: int) -> Image.Image:
    """Linha de mira Carmesim com fade nas pontas."""
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    m = h * SS
    r, g, b = rgb("carmesim")
    for x in range(w * SS):
        t = x / max(1, (w * SS - 1))
        fade = math.sin(math.pi * t) ** 0.6
        alpha = int(235 * fade)
        d.rectangle([x, m * 0.36, x, m * 0.64], fill=(r, g, b, alpha))
    return img


def moldura_painel(w: int, h: int) -> Image.Image:
    """Moldura de painel: Ferro Envelhecido com bisel de Pergaminho."""
    img = Image.new("RGBA", (w * SS, h * SS), rgba("ferro"))
    d = ImageDraw.Draw(img)
    m = max(w, h) * SS
    b = int(m * 0.012)
    d.rectangle([0, 0, w * SS - 1, h * SS - 1], outline=rgba("pergaminho"), width=b)
    d.rectangle([b * 2, b * 2, w * SS - b * 2, h * SS - b * 2],
                outline=rgba("ardosia"), width=b)
    # parafusos nos cantos
    raio = b * 2.4
    for px, py in ((b * 5, b * 5), (w * SS - b * 5, b * 5),
                   (b * 5, h * SS - b * 5), (w * SS - b * 5, h * SS - b * 5)):
        d.ellipse([px - raio, py - raio, px + raio, py + raio], fill=rgba("prata"))
    return img


# ---------------------------------------------------------------------------
# Cenario modular (secao 7.1)
# ---------------------------------------------------------------------------

def tile_chao(lado: int, semente: int) -> Image.Image:
    img = Image.new("RGBA", (lado * SS, lado * SS), rgba("ardosia"))
    d = ImageDraw.Draw(img)
    rng = random.Random(semente)
    m = lado * SS
    # manchas largas de pincelada, fundo de baixa contraste
    for _ in range(26):
        x = rng.uniform(0, m)
        y = rng.uniform(0, m)
        r = rng.uniform(m * 0.08, m * 0.30)
        cor = rgba("ferro", rng.randint(18, 46))
        d.ellipse([x - r, y - r, x + r, y + r], fill=cor)
    # juntas de pedra
    passo = m / 4
    for i in range(5):
        d.line([(0, i * passo), (m, i * passo)], fill=rgba("ferro", 150), width=int(m * 0.008))
        desloc = (i % 2) * passo * 0.5
        for j in range(3):
            x = (j * passo * 1.5 + desloc) % m
            d.line([(x, i * passo), (x, (i + 1) * passo)], fill=rgba("ferro", 150),
                   width=int(m * 0.008))
    return img


def tile_parede(lado: int, semente: int) -> Image.Image:
    img = Image.new("RGBA", (lado * SS, lado * SS), rgba("ferro"))
    d = ImageDraw.Draw(img)
    rng = random.Random(semente)
    m = lado * SS
    for _ in range(18):
        x = rng.uniform(0, m)
        y = rng.uniform(0, m)
        r = rng.uniform(m * 0.10, m * 0.28)
        d.ellipse([x - r, y - r, x + r, y + r], fill=rgba("ardosia", rng.randint(20, 55)))
    passo = m / 3
    for i in range(4):
        d.line([(0, i * passo), (m, i * passo)], fill=rgba("ardosia", 190), width=int(m * 0.012))
        desloc = (i % 2) * passo * 0.5
        for j in range(3):
            x = (j * passo * 1.5 + desloc) % m
            d.line([(x, i * passo), (x, (i + 1) * passo)], fill=rgba("ardosia", 190),
                   width=int(m * 0.012))
    return img


# ---------------------------------------------------------------------------
# Inimigos (secao 7.3) - silhuetas funcionais
# ---------------------------------------------------------------------------

def inimigo_blob(lado: int) -> Image.Image:
    """Inimigo 1 da zona - massa organica de leitura simples."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    d.ellipse([m * 0.14, m * 0.24, m * 0.86, m * 0.92], fill=rgba("ardosia"))
    d.ellipse([m * 0.20, m * 0.30, m * 0.80, m * 0.86], fill=rgba("ferro"))
    d.ellipse([m * 0.34, m * 0.46, m * 0.66, m * 0.72], fill=rgba("ardosia"))
    # olhos
    for ex in (0.40, 0.60):
        d.ellipse([m * (ex - 0.05), m * 0.42, m * (ex + 0.05), m * 0.52],
                  fill=rgba("pergaminho"))
    return img


def inimigo_brutamontes(lado: int) -> Image.Image:
    """Inimigo 2 da zona - silhueta de armor pesada, assimetrica."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    corpo = [(m * 0.26, m * 0.92), (m * 0.20, m * 0.42), (m * 0.34, m * 0.22),
             (m * 0.62, m * 0.18), (m * 0.80, m * 0.36), (m * 0.74, m * 0.92)]
    d.polygon(corpo, fill=rgba("ardosia"))
    d.polygon([(x * 0.97 + m * 0.012, y * 0.97 + m * 0.012) for x, y in corpo],
              fill=rgba("ferro"))
    # ombro assimetrico
    d.ellipse([m * 0.66, m * 0.26, m * 0.94, m * 0.52], fill=rgba("ardosia"))
    d.ellipse([m * 0.70, m * 0.30, m * 0.90, m * 0.48], fill=rgba("ferro"))
    # olho gravado (motivo de vigilancia)
    d.ellipse([m * 0.34, m * 0.40, m * 0.48, m * 0.52], fill=rgba("prata"))
    return img


def inimigo_elite(lado: int) -> Image.Image:
    """Elite: silhueta esguia com placa de leitura e olho gravado."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    d.polygon([(m * 0.34, m * 0.94), (m * 0.30, m * 0.34), (m * 0.46, m * 0.16),
               (m * 0.60, m * 0.36), (m * 0.66, m * 0.94)], fill=rgba("ardosia"))
    d.polygon([(m * 0.40, m * 0.90), (m * 0.37, m * 0.38), (m * 0.48, m * 0.26),
               (m * 0.56, m * 0.40), (m * 0.60, m * 0.90)], fill=rgba("ferro"))
    # placa reta
    d.rectangle([m * 0.24, m * 0.46, m * 0.82, m * 0.56], fill=rgba("ardosia"))
    d.rectangle([m * 0.28, m * 0.48, m * 0.78, m * 0.54], fill=rgba("prata"))
    # olho
    d.ellipse([m * 0.42, m * 0.28, m * 0.58, m * 0.42], fill=rgba("pergaminho"))
    d.ellipse([m * 0.46, m * 0.32, m * 0.54, m * 0.38], fill=rgba("ardosia"))
    return img


def chefe_arquivista(lado: int) -> Image.Image:
    """Chefe final adaptativo: silhueta pesada, placas moveis, olho gravado."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    # manto
    d.polygon([(m * 0.18, m * 0.96), (m * 0.26, m * 0.30), (m * 0.42, m * 0.14),
               (m * 0.62, m * 0.14), (m * 0.78, m * 0.32), (m * 0.86, m * 0.96)],
              fill=rgba("ardosia"))
    d.polygon([(m * 0.26, m * 0.92), (m * 0.33, m * 0.34), (m * 0.45, m * 0.22),
               (m * 0.60, m * 0.22), (m * 0.71, m * 0.36), (m * 0.77, m * 0.92)],
              fill=rgba("ferro"))
    # tres placas: DPS / cura / veneno (retraem conforme o eixo lido)
    d.rectangle([m * 0.30, m * 0.46, m * 0.44, m * 0.74], fill=rgba("ardosia"))
    d.rectangle([m * 0.33, m * 0.49, m * 0.41, m * 0.71], fill=rgba("ambar"))
    d.rectangle([m * 0.45, m * 0.44, m * 0.59, m * 0.76], fill=rgba("ardosia"))
    d.rectangle([m * 0.48, m * 0.47, m * 0.56, m * 0.73], fill=rgba("jade"))
    d.rectangle([m * 0.60, m * 0.46, m * 0.74, m * 0.74], fill=rgba("ardosia"))
    d.rectangle([m * 0.63, m * 0.49, m * 0.71, m * 0.71], fill=rgba("violeta"))
    # olho gravado com anel de leitura
    d.ellipse([m * 0.38, m * 0.16, m * 0.62, m * 0.38], fill=rgba("ardosia"))
    d.ellipse([m * 0.43, m * 0.21, m * 0.57, m * 0.33], fill=rgba("carmesim"))
    d.ellipse([m * 0.47, m * 0.24, m * 0.53, m * 0.30], fill=rgba("ardosia"))
    return img


def miniboss_quebra_cadencia(lado: int) -> Image.Image:
    """Mini-boss anti-DPS: espinhos que reduzem dano bruto."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    d.ellipse([m * 0.16, m * 0.30, m * 0.84, m * 0.94], fill=rgba("ardosia"))
    d.ellipse([m * 0.22, m * 0.36, m * 0.78, m * 0.88], fill=rgba("ferro"))
    # espinhos
    for i in range(7):
        x = m * (0.24 + i * 0.087)
        d.polygon([(x - m * 0.035, m * 0.44), (x + m * 0.035, m * 0.44),
                   (x, m * 0.20)], fill=rgba("prata"))
    d.ellipse([m * 0.38, m * 0.56, m * 0.62, m * 0.74], fill=rgba("ardosia"))
    d.ellipse([m * 0.42, m * 0.60, m * 0.58, m * 0.70], fill=rgba("carmesim"))
    return img


def miniboss_sanguessuga(lado: int) -> Image.Image:
    """Mini-boss anti-cura: drenagem e foco no curandeiro."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    d.ellipse([m * 0.18, m * 0.34, m * 0.82, m * 0.92], fill=rgba("ardosia"))
    d.ellipse([m * 0.24, m * 0.40, m * 0.76, m * 0.86], fill=rgba("ferro"))
    # ganchos que sugam
    for i in range(5):
        x = m * (0.26 + i * 0.12)
        d.line([(x, m * 0.42), (x + m * 0.05, m * 0.70)], fill=rgba("prata"),
               width=int(m * 0.022))
        d.ellipse([x + m * 0.03, m * 0.68, x + m * 0.075, m * 0.72], fill=rgba("jade"))
    d.ellipse([m * 0.40, m * 0.50, m * 0.60, m * 0.68], fill=rgba("ardosia"))
    d.ellipse([m * 0.44, m * 0.54, m * 0.56, m * 0.64], fill=rgba("carmesim"))
    return img


def miniboss_monolito(lado: int) -> Image.Image:
    """Mini-boss anti-veneno: imune a DoT, reage pouco a dano continuo."""
    img = canvas(lado, lado)
    d = ImageDraw.Draw(img)
    m = lado * SS
    d.polygon([(m * 0.28, m * 0.94), (m * 0.30, m * 0.14), (m * 0.70, m * 0.14),
               (m * 0.72, m * 0.94)], fill=rgba("ardosia"))
    d.polygon([(m * 0.34, m * 0.90), (m * 0.36, m * 0.20), (m * 0.64, m * 0.20),
               (m * 0.66, m * 0.90)], fill=rgba("prata"))
    # trincas de vidro
    for i in range(4):
        x = m * (0.38 + i * 0.07)
        d.line([(x, m * 0.24), (x - m * 0.02, m * 0.58), (x + m * 0.02, m * 0.86)],
               fill=rgba("ardosia"), width=int(m * 0.012))
    d.ellipse([m * 0.42, m * 0.44, m * 0.58, m * 0.60], fill=rgba("ardosia"))
    d.ellipse([m * 0.46, m * 0.48, m * 0.54, m * 0.56], fill=rgba("prata"))
    return img


# ---------------------------------------------------------------------------
# Execucao
# ---------------------------------------------------------------------------

def main() -> None:
    print("Gerando placeholders em assets/ ...")

    # Interface
    salvar(icone_dps(128), "ui/icone_dps.png", 128, 128)
    salvar(icone_cura(128), "ui/icone_cura.png", 128, 128)
    salvar(icone_veneno(128), "ui/icone_veneno.png", 128, 128)
    salvar(selo_imunidade(128), "ui/selo_imunidade.png", 128, 128)
    salvar(anel_saturacao(128, 0.0, "carmesim"), "ui/anel_saturacao_vazio.png", 128, 128)
    salvar(anel_saturacao(128, 0.6, "carmesim"), "ui/anel_saturacao_60.png", 128, 128)
    salvar(anel_saturacao(128, 1.0, "carmesim"), "ui/anel_saturacao_cheio.png", 128, 128)
    salvar(olho_adaptacao(160), "ui/olho_adaptacao.png", 160, 160)
    salvar(linha_mira(512, 16), "ui/linha_mira.png", 512, 16)
    salvar(moldura_painel(256, 128), "ui/moldura_painel.png", 256, 128)

    # Cenario
    salvar(tile_chao(256, 7), "cenario/chao_ardosia.png", 256, 256)
    salvar(tile_chao(256, 23), "cenario/chao_ardosia_var2.png", 256, 256)
    salvar(tile_parede(256, 11), "cenario/parede_ferro.png", 256, 256)

    # Inimigos
    salvar(inimigo_blob(96), "inimigos/blob.png", 96, 96)
    salvar(inimigo_brutamontes(96), "inimigos/brutamontes.png", 96, 96)
    salvar(inimigo_elite(112), "inimigos/elite.png", 112, 112)
    salvar(chefe_arquivista(256), "chefes/arquivista_de_cicatrizes.png", 256, 256)
    salvar(miniboss_quebra_cadencia(160), "chefes/quebra_cadencia.png", 160, 160)
    salvar(miniboss_sanguessuga(160), "chefes/sanguessuga_de_prece.png", 160, 160)
    salvar(miniboss_monolito(160), "chefes/monolito_vitreo.png", 160, 160)

    print("Concluido.")


if __name__ == "__main__":
    main()
