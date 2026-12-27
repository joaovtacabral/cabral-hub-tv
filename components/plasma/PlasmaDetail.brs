' Detalhes de filme ou série, com os dados de /vod/info (PlasmaMotor). D4 e E3 de design/plasma-detalhes.html:
' o topo é o destaque grande; a página rola (zona "btn" no topo, "temp"/"eps" nos episódios da série,
' "par" nos Parecidos). Título com versão dublada e legendada: o botão de idioma abre um menu acima
' dele; a escolha recarrega os detalhes com a outra versão (/vod/info?idioma=) e vira a preferência.

sub init()
    m.tasks = {}
    m.d = invalid
    m.zone = "btn"
    m.btn = 0
    m.temp = 0
    m.epCol = 0
    m.epTop = 0
    m.par = []
    m.parIdx = 0
    m.parOff = 0
    m.fMeta = mkFont(false, 28)
    m.fMetaB = mkFont(true, 28)
    m.fBtn = mkFont(true, 26)
    m.fChip = mkFont(true, 22)
    m.fMenu = mkFont(true, 30)
    m.fMenuSub = mkFont(false, 22)
    m.fAba = mkFont(true, 26)
    m.fEpNome = mkFont(true, 28)
    m.fEpSin = mkFont(false, 24)
    m.fEpDur = mkFont(false, 20)
    m.fSecao = mkFont(true, 30)
    m.fEpNum = CreateObject("roSGNode", "Font")
    m.fEpNum.uri = "libpkg:/fonts/SpaceGrotesk-Bold.ttf"
    m.fEpNum.size = 28
    m.fEpGrande = CreateObject("roSGNode", "Font")
    m.fEpGrande.uri = "libpkg:/fonts/SpaceGrotesk-Bold.ttf"
    m.fEpGrande.size = 64
    m.menu = false
    m.menuSel = 0
    m.trocou = false
    ' posições na página (y): começo dos episódios e dos Parecidos
    m.yEps = 880
    m.yPar = 860
end sub

sub onItem()
    it = m.top.item
    m.top.findNode("title").text = cleanText(safeStr(it.nome))
    avisoCarga()
    load()
end sub

sub onInfo(ev as object)
    m.tasks.Delete("info")
    res = ev.getData()
    if not res.ok or res.data.id = invalid then
        av = m.top.findNode("aviso")
        av.modo = "erro"
        av.etiqueta = "Sem resposta do painel"
        av.titulo = "Não deu para abrir"
        av.texto = "Os detalhes desse título não carregaram. Confira a internet da TV e tente de novo."
        av.visible = true
        return
    end if
    primeira = m.d = invalid or m.trocou
    trocou = m.trocou
    m.trocou = false
    pedirPar = m.d = invalid
    m.d = res.data
    m.top.findNode("aviso").visible = false
    if trocou then
        defs = buttonDefs()
        for i = 0 to defs.Count() - 1
            if defs[i].id = "idioma" then m.btn = i
        end for
    end if
    if m.d.t = "s" and primeira then
        ' começa na temporada do episódio do botão principal
        m.temp = 0
        m.epCol = 0
        px = m.d.proximo
        if px <> invalid then
            for i = 0 to m.d.temporadas.Count() - 1
                tp = m.d.temporadas[i]
                if tp.n = px.temp then
                    m.temp = i
                    for j = 0 to tp.eps.Count() - 1
                        if tp.eps[j].id = px.id then m.epCol = j
                    end for
                end if
            end for
        end if
        m.epTop = m.epCol - 1
        if m.epTop < 0 then m.epTop = 0
    end if
    if m.btn >= buttonDefs().Count() then m.btn = 0
    draw()
    if pedirPar then
        api("par", "/vod/parecidos?t=" + m.d.t + "&id=" + m.d.id + "&tmdb=" + safeStr(m.d.tmdb), "onPar")
    end if
    if m.top.tocar then
        m.top.tocar = false
        defs = buttonDefs()
        if defs.Count() > 0 and defs[0].id = "play" then
            m.btn = 0
            pressButton()
        end if
    end if
end sub

sub onPar(ev as object)
    m.tasks.Delete("par")
    res = ev.getData()
    if not res.ok or res.data.itens = invalid then return
    m.par = res.data.itens
    drawPar()
    hints()
end sub

' ---------- desenho ----------

function serieComEps() as boolean
    return m.d <> invalid and m.d.t = "s" and m.d.temporadas <> invalid and m.d.temporadas.Count() > 0
end function

sub draw()
    d = m.d
    serie = d.t = "s"
    bg = m.top.findNode("bg")
    temFundo = safeStr(d.fundo) <> ""
    bg.visible = temFundo
    if temFundo and bg.uri <> d.fundo then bg.uri = d.fundo
    ' sem imagem larga: a capa em pé à direita
    m.top.findNode("capaG").visible = not temFundo
    if not temFundo then m.top.findNode("capa").uri = d.capa

    tag = "FILME"
    cor = "0x0A84FFFF"
    if serie then
        tag = "SÉRIE"
        cor = "0x34C759FF"
    end if
    if safeStr(d.categoria) <> "" then tag = tag + "  ·  " + UCase(d.categoria)
    m.top.findNode("tagTxt").text = tag
    m.top.findNode("tagCor").blendColor = cor
    t = m.top.findNode("title")
    t.text = cleanText(d.nome)
    t.width = 1300
    if not temFundo then t.width = 1200
    parts = []
    if safeStr(d.nota) <> "" then parts.Push({ text: "Nota " + d.nota, bold: true, color: "0x34C759FF" })
    if safeStr(d.ano) <> "" then parts.Push({ text: d.ano })
    if safeStr(d.dur) <> "" then parts.Push({ text: d.dur })
    if safeStr(d.genero) <> "" then parts.Push({ text: cleanText(d.genero) })
    for each tg in d.tags
        parts.Push({ text: cleanText(tg) })
    end for
    if d.selos <> invalid then
        for each tg in d.selos
            parts.Push({ text: tg, chip: true })
        end for
    end if
    drawMeta(m.top.findNode("meta"), parts)
    m.top.findNode("syn").text = cleanText(safeStr(d.sinopse))
    cast = ""
    if safeStr(d.elenco) <> "" then cast = "Com " + cleanText(d.elenco)
    m.top.findNode("cast").text = cast
    layout()
    drawButtonsRow()
    drawProgress()
    temEps = serieComEps()
    m.top.findNode("seasonBar").visible = temEps
    m.top.findNode("eps").visible = temEps
    if temEps then
        m.yPar = m.yEps + 100 + 4 * 196 + 140
        drawSeason()
        drawEps()
    else
        m.yPar = 860
    end if
    drawPar()
    rolar()
    hints()
end sub

' o bloco de texto fica embaixo, com os botões terminando perto de 760 (o resto da página aparece abaixo)
sub layout()
    y = 0
    m.top.findNode("tag").translation = [0, 0]
    y = 40
    t = m.top.findNode("title")
    t.translation = [0, y]
    y = y + t.boundingRect().height + 22
    m.top.findNode("meta").translation = [0, y]
    y = y + 60
    s = m.top.findNode("syn")
    s.translation = [0, y]
    if s.text <> "" then y = y + s.boundingRect().height + 16
    c = m.top.findNode("cast")
    c.translation = [0, y]
    if c.text <> "" then y = y + 44
    y = y + 26
    m.top.findNode("buttons").translation = [0, y]
    m.top.findNode("progress").translation = [0, y + 108]
    alto = y + 80
    if m.d.t = "f" and m.d.pos > 60 then alto = alto + 50
    topo = 770 - alto
    if topo < 70 then topo = 70
    m.top.findNode("info").translation = [96, topo]
end sub

' rola a página conforme a zona: topo, episódios ou Parecidos
sub rolar()
    off = 0
    if m.zone = "temp" or m.zone = "eps" then off = -(m.yEps - 60)
    if m.zone = "par" then off = -(m.yPar - 560)
    m.top.findNode("pagina").translation = [0, off]
    ' o fundo sobe mais devagar e escurece
    m.top.findNode("fundoG").translation = [0, Int(off * 0.6)]
    v = -off / 700.0
    if v > 0.85 then v = 0.85
    m.top.findNode("veu").opacity = v
end sub

' abas de temporada como no guia (traço azul); "16 episódios" ao lado
sub drawSeason()
    g = m.top.findNode("seasonBar")
    g.removeChildrenIndex(g.getChildCount(), 0)
    g.translation = [96, m.yEps + 20]
    temps = m.d.temporadas
    x = 0
    for i = 0 to temps.Count() - 1
        l = g.createChild("Label")
        l.font = m.fAba
        l.text = "Temporada " + safeStr(temps[i].n)
        w = Int(l.boundingRect().width)
        if i = m.temp then
            if m.zone = "temp" then rrect(g, x - 16, -10, w + 32, 54, "0xFFFFFF1F", 12)
            l.color = "0xFFFFFFFF"
            tr = g.createChild("Nove")
            tr.nome = "traco"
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
    n = temps[m.temp].eps.Count()
    c = g.createChild("Label")
    c.font = m.fEpDur
    c.color = "0x6E6E78FF"
    c.text = n.ToStr() + " episódio"
    if n <> 1 then c.text = c.text + "s"
    c.translation = [x + 6, 6]
end sub

function durTexto(seg as dynamic) as string
    if seg = invalid or seg <= 0 then return ""
    mi = Int(seg / 60 + 0.5)
    if mi < 60 then return mi.ToStr() + " min"
    return Int(mi / 60).ToStr() + "h" + pad2(mi mod 60)
end function

' episódios: lista larga, 4 linhas visíveis, cada uma com imagem, número, título, sinopse e duração
sub drawEps()
    g = m.top.findNode("eps")
    g.removeChildrenIndex(g.getChildCount(), 0)
    g.translation = [96, m.yEps + 100]
    eps = m.d.temporadas[m.temp].eps
    n = eps.Count()
    if m.epCol > n - 1 then m.epCol = n - 1
    if m.epCol < 0 then m.epCol = 0
    if m.epTop > m.epCol then m.epTop = m.epCol
    if m.epTop < m.epCol - 3 then m.epTop = m.epCol - 3
    if m.epTop > n - 4 then m.epTop = n - 4
    if m.epTop < 0 then m.epTop = 0
    W = 1728
    ' a coluna da imagem fica para a temporada inteira se algum episódio (ou a série) tiver imagem
    comImg = safeStr(m.d.fundo) <> "" or safeStr(m.d.capa) <> ""
    for each e0 in eps
        if safeStr(e0.img) <> "" then comImg = true
    end for
    for r = 0 to 3
        i = m.epTop + r
        if i >= n then exit for
        e = eps[i]
        row = g.createChild("Group")
        row.translation = [0, r * 196]
        if m.zone = "eps" and i = m.epCol then
            rrect(row, 0, 0, W, 176, "0xFFFFFF14", 16)
            ring = row.createChild("Nove")
            ring.nome = "foco22"
            ring.blendColor = "0x0A84FFFF"
            ring.translation = [-8, -8]
            ring.width = W + 16
            ring.height = 192
        end if
        uri = safeStr(e.img)
        semPropria = uri = ""
        if uri = "" then uri = safeStr(m.d.fundo)
        if uri = "" then uri = safeStr(m.d.capa)
        ' sem imagem nenhuma na temporada: o texto encosta na esquerda, sem caixa vazia
        tx = 320
        if not comImg then
            tx = 24
            uri = ""
        end if
        if uri <> "" then rrect(row, 16, 12, 270, 152, "0x1E1E22FF", 12)
        if uri <> "" then
            p = row.createChild("Poster")
            p.uri = uri
            p.width = 270
            p.height = 152
            p.translation = [16, 12]
            p.loadDisplayMode = "scaleToZoom"
            mk = row.createChild("Nove")
            mk.nome = "cantos15"
            mk.blendColor = "0x0B0B0CFF"
            mk.width = 270
            mk.height = 152
            mk.translation = [16, 12]
            if semPropria then
                ' imagem emprestada da série: escurecida, com o número do episódio por cima
                vv = row.createChild("Rectangle")
                vv.color = "0x0B0B0CB3"
                vv.width = 270
                vv.height = 152
                vv.translation = [16, 12]
                ml = row.createChild("Nove")
                ml.nome = "cantos15"
                ml.blendColor = "0x0B0B0CFF"
                ml.width = 270
                ml.height = 152
                ml.translation = [16, 12]
                en = row.createChild("Label")
                en.font = m.fEpGrande
                en.text = safeStr(e.n)
                en.color = "0xFFFFFFE6"
                en.width = 270
                en.height = 152
                en.horizAlign = "center"
                en.vertAlign = "center"
                en.translation = [16, 12]
            end if
        end if
        total = 0
        if e.total <> invalid then total = e.total
        pr = 0
        if e.visto = true then
            pr = 1
        else if total > 0 and e.pos > 0 then
            pr = e.pos / total
        end if
        if pr > 0 and uri <> "" then
            pb = row.createChild("Rectangle")
            pb.color = "0xFFFFFF33"
            pb.translation = [16, 158]
            pb.width = 270
            pb.height = 6
            pf = row.createChild("Rectangle")
            pf.color = "0x0A84FFFF"
            pf.translation = [16, 158]
            pf.width = Int(270 * pr)
            pf.height = 6
        end if
        nl = row.createChild("Label")
        nl.font = m.fEpNum
        nl.text = safeStr(e.n)
        nl.color = "0x9A9AA4FF"
        sn = cleanText(safeStr(e.sinopse))
        ty = 24
        if sn = "" then ty = 68
        nl.translation = [tx, ty]
        nx = tx + Int(nl.boundingRect().width) + 18
        nome = cleanText(safeStr(e.titulo))
        if nome = "" then nome = "Episódio " + safeStr(e.n)
        tl = row.createChild("Label")
        tl.font = m.fEpNome
        tl.text = nome
        tl.color = "0xFFFFFFFF"
        tl.maxLines = 1
        tl.width = 1500 - nx
        tl.translation = [nx, ty]
        dl = row.createChild("Label")
        dl.font = m.fEpDur
        txt = durTexto(total)
        if pr > 0 and pr < 1 and total > 0 then txt = txt + "  ·  falta " + durTexto(total - e.pos)
        if e.visto = true then txt = txt + "  ·  visto"
        dl.text = txt
        dl.color = "0x9A9AA4FF"
        dl.horizAlign = "right"
        dl.width = 380
        dl.translation = [W - 404, ty + 4]
        if sn <> "" then
            sl = row.createChild("Label")
            sl.font = m.fEpSin
            sl.text = sn
            sl.color = "0xB8B8C0FF"
            sl.wrap = true
            sl.maxLines = 2
            sl.width = W - tx - 40
            sl.lineSpacing = 4
            sl.translation = [tx, 72]
        end if
    end for
end sub

' Parecidos: fileira de capas; anda só quando o foco passa da ponta
sub drawPar()
    g = m.top.findNode("parG")
    g.removeChildrenIndex(g.getChildCount(), 0)
    g.translation = [96, m.yPar]
    if m.par.Count() = 0 then return
    t = g.createChild("Label")
    t.font = m.fSecao
    t.text = "Você também pode gostar"
    t.color = "0xFFFFFFFF"
    cabe = 8
    if m.parIdx < m.parOff then m.parOff = m.parIdx
    if m.parIdx > m.parOff + cabe - 1 then m.parOff = m.parIdx - cabe + 1
    for k = 0 to cabe
        i = m.parOff + k
        if i >= m.par.Count() then exit for
        it = m.par[i]
        c = g.createChild("Group")
        c.translation = [k * 216, 60]
        if m.zone = "par" and i = m.parIdx then
            ring = c.createChild("Nove")
            ring.nome = "foco22"
            ring.blendColor = "0x0A84FFFF"
            ring.translation = [-8, -8]
            ring.width = 212
            ring.height = 310
        end if
        rrect(c, 0, 0, 196, 294, "0x1E1E22FF", 14)
        p = c.createChild("Poster")
        p.uri = safeStr(it.capa)
        p.width = 196
        p.height = 294
        p.loadDisplayMode = "scaleToZoom"
        mk = c.createChild("Nove")
        mk.nome = "cantos15"
        mk.blendColor = "0x0B0B0CFF"
        mk.width = 196
        mk.height = 294
    end for
end sub

sub hints()
    if m.menu then
        m.top.findNode("hint").hints = [{ key: "up", label: "idioma" }, { key: "ok", label: "escolher" }, { key: "back", label: "fechar" }]
        centraHints()
        return
    end if
    h = [{ key: "ok", label: "escolher" }, { key: "back", label: "voltar" }]
    if m.zone = "btn" and (serieComEps() or m.par.Count() > 0) then h = [{ key: "ok", label: "escolher" }, { key: "down", label: "mais" }, { key: "back", label: "voltar" }]
    if m.zone = "temp" then h = [{ key: "left", label: "temporada" }, { key: "down", label: "episódios" }, { key: "back", label: "topo" }]
    if m.zone = "eps" then h = [{ key: "up", label: "episódio" }, { key: "ok", label: "assistir" }, { key: "back", label: "topo" }]
    if m.zone = "par" then h = [{ key: "left", label: "título" }, { key: "ok", label: "abrir" }, { key: "back", label: "topo" }]
    m.top.findNode("hint").hints = h
    ' no topo, a ponta da próxima seção ocupa o pé da tela: as dicas ficariam por cima dela
    m.top.findNode("hint").visible = not (m.zone = "btn" and (serieComEps() or m.par.Count() > 0))
    centraHints()
end sub

sub centraHints()
    hb = m.top.findNode("hint")
    hb.translation = [Int((1920 - hb.boundingRect().width) / 2), 1010]
end sub

' ---------- ações ----------

sub api(tag as string, path as string, callback as string)
    t = CreateObject("roSGNode", "PlasmaApi")
    t.tag = tag
    t.path = path
    t.timeout = 30
    t.observeField("result", callback)
    t.control = "RUN"
    m.tasks[tag] = t
end sub

sub onRefresh()
    load()
end sub

sub load()
    it = m.top.item
    api("info", "/vod/info?t=" + it.t + "&id=" + it.id, "onInfo")
end sub

sub trocarIdioma(v as string)
    m.trocou = true
    api("info", "/vod/info?t=" + m.d.t + "&id=" + m.d.id + "&idioma=" + v, "onInfo")
end sub

sub drawMeta(g as object, parts as object)
    g.removeChildrenIndex(g.getChildCount(), 0)
    x = 0
    for each p in parts
        if p.chip = true then
            ' selo DUB/LEG: pílula com contorno discreto
            cl = CreateObject("roSGNode", "Label")
            cl.font = m.fChip
            cl.text = p.text
            cw = cl.boundingRect().width + 24
            rrect(g, x, 0, cw, 38, "0xA9A9B3FF", 8)
            rrect(g, x + 2, 2, cw - 4, 34, "0x1A1A1EFF", 6)
            cl.color = "0xD4D4DAFF"
            cl.width = cw
            cl.height = 38
            cl.horizAlign = "center"
            cl.vertAlign = "center"
            cl.translation = [x, 0]
            g.appendChild(cl)
            x = x + cw + 14
        else
            l = g.createChild("Label")
            if p.bold = true then l.font = m.fMetaB else l.font = m.fMeta
            l.text = p.text
            if p.color <> invalid then l.color = p.color else l.color = "0xD4D4DAFF"
            l.translation = [x, 0]
            x = x + l.boundingRect().width + 28
        end if
    end for
end sub

function epLabel(px as object) as string
    return "T" + safeStr(px.temp) + ":E" + safeStr(px.ep)
end function

function buttonDefs() as object
    d = m.d
    defs = []
    if d = invalid then return defs
    if d.t = "f" then
        if d.pos > 60 then
            defs.Push({ id: "play", label: "Continuar", key: "play" })
            defs.Push({ id: "inicio", label: "Do início" })
        else
            defs.Push({ id: "play", label: "Assistir", key: "play" })
        end if
    else if d.proximo <> invalid then
        px = d.proximo
        if px.comecou = true then
            defs.Push({ id: "play", label: "Continuar " + epLabel(px), key: "play" })
        else
            defs.Push({ id: "play", label: "Assistir " + epLabel(px), key: "play" })
        end if
    end if
    if d.idiomas <> invalid and d.idiomas.Count() > 1 then
        nome = "Dublado"
        if d.idioma = "leg" then nome = "Legendado"
        defs.Push({ id: "idioma", label: nome, key: "languages" })
    end if
    ' Minha lista: + (vira ✓ quando está na lista); o coração é da curtida
    k = "plus"
    if d.lista = true then k = "check"
    defs.Push({ id: "lista", label: "Minha lista", key: k })
    k = "heart"
    if d.curtido = true then k = "heart_filled"
    defs.Push({ id: "curtir", label: "Curtir", key: k })
    return defs
end function

sub drawButtonsRow()
    defs = buttonDefs()
    for i = 0 to defs.Count() - 1
        defs[i].focused = m.zone = "btn" and i = m.btn
    end for
    drawButtons(m.top.findNode("buttons"), defs, 80)
end sub

function btnX(defs as object, idx as integer) as integer
    x = 0
    for i = 0 to idx - 1
        l = CreateObject("roSGNode", "Label")
        l.font = m.fBtn
        l.text = defs[i].label
        w = l.boundingRect().width + 68
        if defs[i].key <> invalid and defs[i].key <> "" then w = w + 42
        x = x + w + 20
    end for
    return x
end function

sub drawMenu()
    g = m.top.findNode("langMenu")
    g.removeChildrenIndex(g.getChildCount(), 0)
    g.visible = m.menu
    if not m.menu then return
    ops = m.d.idiomas
    w = 600
    ih = 104
    h = ops.Count() * ih + 20
    rrect(g, 0, 0, w, h, "0x3A3A42FF", 14)
    rrect(g, 2, 2, w - 4, h - 4, "0x17171AFF", 12)
    for i = 0 to ops.Count() - 1
        o = ops[i]
        y = 10 + i * ih
        foc = i = m.menuSel
        tc = "0xF2F2F4FF"
        sc = "0xA9A9B3FF"
        if foc then
            rrect(g, 10, y, w - 20, ih, "0xF2F2F4FF", 8)
            tc = "0x111111FF"
            sc = "0x44444CFF"
        end if
        if o.v = m.d.idioma then
            ic = g.createChild("Poster")
            ic.uri = "libpkg:/images/icons/check.png"
            ic.blendColor = tc
            ic.width = 30
            ic.height = 30
            ic.translation = [34, y + 22]
        end if
        n = g.createChild("Label")
        n.font = m.fMenu
        n.text = o.nome
        n.color = tc
        n.translation = [80, y + 14]
        s = g.createChild("Label")
        s.font = m.fMenuSub
        s.text = o.sub
        s.color = sc
        s.width = w - 110
        s.translation = [80, y + 58]
    end for
    defs = buttonDefs()
    idx = 0
    for i = 0 to defs.Count() - 1
        if defs[i].id = "idioma" then idx = i
    end for
    b = m.top.findNode("buttons").translation
    g.translation = [btnX(defs, idx), b[1] - h - 16]
end sub

sub drawProgress()
    d = m.d
    g = m.top.findNode("progress")
    total = 0
    if d.total <> invalid then total = d.total
    g.visible = d.t = "f" and d.pos > 60 and total > 0
    if not g.visible then return
    m.top.findNode("pFill").width = 420 * d.pos / total
    falta = total - d.pos
    if falta < 0 then falta = 0
    h = falta \ 3600
    mi = (falta mod 3600) \ 60
    txt = mi.ToStr() + " min"
    if h > 0 then txt = h.ToStr() + "h" + pad2(mi)
    m.top.findNode("pTxt").text = "Faltam " + txt
end sub

sub playEp(t as integer, idx as integer, ini as integer)
    d = m.d
    fila = []
    tp = d.temporadas[t]
    e = tp.eps[idx]
    for ti = t to d.temporadas.Count() - 1
        tt = d.temporadas[ti]
        j0 = 0
        if ti = t then j0 = idx + 1
        for j = j0 to tt.eps.Count() - 1
            if fila.Count() < 40 then
                x = tt.eps[j]
                fila.Push({ url: x.url, id: x.id, temp: tt.n, ep: x.n, titulo: cleanText(d.nome) + "  ·  T" + safeStr(tt.n) + ":E" + safeStr(x.n), total: x.total })
            end if
        end for
    end for
    m.top.play = { url: e.url, onde: ini, t: "e", id: e.id, serie: d.id, temp: tp.n, ep: e.n, total: e.total,
        titulo: cleanText(d.nome) + "  ·  T" + safeStr(tp.n) + ":E" + safeStr(e.n), fila: fila,
        nome: d.nome, sub: safeStr(e.titulo), sinopse: safeStr(e.sinopse), fundo: safeStr(d.fundo), capa: safeStr(d.capa),
        temporadas: d.temporadas, ti: t, ei: idx }
end sub

sub pressButton()
    defs = buttonDefs()
    id = defs[m.btn].id
    d = m.d
    if id = "idioma" then
        m.menu = true
        m.menuSel = 0
        for i = 0 to d.idiomas.Count() - 1
            if d.idiomas[i].v = d.idioma then m.menuSel = i
        end for
        drawMenu()
        hints()
        return
    else if id = "lista" then
        api("lista", "/vod/lista?t=" + d.t + "&id=" + d.id, "onLista")
    else if id = "curtir" then
        api("curtir", "/vod/curtir?t=" + d.t + "&id=" + d.id, "onCurtir")
    else if d.t = "f" then
        ini = 0
        if id = "play" then ini = d.pos
        m.top.play = { url: d.url, onde: ini, t: "f", id: d.id, titulo: cleanText(d.nome), total: d.total,
            nome: d.nome, sub: filmeSub(d), sinopse: safeStr(d.sinopse) }
    else if d.proximo <> invalid then
        px = d.proximo
        for ti = 0 to d.temporadas.Count() - 1
            tp = d.temporadas[ti]
            for j = 0 to tp.eps.Count() - 1
                if tp.eps[j].id = px.id then
                    playEp(ti, j, px.pos)
                    return
                end if
            end for
        end for
    end if
end sub

sub onCurtir(ev as object)
    m.tasks.Delete("curtir")
    res = ev.getData()
    if not res.ok then return
    m.d.curtido = res.data.curtido
    drawButtonsRow()
end sub

sub onLista(ev as object)
    m.tasks.Delete("lista")
    res = ev.getData()
    if not res.ok then return
    m.d.lista = res.data.lista
    drawButtonsRow()
end sub

' muda de zona e redesenha o que depende dela
sub irZona(z as string)
    m.zone = z
    drawButtonsRow()
    if serieComEps() then
        drawSeason()
        drawEps()
    end if
    drawPar()
    rolar()
    hints()
end sub

sub avisoCarga()
    av = m.top.findNode("aviso")
    av.modo = "carga"
    av.titulo = "Carregando"
    av.texto = ""
    av.visible = true
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    av = m.top.findNode("aviso")
    if av.visible and av.modo = "erro" then
        r = av.callFunc("tecla", key)
        if r = "tentar" then
            avisoCarga()
            load()
        else if r = "voltar" then
            m.top.sair = true
        end if
        return true
    end if
    if m.d = invalid then return false
    serie = serieComEps()
    if m.menu then
        n = m.d.idiomas.Count()
        if key = "up" and m.menuSel > 0 then
            m.menuSel = m.menuSel - 1
        else if key = "down" and m.menuSel < n - 1 then
            m.menuSel = m.menuSel + 1
        else if key = "OK" then
            v = m.d.idiomas[m.menuSel].v
            m.menu = false
            if v <> m.d.idioma then trocarIdioma(v)
        else if key = "back" then
            m.menu = false
        end if
        drawMenu()
        hints()
        return true
    end if
    if key = "back" then
        if m.zone = "btn" then return false ' o PlasmaHome fecha esta tela
        irZona("btn")
        return true
    end if

    if m.zone = "btn" then
        n = buttonDefs().Count()
        if key = "left" and m.btn > 0 then
            m.btn = m.btn - 1
        else if key = "right" and m.btn < n - 1 then
            m.btn = m.btn + 1
        else if key = "OK" then
            pressButton()
        else if key = "play" then
            m.btn = 0
            pressButton()
        else if key = "down" and serie then
            irZona("eps")
            return true
        else if key = "down" and m.par.Count() > 0 then
            irZona("par")
            return true
        end if
        drawButtonsRow()
        hints()
        return true
    end if

    if m.zone = "temp" then
        k = m.d.temporadas.Count()
        if key = "left" or key = "right" then
            if key = "left" then m.temp = (m.temp - 1 + k) mod k else m.temp = (m.temp + 1) mod k
            m.epCol = 0
            m.epTop = 0
            drawSeason()
            drawEps()
        else if key = "up" then
            irZona("btn")
        else if key = "down" or key = "OK" then
            irZona("eps")
        end if
        return true
    end if

    if m.zone = "eps" then
        eps = m.d.temporadas[m.temp].eps
        if key = "up" then
            if m.epCol > 0 then
                m.epCol = m.epCol - 1
                drawEps()
            else
                irZona("temp")
            end if
        else if key = "down" then
            if m.epCol < eps.Count() - 1 then
                m.epCol = m.epCol + 1
                drawEps()
            else if m.par.Count() > 0 then
                irZona("par")
            end if
        else if key = "rewind" or key = "fastforward" then
            if key = "rewind" then m.epCol = m.epCol - 4 else m.epCol = m.epCol + 4
            drawEps()
        else if key = "OK" or key = "play" then
            e = eps[m.epCol]
            ini = e.pos
            if e.visto = true then ini = 0
            playEp(m.temp, m.epCol, ini)
        end if
        return true
    end if

    ' Parecidos
    if key = "left" and m.parIdx > 0 then
        m.parIdx = m.parIdx - 1
        drawPar()
    else if key = "right" and m.parIdx < m.par.Count() - 1 then
        m.parIdx = m.parIdx + 1
        drawPar()
    else if key = "up" then
        if serie then irZona("eps") else irZona("btn")
    else if key = "OK" then
        it = m.par[m.parIdx]
        m.top.abrir = { t: it.t, id: it.id, nome: it.nome }
    end if
    return true
end function

' "2009  ·  2h33" embaixo do título na pausa do player
function filmeSub(d as object) as string
    p = []
    if safeStr(d.ano) <> "" then p.Push(safeStr(d.ano))
    if safeStr(d.dur) <> "" then p.Push(safeStr(d.dur))
    return p.Join("  ·  ")
end function
