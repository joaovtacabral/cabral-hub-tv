' Motor do Plasma: lê as listas, testa os links e cuida de filmes e séries. Fica rodando enquanto
' o app está aberto (o Hub cria um só, em m.global.plasmaMotor) e guarda na memória a
' grade, o resultado dos testes e o catálogo de filmes e séries.
'
' As telas continuam pedindo pela PlasmaApi, com as mesmas rotas de antes:
'   /canais  /falhou?id=  /parar  /vod/inicio  /vod/filmes  /vod/series  /vod/mais
'   /vod/info  /vod/progresso  /vod/tirar  /vod/lista  /vod/curtir  /vod/buscar
' pedido = { id, path }  ->  resposta = { id, ok, data | error }
'
' Trabalho pesado vai para Tasks próprias, para o motor seguir respondendo:
'   PlasmaCarga     lê as listas (no início e a cada 6 h)
'   PlasmaTeste     testa os links (a cada 2 h, enquanto o app está aberto)
'   PlasmaCatalogo  baixa o catálogo do painel (a cada 6 h) para cachefs:/plasma/vod.json

sub init()
    m.top.functionName = "rodar"
end sub

function zmReler() as integer
    return 6 * 3600
end function

function zmRetestar() as integer
    return 2 * 3600
end function

sub rodar()
    m.port = CreateObject("roMessagePort")
    m.top.observeField("pedido", m.port)
    m.fila = []
    m.grade = invalid
    m.canais = invalid
    m.canaisT = 0
    m.status = zuLerJson("status.json")
    if m.status = invalid then m.status = {}
    m.testado = 0
    for each k in m.status
        if m.status[k].t > m.testado then m.testado = m.status[k].t
    end for
    m.carga = invalid
    m.teste = invalid
    m.catalogo = invalid
    m.catTentou = 0

    ' filmes e séries
    m.conta = zuContaVod()
    m.vod = invalid
    m.infos = {}
    m.reg = CreateObject("roRegistrySection", "plasmavod")
    m.prog = ParseJson(m.reg.Read("prog"))
    if m.prog = invalid then m.prog = {}
    m.lista = ParseJson(m.reg.Read("lista"))
    if m.lista = invalid then m.lista = []
    ' curtidas: base das recomendações, a mais recente primeiro
    m.curtidas = invalid
    if m.reg.Exists("curtidas") then m.curtidas = ParseJson(m.reg.Read("curtidas"))
    if m.curtidas = invalid then m.curtidas = []
    ' nome e ano de tudo que está guardado por id, para achar de novo se o painel trocar os ids
    m.nomes = invalid
    if m.reg.Exists("nomes") then m.nomes = ParseJson(m.reg.Read("nomes"))
    if m.nomes = invalid then m.nomes = {}
    m.pref = ParseJson(m.reg.Read("pref"))
    if m.pref = invalid then m.pref = {}
    ' recomendações (TMDB): refeitas quando as curtidas mudam ou o catálogo é relido
    m.tmdb = invalid
    m.recs = {}
    m.paraVoce = []
    m.recSujo = true
    m.recTentou = 0

    ' a última grade lida abre o app na hora; as listas são lidas de novo logo em seguida
    salvo = zuLerJson("canais.json")
    if salvo <> invalid and type(salvo.canais) = "roArray" then
        m.canais = salvo.canais
        m.canaisT = salvo.t
    end if
    zmCarregar()
    zmVigiar()

    while true
        espera = 20000
        if m.filaRec <> invalid and m.filaRec.Count() > 0 then espera = 1000 ' conta os 12 s da espera das recomendações
        msg = wait(espera, m.port)
        if type(msg) = "roSGNodeEvent" then
            campo = msg.getField()
            if campo = "pedido" then
                zmAtender(msg.getData())
            else if campo = "resultado" and msg.getNode() = "carga" then
                zmCargaPronta(msg.getData())
            else if campo = "status" then
                zmTestePronto(msg.getData())
            else if campo = "resultado" and msg.getNode() = "catalogo" then
                zmCatalogoPronto(msg.getData())
            else if campo = "progresso" then
                m.catProg = msg.getData()
            else if campo = "resultado" and msg.getNode() = "tmdb" then
                zmRecsProntas(msg.getData())
            else if campo = "resultado" and msg.getNode() = "parecidos" then
                zmParecidosProntos(msg.getData())
            end if
        end if
        zmVigiar()
    end while
end sub

' ---------- pedidos ----------

sub zmAtender(p as object)
    if p = invalid then return
    path = safeStr(p.path)
    i = Instr(1, path, "?")
    rota = path
    qs = {}
    if i > 0 then
        rota = Left(path, i - 1)
        qs = zuQuery(Mid(path, i + 1))
    end if
    ' ainda sem grade, ou com o catálogo sendo baixado pela primeira vez: espera
    if m.canais = invalid and m.carga <> invalid and (rota = "/canais" or rota = "/vod/inicio") then
        m.fila.Push(p)
        return
    end if
    if Left(rota, 5) = "/vod/" and m.conta <> invalid and m.vod = invalid then
        zmLerCatalogo()
        if m.vod = invalid and m.catalogo = invalid and zuAgora() - m.catTentou > 600 then zmBaixarCatalogo()
        if m.vod = invalid and m.catalogo <> invalid and rota <> "/vod/progresso" then
            m.fila.Push(p)
            return
        end if
    end if
    ' o primeiro Início espera as recomendações do TMDB (até 12 s), para o "Recomendado para você"
    ' já aparecer na abertura
    if rota = "/vod/inicio" and m.recPronto <> true and m.vod <> invalid and safeStr(zuConf().tmdb) <> "" and m.curtidas <> invalid and m.curtidas.Count() > 0 then
        if m.filaRec = invalid then m.filaRec = []
        if m.filaRec.Count() = 0 then m.filaRecT = zuAgora()
        m.filaRec.Push(p)
        if m.tmdb = invalid then zmPedirRecs()
        return
    end if
    dados = invalid
    erro = ""
    m.pedidoAtual = p
    if rota = "/canais" then
        if m.canais = invalid then erro = "as listas não carregaram" else dados = zmGrade()
    else if rota = "/falhou" then
        m.status[safeStr(qs.id)] = { ok: false, t: zuAgora() }
        m.grade = invalid
        zuGravarJson("status.json", m.status)
        dados = { ok: true }
    else if rota = "/parar" then
        dados = { ok: true }
    else if rota = "/config/recarregar" then
        zmRecarregarConf()
        dados = { ok: true }
    else if rota = "/config/conta" then
        dados = { base: "", u: "" }
        if m.conta <> invalid then dados = { base: safeStr(m.conta.base), u: safeStr(m.conta.u) }
    else if rota = "/estado" then
        dados = zmEstado()
    else if rota = "/catalogo" then
        dados = zmCatEstado()
    else if rota = "/catalogo/atualizar" then ' botão das Configurações: canais e catálogo
        if m.carga = invalid then zmCarregar()
        if m.conta <> invalid and m.catalogo = invalid then zmBaixarCatalogo()
        dados = zmCatEstado()
    else if Left(rota, 5) = "/vod/" then
        dados = zmVod(rota, qs)
        if dados = invalid then erro = "rota desconhecida"
    else
        erro = "rota desconhecida"
    end if
    if type(dados) = "roAssociativeArray" and dados.esperar = true then return ' responde quando o TMDB voltar
    if dados <> invalid then
        m.top.resposta = { id: p.id, ok: true, data: dados }
    else
        m.top.resposta = { id: p.id, ok: false, error: erro }
    end if
end sub

sub zmAtenderFila()
    fila = m.fila
    m.fila = []
    for each p in fila
        zmAtender(p)
    end for
end sub

' o que a tela de carregamento mostra enquanto espera
function zmEstado() as object
    if m.canais = invalid and m.carga <> invalid then return { etapa: "Lendo as listas de canais", detalhe: "" }
    if m.catalogo <> invalid and m.vod = invalid then
        detalhe = ""
        if m.catProg <> invalid and m.catProg.total > 0 then detalhe = m.catProg.feitas.ToStr() + " de " + m.catProg.total.ToStr() + " categorias"
        return { etapa: "Baixando filmes e séries", detalhe: detalhe }
    end if
    return { etapa: "Preparando", detalhe: "" }
end function

' ---------- trabalho em segundo plano ----------

sub zmVigiar()
    agora = zuAgora()
    if m.carga = invalid and agora - m.canaisT > zmReler() then zmCarregar()
    if m.teste = invalid and m.canais <> invalid and agora - m.testado > zmRetestar() then zmTestar()
    if m.conta <> invalid and m.catalogo = invalid and agora - m.catTentou > 600 then
        if m.vod = invalid then zmLerCatalogo()
        if m.vod = invalid or agora - m.vod.t > zmReler() then zmBaixarCatalogo()
    end if
    if m.recSujo and m.tmdb = invalid and m.vod <> invalid and agora - m.recTentou > 60 then zmPedirRecs()
    if m.filaRec <> invalid and m.filaRec.Count() > 0 and agora - m.filaRecT >= 12 then zmLiberarRec()
end sub

sub zmCarregar()
    m.carga = CreateObject("roSGNode", "PlasmaCarga")
    m.carga.id = "carga"
    m.carga.observeField("resultado", m.port)
    m.carga.control = "RUN"
end sub

sub zmCargaPronta(r as object)
    m.carga = invalid
    m.cargaErro = not (r <> invalid and r.ok = true)
    if r <> invalid and r.ok = true then
        m.canais = r.canais
        m.canaisT = r.t
        m.grade = invalid
        zuGravarJson("canais.json", { t: r.t, canais: r.canais })
    else if m.canais <> invalid then
        m.canaisT = zuAgora() - zmReler() + 600 ' a internet falhou: tenta de novo em 10 min
    else
        m.canaisT = zuAgora() - zmReler() + 60
    end if
    zmAtenderFila()
end sub

sub zmTestar()
    lista = []
    for each c in m.canais
        if c.testar = true then lista.Push({ id: c.id, url: c.url, hdr: c.hdr })
    end for
    if lista.Count() = 0 then
        m.testado = zuAgora()
        return
    end if
    m.teste = CreateObject("roSGNode", "PlasmaTeste")
    m.teste.id = "teste"
    m.teste.lista = lista
    m.teste.observeField("status", m.port)
    m.teste.control = "RUN"
end sub

sub zmTestePronto(st as object)
    m.teste = invalid
    agora = zuAgora()
    m.testado = agora
    if st = invalid then return
    for each k in st
        m.status[k] = { ok: st[k], t: agora }
    end for
    m.grade = invalid
    zuGravarJson("status.json", m.status)
end sub

sub zmBaixarCatalogo()
    m.catTentou = zuAgora()
    m.catalogo = CreateObject("roSGNode", "PlasmaCatalogo")
    m.catalogo.id = "catalogo"
    m.catalogo.observeField("resultado", m.port)
    m.catalogo.observeField("progresso", m.port)
    m.catProg = invalid
    m.catalogo.control = "RUN"
end sub

' como está o catálogo de filmes e séries (para as Configurações)
function zmCatEstado() as object
    if m.vod = invalid and m.catalogo = invalid then zmLerCatalogo()
    nc = 0
    if m.canais <> invalid then nc = m.canais.Count()
    out = { conta: m.conta <> invalid, baixando: m.catalogo <> invalid, lendo: m.carga <> invalid, canais: nc, canaisT: m.canaisT, canaisErro: m.cargaErro = true, feitas: 0, total: 0, t: 0, filmes: 0, series: 0, erro: m.catErro = true }
    if m.catalogo <> invalid and m.catProg <> invalid then
        out.feitas = m.catProg.feitas
        out.total = m.catProg.total
    end if
    if m.vod <> invalid then
        out.t = m.vod.t
        out.filmes = m.vod.filmes.Count()
        out.series = m.vod.series.Count()
    end if
    return out
end function

sub zmCatalogoPronto(r as object)
    m.catalogo = invalid
    m.catErro = not (r <> invalid and r.ok = true)
    if r <> invalid and r.ok = true then
        zmAnotar() ' ainda pelo catálogo que está saindo
        m.vod = invalid
        m.infos = {}
        zmLerCatalogo()
        m.idxRec = invalid
        m.destCand = invalid
        m.recSujo = true
    end if
    zmAtenderFila()
end sub

sub zmLerCatalogo()
    if m.conta = invalid then return
    v = zuLerJson("vod.json")
    if v = invalid or v.conta <> m.conta.base + "|" + m.conta.u or (v.adultos = true) <> zuAdultos() then return
    m.vod = v
    zmRemapear()
    zmAnotar()
end sub

' ---------- ids que o painel troca ----------
' Quando o painel é refeito, todo filme e série ganha outro id. Progresso, Minha lista e
' curtidas são guardados por id; por isso cada id guardado tem também nome, ano e versão
' (registro "nomes"), e o que some do catálogo é achado de novo por eles.

' tudo que está guardado, como "f:id" / "s:id"
function zmGuardados() as object
    out = {}
    for each k in m.prog
        if Left(k, 2) = "e:" then out["s:" + safeStr(m.prog[k].serie)] = true else out[k] = true
    end for
    for each k in m.lista
        out[k] = true
    end for
    for each k in m.curtidas
        out[k] = true
    end for
    return out
end function

' "chave|ano|leg" do título no catálogo ("" se não está)
function zmIdent(k as string) as string
    i = Mid(k, 3)
    if Left(k, 1) = "f" then
        x = m.vod.filmes[i]
        if x = invalid then return ""
        return Left(x[8], 40) + "|" + x[1] + "|" + x[9].ToStr()
    end if
    x = m.vod.series[i]
    if x = invalid then return ""
    return Left(x[10], 40) + "|" + x[1] + "|" + x[11].ToStr()
end function

sub zmAnotar()
    if m.vod = invalid then return
    novo = {}
    mudou = false
    for each k in zmGuardados()
        id = zmIdent(k)
        if id = "" and m.nomes[k] <> invalid then id = m.nomes[k] ' sumiu: fica para a próxima carga
        if id <> "" then
            novo[k] = id
            if m.nomes[k] <> id then mudou = true
        end if
    end for
    if novo.Count() <> m.nomes.Count() then mudou = true
    if mudou then
        m.nomes = novo
        m.reg.Write("nomes", FormatJson(novo))
        m.reg.Flush()
    end if
end sub

sub zmRemapear()
    if m.nomes.Count() = 0 then return
    faltam = {}
    for each k in zmGuardados()
        if m.nomes[k] <> invalid and zmIdent(k) = "" then faltam[k] = m.nomes[k]
    end for
    if faltam.Count() = 0 then return
    ' procura no catálogo novo: mesmo nome, ano e versão; senão mesmo nome e ano na outra
    ' versão; senão mesmo nome e versão, se houver um só
    quer = {}
    for each k in faltam
        p = faltam[k].Split("|")
        if p.Count() = 3 then
            t = Left(k, 1)
            quer[t + "|" + p[0]] = true
        end if
    end for
    exato = {}
    semVersao = {}
    semAno = {}
    for each t in ["f", "s"]
        if t = "f" then itens = m.vod.filmes else itens = m.vod.series
        for each id in itens
            x = itens[id]
            if t = "f" then
                ch = Left(x[8], 40)
                leg = x[9].ToStr()
            else
                ch = Left(x[10], 40)
                leg = x[11].ToStr()
            end if
            base = t + "|" + ch
            if quer.DoesExist(base) then
                exato[base + "|" + x[1] + "|" + leg] = id
                semVersao[base + "|" + x[1]] = id
                if semAno.DoesExist(base + "|" + leg) then semAno[base + "|" + leg] = "" else semAno[base + "|" + leg] = id
            end if
        end for
    end for
    mapa = {}
    for each k in faltam
        p = faltam[k].Split("|")
        if p.Count() = 3 then
            base = Left(k, 1) + "|" + p[0]
            novo = safeStr(exato[base + "|" + p[1] + "|" + p[2]])
            if novo = "" then novo = safeStr(semVersao[base + "|" + p[1]])
            if novo = "" then novo = safeStr(semAno[base + "|" + p[2]])
            if novo <> "" then mapa[k] = Left(k, 2) + novo
        end if
    end for
    if mapa.Count() = 0 then return

    prog = {}
    for each k in m.prog
        p = m.prog[k]
        nk = k
        if Left(k, 2) = "e:" then
            ks = "s:" + safeStr(p.serie)
            if mapa[ks] <> invalid then p.serie = Mid(mapa[ks], 3) ' o episódio é achado depois, por temporada e número
        else if mapa[k] <> invalid then
            nk = mapa[k]
        end if
        if prog[nk] = invalid or prog[nk].t < p.t then prog[nk] = p
    end for
    m.prog = prog
    m.lista = zmTrocarIds(m.lista, mapa)
    m.curtidas = zmTrocarIds(m.curtidas, mapa)
    for each k in mapa
        m.nomes[mapa[k]] = m.nomes[k]
        m.nomes.Delete(k)
    end for
    m.reg.Write("prog", FormatJson(m.prog))
    m.reg.Write("lista", FormatJson(m.lista))
    m.reg.Write("curtidas", FormatJson(m.curtidas))
    m.reg.Write("nomes", FormatJson(m.nomes))
    m.reg.Flush()
    m.recSujo = true
    print "Plasma: "; mapa.Count(); " de "; faltam.Count(); " títulos guardados achados com id novo"
end sub

function zmTrocarIds(lista as object, mapa as object) as object
    out = []
    vistos = {}
    for each k in lista
        nk = k
        if mapa[k] <> invalid then nk = mapa[k]
        if not vistos.DoesExist(nk) then
            vistos[nk] = true
            out.Push(nk)
        end if
    end for
    return out
end function

' ---------- grade ----------

function zmGrade() as object
    if m.grade <> invalid then return m.grade
    agora = zuAgora()
    cats = zcCategoriasMotor()
    porCat = {}
    nomes = {}
    for each c in m.canais
        s = m.status[c.id]
        fora = false
        ' sem teste, quem tira o canal é a TV (/falhou); depois de um tempo ele ganha outra chance.
        ' Canal ao vivo de painel Xtream nunca sai: com 1 conexão por conta, ele falha só por a
        ' anterior ainda estar presa, e quase nunca está fora do ar de verdade (a TV só pula).
        if s <> invalid and s.ok = false and c.painel <> true then fora = c.testar = true or agora - s.t < zmReler()
        chave = c.chave + "|" + c.cat
        if not fora and not nomes.DoesExist(chave) then ' mesmo canal em outro link: fica o primeiro
            nomes[chave] = true
            if porCat[c.cat] = invalid then porCat[c.cat] = []
            porCat[c.cat].Push(c)
        end if
    end for
    outCats = []
    canais = []
    prox = 100
    for each cat in cats
        doc = porCat[cat.id]
        if doc <> invalid and (cat.id <> "adultos" or zuAdultos()) then
            outCats.Push({ id: cat.id, nome: cat.nome, inicio: prox })
            for i = 0 to doc.Count() - 1
                c = doc[i]
                canais.Push({
                    id: c.id, num: prox + 1 + i, nome: c.nome, qual: c.qual, busca: c.chave,
                    cat: cat.id, catNome: cat.nome, nem247: c.nem247, logo: c.logo,
                    url: c.url, proxy: c.url, hdr: c.hdr
                })
            end for
            prox = ((prox + 1 + doc.Count() + 99) \ 100) * 100 ' próxima centena livre
        end if
    end for
    m.grade = { categorias: outCats, canais: canais, testando: m.teste <> invalid }
    return m.grade
end function

function zcCategoriasMotor() as object
    return [
        { id: "geral", nome: "Geral" }, { id: "noticias", nome: "Notícias" }, { id: "esportes", nome: "Esportes" },
        { id: "infantil", nome: "Infantil" }, { id: "filmes", nome: "Filmes e Séries" }, { id: "variedades", nome: "Variedades" },
        { id: "musica", nome: "Música" }, { id: "educacao", nome: "Educação" }, { id: "religiao", nome: "Religião" },
        { id: "24h", nome: "24 horas" }, { id: "adultos", nome: "Adultos" }
    ]
end function

' ---------- filmes e séries ----------

function zmVod(rota as string, qs as object) as dynamic
    if rota = "/vod/inicio" then return zmInicio(safeStr(qs.canal))
    if rota = "/vod/filmes" then return zmSecao("f")
    if rota = "/vod/series" then return zmSecao("s")
    if rota = "/vod/mais" then return zmMais(safeStr(qs.fileira), Int(Val(safeStr(qs.de))))
    if rota = "/vod/info" then
        t = safeStr(qs.t)
        if t = "" then t = "f"
        return zmInfo(t, safeStr(qs.id), safeStr(qs.idioma))
    end if
    if rota = "/vod/progresso" then return zmProgresso(qs)
    if rota = "/vod/tirar" then return zmTirarContinuar(safeStr(qs.t), safeStr(qs.id))
    if rota = "/vod/lista" then return zmAlternarLista(safeStr(qs.t), safeStr(qs.id))
    if rota = "/vod/curtir" then return zmAlternarCurtida(safeStr(qs.t), safeStr(qs.id))
    if rota = "/vod/buscar" then return zmBuscar(safeStr(qs.q))
    if rota = "/vod/parecidos" then return zmParecidos(safeStr(qs.t), safeStr(qs.id), safeStr(qs.tmdb))
    return invalid
end function

function zmImg(u as string, tam as string) as string
    if u = "" then return ""
    if Left(u, 1) = "~" then return "https://image.tmdb.org/t/p/" + tam + "/" + Mid(u, 2)
    re = CreateObject("roRegex", "(image\.tmdb\.org/t/p/)[^/]+/", "i")
    return re.Replace(u, "\1" + tam + "/")
end function

' título do catálogo como AA (ou invalid)
function zmItem(t as string, i as string) as dynamic
    if m.vod = invalid then return invalid
    if t = "f" then
        x = m.vod.filmes[i]
        if x = invalid then return invalid
        return { id: i, nome: x[0], ano: x[1], tags: zmTags(x[2]), cat: x[3], capa: zmImg(x[4], "w342"), nota: x[5],
            add: x[6], ext: x[7], chave: x[8], leg: x[9] = 1, fundo: "", genero: "", sinopse: "" }
    end if
    x = m.vod.series[i]
    if x = invalid then return invalid
    return { id: i, nome: x[0], ano: x[1], tags: zmTags(x[2]), cat: x[3], capa: zmImg(x[4], "w342"),
        fundo: zmImg(x[5], "w1280"), nota: x[6], genero: zuGenero(x[7]), tmdb: x[8], add: x[9], chave: x[10], leg: x[11] = 1, sinopse: "" }
end function

function zmTags(s as string) as object
    if s = "" then return []
    return s.Split("|")
end function

function zmPar(t as string, i as string) as string
    if m.vod = invalid then return ""
    return safeStr(m.vod.par[t + ":" + i])
end function

function zmUrl(tipo as string, i as string, ext as string) as string
    return m.conta.base + "/" + tipo + "/" + m.conta.u + "/" + m.conta.p + "/" + i + "." + ext
end function

function zmDuracao(info as dynamic) as integer
    if type(info) <> "roAssociativeArray" then return 0
    s = Int(Val(safeStr(info.duration_secs)))
    if s = 0 and safeStr(info.duration) <> "" then
        p = []
        for each x in CreateObject("roRegex", "[^0-9]+", "").Split(safeStr(info.duration))
            if x <> "" then p.Push(Int(Val(x)))
        end for
        if p.Count() = 3 then s = p[0] * 3600 + p[1] * 60 + p[2]
        if p.Count() = 2 then s = p[0] * 60 + p[1]
    end if
    return s
end function

function zmDurTexto(s as integer) as string
    if s <= 0 then return ""
    h = s \ 3600
    mi = (s mod 3600) \ 60
    if h > 0 then return h.ToStr() + "h" + Right("0" + mi.ToStr(), 2)
    return mi.ToStr() + " min"
end function

function zmFundo(info as object) as string
    b = info.backdrop_path
    if type(b) = "roArray" and b.Count() > 0 then return zmImg(safeStr(b[0]), "w1280")
    return ""
end function

function zmElenco(s as string) as string
    out = []
    for each x in s.Split(",")
        x = x.Trim()
        if x <> "" and out.Count() < 4 then out.Push(x)
    end for
    return out.Join(", ")
end function

' detalhes do painel para várias chaves "f:<id>"/"s:<id>" de uma vez (os que faltam vão em paralelo)
sub zmBuscarInfos(chaves as object)
    agora = zuAgora()
    faltam = []
    urls = []
    for each k in chaves
        c = m.infos[k]
        if (c = invalid or agora - c.t > 3600) and zmItem(Left(k, 1), Mid(k, 3)) <> invalid then
            faltam.Push(k)
            if Left(k, 1) = "f" then
                urls.Push(zuApi(m.conta, "get_vod_info", "&vod_id=" + Mid(k, 3)))
            else
                urls.Push(zuApi(m.conta, "get_series_info", "&series_id=" + Mid(k, 3)))
            end if
        end if
    end for
    if faltam.Count() = 0 then return
    corpos = zuGetVarios(urls, 20)
    if m.infos.Count() > 300 then m.infos = {}
    for j = 0 to faltam.Count() - 1
        if corpos[j] <> invalid then
            r = ParseJson(corpos[j])
            if type(r) = "roAssociativeArray" then m.infos[faltam[j]] = { t: agora, d: zmMontarInfo(Left(faltam[j], 1), Mid(faltam[j], 3), r) }
        end if
    end for
end sub

function zmMontarInfo(t as string, i as string, r as object) as object
    base = zmItem(t, i)
    info = r.info
    if type(info) <> "roAssociativeArray" then info = {}
    if t = "f" then
        elenco = safeStr(info.cast)
        if elenco = "" then elenco = safeStr(info.actors)
        sinopse = safeStr(info.plot)
        if sinopse = "" then sinopse = safeStr(info.description)
        ano = base.ano
        if ano = "" then ano = Left(safeStr(info.releasedate), 4)
        return { sinopse: sinopse.Trim(), genero: safeStr(info.genre), elenco: zmElenco(elenco),
            total: zmDuracao(info), fundo: zmFundo(info), ano: ano, tmdb: safeStr(info.tmdb_id) }
    end if
    eps = r.episodes
    temporadas = {}
    if type(eps) = "roArray" then ' alguns painéis mandam lista de temporadas
        for k = 0 to eps.Count() - 1
            temporadas[(k + 1).ToStr()] = eps[k]
        end for
    else if type(eps) = "roAssociativeArray" then
        temporadas = eps
    end if
    ordem = []
    for each n in temporadas
        num = Int(Val(n))
        if num = 0 and n <> "0" then num = 999
        ordem.Push({ n: n, num: num })
    end for
    ordem.SortBy("num")
    temps = []
    for each o in ordem
        lista = temporadas[o.n]
        if type(lista) <> "roArray" then lista = []
        ord = []
        for j = 0 to lista.Count() - 1
            e = lista[j]
            n = Int(Val(safeStr(e.episode_num)))
            if n = 0 then n = j + 1
            ext = safeStr(e.container_extension).Trim()
            if not CreateObject("roRegex", "^[a-z0-9]{2,4}$", "i").IsMatch(ext) then ext = "mp4"
            ei = e.info
            if type(ei) <> "roAssociativeArray" then ei = {}
            ord.Push({ id: safeStr(e.id), n: n, ext: ext, total: zmDuracao(e.info),
                titulo: zmTituloEp(safeStr(e.title), base.nome), img: safeStr(ei.movie_image), sinopse: safeStr(ei.plot).Trim() })
        end for
        ord.SortBy("n")
        tn = o.num
        if tn = 999 then tn = o.n
        temps.Push({ n: tn, eps: ord })
    end for
    sinopse = safeStr(info.plot)
    genero = safeStr(info.genre)
    if genero = "" then genero = base.genero
    fundo = zmFundo(info)
    if fundo = "" then fundo = base.fundo
    return { sinopse: sinopse.Trim(), genero: genero, elenco: zmElenco(safeStr(info.cast)), fundo: fundo, temporadas: temps }
end function

' título do episódio sem o que o painel repete ("Série - S01E02 - ", "Episódio 2"): vazio se só tinha isso
function zmTituloEp(t as string, serie as string) as string
    re = CreateObject("roRegex", "^.*?\bS\d+\s*E\d+\b\s*[-:.]*\s*", "i")
    t = re.Replace(t, "").Trim()
    l = LCase(t)
    if l = LCase(serie.Trim()) or l = LCase(zmNomeLimpo(serie)) then return ""
    re2 = CreateObject("roRegex", "^(epis[oó]dio|ep\.?|cap[ií]tulo)\s*\d+$", "i")
    if re2.IsMatch(t) then return ""
    return t
end function

function zmDetalhes(t as string, i as string) as object
    c = m.infos[t + ":" + i]
    if c = invalid then return {}
    return c.d
end function

' quando a versão foi vista por último (0 se nunca)
function zmVistoEm(t as string, i as string) as integer
    if t = "f" then
        p = m.prog["f:" + i]
        if p = invalid then return 0
        return p.t
    end if
    maior = 0
    for each k in m.prog
        p = m.prog[k]
        if Left(k, 2) = "e:" and safeStr(p.serie) = i and p.t > maior then maior = p.t
    end for
    return maior
end function

' qual versão abrir: a pedida (e ela vira a preferência), senão a vista por último, senão a preferência
function zmVersao(t as string, i as string, idioma as string) as string
    outro = zmPar(t, i)
    if outro = "" then return i
    leg = zmItem(t, i).leg
    if idioma = "dub" or idioma = "leg" then
        if safeStr(m.pref.idioma) <> idioma then
            m.pref.idioma = idioma
            m.reg.Write("pref", FormatJson(m.pref))
            m.reg.Flush()
        end if
        if (idioma = "leg") = leg then return i
        return outro
    end if
    va = zmVistoEm(t, i)
    vb = zmVistoEm(t, outro)
    if va > 0 or vb > 0 then
        if va >= vb then return i
        return outro
    end if
    if (safeStr(m.pref.idioma) = "leg") = leg then return i
    return outro
end function

' curtido em qualquer uma das versões (dublada ou legendada)
function zmCurtido(t as string, i as string) as boolean
    outro = zmPar(t, i)
    for each x in m.curtidas
        if x = t + ":" + i or (outro <> "" and x = t + ":" + outro) then return true
    end for
    return false
end function

' curtir/descurtir: guarda só uma versão do título (a pedida) e tira as duas ao descurtir
function zmAlternarCurtida(t as string, i as string) as object
    k = t + ":" + i
    outro = zmPar(t, i)
    ko = t + ":" + outro
    if zmCurtido(t, i) then
        nova = []
        for each x in m.curtidas
            if x <> k and x <> ko then nova.Push(x)
        end for
        m.curtidas = nova
    else
        nova = [k]
        nova.Append(m.curtidas)
        m.curtidas = nova
        while m.curtidas.Count() > 200
            m.curtidas.Pop()
        end while
    end if
    m.reg.Write("curtidas", FormatJson(m.curtidas))
    m.reg.Flush()
    m.recSujo = true
    m.recTentou = 0
    return { curtido: zmCurtido(t, i) }
end function

function zmNaLista(k as string) as boolean
    for each x in m.lista
        if x = k then return true
    end for
    return false
end function

function zmInfo(t as string, pedido as string, idioma as string) as object
    if zmItem(t, pedido) = invalid then return { erro: "título não encontrado" }
    i = zmVersao(t, pedido, idioma)
    base = zmItem(t, i)
    outro = zmPar(t, i)
    if outro <> "" then
        zmBuscarInfos([t + ":" + i, t + ":" + outro])
        d = {}
        d.Append(zmDetalhes(t, i))
        d2 = zmDetalhes(t, outro)
        ' a versão legendada às vezes vem sem fundo ou sinopse: completa com a outra
        for each k in ["fundo", "sinopse", "genero", "elenco", "ano"]
            if safeStr(d[k]) = "" and safeStr(d2[k]) <> "" then d[k] = d2[k]
        end for
    else
        zmBuscarInfos([t + ":" + i])
        d = zmDetalhes(t, i)
    end if
    selos = []
    if outro <> "" then
        selos = ["DUB", "LEG"]
    else if base.leg then
        selos = ["LEG"]
    end if
    categoria = ""
    for each c in m.vod.cats[t]
        if c[0] = base.cat then categoria = c[1]
    end for
    ano = safeStr(d.ano)
    if ano = "" then ano = base.ano
    fundo = safeStr(d.fundo)
    if fundo = "" then fundo = base.fundo
    genero = safeStr(d.genero)
    if genero = "" then genero = base.genero
    idiomaAtual = "dub"
    if base.leg then idiomaAtual = "leg"
    out = {
        t: t, id: base.id, nome: base.nome, ano: ano, nota: base.nota, tags: base.tags, capa: base.capa,
        fundo: fundo, genero: zuGenero(genero), sinopse: safeStr(d.sinopse), elenco: safeStr(d.elenco),
        lista: zmNaLista(t + ":" + i) or (outro <> "" and zmNaLista(t + ":" + outro)),
        curtido: zmCurtido(t, i),
        categoria: categoria, pedido: pedido, idioma: idiomaAtual, selos: selos
    }
    out.tmdb = safeStr(d.tmdb)
    if t = "s" then out.tmdb = safeStr(base.tmdb)
    if outro <> "" then
        if base.leg then
            idDub = outro
            idLeg = i
        else
            idDub = i
            idLeg = outro
        end if
        out.idiomas = [
            { v: "dub", id: idDub, nome: "Dublado", sub: "Português" },
            { v: "leg", id: idLeg, nome: "Legendado", sub: "Áudio original, legenda em português" }
        ]
    end if
    if t = "f" then
        p = m.prog["f:" + i]
        total = 0
        if d.total <> invalid then total = d.total
        if total = 0 and p <> invalid then total = p.total
        onde = 0
        if p <> invalid then onde = p.pos
        out.url = zmUrl("movie", i, base.ext)
        out.total = total
        out.dur = zmDurTexto(total)
        out.pos = onde
        return out
    end if
    temps = []
    if d.temporadas <> invalid then temps = d.temporadas
    ultimo = invalid
    ' episódio visto com id antigo (painel refeito): acha pela temporada e número
    antigos = {}
    for each k in m.prog
        q = m.prog[k]
        if Left(k, 2) = "e:" and safeStr(q.serie) = i then antigos[safeStr(q.temp) + "|" + safeStr(q.ep)] = k
    end for
    atuais = {}
    for each tp in temps
        for each e in tp.eps
            atuais["e:" + e.id] = true
        end for
    end for
    trocou = false
    for each tp in temps
        for each e in tp.eps
            p = m.prog["e:" + e.id]
            ka = antigos[Int(Val(safeStr(tp.n))).ToStr() + "|" + safeStr(e.n)]
            if p = invalid and ka <> invalid and not atuais.DoesExist(ka) and m.prog[ka] <> invalid then
                p = m.prog[ka]
                m.prog.Delete(ka)
                m.prog["e:" + e.id] = p
                trocou = true
            end if
            e.url = zmUrl("series", e.id, e.ext)
            e.pos = 0
            e.visto = false
            if p <> invalid then
                e.pos = p.pos
                e.visto = p.total > 0 and p.pos >= p.total * 0.92
                if ultimo = invalid or p.t > ultimo.t then ultimo = { t: p.t, temp: tp.n, e: e }
            end if
        end for
    end for
    if trocou then
        m.reg.Write("prog", FormatJson(m.prog))
        m.reg.Flush()
    end if
    out.temporadas = temps
    s = ""
    if temps.Count() <> 1 then s = "s"
    out.dur = temps.Count().ToStr() + " temporada" + s
    out.proximo = zmProximo(temps, ultimo)
    return out
end function

' episódio do botão principal: o que ficou pela metade ou o seguinte ao último visto
function zmProximo(temps as object, ultimo as dynamic) as dynamic
    todos = []
    for each tp in temps
        for each e in tp.eps
            todos.Push({ temp: tp.n, e: e })
        end for
    end for
    if todos.Count() = 0 then return invalid
    if ultimo <> invalid then
        i = 0
        for j = 0 to todos.Count() - 1
            if todos[j].e.id = ultimo.e.id then i = j
        end for
        if ultimo.e.visto then
            if i + 1 < todos.Count() then i = i + 1 else i = 0
        end if
        x = todos[i]
        onde = x.e.pos
        if x.e.visto then onde = 0
        r = { temp: x.temp, ep: x.e.n, id: x.e.id, comecou: true }
        r["pos"] = onde
        return r
    end if
    x = todos[0]
    r = { temp: x.temp, ep: x.e.n, id: x.e.id, comecou: false }
    r["pos"] = 0
    return r
end function

' ---------- fileiras ----------

function zmCard(t as string, i as string) as dynamic
    x = zmItem(t, i)
    if x = invalid then return invalid
    c = { t: t, id: x.id, nome: x.nome, capa: x.capa }
    if x.leg and zmPar(t, i) = "" then c.leg = true ' só existe legendado: selo LEG no pôster
    return c
end function

function zmFileira(fid as string, titulo as string, de = 0 as integer) as object
    t = Left(fid, 1)
    ids = m.vod.porcat[fid]
    if ids = invalid then ids = []
    itens = []
    for j = de to de + 39
        if j >= ids.Count() then exit for
        c = zmCard(t, ids[j])
        if c <> invalid then itens.Push(c)
    end for
    return { id: fid, titulo: titulo, tipo: "capa", itens: itens, total: ids.Count() }
end function

' filmes e séries pela metade, do mais recente para o mais antigo
function zmContinuar(so = "" as string) as object
    ordem = []
    for each k in m.prog
        ordem.Push({ k: k, t: m.prog[k].t })
    end for
    ordem.SortBy("t", "r")
    vistos = {}
    out = []
    for each o in ordem
        p = m.prog[o.k]
        t = Left(o.k, 1)
        i = Mid(o.k, 3)
        if t = "e" then
            t = "s"
            i = safeStr(p.serie)
        end if
        x = invalid
        if p.fora <> true and (so = "" or t = so) and not vistos.DoesExist(t + ":" + i) then x = zmItem(t, i)
        total = 0
        if p.total <> invalid then total = p.total
        if x <> invalid and t = "f" and (p.pos < 60 or (total > 0 and p.pos >= total * 0.92)) then x = invalid
        if x <> invalid then
            vistos[t + ":" + i] = true
            outro = zmPar(t, i)
            if outro <> "" then vistos[t + ":" + outro] = true ' a outra versão do mesmo título não repete
            fundo = safeStr(zmDetalhes(t, i).fundo)
            if fundo = "" then fundo = x.fundo
            prog = 0
            if total > 0 then prog = Int(100 * p.pos / total)
            sub_ = ""
            if t = "s" then sub_ = "T" + safeStr(p.temp) + ":E" + safeStr(p.ep)
            falta = 0
            if total > p.pos then falta = total - p.pos
            out.Push({ t: t, id: x.id, nome: x.nome, img: zmImg(fundo, "w780"), capa: x.capa, prog: prog, sub: sub_, falta: falta })
            if out.Count() >= 20 then exit for
        end if
    end for
    return { id: "continuar", titulo: "Continuar assistindo", tipo: "largo", itens: out, total: out.Count() }
end function

function zmMinhaLista(so = "" as string) as object
    vistos = {}
    itens = []
    for each k in m.lista
        t = Left(k, 1)
        if (so = "" or t = so) and not vistos.DoesExist(k) then
            i = Mid(k, 3)
            outro = zmPar(t, i)
            if outro <> "" then vistos[t + ":" + outro] = true
            c = zmCard(t, i)
            if c <> invalid then itens.Push(c)
        end if
    end for
    return { id: "lista", titulo: "Minha lista", tipo: "capa", itens: itens, total: itens.Count() }
end function

function zmFileiraCanais(ultimo as string) as object
    canais = []
    if m.canais <> invalid then canais = zmGrade().canais
    escolhidos = []
    ids = {}
    for each c in canais
        if c.id = ultimo then zmPorCanal(escolhidos, ids, c)
    end for
    reSp = CreateObject("roRegex", "\bsp\b", "")
    reHd = CreateObject("roRegex", "\b(fhd|hd)\b", "")
    alvos = ["globo", "sbt", "record", "band", "redetv", "cnn brasil", "globonews", "sportv", "espn", "tnt", "discovery", "cartoon"]
    for each alvo in alvos
        re = CreateObject("roRegex", "^" + alvo + "\b", "")
        achou = []
        for each c in canais
            if re.IsMatch(c.busca) then
                a = 1
                if reSp.IsMatch(c.busca) then a = 0
                b = 1
                if reHd.IsMatch(c.busca) then b = 0
                achou.Push({ c: c, ord: a.ToStr() + b.ToStr() + Right("0000" + Len(c.nome).ToStr(), 4) })
            end if
        end for
        if achou.Count() > 0 then ' São Paulo e HD primeiro, depois o nome mais curto
            achou.SortBy("ord")
            zmPorCanal(escolhidos, ids, achou[0].c)
        end if
    end for
    return { id: "canais", titulo: "Canais ao vivo", tipo: "canal", itens: escolhidos, total: escolhidos.Count() }
end function

sub zmPorCanal(escolhidos as object, ids as object, c as object)
    if ids.DoesExist(c.id) or escolhidos.Count() >= 16 then return
    ids[c.id] = true
    escolhidos.Push({ t: "c", id: c.id, nome: c.nome, num: c.num, logo: c.logo, cat: c.cat, catNome: c.catNome })
end sub

' destaques do topo: lançamentos do painel e, com curtidas, metade de recomendações
' (intercaladas: recomendação, lançamento, recomendação...)
function zmDestaques(so = "" as string) as object
    if m.destCand = invalid then m.destCand = zmCandidatos()
    lanc = []
    for each k in m.destCand
        if so = "" or Left(k, 1) = so then lanc.Push(k)
    end for
    recs = []
    usados = {}
    for each r in m.paraVoce
        if recs.Count() >= 4 or so <> "" then exit for ' Filmes e Séries: só lançamentos, sem "Recomendado para você"
        if zmBomDestaque(r.t, r.id) then
            recs.Push(r)
            usados[r.t + ":" + r.id] = true
        end if
    end for
    chaves = []
    for each k in lanc
        chaves.Push(k)
    end for
    for each r in recs
        chaves.Push(r.t + ":" + r.id)
    end for
    pares = []
    for each k in chaves
        outro = zmPar(Left(k, 1), Mid(k, 3))
        if outro <> "" then pares.Push(Left(k, 2) + outro)
    end for
    chaves.Append(pares)
    zmBuscarInfos(chaves) ' tudo de uma vez, antes de montar cada um
    dl = []
    for each k in lanc
        if not usados.DoesExist(k) then
            d = zmInfo(Left(k, 1), Mid(k, 3), "")
            if safeStr(d.fundo) <> "" and safeStr(d.sinopse) <> "" then
                d.Delete("temporadas")
                dl.Push(d)
            end if
        end if
    end for
    dr = []
    for each r in recs
        d = zmInfo(r.t, r.id, "")
        if safeStr(d.fundo) <> "" and safeStr(d.sinopse) <> "" then
            d.Delete("temporadas")
            d.rec = true
            d.motivo = r.motivo
            dr.Push(d)
        end if
    end for
    out = []
    for j = 0 to 7
        if j < dr.Count() then out.Push(dr[j])
        if j < dl.Count() then out.Push(dl[j])
        if out.Count() >= 8 then exit for
    end for
    return out
end function

' ---------- recomendações ----------

' manda para o PlasmaTmdb as 10 curtidas mais recentes
sub zmPedirRecs()
    m.recTentou = zuAgora()
    if safeStr(zuConf().tmdb) = "" or m.curtidas.Count() = 0 then
        m.recs = {}
        m.paraVoce = []
        m.recSujo = false
        return
    end if
    pedidos = []
    for each k in m.curtidas
        if pedidos.Count() >= 10 then exit for
        t = Left(k, 1)
        x = zmItem(t, Mid(k, 3))
        if x <> invalid then
            tipo = "movie"
            tmdb = ""
            if t = "s" then
                tipo = "tv"
                tmdb = safeStr(x.tmdb)
            end if
            pedidos.Push({ k: k, tipo: tipo, tmdb: tmdb, nome: zmNomeLimpo(x.nome), ano: safeStr(x.ano) })
        end if
    end for
    m.tmdb = CreateObject("roSGNode", "PlasmaTmdb")
    m.tmdb.id = "tmdb"
    m.tmdb.pedidos = pedidos
    m.tmdb.observeField("resultado", m.port)
    m.tmdb.control = "RUN"
end sub

' nome sem as marcas do painel ("[L]", "(2019)", "4K"...) para procurar no TMDB
function zmNomeLimpo(nome as string) as string
    re = CreateObject("roRegex", "\[[^\]]*\]|\([^)]*\)|\b(4K|FHD|HD|SD|UHD|DUB|LEG|DUBLADO|LEGENDADO)\b", "i")
    return re.ReplaceAll(nome, "").Trim()
end function

sub zmLiberarRec()
    m.recPronto = true
    if m.filaRec = invalid then return
    fila = m.filaRec
    m.filaRec = []
    for each p in fila
        zmAtender(p)
    end for
end sub

sub zmRecsProntas(r as object)
    m.tmdb = invalid
    if r = invalid or r.ok <> true then
        zmLiberarRec()
        return
    end if
    if r = invalid or r.ok <> true then return ' tenta de novo daqui a um minuto
    m.recs = r.recs
    m.recSujo = false
    zmMontarParaVoce()
    zmLiberarRec()
    print "Plasma: recomendações de "; m.recs.Count(); " curtida(s), "; m.paraVoce.Count(); " título(s) do painel"
end sub

' índices do catálogo para achar no painel o que o TMDB recomendou: código do TMDB (séries)
' e nome sem acento (filmes e séries)
sub zmIndiceRec()
    m.idxRec = { tmdb: {}, nome: {} }
    for each t in ["f", "s"]
        if t = "f" then itens = m.vod.filmes else itens = m.vod.series
        for each id in itens
            x = itens[id]
            if t = "s" and safeStr(x[8]) <> "" then m.idxRec.tmdb[safeStr(x[8])] = id
            if t = "f" then ch = x[8] else ch = x[10]
            ch = t + ":" + safeStr(ch)
            l = m.idxRec.nome[ch]
            if l = invalid then
                m.idxRec.nome[ch] = [id]
            else
                l.Push(id)
            end if
        end for
    end for
end sub

' um item do TMDB no catálogo: mesmo código (série) ou mesmo nome com ano perto
function zmAcharRec(x as object) as string
    t = "f"
    if x.tipo = "tv" then t = "s"
    if t = "s" and m.idxRec.tmdb.DoesExist(x.tmdb) then return m.idxRec.tmdb[x.tmdb]
    for each nome in [x.nome, x.orig]
        if nome <> "" then
            l = m.idxRec.nome[t + ":" + zuChaveBusca(nome)]
            if l <> invalid then
                for each id in l
                    it = zmItem(t, id)
                    if x.ano = "" or it.ano = "" or Abs(Val(x.ano) - Val(it.ano)) <= 1 then return id
                end for
            end if
        end if
    end for
    return ""
end function

' junta as recomendações de todas as curtidas: quem aparece por mais curtidas e mais no
' topo da lista do TMDB vem antes; as curtidas mais recentes pesam mais. Fica de fora o que
' já foi curtido e o que já começou a ver. O motivo é a curtida que mais contribuiu.
sub zmMontarParaVoce()
    if m.idxRec = invalid then zmIndiceRec()
    vistos = {}
    for each k in m.prog
        if Left(k, 1) = "e" then vistos["s:" + safeStr(m.prog[k].serie)] = true else vistos[k] = true
    end for
    pontos = {}
    for li = 0 to m.curtidas.Count() - 1
        k = m.curtidas[li]
        itens = m.recs[k]
        base = zmItem(Left(k, 1), Mid(k, 3))
        if itens <> invalid and base <> invalid then
            peso = 1.0 / (1 + li * 0.2)
            for r = 0 to itens.Count() - 1
                id = zmAcharRec(itens[r])
                if id <> "" then
                    t = "f"
                    if itens[r].tipo = "tv" then t = "s"
                    ' prefere a versão dublada quando existem as duas
                    it = zmItem(t, id)
                    outro = zmPar(t, id)
                    if it.leg and outro <> "" then id = outro
                    ch = t + ":" + id
                    if not vistos.DoesExist(ch) and not (outro <> "" and vistos.DoesExist(t + ":" + outro)) and not zmCurtido(t, id) then
                        v = peso * (1 - r / 25.0)
                        p = pontos[ch]
                        if p = invalid then
                            pontos[ch] = { t: t, id: id, v: v, top: v, motivo: zmNomeLimpo(base.nome) }
                        else
                            p.v = p.v + v
                            if v > p.top then
                                p.top = v
                                p.motivo = zmNomeLimpo(base.nome)
                            end if
                        end if
                    end if
                end if
            end for
        end if
    end for
    lista = []
    for each ch in pontos
        lista.Push(pontos[ch])
    end for
    lista.SortBy("v", "r")
    m.paraVoce = []
    for each p in lista
        if m.paraVoce.Count() >= 60 then exit for
        m.paraVoce.Push({ t: p.t, id: p.id, motivo: p.motivo })
    end for
end sub

function zmParaVoce(so = "" as string) as object
    itens = []
    for each r in m.paraVoce
        if so = "" or r.t = so then
            c = zmCard(r.t, r.id)
            if c <> invalid then
                c.motivo = r.motivo
                itens.Push(c)
            end if
        end if
    end for
    return { id: "paravoce", titulo: "Para você", tipo: "capa", itens: itens, total: itens.Count() }
end function

function zmCatPorNome(t as string, nome as string) as string
    for each c in m.vod.cats[t]
        if Left(zuSemAcento(c[1]), Len(nome)) = nome then return c[0]
    end for
    return ""
end function

function zmSemFileirasVazias(fileiras as object) as object
    out = []
    for each f in fileiras
        if f.itens.Count() > 0 then out.Push(f)
    end for
    return out
end function

function zmInicio(ultimo as string) as object
    if m.conta = invalid or m.vod = invalid then
        return { destaques: [], fileiras: zmSemFileirasVazias([zmFileiraCanais(ultimo)]), vod: false }
    end if
    fileiras = [zmContinuar(), zmMinhaLista(), zmParaVoce(), zmFileiraCanais(ultimo)]
    defs = [["f", "Lançamentos em filmes"], ["s", "Lançamentos em séries"]]
    for each x in defs
        c = zmCatPorNome(x[0], "lancamento")
        if c <> "" then fileiras.Push(zmFileira(x[0] + ":" + c, x[1]))
    end for
    defs = [["netflix", "Séries Netflix"], ["globoplay", "Séries Globoplay"], ["hbo max", "Séries HBO Max"], ["disney+", "Séries Disney+"], ["prime video", "Séries Prime Video"], ["novelas brasileiras", "Novelas brasileiras"], ["doramas", "Doramas"], ["animes", "Animes"]]
    series = []
    for each x in defs
        c = zmCatPorNome("s", x[0])
        if c <> "" then series.Push(["s:" + c, x[1]])
    end for
    defs = [["acao", "Filmes de ação"], ["comedia", "Comédias"], ["animacao", "Animações"], ["terror", "Terror"], ["drama", "Dramas"], ["familia", "Para a família"], ["ficcao cientifica", "Ficção científica"]]
    filmes = []
    for each x in defs
        c = zmCatPorNome("f", x[0])
        if c <> "" then filmes.Push(["f:" + c, x[1]])
    end for
    n = series.Count()
    if filmes.Count() > n then n = filmes.Count()
    for j = 0 to n - 1
        if j < series.Count() then fileiras.Push(zmFileira(series[j][0], series[j][1]))
        if j < filmes.Count() then fileiras.Push(zmFileira(filmes[j][0], filmes[j][1]))
    end for
    return { destaques: zmDestaques(), fileiras: zmSemFileirasVazias(fileiras), vod: true }
end function

function zmSecao(t as string) as object
    if m.vod = invalid then return { destaques: [], fileiras: [], vod: false }
    fileiras = [zmContinuar(t), zmMinhaLista(t), zmParaVoce(t)]
    for each c in m.vod.cats[t]
        fileiras.Push(zmFileira(t + ":" + c[0], c[1]))
    end for
    return { destaques: zmDestaques(t), fileiras: zmSemFileirasVazias(fileiras), vod: true }
end function

function zmMais(fid as string, de as integer) as object
    if m.vod = invalid or Instr(1, fid, ":") = 0 then return { itens: [] }
    return { itens: zmFileira(fid, "", de).itens }
end function

' ---------- progresso, lista e busca ----------

function zmProgresso(qs as object) as object
    t = safeStr(qs.t)
    p = { total: Int(Val(safeStr(qs.total))), t: zuAgora() }
    p["pos"] = Int(Val(safeStr(qs["pos"])))
    if t = "e" then
        p.serie = safeStr(qs.serie)
        p.temp = Int(Val(safeStr(qs.temp)))
        if p.temp = 0 then p.temp = 1
        p.ep = Int(Val(safeStr(qs.ep)))
        if p.ep = 0 then p.ep = 1
    end if
    m.prog[t + ":" + safeStr(qs.id)] = p
    ' o registro da Roku é pequeno: ficam os 60 mais recentes
    if m.prog.Count() > 60 then
        ordem = []
        for each k in m.prog
            ordem.Push({ k: k, t: m.prog[k].t })
        end for
        ordem.SortBy("t", "r")
        novo = {}
        for j = 0 to 59
            novo[ordem[j].k] = m.prog[ordem[j].k]
        end for
        m.prog = novo
    end if
    m.reg.Write("prog", FormatJson(m.prog))
    m.reg.Flush()
    return { ok: true }
end function

' tira o título (e a outra versão dele) da fileira Continuar assistindo. O ponto e os episódios
' vistos ficam; assistir de novo grava um progresso novo, sem a marca, e ele volta à fileira
function zmTirarContinuar(t as string, i as string) as object
    outro = zmPar(t, i)
    for each k in m.prog
        p = m.prog[k]
        kid = Mid(k, 3)
        if t = "s" then kid = safeStr(p.serie)
        tipo = Left(k, 1)
        if tipo = "e" then tipo = "s"
        if tipo = t and (kid = i or (outro <> "" and kid = outro)) then p.fora = true
    end for
    m.reg.Write("prog", FormatJson(m.prog))
    m.reg.Flush()
    return { ok: true }
end function

function zmAlternarLista(t as string, i as string) as object
    k = t + ":" + i
    outro = zmPar(t, i)
    ko = t + ":" + outro
    if zmNaLista(k) or (outro <> "" and zmNaLista(ko)) then
        nova = []
        for each x in m.lista
            if x <> k and x <> ko then nova.Push(x)
        end for
        m.lista = nova
    else
        nova = [k]
        nova.Append(m.lista)
        m.lista = nova
        while m.lista.Count() > 200
            m.lista.Pop()
        end while
    end if
    m.reg.Write("lista", FormatJson(m.lista))
    m.reg.Flush()
    return { lista: zmNaLista(k) }
end function

function zmBuscar(texto as string) as object
    qs = zuChaveBusca(texto)
    if Len(qs) < 2 or m.vod = invalid then return { itens: [] }
    comeca = []
    contem = []
    for each t in ["f", "s"]
        if t = "f" then
            itens = m.vod.filmes
            iChave = 8
            iLeg = 9
            iAdd = 6
        else
            itens = m.vod.series
            iChave = 10
            iLeg = 11
            iAdd = 9
        end if
        for each id in itens
            x = itens[id]
            achou = Instr(1, x[iChave], qs)
            if achou > 0 then
                temPar = m.vod.par.DoesExist(t + ":" + id)
                if not (x[iLeg] = 1 and temPar) then ' o par aparece uma vez só, pela versão dublada
                    r = { t: t, id: id, add: zuOrdem(x[iAdd], id), soLeg: x[iLeg] = 1 and not temPar }
                    if achou = 1 then comeca.Push(r) else contem.Push(r)
                end if
            end if
        end for
    end for
    comeca.SortBy("add", "r")
    contem.SortBy("add", "r")
    res = comeca
    res.Append(contem)
    out = []
    for each r in res
        if out.Count() >= 60 then exit for
        x = zmItem(r.t, r.id)
        tipo = "Filme"
        if r.t = "s" then tipo = "Série"
        if r.soLeg then tipo = tipo + " · LEG" ' na busca cabe pouco: só o aviso de quem não tem dublado
        out.Push({ t: r.t, id: r.id, nome: x.nome, capa: x.capa, ano: x.ano, tipo: tipo })
    end for
    return { itens: out, total: res.Count() }
end function

' ---------- parecidos (TMDB do próprio título) ----------

' títulos do catálogo que o TMDB recomenda para este. Na primeira vez pede ao TMDB e a resposta
' sai quando ele voltar; depois fica na memória (e em parecidos.json por 7 dias)
function zmParecidos(t as string, i as string, tmdb as string) as object
    k = t + ":" + i
    if m.parec = invalid then m.parec = {}
    if m.parec.DoesExist(k) then return { itens: zmParecidosItens(t, i, m.parec[k]) }
    x = zmItem(t, i)
    if x = invalid or safeStr(zuConf().tmdb) = "" then return { itens: [] }
    if m.parFila = invalid then m.parFila = {}
    if m.parFila.DoesExist(k) then
        m.parFila[k].Push(m.pedidoAtual)
        return { esperar: true }
    end if
    m.parFila[k] = [m.pedidoAtual]
    tipo = "movie"
    if t = "s" then
        tipo = "tv"
        if tmdb = "" then tmdb = safeStr(x.tmdb)
    end if
    if m.parTask = invalid then m.parTask = []
    tk = CreateObject("roSGNode", "PlasmaTmdb")
    tk.id = "parecidos"
    tk.arquivo = "parecidos.json"
    tk.manter = true
    tk.pedidos = [{ k: k, tipo: tipo, tmdb: tmdb, nome: zmNomeLimpo(x.nome), ano: safeStr(x.ano) }]
    tk.observeField("resultado", m.port)
    tk.control = "RUN"
    m.parTask.Push(tk)
    return { esperar: true }
end function

sub zmParecidosProntos(r as object)
    if m.parTask <> invalid and m.parTask.Count() > 0 then m.parTask.Shift()
    if r = invalid or r.ok <> true then r = { recs: {} }
    if m.parec = invalid then m.parec = {}
    chaves = []
    for each k in m.parFila
        chaves.Push(k)
    end for
    for each k in chaves
        if r.recs.DoesExist(k) then
            m.parec[k] = r.recs[k]
            fila = m.parFila[k]
            m.parFila.Delete(k)
            for each p in fila
                zmAtender(p)
            end for
        end if
    end for
    ' quem não voltou (erro do TMDB): responde vazio para a tela não ficar esperando
    if r.recs.Count() = 0 then
        for each k in m.parFila
            for each p in m.parFila[k]
                m.top.resposta = { id: p.id, ok: true, data: { itens: [] } }
            end for
        end for
        m.parFila = {}
    end if
end sub

' recomendações do TMDB que existem no catálogo, como itens de capa (até 20)
function zmParecidosItens(t as string, i as string, recs as object) as object
    if m.idxRec = invalid then zmIndiceRec()
    out = []
    ja = {}
    ja[t + ":" + i] = true
    outro = zmPar(t, i)
    if outro <> "" then ja[t + ":" + outro] = true
    for each x in recs
        if out.Count() >= 20 then exit for
        id = zmAcharRec(x)
        if id <> "" then
            tt = "f"
            if x.tipo = "tv" then tt = "s"
            it = zmItem(tt, id)
            o2 = zmPar(tt, id)
            if it.leg and o2 <> "" then
                id = o2
                it = zmItem(tt, id)
            end if
            if not ja.DoesExist(tt + ":" + id) then
                ja[tt + ":" + id] = true
                out.Push({ t: tt, id: id, nome: it.nome, capa: it.capa })
            end if
        end if
    end for
    return out
end function

' ---------- filtro dos destaques ----------

' nota do catálogo ("7,7") como número
function zmNotaNum(t as string, i as string) as float
    if t = "f" then x = m.vod.filmes[i] else x = m.vod.series[i]
    if x = invalid then return 0
    if t = "f" then n = x[5] else n = x[6]
    return Val(safeStr(n).Replace(",", "."))
end function

' destaque só com nota 7 ou mais e título que cabe em 2 linhas no topo (imagem de fundo é
' conferida depois, com os detalhes)
function zmBomDestaque(t as string, i as string) as boolean
    x = zmItem(t, i)
    if x = invalid then return false
    if zmNotaNum(t, i) < 7 then return false
    return zmCabeDuasLinhas(x.nome)
end function

' estimativa do título em Space Grotesk 128 numa caixa de 1300 px (a TV quebra por palavra)
function zmCabeDuasLinhas(nome as string) as boolean
    estreitas = "iljtfr.,:;'!|() -"
    largas = "mwMWQOGCDHNU@"
    linhas = 1
    atual = 0.0
    for each p in nome.Trim().Split(" ")
        w = 0.0
        for k = 1 to Len(p)
            ch = Mid(p, k, 1)
            if Instr(1, estreitas, ch) > 0 then
                w = w + 0.30
            else if Instr(1, largas, ch) > 0 then
                w = w + 0.78
            else if UCase(ch) = ch and LCase(ch) <> ch then
                w = w + 0.66
            else
                w = w + 0.56
            end if
        end for
        w = w * 128
        espaco = 0.0
        if atual > 0 then espaco = 0.26 * 128
        if atual + espaco + w > 1300 and atual > 0 then
            linhas = linhas + 1
            atual = w
        else
            atual = atual + espaco + w
        end if
    end for
    return linhas <= 2
end function

' candidatos a destaque, calculados uma vez por catálogo: os lançamentos em filme e as séries
' mais novas com imagem larga, todos passando pelo filtro (até 6 de cada)
function zmCandidatos() as object
    gf = []
    for each c in m.vod.cats.f
        if Left(zuSemAcento(c[1]), 10) = "lancamento" then
            lista = m.vod.porcat["f:" + c[0]]
            if lista <> invalid then
                for each id in lista
                    if gf.Count() >= 6 then exit for
                    if m.vod.filmes[id][4] <> "" and zmBomDestaque("f", id) then gf.Push("f:" + id)
                end for
            end if
            exit for
        end if
    end for
    todas = []
    for each id in m.vod.series
        x = m.vod.series[id]
        if x[5] <> "" then todas.Push({ id: id, add: zuOrdem(x[9], id) })
    end for
    todas.SortBy("add", "r")
    gs = []
    for each y in todas
        if gs.Count() >= 6 then exit for
        if zmBomDestaque("s", y.id) then gs.Push("s:" + y.id)
    end for
    out = []
    for j = 0 to 5
        if j < gf.Count() then out.Push(gf[j])
        if j < gs.Count() then out.Push(gs[j])
    end for
    return out
end function

' as Configurações mudaram listas, adultos ou a chave do TMDB: relê tudo o que depende delas
sub zmRecarregarConf()
    m.zuConfLida = invalid
    m.conta = zuContaVod()
    m.vod = invalid
    m.infos = {}
    m.destCand = invalid
    m.idxRec = invalid
    zmLerCatalogo()
    m.catTentou = 0
    m.canaisT = 0
    m.grade = invalid
    if m.carga = invalid then zmCarregar()
    m.recSujo = true
    m.recTentou = 0
    m.recPronto = false
end sub
