' Catálogo de filmes e séries do painel Xtream, baixado uma categoria por vez (o catálogo
' inteiro num pedido só passa de 25 MB, demais para a memória da TV). Sai numa versão
' compacta em cachefs:/plasma/vod.json, que o motor lê. Conteúdo adulto fica de fora, a não
' ser que o deploy tenha liberado (PLASMA_ADULTOS=1).
'
' filmes[id] = [nome, ano, tags, cat, capa, nota, add, ext, chave, leg]
' series[id] = [nome, ano, tags, cat, capa, fundo, nota, genero, tmdb, add, chave, leg]
' capa e fundo do TMDB vão só com o nome do arquivo, depois de "~" (o motor completa)

sub init()
    m.top.functionName = "baixar"
end sub

sub baixar()
    conta = zuContaVod()
    if conta = invalid then
        m.top.resultado = { ok: true, vazio: true }
        return
    end if
    m.liberado = zuAdultos()
    m.adultoCat = CreateObject("roRegex", "xxx|adult|\+18", "i")
    m.adultoNome = CreateObject("roRegex", "\[(xxx|adult[oa]?s?)\]|\+18", "i")
    m.reTag = CreateObject("roRegex", "\[([^\]]+)\]", "")
    m.reTagFora = CreateObject("roRegex", "\s*\[[^\]]+\]", "")
    m.reAno = CreateObject("roRegex", "\s*(?:-\s*)?\(?((?:19|20)\d\d)\)?\s*$", "")
    m.re4k = CreateObject("roRegex", "\s4K$", "")
    m.reLegPar = CreateObject("roRegex", "\s*\(L\)", "")
    m.reExt = CreateObject("roRegex", "^[a-z0-9]{2,4}$", "i")
    m.catLeg = {} ' categorias "Legendados": muito título ali vem sem [L] no nome
    m.reTmdb = CreateObject("roRegex", "^https?://image\.tmdb\.org/t/p/[^/]+/", "i")
    t0 = CreateObject("roTimespan")

    r = zuGetVarios([zuApi(conta, "get_vod_categories"), zuApi(conta, "get_series_categories")], 40)
    if r[0] = invalid or r[1] = invalid then
        m.top.resultado = { ok: false }
        return
    end if
    cats = { f: zcatCategorias(ParseJson(r[0])), s: zcatCategorias(ParseJson(r[1])) }

    filmes = {}
    series = {}
    porCat = {}
    total = cats.f.Count() + cats.s.Count()
    feitas = 0
    m.top.progresso = { feitas: 0, total: total }
    for each t in ["f", "s"]
        acao = "get_vod_streams"
        if t = "s" then acao = "get_series"
        lista = cats[t]
        ' três categorias por vez
        i = 0
        while i < lista.Count()
            urls = []
            for j = i to i + 2
                if j < lista.Count() then urls.Push(zuApi(conta, acao, "&category_id=" + zuEnc(lista[j][0])))
            end for
            corpos = zuGetVarios(urls, 90)
            for j = 0 to corpos.Count() - 1
                cid = lista[i + j][0]
                itens = invalid
                if corpos[j] <> invalid then itens = ParseJson(corpos[j])
                corpos[j] = invalid
                if type(itens) = "roArray" then
                    ids = []
                    for each v in itens
                        if t = "f" then x = zcatFilme(v, cid) else x = zcatSerie(v, cid)
                        if x <> invalid then
                            if t = "f" then filmes[x.id] = x.d else series[x.id] = x.d
                            ids.Push({ id: x.id, add: zuOrdem(x.add, x.id) })
                        end if
                    end for
                    ids.SortBy("add", "r")
                    so = []
                    for each x in ids
                        so.Push(x.id)
                    end for
                    if so.Count() > 0 then porCat[t + ":" + cid] = so
                end if
            end for
            i = i + 3
            feitas = feitas + urls.Count()
            m.top.progresso = { feitas: feitas, total: total }
        end while
    end for
    ' categorias vazias (eram só de adulto, por exemplo) saem
    for each t in ["f", "s"]
        cheias = []
        for each c in cats[t]
            if porCat.DoesExist(t + ":" + c[0]) then cheias.Push(c)
        end for
        cats[t] = cheias
    end for

    ' destaques: os lançamentos em filme (a imagem de fundo vem nos detalhes) e as séries mais
    ' novas que já têm imagem larga (lançamento de série quase nunca tem)
    gf = []
    for each c in cats.f
        if Left(zuSemAcento(c[1]), 10) = "lancamento" then
            for each id in porCat["f:" + c[0]]
                if filmes[id][4] <> "" and gf.Count() < 4 then gf.Push("f:" + id)
            end for
            exit for
        end if
    end for
    gs = []
    todas = []
    for each id in series
        if series[id][5] <> "" then todas.Push({ id: id, add: zuOrdem(series[id][9], id) })
    end for
    todas.SortBy("add", "r")
    for each x in todas
        if gs.Count() >= 4 then exit for
        gs.Push("s:" + x.id)
    end for
    destaques = []
    for j = 0 to 3
        if j < gf.Count() then destaques.Push(gf[j])
        if j < gs.Count() then destaques.Push(gs[j])
    end for

    par = zcatParear(filmes, series)
    zuGravarJson("vod.json", {
        conta: conta.base + "|" + conta.u, adultos: m.liberado, t: zuAgora(), cats: cats, filmes: filmes, series: series,
        porcat: porCat, par: par, destaques: destaques
    })
    print "Plasma: catálogo com "; filmes.Count(); " filmes e "; series.Count(); " séries ("; Int(t0.TotalMilliseconds() / 1000); " s)"
    m.top.resultado = { ok: true }
end sub

function zcatCategorias(lista as dynamic) as object
    out = []
    if type(lista) <> "roArray" then return out
    reIni = CreateObject("roRegex", "^[^\w]*", "")
    rePref = CreateObject("roRegex", "^(filmes|series|séries)\s*-\s*", "i")
    for each c in lista
        nome = safeStr(c.category_name)
        if m.liberado or (safeStr(c.is_adult) <> "1" and not m.adultoCat.IsMatch(nome)) then
            nome = rePref.Replace(reIni.Replace(nome, ""), "").Trim()
            if Left(zuSemAcento(nome), 8) = "legendad" then m.catLeg[safeStr(c.category_id)] = true
            out.Push([safeStr(c.category_id), nome])
        end if
    end for
    return out
end function

function zcatImg(url as dynamic) as string
    u = safeStr(url).Trim()
    mt = m.reTmdb.Match(u)
    if mt.Count() > 0 then return "~" + Mid(u, Len(mt[0]) + 1)
    return u
end function

function zcatNota(v as dynamic) as string
    n = Val(safeStr(v))
    if n <= 0 then return ""
    d = Int(n * 10 + 0.5)
    return (d \ 10).ToStr() + "," + (d mod 10).ToStr()
end function

function zcatNum(v as dynamic) as integer
    return Int(Val(safeStr(v)))
end function

' 'Berserk [L] 2022' -> { nome: "Berserk", ano: "2022", tags: "", leg: true }
function zcatNome(bruto as dynamic) as object
    nome = safeStr(bruto).Trim()
    tags = []
    leg = false
    if m.reLegPar.IsMatch(nome) then ' "Malabarista - Jugglers (L)"
        leg = true
        nome = m.reLegPar.ReplaceAll(nome, "")
    end if
    resto = nome
    while true
        mt = m.reTag.Match(resto)
        if mt.Count() < 2 then exit while
        tg = mt[1].Trim()
        if UCase(tg) = "L" then leg = true else tags.Push(tg)
        resto = Mid(resto, Instr(1, resto, mt[0]) + Len(mt[0]))
    end while
    nome = m.reTagFora.ReplaceAll(nome, "").Trim()
    ano = ""
    mt = m.reAno.Match(nome)
    if mt.Count() > 1 and Len(nome) > Len(mt[0]) then
        ano = mt[1]
        nome = Left(nome, Len(nome) - Len(mt[0])).Trim()
        while Right(nome, 1) = "-"
            nome = Left(nome, Len(nome) - 1).Trim()
        end while
    end if
    if m.re4k.IsMatch(nome) then
        nome = Left(nome, Len(nome) - 3).Trim()
        tags.Push("4K")
    end if
    return { nome: nome, ano: ano, tags: tags.Join("|"), leg: leg }
end function

function zcatFilme(v as object, cid as string) as dynamic
    if not m.liberado and (safeStr(v.is_adult) = "1" or m.adultoNome.IsMatch(safeStr(v.name))) then return invalid
    n = zcatNome(v.name)
    id = safeStr(v.stream_id)
    add = zcatNum(v.added)
    ext = safeStr(v.container_extension).Trim()
    if not m.reExt.IsMatch(ext) then ext = "mp4" ' já veio pedaço do nome no lugar da extensão
    leg = 0
    if n.leg or m.catLeg.DoesExist(cid) then leg = 1
    return { id: id, add: add, d: [n.nome, n.ano, n.tags, cid, zcatImg(v.stream_icon), zcatNota(v.rating), add, ext, zuChaveBusca(n.nome), leg] }
end function

function zcatSerie(s as object, cid as string) as dynamic
    if not m.liberado and m.adultoNome.IsMatch(safeStr(s.name)) then return invalid
    n = zcatNome(s.name)
    fundo = ""
    if type(s.backdrop_path) = "roArray" and s.backdrop_path.Count() > 0 then fundo = zcatImg(s.backdrop_path[0])
    ano = n.ano
    if ano = "" then ano = Left(safeStr(s.releaseDate), 4)
    tmdb = safeStr(s.tmdb_id).Trim()
    if tmdb = "" then tmdb = safeStr(s.tmdb).Trim()
    if CreateObject("roRegex", "^0*$", "").IsMatch(tmdb) then tmdb = ""
    id = safeStr(s.series_id)
    add = zcatNum(s.last_modified)
    leg = 0
    if n.leg or m.catLeg.DoesExist(cid) then leg = 1
    return { id: id, add: add, d: [n.nome, ano, n.tags, cid, zcatImg(s.cover), fundo, zcatNota(s.rating), safeStr(s.genre), tmdb, add, zuChaveBusca(n.nome), leg] }
end function

' Junta a versão dublada e a legendada do mesmo título. Séries pelo código do TMDB;
' filmes (a lista não traz TMDB) pelo nome, só quando há exatamente uma de cada e o
' ano não diverge: dois "Tubarão" dublados ficam separados.
function zcatParear(filmes as object, series as object) as object
    par = {}
    for each t in ["f", "s"]
        if t = "f" then itens = filmes else itens = series
        grupos = {}
        for each id in itens
            x = itens[id]
            if t = "f" then
                k = "nome:" + x[8]
                leg = x[9]
                add = zuOrdem(x[6], id)
            else
                if x[8] <> "" then k = "tmdb:" + x[8] else k = "nome:" + x[10]
                leg = x[11]
                add = zuOrdem(x[9], id)
            end if
            g = grupos[k]
            if g = invalid then
                g = { dub: [], leg: [] }
                grupos[k] = g
            end if
            if leg = 1 then g.leg.Push({ id: id, add: add, ano: x[1] }) else g.dub.Push({ id: id, add: add, ano: x[1] })
        end for
        for each k in grupos
            g = grupos[k]
            if g.dub.Count() > 0 and g.leg.Count() > 0 and not (Left(k, 5) = "nome:" and (g.dub.Count() > 1 or g.leg.Count() > 1)) then
                g.dub.SortBy("add", "r")
                g.leg.SortBy("add", "r")
                a = g.dub[0]
                b = g.leg[0]
                if a.ano = "" or b.ano = "" or a.ano = b.ano then
                    par[t + ":" + a.id] = b.id
                    par[t + ":" + b.id] = a.id
                end if
            end if
        end for
    end for
    return par
end function
