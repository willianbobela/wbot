"""Previa da janela do WBOT a partir do src/frm_wbot.xml (sem o jogo): desenha cada controle na posicao do XML.

    python ferramentas/wbot/previa_ui.py [pagina]     -> ferramentas/wbot/previa/<pagina>.png (todas sem argumento)

Labels com fundo = retangulo; Label/Button com texto = o texto; CheckButton = quadrado; EditBox = caixa; botao
PushButton = botao. Serve para conferir sobreposicao e alinhamento antes de testar no client.
"""
import os
import sys
import xml.etree.ElementTree as ET

from PIL import Image, ImageDraw, ImageFont

AQUI = os.path.dirname(os.path.abspath(__file__))
XML = os.path.join(AQUI, "src", "frm_wbot.xml")
SAIDA = os.path.join(AQUI, "previa")
PAGINAS = ["wbQuest", "wbQuest2", "wbTeam", "wbBloq", "wbVende", "wbBanco", "wbMail", "wbFay", "wbCaves", "wbHell", "wbTrava", "wbEnc", "wbBest", "wbSave", "wbLeilao", "wbPot", "wbCyc", "wbGear", "wbGRank"]


def cor(s, padrao):
    if not s or not s.startswith("#") or len(s) != 9:
        return padrao
    a, r, g, b = (int(s[i:i + 2], 16) for i in (1, 3, 5, 7))
    return (r, g, b, max(a, 60))


def desenhar(frm, pagina, fonte):
    W, H = (int(v) for v in frm.get("Size").split(","))
    img = Image.new("RGBA", (W, H), (40, 60, 40, 255))
    d = ImageDraw.Draw(img, "RGBA")

    def visitar(e, ox, oy, visivel):
        for f in e:
            if f.tag not in ("Label", "Button", "CheckButton", "EditBox", "Widget"):
                continue
            nome = f.get("Name", "")
            locs = f.get("Location")
            if not locs:
                continue
            x, y, w, h = (int(v) for v in locs.split(","))
            x, y = x + ox, y + oy
            show = f.get("Show", "true") != "false"
            if f.tag == "Widget":
                if nome in PAGINAS:
                    show = nome == pagina
                if show and visivel:
                    visitar(f, x, y, True)
                continue
            if not (show and visivel):
                continue
            if f.tag == "Label" and f.get("BackgroundColor"):
                d.rectangle([x, y, x + w, y + h], fill=cor(f.get("BackgroundColor"), (0, 0, 0, 120)))
            elif f.tag == "CheckButton":
                d.rectangle([x + 2, y + 2, x + 16, y + 16], outline=(230, 200, 90, 255), width=2)
            elif f.tag == "EditBox":
                d.rectangle([x, y, x + w, y + h], fill=(10, 10, 10, 220), outline=(90, 90, 90, 255))
            elif f.tag == "Button":
                if f.get("Inherit") == "PushButton":
                    d.rectangle([x, y, x + w, y + h], fill=(150, 100, 40, 255), outline=(230, 180, 90, 255))
                else:
                    d.rectangle([x, y, x + w, y + h], outline=(200, 200, 200, 160))
            t = f.get("Text")
            if t:
                c = cor(f.get("TextColor"), (255, 255, 255, 255))
                d.text((x + (4 if f.tag == "Button" else 0), y + 2), t, fill=c, font=fonte)
            elif f.tag == "Label" and not f.get("BackgroundColor") and nome:
                d.text((x, y + 2), "[" + nome + "]", fill=(140, 140, 140, 255), font=fonte)
    visitar(frm, 0, 0, True)
    return img


def main():
    os.makedirs(SAIDA, exist_ok=True)
    raiz = ET.parse(XML).getroot()
    frm = [f for f in raiz.iter("Form") if f.get("Name") == "frmWBot"][0]
    try:
        fonte = ImageFont.truetype("arial.ttf", 12)
    except OSError:
        fonte = ImageFont.load_default()
    paginas = sys.argv[1:] or PAGINAS
    for p in paginas:
        img = desenhar(frm, p, fonte)
        caminho = os.path.join(SAIDA, p + ".png")
        img.save(caminho)
        print(caminho)


if __name__ == "__main__":
    main()
