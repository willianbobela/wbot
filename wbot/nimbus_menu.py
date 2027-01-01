"""WBOT v2.210: menu de entrada (lista Accounts, escolha do mundo, entrar no personagem) PERMANENTE no client Nimbus (003).

No client oficial esses widgets entram em memoria pelos ganchos do WBOT.bat (wbot_client.py: por_login, por_mundo,
por_fila), porque a UI dele e compilada. No 003 a UI e texto: os mesmos widgets vao direto nos XML do client e
aparecem com ou sem o WBOT.bat aberto (a senha salva e o clique no mundo/OK precisam do WBOT.bat).

    lay_login.xml              -> wbWConta (lista Accounts ao lado do quadro de login)    [frm_wbot_contas.xml]
    lay_select_character2.xml  -> wbWMundo (mundo + Enter Game) e wbWLogin2 (contagem)   [frm_wbot_mundo.xml, fila2]
    Frm_gamewatting.xml        -> wbWLogin dentro do frmGameWatting (Auto/Left/...)      [frm_wbot_fila1.xml]

Os blocos ficam entre marcas e sao trocados a cada publicacao (idempotente). Uso: python nimbus_menu.py <pasta 003>
"""
import os
import re
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))
INI, FIM = "<!-- WBOT menu de entrada (inicio) -->", "<!-- WBOT menu de entrada (fim) -->"

# (arquivo do client, onde entra, [(xml do widget, lua que ele carrega)])
ALVOS = [
    ("lay_login.xml", "layer", [("frm_wbot_contas.xml", "frm_wbot_contas.lua")]),
    ("lay_select_character2.xml", "layer", [("frm_wbot_mundo.xml", "frm_wbot_contas.lua"),
                                            ("frm_wbot_fila2.xml", "frm_wbot_fila.lua")]),
    ("Frm_gamewatting.xml", "form", [("frm_wbot_fila1.xml", "frm_wbot_fila.lua")]),
]


def widget(nome_xml, lua):
    x = open(os.path.join(AQUI, "fila", nome_xml), encoding="utf-8").read().strip()
    x = re.sub(r"<!-- painel de times \(painel_xml.py\) -->.*?<!-- fim do painel de times -->\n?", "", x, flags=re.S)    # v3.0: so no oficial
    x = x.replace("@DIR@", "ui/").replace("@LUA@", "ui/" + lua)
    # marca o client como Nimbus antes de carregar o Lua da lista Accounts (asteriscos pelo Lua, ver WCONTA_Entregar)
    x = x.replace('WCONTA_DIR = "ui/";', 'WCONTA_NIMBUS = true; WCONTA_DIR = "ui/";')
    return x


def achar(pasta, nome):
    for f in os.listdir(pasta):
        if f.lower() == nome.lower():
            return os.path.join(pasta, f)
    raise FileNotFoundError(nome)


def instalar(c003):
    ui = os.path.join(c003, "ui")
    feitos = []
    for nome, onde, ws in ALVOS:
        p = achar(ui, nome)
        bruto = open(p, "rb").read()
        crlf = b"\r\n" in bruto
        t = bruto.decode("utf-8").replace("\r\n", "\n")
        t = re.sub(r"\n?[ \t]*" + re.escape(INI) + r".*?" + re.escape(FIM), "", t, flags=re.S)
        bloco = "\n    " + INI + "\n" + "\n".join(widget(x, l) for x, l in ws) + "\n    " + FIM
        fecho = "</Layer>" if onde == "layer" else "</Form>"
        i = t.rfind(fecho)
        assert i > 0, (nome, fecho)
        i = t.rfind("\n", 0, i)          # antes da linha do fechamento
        t = t[:i] + bloco + t[i:]
        if crlf:
            t = t.replace("\n", "\r\n")
        novo = t.encode("utf-8")
        if novo != bruto:
            open(p, "wb").write(novo)
            feitos.append(nome)
    return feitos


if __name__ == "__main__":
    print(instalar(sys.argv[1]))
