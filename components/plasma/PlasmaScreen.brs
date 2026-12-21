' Plasma: TV ao vivo. O motor (PlasmaMotor, na própria Roku) lê as listas M3U, testa os links
' e manda a grade pronta; a Roku toca o HLS direto, com os cabeçalhos que a lista pede.
' Canal que não abre de jeito nenhum é avisado ao motor e pulado.

sub init()
    m.video = m.top.findNode("video")
    m.osd = m.top.findNode("osd")
    m.guide = m.top.findNode("guide")
    m.reg = CreateObject("roRegistrySection", "plasma")
    m.canais = []
    m.cats = []
    m.idx = 0
    m.dir = 1
    m.seq = 0
    m.tasks = {}
    m.falhas = 0
    m.search = invalid
    m.tocou = false
    m.reaberturas = 0
    m.tentouDeNovo = false
    m.espera = invalid
    ' canal ao vivo de painel Xtream: sob demanda, a playlist nasce quase vazia (ver PlasmaEspera)
    m.rePainel = CreateObject("roRegex", "/live/[^/]+/[^/]+/\d+\.m3u8$", "i")

    m.top.findNode("tuneTimer").observeField("fire", "onTuneTimer")
    m.top.findNode("osdTimer").observeField("fire", "hideOsd")
    m.top.findNode("tickTimer").observeField("fire", "onTick")
    m.top.findNode("stallTimer").observeField("fire", "onStall")
    m.top.findNode("skipTimer").observeField("fire", "onSkip")
    m.top.findNode("rebufTimer").observeField("fire", "onRebuf")
    m.top.findNode("retryTimer").observeField("fire", "onRetry")
    m.video.observeField("state", "onVideoState")
    m.top.findNode("tickTimer").control = "start"
    m.top.findNode("gHint").hints = [{ key: "up", label: "canal" }, { key: "left", label: "categoria" }, { key: "ok", label: "sintonizar" }, { key: "star", label: "buscar" }, { key: "back", label: "fechar" }]
    ' dicas centralizadas na tela
    gh = m.top.findNode("gHint")
    gh.translation = [Int((1920 - gh.boundingRect().width) / 2), 1004]

    avisoCarga("Sintonizando")
    api("canais", "/canais", "onCanais")
end sub

' ---------- servidor ----------

sub api(tag as string, path as string, callback as string)
    t = CreateObject("roSGNode", "PlasmaApi")
    t.tag = tag
    t.path = path
    t.observeField("result", callback)
    t.control = "RUN"
    m.tasks[tag] = t ' segura a referência até a resposta chegar
end sub

sub onIgnore(ev as object)
    m.tasks.Delete(ev.getRoSGNode().tag)
end sub

sub onCanais(ev as object)
    m.tasks.Delete("canais")
    res = ev.getData()
    if not res.ok then
        avisoErro("canais", "Sem internet", "Sem sinal", "As listas de canais não carregaram. Confira a internet da TV e tente de novo.")
        return
    end if
    m.canais = res.data.canais
    m.cats = [{ id: "busca", nome: "Buscar" }, { id: "", nome: "Todos" }]
    m.cats.Append(res.data.categorias)
    if m.canais.Count() = 0 then
        avisoErro("canais", "Listas sem canais", "Nenhum canal no ar", "Nenhuma lista trouxe canais que funcionam agora. Tente de novo em alguns minutos.")
        return
    end if
    want = m.reg.Read("canal")
    m.idx = 0
    for i = 0 to m.canais.Count() - 1
        if m.canais[i].id = want then m.idx = i
    end for
    tune(m.idx, 1)
end sub

' ---------- sintonia ----------

sub tune(idx as integer, dir as integer)
    n = m.canais.Count()
    if n = 0 then return
    m.idx = (idx + n) mod n
    m.dir = dir
    c = m.canais[m.idx]
    m.reg.Write("canal", c.id)
    m.reg.Flush()
    m.seq = m.seq + 1 ' eventos do vídeo anterior deixam de valer
    m.video.control = "stop"
    m.top.findNode("skipTimer").control = "stop"
    m.top.findNode("stallTimer").control = "stop"
    m.top.findNode("rebufTimer").control = "stop"
    m.top.findNode("retryTimer").control = "stop"
    m.espera = invalid
    m.tocou = false
    m.reaberturas = 0
    m.tentouDeNovo = false
    hideMsg()
    showOsd(false)
    ' espera o dedo parar de trocar antes de abrir o stream
    m.top.findNode("tuneTimer").control = "stop"
    m.top.findNode("tuneTimer").control = "start"
end sub

sub onTuneTimer()
    abrir(m.canais[m.idx].url)
end sub

' canal do painel espera a playlist ter folga antes do play; os outros tocam direto
sub abrir(url as string)
    if not m.rePainel.IsMatch(url) then
        play(url)
        return
    end if
    m.playing = url
    m.playSeq = m.seq
    t = CreateObject("roSGNode", "PlasmaEspera")
    t.url = url
    hdr = m.canais[m.idx].hdr
    if hdr <> invalid then t.hdr = hdr
    t.addField("seq", "integer", false)
    t.seq = m.seq
    t.observeField("pronto", "onEspera")
    m.espera = t
    t.control = "RUN"
end sub

sub onEspera(ev as object)
    t = ev.getRoSGNode()
    if m.espera = invalid or not m.espera.isSameNode(t) then return
    m.espera = invalid
    if t.seq = m.seq then play(m.playing)
end sub

sub play(url as string)
    m.playing = url
    m.playSeq = m.seq
    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.streamFormat = "hls"
    content.live = true
    ' cabeçalhos da lista (User-Agent, Referer), que antes o proxy do PC mandava
    hdr = m.canais[m.idx].hdr
    if hdr <> invalid and hdr.Count() > 0 then
        h = []
        for each k in hdr
            h.Push(k + ":" + hdr[k])
        end for
        content.HttpHeaders = h
    end if
    m.video.content = content
    ' painel: engasgo costuma passar sozinho, e reabrir faz o servidor recomeçar o canal do zero
    if m.rePainel.IsMatch(url) then
        m.top.findNode("rebufTimer").duration = 30
    else
        m.top.findNode("rebufTimer").duration = 8
    end if
    m.video.control = "play"
    m.top.findNode("stallTimer").control = "start"
end sub

sub onVideoState()
    if m.playSeq <> m.seq then return
    s = m.video.state
    if s = "playing" then
        m.top.findNode("stallTimer").control = "stop"
        m.top.findNode("rebufTimer").control = "stop"
        m.tocou = true
        m.tocouEm = nowSeconds()
        m.falhas = 0
        hideMsg()
        drawPill(true)
        if not m.guide.visible then m.top.findNode("osdTimer").control = "start"
    else if s = "buffering" and m.tocou = true then
        m.top.findNode("rebufTimer").control = "start"
    else if s = "error" or s = "finished" then
        print "Plasma: "; s; " "; m.video.errorCode; " "; m.video.errorMsg
        m.top.findNode("rebufTimer").control = "stop"
        if m.tocou = true and m.tocouEm <> invalid and nowSeconds() - m.tocouEm > 60 then m.reaberturas = 0
        if m.tocou = true and m.reaberturas < 3 then
            reabrir() ' caiu no meio: o canal estava no ar, então volta para ele
        else
            falhou()
        end if
    end if
end sub

' o stream engasgou depois de tocar (a fonte do canal reiniciou, por exemplo):
' reabre o mesmo link em vez de deixar a tela preta
sub onRebuf()
    if m.video.state <> "buffering" then return
    if m.tocouEm <> invalid and nowSeconds() - m.tocouEm > 60 then m.reaberturas = 0
    if m.reaberturas < 3 then reabrir()
end sub

sub reabrir()
    ' tocou bem por um tempo desde a última queda: as tentativas começam de novo
    if m.tocouEm <> invalid and nowSeconds() - m.tocouEm > 60 then m.reaberturas = 0
    m.reaberturas = m.reaberturas + 1
    print "Plasma: reabrindo o canal ("; m.reaberturas; ")"
    m.video.control = "stop"
    abrir(m.playing)
end sub

sub onRetry()
    if m.playSeq = m.seq then play(m.playing)
end sub

sub onStall()
    print "Plasma: canal travado no carregamento"
    falhou()
end sub

' não abriu nem na segunda tentativa: avisa o motor e pula
sub falhou()
    m.top.findNode("stallTimer").control = "stop"
    c = m.canais[m.idx]
    ' primeira recusa: espera o painel soltar a conexão anterior e tenta o mesmo link
    if not m.tentouDeNovo and m.tocou <> true then
        m.tentouDeNovo = true
        m.video.control = "stop"
        m.top.findNode("retryTimer").control = "start"
        return
    end if
    m.video.control = "stop"
    api("falhou" + m.seq.ToStr(), "/falhou?id=" + c.id, "onIgnore")
    m.falhas = m.falhas + 1
    if m.falhas >= 6 then
        avisoErro("tune", "Sem internet", "Sem sinal", "Vários canais seguidos não abriram. Confira a internet da TV e tente de novo.")
        m.falhas = 0
        return
    end if
    n = m.canais.Count()
    prox = ""
    if n > 1 then
        j = vizinho(m.idx, m.dir)
        if j <> m.idx then prox = "Pulando para " + safeStr(m.canais[j].num) + " " + cleanText(m.canais[j].nome)
    end if
    avisoPassagem("Canal fora do ar", prox)
    m.top.findNode("skipTimer").control = "start"
end sub

sub onSkip()
    j = vizinho(m.idx, m.dir)
    alvo = ""
    if j <> m.idx then alvo = m.canais[j].id
    m.canais.Delete(m.idx)
    if m.canais.Count() = 0 then
        avisoErro("canais", "Listas sem canais", "Nenhum canal no ar", "Todos os canais da lista falharam agora. Tente de novo em alguns minutos.")
        return
    end if
    for i = 0 to m.canais.Count() - 1
        if m.canais[i].id = alvo then
            tune(i, m.dir)
            return
        end if
    end for
    if m.dir > 0 then tune(m.idx, 1) else tune(m.idx - 1, -1)
end sub

' 24 horas e adultos são grupos à parte: cima/baixo dão a volta dentro do grupo do canal atual
' (dos canais normais nunca se cai num adulto, e de um adulto só se anda entre adultos)
function grupoCanal(c as object) as string
    if c.cat = "24h" or c.cat = "adultos" then return c.cat
    return ""
end function

' o próximo (dir 1) ou o anterior (dir -1) do mesmo grupo; o próprio idx se ele for o único
function vizinho(idx as integer, dir as integer) as integer
    n = m.canais.Count()
    if n = 0 then return idx
    g = grupoCanal(m.canais[idx])
    j = idx
    for k = 1 to n - 1
        j = (j + dir + n) mod n
        if grupoCanal(m.canais[j]) = g then return j
    end for
    return idx
end function

' ---------- aviso de canal ----------

function clockText() as string
    d = CreateObject("roDateTime")
    d.ToLocalTime()
    return pad2(d.GetHours()) + ":" + pad2(d.GetMinutes())
end function

function metaText(c as object) as string
    s = c.catNome
    if c.qual <> "" then s = s + " · " + c.qual
    if c.nem247 = true then s = s + " · nem sempre no ar"
    return s
end function

sub showOsd(autoHide as boolean)
    n = m.canais.Count()
    if n = 0 then return
    c = m.canais[m.idx]
    m.top.findNode("clock").text = clockText()
    m.top.findNode("cardLogo").canal = c
    cat = m.top.findNode("cardCat")
    cat.text = UCase(safeStr(c.catNome))
    cat.color = corCategoria(safeStr(c.cat))
    ' detalhes que não são a categoria: qualidade e "nem sempre no ar"
    extra = []
    if safeStr(c.qual) <> "" then extra.Push(UCase(c.qual))
    if c.nem247 = true then extra.Push("NEM SEMPRE NO AR")
    m.top.findNode("cardMeta").text = extra.Join("  ·  ")
    num = m.top.findNode("cardNum")
    num.text = c.num.ToStr()
    nm = m.top.findNode("cardName")
    nm.text = cleanText(c.nome)
    x = num.boundingRect().width + 24
    nm.translation = [x, 30]
    nm.width = 1824 - 246 - x
    ' baixo volta para o número anterior, cima vai para o seguinte
    viz = m.top.findNode("osdViz")
    viz.visible = vizinho(m.idx, 1) <> m.idx
    if viz.visible then
        a = m.canais[vizinho(m.idx, -1)]
        p = m.canais[vizinho(m.idx, 1)]
        at = m.top.findNode("antTxt")
        at.text = a.num.ToStr() + "  " + cleanText(a.nome)
        px = 28 + at.boundingRect().width + 48
        m.top.findNode("proxSeta").translation = [px, 9]
        pt = m.top.findNode("proxTxt")
        pt.text = p.num.ToStr() + "  " + cleanText(p.nome)
        pt.translation = [px + 28, 0]
    end if
    drawPill(m.video.state = "playing" and m.playSeq = m.seq)
    m.osd.visible = true
    m.top.findNode("osdTimer").control = "stop"
    if autoHide then m.top.findNode("osdTimer").control = "start"
end sub

' AO VIVO com a bolinha vermelha quando toca; "SINTONIZANDO" com a bolinha cinza enquanto carrega
sub drawPill(live as boolean)
    k = m.top.findNode("cardKicker")
    dot = m.top.findNode("cardDot")
    if live then
        k.text = "AO VIVO"
        dot.blendColor = "0xFF3B30FF"
    else
        k.text = "SINTONIZANDO"
        dot.blendColor = "0x9A9AA4FF"
    end if
    cat = m.top.findNode("cardCat")
    cx = 22 + k.boundingRect().width + 18
    cat.translation = [cx, 0]
    m.top.findNode("cardMeta").translation = [cx + cat.boundingRect().width + 18, 0]
end sub

sub hideOsd()
    if m.video.state <> "playing" then return ' ainda carregando: o aviso fica
    m.osd.visible = false
end sub

sub onTick()
    m.top.findNode("clock").text = clockText()
    m.top.findNode("gClock").text = clockText()
end sub

' ---------- avisos (E4 e T3 de design/plasma-avisos.html) ----------

sub avisoErro(acao as string, etiqueta as string, titulo as string, texto as string)
    m.erroAcao = acao
    a = m.top.findNode("aviso")
    a.modo = "erro"
    a.cor = "0xFF3B30FF"
    a.etiqueta = etiqueta
    a.titulo = titulo
    a.texto = texto
    a.visible = true
end sub

sub avisoPassagem(titulo as string, texto as string)
    a = m.top.findNode("aviso")
    a.modo = "passagem"
    a.titulo = titulo
    a.texto = texto
    a.visible = true
end sub

sub avisoCarga(titulo as string)
    a = m.top.findNode("aviso")
    a.modo = "carga"
    a.titulo = titulo
    a.texto = ""
    a.visible = true
end sub

sub hideMsg()
    m.top.findNode("aviso").visible = false
end sub

sub tentarDeNovo()
    if m.erroAcao = "tune" and m.canais <> invalid and m.canais.Count() > 0 then
        m.falhas = 0
        tune(m.idx, 1)
    else
        avisoCarga("Sintonizando")
        api("canais", "/canais", "onCanais")
    end if
end sub

' ---------- guia ----------

sub openGuide()
    if m.canais.Count() = 0 then return
    m.osd.visible = false
    m.gCat = 1 ' Todos (o 0 é a aba Buscar)
    filterGuide()
    m.gSel = 0
    for i = 0 to m.gList.Count() - 1
        if m.gList[i] = m.idx then m.gSel = i
    end for
    m.gTop = m.gSel - 3
    m.top.findNode("gClock").text = clockText()
    m.guide.visible = true ' o vídeo continua em tela cheia, atrás do painel
    drawChipsRow()
    drawGuide()
end sub

sub closeGuide()
    m.guide.visible = false
end sub

sub filterGuide()
    m.gList = []
    cat = m.cats[m.gCat].id
    if cat = "busca" then return ' na aba Buscar a lista fica vazia, com o convite para buscar
    for i = 0 to m.canais.Count() - 1
        c = m.canais[i].cat
        ' "Todos" é só canal de verdade: 24 horas (série em looping) e adultos ficam na categoria deles
        if (cat = "" and c <> "24h" and c <> "adultos") or c = cat then m.gList.Push(i)
    end for
end sub

' abas com o traço azul embaixo da atual (como o menu do início); andam para a aba atual caber
sub drawChipsRow()
    g = m.top.findNode("gChips")
    g.removeChildrenIndex(g.getChildCount(), 0)
    if m.gfAba = invalid then m.gfAba = mkFont(true, 24)
    x = 0
    ini = 0
    fim = 0
    for i = 0 to m.cats.Count() - 1
        if m.cats[i].id = "busca" then
            ' a busca é só um ícone (lupa); em foco fica branca com o traço azul e OK abre a busca
            ic = g.createChild("Poster")
            ic.uri = "libpkg:/images/ui/search.png"
            ic.width = 30
            ic.height = 30
            ic.translation = [x, 2]
            ic.blendColor = "0xFFFFFF8C"
            if i = m.gCat then
                ic.blendColor = "0xFFFFFFFF"
                t = g.createChild("Nove")
                t.nome = "traco"
                t.blendColor = "0x0A84FFFF"
                t.translation = [x, 42]
                t.width = 30
                t.height = 6
                ini = x
                fim = x + 30
            end if
            x = x + 30 + 30
        else
            l = g.createChild("Label")
            l.font = m.gfAba
            l.text = m.cats[i].nome
            l.translation = [x, 0]
            w = l.boundingRect().width
            if i = m.gCat then
                l.color = "0xFFFFFFFF"
                t = g.createChild("Nove")
                t.nome = "traco"
                t.blendColor = "0x0A84FFFF"
                t.translation = [x, 42]
                t.width = w
                t.height = 6
                ini = x
                fim = x + w
            else
                l.color = "0xFFFFFF8C"
            end if
            x = x + w + 30
        end if
    end for
    if m.gTabX = invalid then m.gTabX = 0
    if ini + m.gTabX < 0 then m.gTabX = -ini
    if m.gCat = 1 then m.gTabX = 0 ' em Todos a lupa fica sempre visível
    if fim + m.gTabX > 1460 then m.gTabX = 1460 - fim
    g.translation = [m.gTabX, 0]
end sub

function fonteSG(size as integer) as object
    f = CreateObject("roSGNode", "Font")
    f.uri = "libpkg:/fonts/SpaceGrotesk-Bold.ttf"
    f.size = size
    return f
end function

sub drawGuide()
    rows = 8
    n = m.gList.Count()
    if m.gTop > m.gSel then m.gTop = m.gSel
    if m.gTop < m.gSel - rows + 1 then m.gTop = m.gSel - rows + 1
    if m.gTop > n - rows then m.gTop = n - rows
    if m.gTop < 0 then m.gTop = 0
    if m.gfNum = invalid then
        m.gfNum = fonteSG(28)
        m.gfNome = mkFont(true, 28)
        m.gfLado = mkFont(true, 18)
    end if
    g = m.top.findNode("gRows")
    g.removeChildrenIndex(g.getChildCount(), 0)
    W = 1776
    H = 92
    if m.cats[m.gCat].id = "busca" then
        ' o foco está na lupa: a lista fica vazia, só com o convite
        addLabel(g, "Aperte OK para buscar canal pelo nome", 10, 27, 900, 28, "0xFFFFFF8C", "left")
        return
    end if
    todos = m.cats[m.gCat].id = ""
    for r = 0 to rows - 1
        i = m.gTop + r
        if i >= n then exit for
        c = m.canais[m.gList[i]]
        row = g.createChild("Group")
        row.translation = [0, r * 104]
        if i = m.gSel then focoLinha(row, W, H)
        ' linha fina separando um canal do próximo (some encostada no foco, para não cruzar o anel)
        if r < rows - 1 and i + 1 < n and i <> m.gSel and i + 1 <> m.gSel then
            sep = row.createChild("Rectangle")
            sep.color = "0xFFFFFF1F"
            sep.width = W - 20
            sep.height = 2
            sep.translation = [10, H + 5]
        end if
        p = row.createChild("PlasmaLogo")
        p.quadrado = true
        p.largura = 72
        p.altura = 72
        p.translation = [10, 10]
        p.canal = c
        ' número numa etiqueta (N3 de design/plasma-guia.html): fundo fraco e texto na cor da categoria
        corCat = corCategoria(safeStr(c.cat))
        tag = row.createChild("Nove")
        tag.nome = "rr8"
        tag.blendColor = corCat
        tag.opacity = 0.16
        l = row.createChild("Label")
        l.font = m.gfNum
        l.text = c.num.ToStr()
        l.color = corCat
        tw = Int(l.boundingRect().width) + 28
        tag.translation = [104, 24]
        tag.width = tw
        tag.height = 44
        l.translation = [118, 27]
        nx = 104 + tw + 20
        nm = row.createChild("Label")
        nm.font = m.gfNome
        nm.text = cleanText(c.nome)
        nm.color = "0xFFFFFFFF"
        nm.maxLines = 1
        nm.translation = [nx, 27]
        nm.width = W - nx - 160
        if m.gList[i] = m.idx then
            ' o que está tocando agora
            d = row.createChild("Poster")
            d.uri = "libpkg:/images/ui/ponto.png"
            d.blendColor = "0xFF3B30FF"
            d.width = 12
            d.height = 12
            d.translation = [W - 94, 41]
            addLabelF(row, "NO AR", W - 76, 35, 60, m.gfLado, "0xFF3B30FF", "left")
        else
            side = safeStr(c.qual)
            cor = "0x9A9AA4FF"
            if todos then
                side = UCase(safeStr(c.catNome))
                cor = corCategoria(safeStr(c.cat))
            end if
            addLabelF(row, side, W - 150, 35, 128, m.gfLado, cor, "right")
        end if
    end for
end sub

' linha em foco: fundo levemente claro e o anel azul com respiro (como nos cartões)
sub focoLinha(g as object, w as integer, h as integer)
    rrect(g, 0, 0, w, h, "0xFFFFFF14", 14)
    r = g.createChild("Nove")
    r.nome = "foco22"
    r.blendColor = "0x0A84FFFF"
    r.translation = [-8, -8]
    r.width = w + 16
    r.height = h + 16
end sub

sub addLabelF(parent as object, text as string, x as integer, y as integer, w as integer, font as object, color as string, align as string)
    l = parent.createChild("Label")
    l.font = font
    l.text = text
    l.width = w
    l.translation = [x, y]
    l.color = color
    l.horizAlign = align
end sub

sub addLabel(parent as object, text as string, x as integer, y as integer, w as integer, size as integer, color as string, align as string)
    l = parent.createChild("Label")
    l.font = mkFont(align = "left", size)
    l.text = text
    l.width = w
    l.translation = [x, y]
    l.color = color
    l.horizAlign = align
end sub

' ---------- busca (B1): tela própria com teclado, por cima do guia ----------

sub openSearch()
    m.search = CreateObject("roSGNode", "PlasmaSearch")
    m.search.canais = m.canais
    m.search.observeField("escolhido", "onSearchPick")
    m.search.observeField("fechar", "closeSearch")
    m.top.appendChild(m.search)
    m.search.setFocus(true)
end sub

sub closeSearch()
    if m.search = invalid then return
    m.top.removeChild(m.search)
    m.search = invalid
    m.top.setFocus(true)
end sub

sub onSearchPick()
    sel = m.search.escolhido
    closeSearch()
    closeGuide()
    if sel <> m.idx then tune(sel, 1) else showOsd(true)
end sub

' ---------- teclas ----------

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if m.search <> invalid then return true ' a busca trata as próprias teclas
    av = m.top.findNode("aviso")
    if av.visible and av.modo = "erro" then
        r = av.callFunc("tecla", key)
        if r = "tentar" then
            tentarDeNovo()
        else if r = "voltar" then
            m.video.control = "stop"
            api("parar", "/parar", "onIgnore")
            m.top.sair = true
        end if
        return true
    end if

    if m.guide.visible then
        n = m.gList.Count()
        if key = "up" and n > 0 then
            m.gSel = (m.gSel - 1 + n) mod n
            drawGuide()
        else if key = "down" and n > 0 then
            m.gSel = (m.gSel + 1) mod n
            drawGuide()
        else if key = "rewind" or key = "fastforward" then
            ' pula uma página
            if key = "rewind" then m.gSel = m.gSel - 8 else m.gSel = m.gSel + 8
            if m.gSel < 0 then m.gSel = 0
            if m.gSel > n - 1 then m.gSel = n - 1
            drawGuide()
        else if key = "left" or key = "right" then
            k = m.cats.Count()
            if key = "left" then m.gCat = (m.gCat - 1 + k) mod k else m.gCat = (m.gCat + 1) mod k
            filterGuide()
            m.gSel = 0
            m.gTop = 0
            drawChipsRow()
            drawGuide()
        else if (key = "OK" and m.cats[m.gCat].id = "busca") or key = "options" then
            openSearch()
        else if key = "OK" and n > 0 then
            sel = m.gList[m.gSel]
            closeGuide()
            if sel <> m.idx then tune(sel, 1) else showOsd(true)
        else if key = "back" then
            closeGuide()
        end if
        return true
    end if

    if key = "up" or key = "channelup" then
        tune(vizinho(m.idx, 1), 1)
        return true
    else if key = "down" or key = "channeldown" then
        tune(vizinho(m.idx, -1), -1)
        return true
    else if key = "OK" then
        openGuide() ' a lista de canais abre com OK; o aviso do canal aparece sozinho ao trocar
        return true
    else if key = "left" or key = "right" or key = "options" or key = "info" then
        showOsd(true) ' o * da Roku TV abre as configurações do sistema: o aviso fica nas setas
        return true
    else if key = "replay" then
        tune(m.idx, m.dir)
        return true
    else if key = "back" then
        m.video.control = "stop"
        api("parar", "/parar", "onIgnore")
        return false ' a tela inicial fecha o app
    end if
    return false
end function
