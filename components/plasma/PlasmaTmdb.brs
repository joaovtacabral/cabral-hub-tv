' Recomendações do TMDB para os títulos curtidos. A chave (v3, "Chave da API") vem do
' config/plasma.json do deploy.sh. Filme não tem o código do TMDB no painel: procura pelo
' nome e ano. A resposta de cada título fica em tmdb.json por 7 dias.

sub init()
    m.top.functionName = "rodar"
end sub

sub rodar()
    chave = safeStr(zuConf().tmdb)
    if chave = "" then
        m.top.resultado = { ok: false, erro: "sem chave do TMDB" }
        return
    end if
    cache = zuLerJson(m.top.arquivo)
    if type(cache) <> "roAssociativeArray" then cache = {}
    agora = zuAgora()
    recs = {}
    faltam = []
    for each p in m.top.pedidos
        c = cache[p.k]
        if c <> invalid and agora - c.t < 7 * 86400 then
            recs[p.k] = c.itens
        else
            faltam.Push(p)
        end if
    end for

    ' 1) código do TMDB de quem não tem (filmes)
    busca = []
    urls = []
    for each p in faltam
        if safeStr(p.tmdb) = "" then
            qs = "&query=" + zuEnc(p.nome)
            if safeStr(p.ano) <> "" then
                if p.tipo = "movie" then qs = qs + "&year=" + p.ano else qs = qs + "&first_air_date_year=" + p.ano
            end if
            busca.Push(p)
            urls.Push(ttUrl(chave, "/search/" + p.tipo, qs))
        end if
    end for
    if urls.Count() > 0 then
        corpos = zuGetVarios(urls, 20)
        for j = 0 to busca.Count() - 1
            r = invalid
            if corpos[j] <> invalid then r = ParseJson(corpos[j])
            if r <> invalid and type(r.results) = "roArray" and r.results.Count() > 0 then busca[j].tmdb = r.results[0].id.ToStr()
        end for
    end if

    ' 2) recomendações de cada um
    pedidos = []
    urls = []
    for each p in faltam
        if safeStr(p.tmdb) <> "" then
            pedidos.Push(p)
            urls.Push(ttUrl(chave, "/" + p.tipo + "/" + safeStr(p.tmdb) + "/recommendations", "&page=1"))
        else
            cache[p.k] = { t: agora, itens: [] } ' não achou no TMDB: não insiste por 7 dias
            recs[p.k] = []
        end if
    end for
    if urls.Count() > 0 then
        corpos = zuGetVarios(urls, 20)
        for j = 0 to pedidos.Count() - 1
            r = invalid
            if corpos[j] <> invalid then r = ParseJson(corpos[j])
            if r <> invalid and type(r.results) = "roArray" then
                itens = []
                for each x in r.results
                    tipo = safeStr(x.media_type)
                    if tipo = "" then tipo = pedidos[j].tipo
                    if tipo = "movie" then
                        itens.Push({ tipo: tipo, tmdb: safeStr(x.id), nome: safeStr(x.title), orig: safeStr(x.original_title), ano: Left(safeStr(x.release_date), 4) })
                    else if tipo = "tv" then
                        itens.Push({ tipo: tipo, tmdb: safeStr(x.id), nome: safeStr(x.name), orig: safeStr(x.original_name), ano: Left(safeStr(x.first_air_date), 4) })
                    end if
                end for
                cache[pedidos[j].k] = { t: agora, itens: itens }
                recs[pedidos[j].k] = itens
            end if
        end for
    end if

    ' só fica no cache o que ainda está curtido (ou, no Parecidos, o que tem menos de 7 dias)
    novo = {}
    if m.top.manter then
        for each k in cache
            if agora - cache[k].t < 7 * 86400 and novo.Count() < 200 then novo[k] = cache[k]
        end for
    else
        for each p in m.top.pedidos
            if cache[p.k] <> invalid then novo[p.k] = cache[p.k]
        end for
    end if
    zuGravarJson(m.top.arquivo, novo)
    m.top.resultado = { ok: true, recs: recs }
end sub

function ttUrl(chave as string, caminho as string, qs as string) as string
    return "https://api.themoviedb.org/3" + caminho + "?api_key=" + zuEnc(chave) + "&language=pt-BR" + qs
end function
