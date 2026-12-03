"""Corta um arquivo Lua nos itens de nivel superior (funcao, local, atribuicao, bloco), com os comentarios que vem
logo antes. Usado pelo separar.py e pelo build.py (regras dos modulos)."""
import re

_PAL = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


def _longo(s, i):
    """Se s[i:] abre um colchete longo [[ / [==[, devolve o fim do fechamento; senao None."""
    m = re.match(r"\[(=*)\[", s[i:])
    if not m:
        return None
    fecha = "]" + m.group(1) + "]"
    j = s.find(fecha, i + len(m.group(0)))
    return len(s) if j < 0 else j + len(fecha)


def profundidades(s):
    """Lista (pos do inicio da linha, profundidade no inicio da linha) para cada linha."""
    blocos, chaves = 0, 0
    inicios = {0}
    i, n = 0, len(s)
    prof_linha = {}
    linha_ini = 0
    prof_linha[0] = 0
    while i < n:
        c = s[i]
        if c == "\n":
            i += 1
            prof_linha[i] = blocos + chaves
            continue
        if s.startswith("--", i):
            j = _longo(s, i + 2)
            if j is not None:
                for k in range(i, j):
                    if s[k] == "\n":
                        prof_linha[k + 1] = -1     # dentro de comentario longo
                i = j
            else:
                k = s.find("\n", i)
                i = n if k < 0 else k
            continue
        if c in "\"'":
            j = i + 1
            while j < n and s[j] != c:
                if s[j] == "\\":
                    j += 1
                elif s[j] == "\n":
                    break
                j += 1
            i = j + 1
            continue
        if c == "[":
            j = _longo(s, i)
            if j is not None:
                for k in range(i, j):
                    if s[k] == "\n":
                        prof_linha[k + 1] = -1
                i = j
                continue
        if c in "({[":
            chaves += 1
            i += 1
            continue
        if c in ")}]":
            chaves -= 1
            i += 1
            continue
        m = _PAL.match(s, i)
        if m:
            w = m.group(0)
            if i > 0 and (s[i - 1].isalnum() or s[i - 1] in "_."):
                i = m.end()
                continue
            if w in ("function", "if", "do", "repeat"):
                blocos += 1
            elif w in ("end", "until"):
                blocos -= 1
            i = m.end()
            continue
        i += 1
    return prof_linha


def itens(s):
    """[{ini, fim (linhas 0-based, fim exclusivo), tipo, nome, texto}] cobrindo o arquivo inteiro (s com \\n)."""
    linhas = s.split("\n")
    pos = [0]
    for l in linhas[:-1]:
        pos.append(pos[-1] + len(l) + 1)
    prof = profundidades(s)
    comeca = []
    for k, l in enumerate(linhas):
        p = prof.get(pos[k], -1)
        if p == 0 and l[:1] not in ("", " ", "\t") and not l.startswith("--"):
            comeca.append(k)
    # comentarios/brancos colados antes de cada item vao junto com ele
    inicios = []
    for k in comeca:
        j = k
        while j - 1 >= 0 and prof.get(pos[j - 1], -1) == 0 and (linhas[j - 1].startswith("--") or linhas[j - 1].strip() == "") \
                and (j - 1) not in comeca and (not inicios or j - 1 >= inicios[-1][1]):
            j -= 1
        # nao leva brancos do topo do bloco de comentario
        while j < k and linhas[j].strip() == "":
            j += 1
        inicios.append((j, k))
    out = []
    if inicios and inicios[0][0] > 0:
        out.append({"ini": 0, "fim": inicios[0][0], "tipo": "solto", "nome": None})
    for idx, (j, k) in enumerate(inicios):
        fim = inicios[idx + 1][0] if idx + 1 < len(inicios) else len(linhas)
        cab = linhas[k]
        tipo, nome = "outro", None
        m = re.match(r"(local\s+)?function\s+([A-Za-z_][A-Za-z0-9_.:]*)", cab)
        if m:
            tipo, nome = ("localfunc" if m.group(1) else "func"), m.group(2)
        else:
            m = re.match(r"local\s+([A-Za-z_][A-Za-z0-9_]*)", cab)
            if m:
                tipo, nome = "local", m.group(1)
            else:
                m = re.match(r"([A-Za-z_][A-Za-z0-9_.]*)\s*=", cab)
                if m:
                    tipo, nome = "atrib", m.group(1)
                else:
                    m = re.match(r"([A-Za-z_][A-Za-z0-9_]*)", cab)
                    tipo, nome = "stmt", m.group(1) if m else None
        out.append({"ini": j, "fim": fim, "cab": k, "tipo": tipo, "nome": nome})
    for it in out:
        it["texto"] = "\n".join(linhas[it["ini"]:it["fim"]])
    return out
