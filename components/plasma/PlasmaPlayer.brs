' Player de VOD com barra própria. O painel só aceita uma conexão por vez, então o
' ao vivo já foi fechado antes (o PlasmaScreen sai da pilha). Progresso vai para
' /vod/progresso a cada 15 s, ao pausar e ao sair; no fim do episódio entra o próximo.
'
' Modos (m.modo):
'   "tocando": OK mostra a barra; esquerda/direita -10/+10 s e rew/ff -60/+60 s (somam
'              enquanto aperta, o salto vem depois que para); OK ou play pausam com a barra aberta
'   "pausa":   título grande, sinopse e os botões Continuar e Episódios (m.pz = "btn"); para
'              baixo vai para a barra (m.pz = "bar"), onde esquerda/direita andam no vídeo
'   "eps":     a temporada por cima do vídeo; para cima as abas de temporada, OK toca o episódio
' Nos últimos 25 s do episódio aparece o próximo (Assistir agora / Ver os créditos).

sub init()
    m.video = m.top.findNode("video")
    m.bar = m.top.findNode("bar")
    m.tasks = {}
    m.cur = invalid
    m.fila = []
    m.temps = invalid
    m.seq = 0
    m.seekTo = invalid
    m.modo = "tocando"
    m.pz = "btn"
    m.pb = 0
    m.nb = 0
    m.creditos = false
    m.fBtn = mkFont(true, 30)
    m.fEpKick = mkFont(true, 18)
    m.fEpNome = mkFont(true, 24)
    m.fTag = mkFont(true, 16)
    m.fAba = mkFont(true, 30)
    m.fAbaN = mkFont(false, 24)
    m.fNum = CreateObject("roSGNode", "Font")
    m.fNum.uri = "libpkg:/fonts/SpaceGrotesk-Bold.ttf"
    m.fNum.size = 72
    m.video.observeField("state", "onState")
    m.video.observeField("position", "onPosition")
    m.top.findNode("saveTimer").observeField("fire", "save")
    m.top.findNode("hideTimer").observeField("fire", "onHide")
    m.top.findNode("seekTimer").observeField("fire", "onSeekTimer")
    m.top.findNode("travaTimer").observeField("fire", "onTrava")
end sub

sub api(tag as string, path as string)
    t = CreateObject("roSGNode", "PlasmaApi")
    t.tag = tag
    t.path = path
    t.timeout = 10
    t.observeField("result", "onApi")
    t.control = "RUN"
    m.tasks[tag] = t
end sub

sub onApi(ev as object)
    m.tasks.Delete(ev.getRoSGNode().tag)
end sub

sub onItem()
    it = m.top.item
    m.fila = []
    if it.fila <> invalid then m.fila = it.fila
    m.temps = invalid
    if it.temporadas <> invalid and it.ti <> invalid then
        m.temps = it.temporadas
        m.ti = it.ti
        m.ei = it.ei
    end if
    start(it)
end sub

sub start(it as object)
    m.cur = it
    m.seq = m.seq + 1
    m.seekTo = invalid
    m.creditos = false
    m.top.findNode("msg").visible = false
    m.top.findNode("next").visible = false
    m.top.findNode("eps").visible = false
    m.top.findNode("pausa").visible = false
    m.top.findNode("veu").opacity = 0
    m.modo = "tocando"
    c = CreateObject("roSGNode", "ContentNode")
    c.url = it.url
    c.title = it.titulo
    c.streamFormat = "mp4"
    if LCase(Right(it.url, 4)) = ".mkv" then c.streamFormat = "mkv"
    ini = 0
    if it.onde <> invalid then ini = it.onde
    ' quase no fim: começa do início
    if it.total <> invalid and it.total > 0 and ini > it.total * 0.95 then ini = 0
    if ini > 5 then c.PlayStart = ini - 5 ' volta uns segundos para lembrar onde estava
    m.video.content = c
    m.video.control = "play"
    m.tocou = false
    m.top.findNode("travaTimer").control = "stop"
    m.top.findNode("travaTimer").control = "start"
    m.top.setFocus(true) ' as teclas ficam com esta tela, não com o vídeo
    m.top.findNode("saveTimer").control = "start"
    showBar(true)
end sub

' ---------- textos do item ----------

function nomeItem() as string
    if safeStr(m.cur.nome) <> "" then return cleanText(m.cur.nome)
    return cleanText(m.cur.titulo)
end function

function subItem() as string
    it = m.cur
    if it.t = "e" then
        s = "T" + safeStr(it.temp) + ":E" + safeStr(it.ep)
        if safeStr(it.sub) <> "" then s = s + "  ·  " + cleanText(it.sub)
        return s
    end if
    return safeStr(it.sub)
end function

function durTexto(seg as dynamic) as string
    if seg = invalid or seg <= 0 then return ""
    mi = Int(seg / 60 + 0.5)
    if mi < 60 then return mi.ToStr() + " MIN"
    return Int(mi / 60).ToStr() + "H" + pad2(mi mod 60)
end function

function tituloEp(e as object) as string
    t = cleanText(safeStr(e.titulo))
    if t = "" then t = "Episódio " + safeStr(e.n)
    return t
end function

' ---------- barra ----------

sub showBar(autoHide as boolean)
    drawBar()
    m.bar.visible = true
    m.top.findNode("hideTimer").control = "stop"
    if autoHide then m.top.findNode("hideTimer").control = "start"
end sub

sub onHide()
    ' pausado, carregando ou no meio de um salto: a barra fica
    if m.video.state <> "playing" or m.seekTo <> invalid or m.modo <> "tocando" then
        m.top.findNode("hideTimer").control = "start"
        return
    end if
    m.bar.visible = false
end sub

function totalVideo() as float
    total = m.video.duration
    if (total = invalid or total <= 0) and m.cur <> invalid and m.cur.total <> invalid then total = m.cur.total
    if total = invalid then total = 0
    return total
end function

sub drawBar()
    total = totalVideo()
    agora = m.video.position
    if m.seekTo <> invalid then agora = m.seekTo
    p = 0
    if total > 0 then p = agora / total
    if p > 1 then p = 1
    w = 1728 * p
    fill = m.top.findNode("fill")
    fill.visible = w >= 8
    fill.width = w
    m.top.findNode("knob").translation = [96 + w - 12, 952]
    ring = m.top.findNode("knobRing")
    ring.translation = [96 + w - 18, 946]
    ring.visible = m.modo = "pausa" and m.pz = "bar"
    m.top.findNode("timeNow").text = fmtDuration(agora)
    tl = ""
    if total > agora then tl = "-" + fmtDuration(total - agora)
    m.top.findNode("timeLeft").text = tl
    dt = CreateObject("roDateTime")
    dt.ToLocalTime()
    m.top.findNode("clock").text = pad2(dt.GetHours()) + ":" + pad2(dt.GetMinutes())
end sub

sub seekBy(delta as integer)
    total = m.video.duration
    if total = invalid or total <= 0 then return
    if m.seekTo = invalid then m.seekTo = m.video.position
    m.seekTo = m.seekTo + delta
    if m.seekTo < 0 then m.seekTo = 0
    if m.seekTo > total - 5 then m.seekTo = total - 5
    showBar(m.modo = "tocando")
    m.top.findNode("seekTimer").control = "stop"
    m.top.findNode("seekTimer").control = "start"
end sub

sub onSeekTimer()
    if m.seekTo = invalid then return
    m.video.seek = m.seekTo
    m.seekTo = invalid
    showBar(m.modo = "tocando")
end sub

' ---------- pausa ----------

sub pausar()
    if m.video.state <> "playing" and m.video.state <> "buffering" then return
    m.video.control = "pause"
    abrirPausa()
end sub

sub abrirPausa()
    m.modo = "pausa"
    m.pz = "btn"
    m.pb = 0
    m.top.findNode("next").visible = false
    m.top.findNode("eps").visible = false
    m.top.findNode("veu").opacity = 0.62
    m.top.findNode("pKick").translation = [0, 300]
    t = m.top.findNode("pTitulo")
    t.text = nomeItem()
    t.translation = [0, 336]
    y = 336 + Int(t.boundingRect().height) + 8
    s = m.top.findNode("pSub")
    s.text = subItem()
    s.translation = [0, y]
    s.visible = s.text <> ""
    if s.visible then y = y + 52
    sn = m.top.findNode("pSin")
    sn.text = cleanText(safeStr(m.cur.sinopse))
    sn.translation = [0, y + 4]
    sn.visible = sn.text <> ""
    if sn.visible then y = y + 4 + Int(sn.boundingRect().height)
    m.top.findNode("pBtns").translation = [0, y + 48]
    drawPausaBtns()
    m.top.findNode("pausa").visible = true
    atualizaCarga()
    showBar(false)
end sub

sub continuar()
    m.modo = "tocando"
    m.top.findNode("pausa").visible = false
    m.top.findNode("eps").visible = false
    m.top.findNode("veu").opacity = 0
    if m.video.state = "paused" then m.video.control = "resume"
    atualizaCarga()
    showBar(true)
end sub

function pausaBtns() as object
    b = [{ id: "continuar", label: "Continuar", play: true }]
    if m.cur.t = "e" and m.temps <> invalid then b.Push({ id: "eps", label: "Episódios", play: false })
    return b
end function

' como os botões do destaque: o primeiro branco, os outros translúcidos, foco com contorno azul
sub botoes(g as object, defs as object, sel as integer, foc as boolean)
    g.removeChildrenIndex(g.getChildCount(), 0)
    h = 72
    x = 0
    for i = 0 to defs.Count() - 1
        d = defs[i]
        bg = "0xFFFFFF33"
        tc = "0xFFFFFFFF"
        if i = 0 then
            bg = "0xFFFFFFFF"
            tc = "0x0B0B0CFF"
        end if
        l = CreateObject("roSGNode", "Label")
        l.font = m.fBtn
        l.text = d.label
        iconW = 0
        if d.play then iconW = 40
        w = l.boundingRect().width + iconW + 84
        if foc and sel = i then rrect(g, x - 8, -8, w + 16, h + 16, "0x0A84FFFF", "foco22")
        rrect(g, x, 0, w, h, bg, 14)
        cx = x + 42
        if d.play then
            ic = g.createChild("Poster")
            ic.uri = "libpkg:/images/icons/play.png"
            ic.blendColor = tc
            ic.width = 26
            ic.height = 26
            ic.translation = [cx, (h - 26) / 2]
            cx = cx + iconW
        end if
        l.color = tc
        l.height = h
        l.vertAlign = "center"
        l.translation = [cx, 0]
        g.appendChild(l)
        x = x + w + 18
    end for
end sub

sub drawPausaBtns()
    botoes(m.top.findNode("pBtns"), pausaBtns(), m.pb, m.pz = "btn")
    drawBar()
end sub

function teclaPausa(key as string) as boolean
    defs = pausaBtns()
    if key = "back" or key = "play" then
        continuar()
    else if m.pz = "btn" then
        if key = "left" and m.pb > 0 then
            m.pb = m.pb - 1
        else if key = "right" and m.pb < defs.Count() - 1 then
            m.pb = m.pb + 1
        else if key = "down" then
            m.pz = "bar"
        else if key = "OK" then
            if defs[m.pb].id = "eps" then abrirEps() else continuar()
            return true
        else if key = "rewind" then
            seekBy(-60)
        else if key = "fastforward" then
            seekBy(60)
        end if
        drawPausaBtns()
    else
        if key = "up" then
            m.pz = "btn"
            drawPausaBtns()
        else if key = "left" or key = "replay" then
            seekBy(-10)
        else if key = "right" then
            seekBy(10)
        else if key = "rewind" then
            seekBy(-60)
        else if key = "fastforward" then
            seekBy(60)
        else if key = "OK" then
            continuar()
        end if
    end if
    return true
end function

' ---------- episódios ----------

sub abrirEps()
    m.modo = "eps"
    m.ez = "row"
    m.et = m.ti
    m.ee = m.ei
    m.eOff = m.ee - 1
    if m.eOff < 0 then m.eOff = 0
    m.top.findNode("pausa").visible = false
    m.bar.visible = false
    m.top.findNode("veu").opacity = 0.86
    m.top.findNode("eSerie").text = UCase(nomeItem())
    drawEps()
    m.top.findNode("eps").visible = true
end sub

sub fecharEps()
    m.top.findNode("eps").visible = false
    abrirPausa()
    if pausaBtns().Count() > 1 then m.pb = 1
    drawPausaBtns()
end sub

sub drawEps()
    ' abas de temporada
    g = m.top.findNode("eTemps")
    g.removeChildrenIndex(g.getChildCount(), 0)
    x = 0
    for i = 0 to m.temps.Count() - 1
        l = g.createChild("Label")
        l.font = m.fAba
        l.text = "Temporada " + safeStr(m.temps[i].n)
        w = Int(l.boundingRect().width)
        if i = m.et then
            if m.ez = "temp" then rrect(g, x - 16, -10, w + 32, 54, "0xFFFFFF1F", 12)
            l.color = "0xFFFFFFFF"
            tr = g.createChild("Poster")
            tr.uri = "libpkg:/images/ui/traco.9.png"
            tr.blendColor = "0x0A84FFFF"
            tr.translation = [x, 50]
            tr.width = w
            tr.height = 6
        else
            l.color = "0xFFFFFF8C"
        end if
        l.translation = [x, 0]
        x = x + w + 44
    end for
    eps = m.temps[m.et].eps
    c = g.createChild("Label")
    c.font = m.fAbaN
    c.color = "0x6E6E78FF"
    c.text = eps.Count().ToStr() + " episódio"
    if eps.Count() <> 1 then c.text = c.text + "s"
    c.translation = [x + 6, 6]

    ' fileira: 4 cartões de 400x225 (o quinto aparece cortado)
    if m.ee < m.eOff then m.eOff = m.ee
    if m.ee > m.eOff + 3 then m.eOff = m.ee - 3
    r = m.top.findNode("eRow")
    r.removeChildrenIndex(r.getChildCount(), 0)
    for j = m.eOff to m.eOff + 4
        if j >= eps.Count() then exit for
        cartaoEp(r, eps[j], 96 + (j - m.eOff) * 424, m.ez = "row" and j = m.ee, m.et = m.ti and j = m.ei)
    end for

    ' o episódio em foco embaixo
    e = eps[m.ee]
    k = "T" + safeStr(m.temps[m.et].n) + ":E" + safeStr(e.n)
    d = durTexto(e.total)
    if d <> "" then k = k + "  ·  " + d
    m.top.findNode("eKick").text = k
    m.top.findNode("eTitulo").text = tituloEp(e)
    m.top.findNode("eSin").text = cleanText(safeStr(e.sinopse))
end sub

sub cartaoEp(r as object, e as object, x as integer, foc as boolean, atual as boolean)
    w = 400
    h = 225
    grp = r.createChild("Group")
    grp.translation = [x, 0]
    if foc then rrect(grp, -8, -8, w + 16, h + 16, "0x0A84FFFF", "foco22")
    rrect(grp, 0, 0, w, h, "0x1A1A1EFF", 14)
    uri = safeStr(e.img)
    emprestada = uri = ""
    if uri = "" then uri = safeStr(m.cur.fundo)
    if uri = "" then uri = safeStr(m.cur.capa)
    if uri <> "" then
        p = grp.createChild("Poster")
        p.uri = uri
        p.width = w
        p.height = h
        p.loadDisplayMode = "scaleToZoom"
    end if
    if emprestada then
        ' imagem da série: escurece e mostra o número do episódio
        rrect(grp, 0, 0, w, h, "0x000000A6", 14)
        n = grp.createChild("Label")
        n.font = m.fNum
        n.text = safeStr(e.n)
        n.color = "0xFFFFFFFF"
        n.width = w
        n.height = h
        n.horizAlign = "center"
        n.vertAlign = "center"
    end if
    mk = grp.createChild("Poster")
    mk.uri = "libpkg:/images/ui/cantos15.9.png"
    mk.blendColor = "0x060607FF"
    mk.width = w
    mk.height = h
    ' progresso: o atual pela posição do vídeo, os outros pelo que veio dos detalhes
    ps = 0
    if e.pos <> invalid then ps = e.pos
    tot = 0
    if e.total <> invalid then tot = e.total
    if atual then
        ps = m.video.position
        tot = totalVideo()
    end if
    if tot > 0 and ps > 0 then
        f = ps / tot
        if f > 1 or e.visto = true then f = 1
        rrect(grp, 14, h - 18, w - 28, 6, "0xFFFFFF4D", "barra6")
        if f * (w - 28) >= 6 then rrect(grp, 14, h - 18, f * (w - 28), 6, "0x0A84FFFF", "barra6")
    end if
    if atual then
        tl = CreateObject("roSGNode", "Label")
        tl.font = m.fTag
        tl.text = "ASSISTINDO"
        tw = Int(tl.boundingRect().width)
        rrect(grp, 14, 14, tw + 20, 30, "0x0A84FFFF", 8)
        tl.color = "0xFFFFFFFF"
        tl.translation = [24, 14]
        tl.height = 30
        tl.vertAlign = "center"
        grp.appendChild(tl)
    end if
    k = grp.createChild("Label")
    k.font = m.fEpKick
    k.color = "0x9A9AA4FF"
    k.text = "T" + safeStr(m.temps[m.et].n) + ":E" + safeStr(e.n)
    k.translation = [0, h + 16]
    t = grp.createChild("Label")
    t.font = m.fEpNome
    t.width = w
    t.text = tituloEp(e)
    t.translation = [0, h + 42]
    if foc then t.color = "0xFFFFFFFF" else t.color = "0xD0D0D6FF"
end sub

function teclaEps(key as string) as boolean
    eps = m.temps[m.et].eps
    if key = "back" then
        fecharEps()
        return true
    end if
    if m.ez = "temp" then
        if key = "left" and m.et > 0 then
            m.et = m.et - 1
            m.ee = 0
            m.eOff = 0
        else if key = "right" and m.et < m.temps.Count() - 1 then
            m.et = m.et + 1
            m.ee = 0
            m.eOff = 0
        else if key = "down" or key = "OK" then
            m.ez = "row"
        end if
    else
        if key = "left" and m.ee > 0 then
            m.ee = m.ee - 1
        else if key = "right" and m.ee < eps.Count() - 1 then
            m.ee = m.ee + 1
        else if key = "up" and m.temps.Count() > 1 then
            m.ez = "temp"
        else if key = "OK" then
            save()
            tocarEp(m.et, m.ee, true)
            return true
        end if
    end if
    drawEps()
    return true
end function

' ---------- episódio seguinte ----------

sub tocarEp(ti as integer, ei as integer, retomar as boolean)
    tp = m.temps[ti]
    e = tp.eps[ei]
    m.ti = ti
    m.ei = ei
    ini = 0
    if retomar and e.pos <> invalid and e.visto <> true then ini = e.pos
    start({ url: e.url, onde: ini, t: "e", id: e.id, serie: m.cur.serie, temp: tp.n, ep: e.n, total: e.total,
        titulo: nomeItem() + "  ·  T" + safeStr(tp.n) + ":E" + safeStr(e.n), nome: m.cur.nome, sub: safeStr(e.titulo),
        sinopse: safeStr(e.sinopse), fundo: m.cur.fundo, capa: m.cur.capa })
end sub

' { ti, ei, e, n } do próximo episódio, ou invalid
function proxEp() as object
    if m.cur = invalid or m.cur.t <> "e" then return invalid
    if m.temps <> invalid then
        ti = m.ti
        ei = m.ei + 1
        while ti < m.temps.Count()
            if ei < m.temps[ti].eps.Count() then return { ti: ti, ei: ei, e: m.temps[ti].eps[ei], n: m.temps[ti].n }
            ti = ti + 1
            ei = 0
        end while
        return invalid
    end if
    if m.fila.Count() = 0 then return invalid
    x = m.fila[0]
    return { e: { n: x.ep, titulo: "", img: "" }, n: x.temp }
end function

function proximo() as boolean
    px = proxEp()
    if px = invalid then return false
    if m.temps <> invalid then
        tocarEp(px.ti, px.ei, false)
        return true
    end if
    nx = m.fila.Shift()
    start({ url: nx.url, onde: 0, t: "e", id: nx.id, serie: m.cur.serie, temp: nx.temp, ep: nx.ep, titulo: nx.titulo, total: nx.total })
    return true
end function

sub drawNext(falta as float)
    px = proxEp()
    if px = invalid then return
    s = Int(falta + 0.99)
    m.top.findNode("nKick").text = "PRÓXIMO EM " + s.ToStr() + " S"
    m.top.findNode("nTitulo").text = "T" + safeStr(px.n) + ":E" + safeStr(px.e.n) + "  ·  " + tituloEp(px.e)
    botoes(m.top.findNode("nBtns"), [{ label: "Assistir agora", play: true }, { label: "Ver os créditos", play: false }], m.nb, true)
    g = m.top.findNode("nCard")
    g.removeChildrenIndex(g.getChildCount(), 0)
    w = 484
    h = 272
    uri = safeStr(px.e.img)
    if uri = "" then uri = safeStr(m.cur.fundo)
    if uri <> "" then
        p = g.createChild("Poster")
        p.uri = uri
        p.width = w
        p.height = h
        p.loadDisplayMode = "scaleToZoom"
        mk = g.createChild("Poster")
        mk.uri = "libpkg:/images/ui/cantos15.9.png"
        mk.blendColor = "0x0B0B0CFF"
        mk.width = w
        mk.height = h
    end if
    ' a barra enche até o próximo começar sozinho
    f = 1 - falta / 25
    if f < 0 then f = 0
    if f > 1 then f = 1
    rrect(g, 0, h + 14, w, 6, "0xFFFFFF40", "barra6")
    if f * w >= 6 then rrect(g, 0, h + 14, f * w, 6, "0x0A84FFFF", "barra6")
end sub

' ---------- vídeo ----------

' as células pulsando só com o vídeo carregando e nada por cima
sub atualizaCarga()
    carregando = m.video.state = "buffering" and m.modo = "tocando"
    lg = m.top.findNode("loading")
    if lg.visible = carregando then return
    lg.visible = carregando
    for each id in ["pulsoR", "pulsoG", "pulsoB"]
        if carregando then m.top.findNode(id).control = "start" else m.top.findNode(id).control = "stop"
    end for
end sub

sub onState()
    s = m.video.state
    atualizaCarga()
    if m.bar.visible then drawBar()
    if s = "playing" then
        m.tocou = true
        m.top.findNode("travaTimer").control = "stop"
    end if
    if s = "playing" and m.modo <> "tocando" then
        ' voltou a tocar por fora (botão play do controle, salto na barra)
        continuar()
    else if s = "paused" then
        save()
    else if s = "finished" then
        save()
        if not proximo() then fechar()
    else if s = "error" then
        print "PlasmaPlayer: "; m.video.errorCode; " "; m.video.errorMsg
        m.top.findNode("saveTimer").control = "stop"
        m.bar.visible = false
        m.top.findNode("pausa").visible = false
        m.top.findNode("eps").visible = false
        m.top.findNode("next").visible = false
        m.top.findNode("veu").opacity = 0
        erroVideo()
    end if
end sub

sub onPosition()
    if m.bar.visible then drawBar()
    ' próximo episódio nos últimos 25 s
    nx = m.top.findNode("next")
    if m.modo <> "tocando" or m.creditos or proxEp() = invalid or m.video.duration <= 0 then
        if nx.visible then nx.visible = false
        return
    end if
    falta = m.video.duration - m.video.position
    if falta < 25 and falta > 0 then
        if not nx.visible then
            m.nb = 0
            m.bar.visible = false
            nx.visible = true
        end if
        drawNext(falta)
    else if nx.visible then
        nx.visible = false
    end if
end sub

' E4 em azul: vídeo que não abriu ou que ficou carregando sem nunca começar
sub erroVideo()
    m.top.findNode("travaTimer").control = "stop"
    m.top.findNode("saveTimer").control = "stop"
    m.video.control = "stop"
    m.modo = "tocando"
    m.bar.visible = false
    m.top.findNode("pausa").visible = false
    m.top.findNode("eps").visible = false
    m.top.findNode("next").visible = false
    m.top.findNode("veu").opacity = 0
    atualizaCarga()
    av = m.top.findNode("msg")
    av.texto = "O painel não respondeu ou recusou a conexão. A conta aceita uma por vez: feche em outro aparelho e tente de novo."
    av.visible = true
end sub

sub onTrava()
    if m.tocou <> true and m.top.findNode("msg").visible = false then erroVideo()
end sub

sub save()
    it = m.cur
    if it = invalid then return
    agora = Int(m.video.position)
    total = Int(m.video.duration)
    if m.video.state = "finished" and total > 0 then agora = total
    if agora < 5 or total <= 0 then return
    path = "/vod/progresso?t=" + it.t + "&id=" + it.id + "&pos=" + agora.ToStr() + "&total=" + total.ToStr()
    if it.t = "e" then path = path + "&serie=" + safeStr(it.serie) + "&temp=" + safeStr(it.temp) + "&ep=" + safeStr(it.ep)
    m.seq = m.seq + 1
    api("prog" + m.seq.ToStr(), path)
    ' o episódio atual na lista guarda onde parou
    if m.temps <> invalid and it.t = "e" then
        e = m.temps[m.ti].eps[m.ei]
        e.pos = agora
        e.visto = agora >= total * 0.92
    end if
end sub

sub fechar()
    m.top.findNode("saveTimer").control = "stop"
    m.top.findNode("hideTimer").control = "stop"
    m.video.control = "stop"
    m.top.fechado = true
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    av = m.top.findNode("msg")
    if av.visible then
        r = av.callFunc("tecla", key)
        if r = "voltar" then
            fechar()
        else if r = "tentar" then
            av.visible = false
            it = m.cur
            it.onde = Int(m.video.position)
            if it.onde < 5 and m.cur.onde <> invalid then it.onde = m.cur.onde
            start(it)
        end if
        return true
    end if
    if m.modo = "pausa" then return teclaPausa(key)
    if m.modo = "eps" then return teclaEps(key)
    nx = m.top.findNode("next")
    if nx.visible then
        if key = "left" or key = "right" then
            m.nb = 1 - m.nb
            drawNext(m.video.duration - m.video.position)
            return true
        else if key = "OK" then
            if m.nb = 0 then
                save()
                proximo()
            else
                m.creditos = true
                nx.visible = false
            end if
            return true
        end if
    end if
    if key = "back" then
        save()
        fechar()
    else if key = "OK" then
        if m.bar.visible then pausar() else showBar(m.video.state = "playing")
    else if key = "play" then
        pausar()
    else if key = "left" or key = "replay" then
        seekBy(-10)
    else if key = "right" then
        seekBy(10)
    else if key = "rewind" then
        seekBy(-60)
    else if key = "fastforward" then
        seekBy(60)
    else if key = "up" or key = "down" then
        showBar(m.video.state = "playing")
    end if
    return true
end function
