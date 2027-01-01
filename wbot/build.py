"""Monta o frm_wbot.lua do WBOT a partir dos modulos de ferramentas/wbot/src e confere tudo antes de gravar.

    python build.py            # confere e grava ferramentas/release/WBOT/ui/frm_wbot.lua
    python build.py --conferir # so confere (nao grava)

Ordem de carga: src/NN_*.lua pelo nome, os dados (src/dados/*.lua) antes do 99_inicio. Cada modulo entra dentro de
"do ... end" (um local so vale no proprio modulo; o que e dividido entre modulos e global com o prefixo WBOT_).

Verificacao (qualquer erro = nada gravado):
  1. sintaxe de cada modulo e do arquivo inteiro (Lua 5.1, com mensagem e linha do modulo);
  2. todo global WBOT_*/INTERFACE_* lido em algum lugar e definido em algum lugar (fim da "funcao que caduca");
  3. nenhuma funcao definida duas vezes (a segunda apagava a primeira sem aviso);
  4. ordem de carga: o que um modulo usa NA CARGA ja foi definido antes;
  5. nenhum global novo fora dos prefixos permitidos;
  6. todo handler chamado pelo frm_wbot.xml existe;
  7. compatibilidade com o Lua do client (5.0): sem "#", sem operador "%", sem goto, sem string.match/gmatch puro.
"""
import os
import re
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import luabc   # noqa: E402
import luatop  # noqa: E402

SRC = os.path.join(AQUI, "src")
RELEASE = os.path.normpath(os.path.join(AQUI, "..", "release", "WBOT"))
SAIDA = os.path.join(RELEASE, "ui", "frm_wbot.lua")
XML = os.path.join(RELEASE, "ui", "frm_wbot.xml")
XML_SRC = os.path.join(SRC, "frm_wbot.xml")   # v2.3: fonte da janela (o build copia para o release)

PREFIXOS_PROPRIOS = ("WBOT", "INTERFACE_")
PREFIXOS_GLOBAIS_OK = ("WBOT", "INTERFACE_", "layWorld_")
# definidos fora do frm_wbot.lua: pelo carregador do client (wbot_client.py / XML) ou pelo jogo
EXTERNOS = {"WBOT_FORM_OBJ", "WBOT_ENTRA_PEDIDO", "WBOT_TICK_OBJ", "layWorld_frmLootBodyEx_btPickAll_OnLClick",
            "layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink", "layWorld_wtChatEx_frmChatInput_ebInput_OnUpdateText",
            "layWorld_wtLayerChatEx_frmChatInput_ebInput_OnUpdateText"}


class Falha(Exception):
    pass


def ler(p):
    return open(p, "rb").read().decode("latin-1").replace("\r\n", "\n").replace("\r", "")


def modulos():
    nomes = sorted(f for f in os.listdir(SRC) if re.match(r"\d\d_.*\.lua$", f))
    dados = sorted(os.listdir(os.path.join(SRC, "dados")))
    out = []
    for f in nomes:
        if f.startswith("99_"):
            for d in dados:
                out.append(("dados/" + d, ler(os.path.join(SRC, "dados", d))))
        out.append((f, ler(os.path.join(SRC, f))))
    return out


def sem_strings_comentarios(s):
    """Codigo com strings e comentarios trocados por espacos (mesmas linhas)."""
    out, i, n = [], 0, len(s)
    while i < n:
        c = s[i]
        if s.startswith("--", i):
            j = luatop._longo(s, i + 2)
            if j is None:
                k = s.find("\n", i)
                j = n if k < 0 else k
            out.append(re.sub(r"[^\n]", " ", s[i:j]))
            i = j
            continue
        if c in "\"'":
            j = i + 1
            while j < n and s[j] != c and s[j] != "\n":
                j += 2 if s[j] == "\\" else 1
            out.append(" " * (j + 1 - i))
            i = j + 1
            continue
        if c == "[":
            j = luatop._longo(s, i)
            if j is not None:
                out.append(re.sub(r"[^\n]", " ", s[i:j]))
                i = j
                continue
        out.append(c)
        i += 1
    return "".join(out)


def conferir(mods):
    erros = []
    # 1. sintaxe por modulo
    for nome, txt in mods:
        try:
            luabc.compilar(txt, nome)
        except SyntaxError as e:
            erros.append("sintaxe: %s" % e)
    if erros:
        raise Falha("\n".join(erros))
    # 7. compatibilidade 5.0 (so modulos de codigo)
    for nome, txt in mods:
        if nome.startswith("dados/"):
            continue
        limpo = sem_strings_comentarios(txt)
        for k, l in enumerate(limpo.split("\n"), 1):
            for rx, msg in ((r"#", "operador # (use table.getn)"), (r"[\w\)\]]\s*%\s*[\w\(]", "operador % (use math.mod)"),
                            (r"\bgoto\b", "goto"), (r"string\.g?match\b(?!\s+or)", "string.match/gmatch sem reserva 5.0")):
                if re.search(rx, l):
                    if msg.startswith("string") and re.search(r"string\.gmatch\s+or\s+string\.gfind|\(string\.gmatch or", l):
                        continue
                    erros.append("compat 5.0: %s:%d: %s" % (nome, k, msg))
            # 8. regras da arquitetura v2.0
            if re.search(r"WBOT\.atacadoAte\s*=[^=]", l) and not nome.startswith("90_"):
                erros.append("arquitetura: %s:%d grava WBOT.atacadoAte (so o tick grava: HP caindo; alvo escolhido = "
                             "WBOT_AlvoPedir)" % (nome, k))
    # v2.270: Lua 5.0: ipairs(f()) com f devolvendo mais de um valor da erro no client (o 5.1 do simulador aceita)
    varios = set()
    for nome, txt in mods:
        for m in re.finditer(r"^function (WBOT_\w+)\([^\n]*\n(.*?)^end", txt, re.S | re.M):
            for v in re.findall(r"\breturn ([^\n]*)", m.group(2)):
                v = re.sub(r"--.*|\"[^\"]*\"", "", v)
                while re.search(r"[({][^(){}]*[)}]", v):
                    v = re.sub(r"[({][^(){}]*[)}]", "", v)
                if "," in v:
                    varios.add(m.group(1))
    for nome, txt in mods:
        for k, l in enumerate(txt.split("\n"), 1):
            for f in re.findall(r"\bipairs\((WBOT_\w+)\(", l):
                if f in varios:
                    erros.append("compat 5.0: %s:%d: ipairs(%s()) recebe mais de um valor (use ipairs((%s())))" % (nome, k, f, f))
    # 8b. so o 02_movimento chama o andar do jogo (os outros: WBOT_Andar(fonte, ...))
    for nome, txt in mods:
        if nome.startswith(("dados/", "02_")):
            continue
        r = luabc.resumo(txt, nome)
        if not nome.startswith("03_"):       # v2.238
            for g in ("uiUserSetTarget", "uiUserGetTargetInfo", "TargetNearestEnemy"):
                for k, l in enumerate(txt.split("\n"), 1):
                    if g in l and not l.lstrip().startswith("--") and "@alvo-do-jogo" not in l:
                        erros.append("arquitetura: %s:%d usa %s direto (use WBOT_AlvoSet / WBOT_AlvoInfo / WBOT_AlvoTab)" % (nome, k, g))
        for g in ("uiWorldMap_AutoWalk", "uiTaskActiveLocate"):
            for ln in r["exec_get"].get(g, []) + r["carga_get"].get(g, []):
                erros.append("arquitetura: %s:%d chama %s direto (use WBOT_Andar(fonte, ...))" % (nome, ln, g))
    # 2/4/5. globais por modulo
    definidos = set(EXTERNOS)
    por_mod = []
    for nome, txt in mods:
        r = luabc.resumo(txt, nome)
        por_mod.append((nome, r))
        definidos |= set(r["carga_set"]) | set(r["exec_set"])
    ja = set(EXTERNOS)
    fontes = dict(mods)
    for nome, r in por_mod:
        linhas_src = fontes[nome].split("\n")
        # 4. ordem de carga
        for g, linhas in r["carga_get"].items():
            if not g or not g.startswith(PREFIXOS_PROPRIOS):
                continue
            if g in ja:
                continue
            sets = r["carga_set"].get(g, [])
            if sets and min(sets) <= min(linhas):
                continue
            antes = [ln for ln in linhas if not sets or ln < min(sets)]
            if all("@carga-anterior" in linhas_src[ln - 1] for ln in antes if 0 < ln <= len(linhas_src)):
                continue
            erros.append("ordem de carga: %s:%d usa %s antes de ser definido" % (nome, min(linhas), g))
        ja |= set(r["carga_set"])
        # 2. lidos e nunca definidos
        for g, linhas in list(r["exec_get"].items()) + list(r["carga_get"].items()):
            if g and g.startswith(PREFIXOS_PROPRIOS) and g not in definidos:
                erros.append("indefinido: %s:%d le %s, que nao e definido em lugar nenhum" % (nome, linhas[0], g))
        # 5. globais novos sem prefixo
        for g, linhas in list(r["carga_set"].items()) + list(r["exec_set"].items()):
            if g and not g.startswith(PREFIXOS_GLOBAIS_OK):
                erros.append("global sem prefixo: %s:%d grava %s (use WBOT_ ou local)" % (nome, linhas[0], g))
    # 3. funcoes duplicadas
    onde = {}
    for nome, txt in mods:
        for it in luatop.itens(txt):
            if it["tipo"] == "func":
                onde.setdefault(it["nome"], []).append("%s:%d" % (nome, it["cab"] + 1))
    for f, lst in onde.items():
        if len(lst) > 1:
            erros.append("funcao duplicada: %s em %s" % (f, ", ".join(lst)))
    # 6. handlers do XML (a fonte)
    xp = XML_SRC if os.path.exists(XML_SRC) else XML
    if os.path.exists(xp):
        x = open(xp, "rb").read().decode("utf-8", "replace")
        for corpo in re.findall(r"<On\w+>(.*?)</On\w+>", x, re.S):
            for f in re.findall(r"\b((?:WBOT|layWorld|INTERFACE)_\w+)\s*\(", corpo):
                if f not in definidos:
                    erros.append("XML chama %s, que nao existe no Lua" % f)
    if erros:
        raise Falha("\n".join(sorted(set(erros))))
    return definidos


def juntar(mods):
    partes = ["-- WBOT: ARQUIVO GERADO por ferramentas/wbot/build.py a partir de ferramentas/wbot/src/. NAO EDITAR AQUI.\n"]
    for nome, txt in mods:
        partes.append("do -- ===== modulo %s =====\n%s\nend -- ===== fim %s =====\n" % (nome, txt.rstrip("\n"), nome))
    return "".join(partes)


def mapa_linhas(mods=None):
    """[(1a linha no frm_wbot.lua, modulo)] para traduzir "frm_wbot.lua:N" em "modulo:linha"."""
    mods = mods or modulos()
    out, linha = [], 2                      # linha 1 = cabecalho; linha = a do "do" do modulo
    for nome, txt in mods:
        out.append((linha + 1, nome))
        n = txt.rstrip("\n").count("\n") + 1
        linha += n + 2                      # "do" + conteudo + "end"
    return out


def onde(n, mapa):
    """Linha do frm_wbot.lua -> "modulo:linha"."""
    atual = None
    for ini, nome in mapa:
        if n >= ini:
            atual = (ini, nome)
    return "%s:%d" % (atual[1], n - atual[0] + 1) if atual else str(n)


def versao(mods):
    for _, txt in mods:
        m = re.search(r'^WBOT_VERSAO = "([^"]+)"', txt, re.M)
        if m:
            return m.group(1)
    return "?"


FILA = ("frm_wbot_fila.lua", "frm_wbot_fila1.xml", "frm_wbot_fila2.xml",
        "frm_wbot_cartao.lua", "frm_wbot_jogo.lua",     # v2.258: cartao do personagem e mini game na fila
        "frm_wbot_contas.lua", "frm_wbot_contas.xml", "frm_wbot_mundo.xml", "frm_wbot_painel.lua",
        "frm_wbot_sys.lua", "frm_wbot_sys.xml")   # v2.185: botao Re-Login do menu System   # v2.144: contas na tela de login
CYC = ("wbot_cyc_o.lua", "wbot_cyc_n.lua", "wbot_gear_o.lua", "wbot_gear_n.lua")   # v2.119: dados da aba Cyclopedia (ferramentas/evtool/wbot_cyclo.py)


def montar(gravar=True, saida=SAIDA):
    mods = modulos()
    conferir(mods)
    tudo = juntar(mods)
    try:
        luabc.compilar(tudo, "frm_wbot.lua")
    except SyntaxError as e:
        raise Falha("sintaxe do arquivo inteiro: %s" % e)
    for n in FILA:
        if n.endswith(".lua"):
            luabc.compilar(open(os.path.join(AQUI, "fila", n), "rb").read().decode("latin-1"), n)
    if gravar:
        open(saida, "wb").write(tudo.replace("\n", "\r\n").encode("latin-1"))
        # v2.3: a janela tambem e fonte (src/frm_wbot.xml): vai igual para o release
        if os.path.exists(XML_SRC):
            open(XML, "wb").write(open(XML_SRC, "rb").read())
        # v2.77: tela da fila (arquivos a parte: carregam antes do resto do WBOT)
        for n in FILA:
            open(os.path.join(RELEASE, "ui", n), "wb").write(open(os.path.join(AQUI, "fila", n), "rb").read())
        # v2.262: gravador do cartao para quando o WBOT esta fechado (frm_wbot_sys.lua, WSYS_Cartao)
        open(os.path.join(RELEASE, "ui", "frm_wbot_grava.lua"), "wb").write(open(os.path.join(SRC, "56_cartao.lua"), "rb").read())
        for n in CYC:
            open(os.path.join(RELEASE, "ui", n), "wb").write(open(os.path.join(AQUI, "cyclo", n), "rb").read())
    return versao(mods), len(mods), tudo


def main():
    try:
        v, n, tudo = montar(gravar="--conferir" not in sys.argv)
    except Falha as e:
        print("BUILD FALHOU:\n" + str(e))
        sys.exit(1)
    print("ok: WBOT v%s, %d partes, %d linhas%s" % (v, n, tudo.count("\n"),
                                                   "" if "--conferir" in sys.argv else " -> " + SAIDA))


if __name__ == "__main__":
    main()
