' Lê as listas da configuração e devolve os canais ao vivo, na ordem da grade.
' Lista M3U (da internet ou empacotada pelo deploy.sh) é lida linha a linha; painel Xtream
' (get.php) vem pela API ao vivo, que é bem menor que a M3U dele (essa traz os filmes juntos).

sub init()
    m.top.functionName = "carregar"
end sub

' categorias da iptv-org -> faixa do Plasma, na ordem da numeração
function zcCategorias() as object
    return [
        { id: "geral", nome: "Geral", ids: ["general", "undefined"] },
        { id: "noticias", nome: "Notícias", ids: ["news", "legislative", "business", "weather"] },
        { id: "esportes", nome: "Esportes", ids: ["sports"] },
        { id: "infantil", nome: "Infantil", ids: ["kids", "animation", "family"] },
        { id: "filmes", nome: "Filmes e Séries", ids: ["movies", "series", "classic"] },
        { id: "variedades", nome: "Variedades", ids: ["entertainment", "comedy", "lifestyle", "cooking", "travel", "auto", "shop", "relax"] },
        { id: "musica", nome: "Música", ids: ["music"] },
        { id: "educacao", nome: "Educação", ids: ["education", "documentary", "culture", "science", "outdoor"] },
        { id: "religiao", nome: "Religião", ids: ["religious"] },
        { id: "24h", nome: "24 horas", ids: [] },
        { id: "adultos", nome: "Adultos", ids: ["xxx"] } ' fora da grade, a não ser com PLASMA_ADULTOS=1
    ]
end function

sub carregar()
    m.cats = zcCategorias()
    m.iptv = {}
    for each c in m.cats
        for each g in c.ids
            m.iptv[g] = c.id
        end for
    end for
    ' grupos dos painéis Xtream -> categoria; vale o primeiro padrão que aparecer
    padroes = [
        ["xxx|adult|\+18", "adultos"], ["24 ?h(oras)?\b", "24h"], ["noticia|news", "noticias"],
        ["esporte|espn|sportv|premiere|futebol|\bf1\b|combate|dazn|ppv|nba|ufc|fight|ge tv|band sports|camp|concacaf|nations|evento", "esportes"],
        ["infantil|desenho|kids", "infantil"],
        ["filme|serie|telecine|hbo|cine|disney|paramount|prime video|\bmax\b|filmelier|globoplay|runtime", "filmes"],
        ["document", "educacao"], ["religi", "religiao"],
        ["variedade|fazenda|youtube|diversos|pluto|latino|adrenalina", "variedades"]
    ]
    m.painel = []
    for each p in padroes
        m.painel.Push({ re: CreateObject("roRegex", p[0], ""), cat: p[1] })
    end for
    m.foraDaGrade = CreateObject("roRegex", "\bencerrado\b", "i")
    m.reAttr = CreateObject("roRegex", "([\w-]+)=" + Chr(34) + "([^" + Chr(34) + "]*)" + Chr(34), "")
    m.reQual = CreateObject("roRegex", "\s*\((\d+p)\)", "")
    m.reTag = CreateObject("roRegex", "\[([^\]]+)\]", "")
    m.reTagFora = CreateObject("roRegex", "\s*\[[^\]]+\]", "")
    m.reVodCaminho = CreateObject("roRegex", "/(movie|movies|series|vod)/", "i")
    m.reVodExt = CreateObject("roRegex", "\.(mp4|mkv|avi|mov|wmv|m4v|webm)$", "i")
    m.rePainelLive = CreateObject("roRegex", "/live/[^/]+/[^/]+/\d+\.m3u8$", "i")

    todos = []
    vistos = {}
    nFontes = 0
    for each f in zuFontes()
        conta = zuConta(f.fonte)
        if conta <> invalid then
            canais = zcPainel(conta)
        else
            canais = zcM3u(f.fonte)
        end if
        if canais <> invalid then nFontes = nFontes + 1 else canais = []
        for each c in canais
            ' canal adulto só entra na grade com o conteúdo adulto liberado no deploy
            if c.cat = "adultos" and not zuAdultos() then vistos[c.id] = true
            if not vistos.DoesExist(c.id) then
                vistos[c.id] = true
                c.testar = f.testar
                todos.Push(c)
            end if
        end for
    end for

    ' ordem da grade: categoria, depois nome (entre repetidos fica na frente o que veio antes)
    posCat = {}
    for i = 0 to m.cats.Count() - 1
        posCat[m.cats[i].id] = i
    end for
    for i = 0 to todos.Count() - 1
        c = todos[i]
        c.ordem = Chr(65 + posCat[c.cat]) + " " + c.chave + Chr(1) + Right("00000" + i.ToStr(), 6)
    end for
    todos.SortBy("ordem")
    for each c in todos
        c.Delete("ordem")
    end for
    print "Plasma: "; todos.Count(); " canais em "; nFontes; " lista(s)"
    m.top.resultado = { ok: nFontes > 0, canais: todos, t: zuAgora() }
end sub

' ---------- M3U ----------

function zcM3u(fonte as string) as dynamic
    if LCase(Left(fonte, 4)) = "http" then
        r = zuGet(fonte, 40)
        if not r.ok then
            print "Plasma: não baixou "; fonte; " ("; r.code; ")"
            return invalid
        end if
        texto = r.body
    else
        if not CreateObject("roFileSystem").Exists(fonte) then return invalid
        texto = ReadAsciiFile(fonte)
    end if
    canais = []
    info = invalid
    hdr = {}
    for each linha in texto.Tokenize(Chr(10))
        linha = linha.Trim()
        if Left(linha, 7) = "#EXTINF" then
            attrs = {}
            for each a in zcAtributos(linha)
                attrs[a[0]] = a[1]
            end for
            titulo = linha
            vg = zcUltimaVirgula(linha)
            if vg > 0 then titulo = Mid(linha, vg + 1).Trim()
            info = { attrs: attrs, titulo: titulo }
            hdr = {}
        else if Left(linha, 11) = "#EXTVLCOPT:" then
            kv = Mid(linha, 12)
            i = Instr(1, kv, "=")
            if i > 0 then
                k = Left(kv, i - 1)
                if k = "http-user-agent" then hdr["User-Agent"] = Mid(kv, i + 1)
                if k = "http-referrer" then hdr["Referer"] = Mid(kv, i + 1)
            end if
        else if linha <> "" and Left(linha, 1) <> "#" and info <> invalid then
            grupo = safeStr(info.attrs["group-title"])
            if not zcEVod(info.attrs, linha) and not m.foraDaGrade.IsMatch(grupo + " " + info.titulo) then
                canais.Push(zcMontar(info.titulo, grupo, safeStr(info.attrs["tvg-logo"]), linha, hdr))
            end if
            info = invalid
            hdr = {}
        end if
    end for
    return canais
end function

' pares [nome, valor] dos atributos do #EXTINF (o MatchAll não existe em toda Roku)
function zcAtributos(linha as string) as object
    out = []
    resto = linha
    while true
        mt = m.reAttr.Match(resto)
        if mt.Count() < 3 then exit while
        out.Push([mt[1], mt[2]])
        i = Instr(1, resto, mt[0])
        resto = Mid(resto, i + Len(mt[0]))
    end while
    return out
end function

function zcUltimaVirgula(s as string) as integer
    ' a vírgula do título é a última fora das aspas
    dentro = false
    ultima = 0
    for i = 1 to Len(s)
        ch = Mid(s, i, 1)
        if ch = Chr(34) then
            dentro = not dentro
        else if ch = "," and not dentro then
            ultima = i
        end if
    end for
    return ultima
end function

' filme ou episódio de série: o tipo declarado, o caminho dos painéis ou a extensão
function zcEVod(attrs as object, url as string) as boolean
    tipo = LCase(safeStr(attrs["tvg-type"]) + safeStr(attrs["type"]))
    if tipo = "movie" or tipo = "movies" or tipo = "series" or tipo = "vod" then return true
    caminho = url
    i = Instr(1, caminho, "?")
    if i > 0 then caminho = Left(caminho, i - 1)
    return m.reVodCaminho.IsMatch(caminho) or m.reVodExt.IsMatch(caminho)
end function

' ---------- painel Xtream ----------

function zcPainel(conta as object) as dynamic
    r = zuGetVarios([zuApi(conta, ""), zuApi(conta, "get_live_categories"), zuApi(conta, "get_live_streams")], 60)
    if r[2] = invalid then
        print "Plasma: o painel não mandou os canais ao vivo"
        return invalid
    end if
    ' os links ao vivo vão no servidor que o painel indica (o mesmo da M3U dele)
    host = conta.base
    info = invalid
    if r[0] <> invalid then info = ParseJson(r[0])
    if info <> invalid and type(info.server_info) = "roAssociativeArray" then
        si = info.server_info
        if safeStr(si.url) <> "" then
            proto = safeStr(si.server_protocol)
            if proto = "" then proto = "http"
            porta = safeStr(si.port)
            if proto = "https" and safeStr(si.https_port) <> "" then porta = safeStr(si.https_port)
            host = proto + "://" + si.url
            if porta <> "" then host = host + ":" + porta
        end if
    end if
    nomes = {}
    cats = invalid
    if r[1] <> invalid then cats = ParseJson(r[1])
    if cats <> invalid then
        for each c in cats
            nomes[safeStr(c.category_id)] = safeStr(c.category_name)
        end for
    end if
    lista = ParseJson(r[2])
    if lista = invalid then return invalid
    canais = []
    for each s in lista
        grupo = safeStr(nomes[safeStr(s.category_id)])
        nome = safeStr(s.name)
        if not m.foraDaGrade.IsMatch(grupo + " " + nome) then
            url = host + "/live/" + conta.u + "/" + conta.p + "/" + safeStr(s.stream_id) + ".m3u8"
            logo = safeStr(s.stream_icon)
            if LCase(Left(logo, 4)) <> "http" then logo = "" ' "s:1:/images/..." não é endereço
            canais.Push(zcMontar(nome, grupo, logo, url, {}))
        end if
    end for
    return canais
end function

' ---------- canal ----------

function zcMontar(titulo as string, grupo as string, logo as string, url as string, hdr as object) as object
    qual = ""
    mt = m.reQual.Match(titulo)
    if mt.Count() > 1 then
        qual = mt[1]
        titulo = titulo.Replace(mt[0], "")
    end if
    nem247 = Instr(1, titulo, "[Not 24/7]") > 0
    nome = m.reTagFora.ReplaceAll(titulo, "").Trim()
    while Left(nome, 1) = "-" or Left(nome, 1) = " "
        nome = Mid(nome, 2)
    end while
    if nome = "" then nome = titulo
    cat = ""
    for each g in grupo.Split(";")
        g = LCase(g.Trim())
        if g <> "" and m.iptv.DoesExist(g) then
            cat = m.iptv[g]
            exit for
        end if
    end for
    if cat = "" then
        g = zuSemAcento(grupo)
        cat = "geral"
        for each p in m.painel
            if p.re.IsMatch(g) then
                cat = p.cat
                exit for
            end if
        end for
    end if
    u = LCase(url)
    i = Instr(1, u, "?")
    semQuery = u
    if i > 0 then semQuery = Left(u, i - 1)
    hls = Instr(1, u, ".m3u8") > 0 or Right(semQuery, 4) = ".m3u"
    return {
        id: Left(zuSha1(url), 10), ' pelo link da lista: a TV guarda o último canal por ele
        nome: nome, qual: qual, cat: cat, url: url, logo: logo, nem247: nem247,
        chave: zuSemAcento(nome), hls: hls, hdr: hdr,
        painel: m.rePainelLive.IsMatch(url)
    }
end function
