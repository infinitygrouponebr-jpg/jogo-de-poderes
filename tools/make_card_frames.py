"""Monta a carta completa (moldura, plaquinha de topo, arte, faixa do nome, plaquinha do atributo) em volta da arte de cada carta.

Uso:  python tools/make_card_frames.py
Entrada: assets/card-art/art/<Id>.png   (arte quadrada; as imagens enviadas pelo usuário, NÃO são redesenhadas aqui)
Saída:   assets/card-art/cards/<Id>.png (768x1052, cantos cortados transparentes)
A raridade NÃO aparece na imagem: ela é mostrada pela cor da aura da carta no chão. Só precisa de Pillow e numpy."""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
IN_ART = os.path.join(ROOT, "assets", "card-art", "art")
OUT_CARD = os.path.join(ROOT, "assets", "card-art", "cards")
FONT = "C:/Windows/Fonts/segoeuib.ttf"

# id: (nome na faixa, atributo na plaquinha, cor do tema da moldura)
CARDS = {
    "Vitality": ("VITALIDADE", "VIDA MÁXIMA", (255, 70, 70)),
    "Resistance": ("RESISTÊNCIA", "REDUÇÃO DE DANO", (70, 150, 255)),
    "Agility": ("AGILIDADE", "VELOCIDADE", (30, 225, 200)),
    "Energy": ("ENERGIA", "ENERGIA MÁXIMA", (255, 205, 40)),
    "Recovery": ("RECUPERAÇÃO", "REGENERAÇÃO", (60, 230, 100)),
    "Precision": ("PRECISÃO", "PROJÉTEIS E ÁREA", (255, 140, 40)),
    "Vampirism": ("VAMPIRISMO", "ROUBO DE VIDA", (235, 55, 100)),
}
CW, CH, K = 768, 1052, 2


def mix(a, b, t):
    return a * (1 - t) + b * t


def chamfer(x0, y0, x1, y1, c):
    return [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]


def font(sz):
    return ImageFont.truetype(FONT, sz * K)


def text_spaced(d, cx, cy, txt, f, fill, space):
    w = sum(d.textlength(ch, font=f) for ch in txt) + space * K * (len(txt) - 1)
    x = cx * K - w / 2
    for ch in txt:
        d.text((x, cy * K), ch, font=f, fill=fill, anchor="lm")
        x += d.textlength(ch, font=f) + space * K


def rgb255(v):
    return tuple(int(x) for x in v)


def build_card(cid, art_img):
    name, stat, tint = CARDS[cid]
    tc = np.array(tint, np.float32) / 255.0
    W, H = CW * K, CH * K

    def pts(p):
        return [(x * K, y * K) for x, y in p]

    def fill_poly(canvas, poly, top, bot):
        m = Image.new("L", (W, H), 0)
        ImageDraw.Draw(m).polygon(pts(poly), fill=255)
        ys = [p[1] * K for p in poly]
        y0, y1 = int(min(ys)), int(max(ys))
        t = np.linspace(0, 1, y1 - y0, dtype=np.float32)[:, None, None]
        g = np.zeros((H, W, 3), np.float32)
        g[y0:y1] = np.repeat(np.array(top, np.float32) * (1 - t) + np.array(bot, np.float32) * t, W, axis=1)
        canvas.paste(Image.fromarray(np.clip(g * 255, 0, 255).astype(np.uint8)), (0, 0), m)

    card = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # moldura de metal escuro com o tom do tema
    fill_poly(card, chamfer(0, 0, CW, CH, 44), tuple(mix(tc, np.ones(3), 0.45) * 0.9), tuple(tc * 0.25))
    fill_poly(card, chamfer(12, 12, CW - 12, CH - 12, 34), tuple(tc * 0.20 + 0.04), tuple(tc * 0.07 + 0.02))
    d = ImageDraw.Draw(card)
    d.polygon(pts(chamfer(12, 12, CW - 12, CH - 12, 34)), outline=rgb255(mix(tc, np.ones(3), 0.4) * 255) + (255,), width=3 * K)
    d.polygon(pts(chamfer(22, 22, CW - 22, CH - 22, 28)), outline=rgb255(tc * 150) + (255,), width=2 * K)

    light = rgb255(mix(tc, np.ones(3), 0.55) * 255)
    # plaquinha de topo
    d.polygon(pts(chamfer(150, 38, CW - 150, 96, 18)), fill=rgb255(tc * 40 + 8) + (255,), outline=light + (255,), width=3 * K)
    text_spaced(d, CW / 2, 67, "ATRIBUTO", font(28), light + (255,), 6)
    for sx in (110, CW - 110):
        d.polygon(pts([(sx, 52), (sx + 16, 67), (sx, 82), (sx - 16, 67)]), fill=light + (255,))

    # janela da arte
    ax0, ay0, aw = 44, 112, 680
    art = art_img.convert("RGB").resize((aw * K, aw * K), Image.LANCZOS)
    am = Image.new("L", (W, H), 0)
    ImageDraw.Draw(am).polygon(pts(chamfer(ax0, ay0, ax0 + aw, ay0 + aw, 30)), fill=255)
    layer = Image.new("RGB", (W, H), (0, 0, 0))
    layer.paste(art, (ax0 * K, ay0 * K))
    card.paste(layer, (0, 0), am)
    d = ImageDraw.Draw(card)
    d.polygon(pts(chamfer(ax0, ay0, ax0 + aw, ay0 + aw, 30)), outline=light + (255,), width=5 * K)
    d.polygon(pts(chamfer(ax0 + 8, ay0 + 8, ax0 + aw - 8, ay0 + aw - 8, 24)), outline=rgb255(tc * 140) + (255,), width=2 * K)

    # faixa do nome
    fill_poly(card, chamfer(26, 772, CW - 26, 868, 26), tuple(tc * 0.80), tuple(tc * 0.22))
    d = ImageDraw.Draw(card)
    d.polygon(pts(chamfer(26, 772, CW - 26, 868, 26)), outline=light + (255,), width=4 * K)
    d.text((CW / 2 * K, 822 * K), name, font=font(66), fill=(255, 255, 255, 255), anchor="mm", stroke_width=5 * K, stroke_fill=(10, 10, 20, 255))

    # plaquinha do atributo
    d.polygon(pts(chamfer(120, 892, CW - 120, 968, 20)), fill=rgb255(tc * 34 + 8) + (255,), outline=rgb255(tc * 200) + (255,), width=3 * K)
    text_spaced(d, CW / 2, 930, stat, font(36), light + (255,), 3)

    # ornamento de baixo e rebites
    line = rgb255(tc * 200) + (255,)
    d.line([(150 * K, 1004 * K), ((CW / 2 - 40) * K, 1004 * K)], fill=line, width=3 * K)
    d.line([((CW / 2 + 40) * K, 1004 * K), ((CW - 150) * K, 1004 * K)], fill=line, width=3 * K)
    for dx, s in ((-18, 8), (0, 12), (18, 8)):
        cx, cy = (CW / 2 + dx) * K, 1004 * K
        d.polygon([(cx, cy - s * K), (cx + s * K, cy), (cx, cy + s * K), (cx - s * K, cy)], fill=light + (255,))
    for rx, ry in ((40, 40), (CW - 40, 40), (40, CH - 40), (CW - 40, CH - 40)):
        d.ellipse([(rx - 7) * K, (ry - 7) * K, (rx + 7) * K, (ry + 7) * K], fill=light + (255,), outline=(20, 20, 30, 255), width=2 * K)

    return card.resize((CW, CH), Image.LANCZOS)


def main():
    os.makedirs(OUT_CARD, exist_ok=True)
    for cid in CARDS:
        src = os.path.join(IN_ART, cid + ".png")
        if not os.path.exists(src):
            print("sem arte:", cid)
            continue
        build_card(cid, Image.open(src)).save(os.path.join(OUT_CARD, cid + ".png"))
        print("ok", cid)


if __name__ == "__main__":
    main()
