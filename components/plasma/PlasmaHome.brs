' Plasma: tela inicial no estilo dos apps de streaming. Os dados vêm do PlasmaMotor
' (/vod/inicio, /vod/filmes, /vod/series). Duas posições:
'   topo      destaque em tela cheia (os destaques giram sozinhos), título grande embaixo,
'             traços mostrando qual destaque está na tela (opção B de design/plasma-inicio.html)
'   fileiras  a imagem do título em foco fica no alto à direita, os dados à esquerda e as
'             fileiras embaixo (opção 1 de design/plasma-fileiras.html)
' Telas por cima (ao vivo, detalhes, player, busca) ficam numa pilha: a de cima tem o foco
' e a tecla voltar que ela não usa chega aqui e fecha essa tela.

sub init()
    ' abertura do Plasma: fica um instante e esmaece; some de vez no fim
    sai = m.top.findNode("aberturaSai")
    sai.observeField("state", "onAberturaSai")
    sai.control = "start"
    m.desdeAbrir = CreateObject("roTimespan")
    m.reg = CreateObject("roRegistrySection", "plasma")
    m.tasks = {}
    m.infos = {}       ' "f:<id>" -> detalhes já buscados
    m.stack = []
    m.sec = ""
    m.data = invalid
    m.secCache = {}
    m.reqSec = ""
    m.zone = "nav"
    m.navSel = 1 ' Início (Ao vivo vem antes no menu, mas o Plasma abre no Início)
    m.heroIdx = 0
    m.heroBtn = 0
    m.row = 0
    m.cols = []
    m.focusSeq = 0
    m.loadingMore = {}

    m.heroImg = m.top.findNode("heroImg")
    m.heroLogo = m.top.findNode("heroLogo")
    m.shadeL = m.top.findNode("shadeL")
    m.shadeB = m.top.findNode("shadeB")
    m.heroText = m.top.findNode("heroText")
    m.hTitle = m.top.findNode("hTitle")
    m.hSyn = m.top.findNode("hSyn")
    m.fTitleBig = fonteTitulo(128)
    m.fTitleSmall = fonteTitulo(66)
    m.fRow = mkFont(true, 30)
    m.fName = mkFont(true, 24)
    m.fSmall = mkFont(true, 20)
    m.fMeta = mkFont(false, 28)
    m.fMetaB = mkFont(true, 28)

    m.navDefs = [
        { id: "live", label: "Ao vivo", icon: "libpkg:/images/ui/aovivo.png", cor: "0xFF3B30FF" }, { id: "inicio", label: "Início" },
        { id: "filmes", label: "Filmes" }, { id: "series", label: "Séries" },
        { id: "busca", label: "", icon: "libpkg:/images/ui/search.png" }
    ]
    buildNav()
    buildRows()

    ' quem abre o Plasma dá o foco para ele depois do autoplay: devolve para a tela de cima
    m.top.observeField("focusedChild", "onFocusMoved")
    m.top.findNode("focusTimer").observeField("fire", "onFocusTimer")
    m.top.findNode("navTimer").observeField("fire", "onNavTimer")
    m.top.findNode("rotateTimer").observeField("fire", "onRotate")
    m.segurando = false
    m.menuItem = invalid ' título com o menu do cartão aberto
    m.menuSel = 0
    m.top.findNode("segurarTimer").observeField("fire", "onSegurou")
    m.top.findNode("clockTimer").observeField("fire", "onClock")
    m.top.findNode("clockTimer").control = "start"
    onClock()
    loadSection("inicio")
end sub

sub onFocusMoved()
    if m.top.hasFocus() and m.stack.Count() > 0 then m.stack.Peek().setFocus(true)
end sub

sub onAutoplay()
    if m.top.autoplay = "live" then openLive("")
end sub

' ---------- servidor ----------

sub api(tag as string, path as string, callback as string)
    t = CreateObject("roSGNode", "PlasmaApi")
    t.tag = tag
    t.path = path
    t.timeout = 180 ' na primeira vez, o catálogo do painel leva uns minutos para baixar
    t.observeField("result", callback)
    t.control = "RUN"
    m.tasks[tag] = t
end sub

function caminhoSecao(sec as string) as string
    path = "/vod/" + sec
    if sec = "inicio" then path = path + "?canal=" + m.reg.Read("canal").EncodeUriComponent()
    return path
end function

sub onAberturaSai(ev as object)
    if ev.getData() = "stopped" then m.top.findNode("abertura").visible = false
end sub

' seção guardada na memória aparece na hora; os dados são pedidos de novo se tiverem mais de 1 min
sub loadSection(sec as string)
    m.loadingSec = sec
    c = m.secCache[sec]
    if c <> invalid and sec <> m.sec then aplicarSecao(sec, c.data)
    if c <> invalid and zuAgoraH() - c.t < 60 and sec <> m.sec then return
    if m.data = invalid then mostrarCarga()
    m.reqSec = sec
    api("secao", caminhoSecao(sec), "onSection")
end sub

function zuAgoraH() as integer
    return CreateObject("roDateTime").AsSeconds()
end function

sub onSection(ev as object)
    ' resposta de uma seção que já foi trocada por outra (passou rápido pelo menu): ignora
    atual = m.tasks["secao"]
    if atual <> invalid and not atual.isSameNode(ev.getRoSGNode()) then return
    m.tasks.Delete("secao")
    res = ev.getData()
    if res.ok and m.data = invalid and m.prePend = invalid then
        ' abertura: a tela de carregamento continua até Filmes e Séries também chegarem
    else
        esconderCarga()
    end if
    if not res.ok then
        esconderCarga()
        if m.data = invalid then showMsg("Sem sinal", "O Plasma não conseguiu carregar. Confira a internet da TV e tente de novo.")
        return
    end if
    sec = m.reqSec
    m.secCache[sec] = { t: zuAgoraH(), data: res.data }
    ' o usuário já foi para outra seção enquanto esta carregava: só guarda
    if sec <> m.loadingSec then return
    primeira = m.data = invalid and m.prePend = invalid
    if not primeira then
        aplicarSecao(sec, res.data)
        return
    end if
    ' abertura: carrega as outras seções antes de sair da tela de carregamento, para o menu
    ' trocar na hora
    m.prePend = 0
    m.top.findNode("cargaEtapa").text = "Preparando filmes e séries"
    if true then
        for each o in ["inicio", "filmes", "series"]
            if o <> sec then
                t = CreateObject("roSGNode", "PlasmaApi")
                t.tag = "pre_" + o
                t.path = caminhoSecao(o)
                t.timeout = 60
                t.observeField("result", "onPreSecao")
                t.control = "RUN"
                m.tasks["pre_" + o] = t
                m.prePend = m.prePend + 1
            end if
        end for
    end if
end sub

sub onPreSecao(ev as object)
    t = ev.getRoSGNode()
    m.tasks.Delete(t.tag)
    res = ev.getData()
    if res.ok then m.secCache[Mid(t.tag, 5)] = { t: zuAgoraH(), data: res.data }
    m.prePend = m.prePend - 1
    ' a última que faltava: sai da tela de carregamento e mostra a seção pedida
    if m.prePend <= 0 and m.data = invalid then fimDaCarga()
end sub

' depois da abertura, a tela de carregamento aparece pelo menos um pouco, mesmo com tudo
' já na memória do motor: abertura (1,25 s) + 1,5 s
sub fimDaCarga()
    falta = 2750 - m.desdeAbrir.TotalMilliseconds()
    if falta > 50 then
        t = CreateObject("roSGNode", "Timer")
        t.duration = falta / 1000
        t.observeField("fire", "onFimDaCarga")
        t.control = "start"
        m.cargaEspera = t
        return
    end if
    onFimDaCarga()
end sub

sub onFimDaCarga()
    m.cargaEspera = invalid
    if m.data <> invalid then return
    esconderCarga()
    c = m.secCache[m.loadingSec]
    if c <> invalid then aplicarSecao(m.loadingSec, c.data)
end sub

sub aplicarSecao(sec as string, dados as object)
    hideMsg()
    keepRow = ""
    keepCol = 0
    keepOff = 0
    refresh = m.sec = sec and m.data <> invalid
    if refresh and m.data.fileiras.Count() > m.row then
        keepRow = m.data.fileiras[m.row].id
        keepCol = m.cols[m.row]
        keepOff = m.offs[m.row]
    end if
    m.sec = sec
    m.data = dados
    m.cols = []
    m.offs = []
    for each f in m.data.fileiras
        m.cols.Push(0)
        m.offs.Push(0)
    end for
    m.loadingMore = {}
    ' com o foco no menu, quem manda é ele (o usuário pode já ter passado para outro item)
    if m.zone <> "nav" then
        for i = 0 to m.navDefs.Count() - 1
            if m.navDefs[i].id = m.sec then m.navSel = i
        end for
    end if
    if refresh then
        ' volta para a mesma fileira e o mesmo título (a fileira pode ter mudado de lugar)
        m.row = 0
        for i = 0 to m.data.fileiras.Count() - 1
            if m.data.fileiras[i].id = keepRow then
                m.row = i
                n = m.data.fileiras[i].itens.Count()
                if keepCol < n then m.cols[i] = keepCol else m.cols[i] = n - 1
                if m.cols[i] < 0 then m.cols[i] = 0
                if keepOff <= m.cols[i] then m.offs[i] = keepOff
                ajustaOff(i)
            end if
        end for
        if m.heroIdx >= m.data.destaques.Count() then m.heroIdx = 0
        render()
        return
    end if
    m.row = 0
    m.heroIdx = 0
    m.heroBtn = 0
    if m.data.destaques.Count() > 0 or m.zone = "nav" then
        m.zone = "nav"
    else
        m.zone = "rows"
    end if
    render()
end sub

' ---------- desenho ----------

' títulos na fonte da marca (Space Grotesk, licença OFL em fonts/)
function fonteTitulo(size as integer) as object
    f = CreateObject("roSGNode", "Font")
    f.uri = "libpkg:/fonts/SpaceGrotesk-Bold.ttf"
    f.size = size
    return f
end function

' "FALTAM 32 MIN", "FALTA 1H 05"
function textoFalta(s as integer) as string
    mins = Int(s / 60)
    if mins < 60 then
        if mins = 1 then return "FALTA 1 MIN"
        return "FALTAM " + mins.ToStr() + " MIN"
    end if
    return "FALTA " + Int(mins / 60).ToStr() + "H " + pad2(mins mod 60)
end function

' cor de cada tipo, das células da marca: canal vermelho, filme azul, série verde
function corTipo(t as string) as string
    if t = "c" then return "0xFF3B30FF"
    if t = "s" then return "0x34C759FF"
    return "0x0A84FFFF"
end function

sub onClock()
    d = CreateObject("roDateTime")
    d.ToLocalTime()
    m.top.findNode("clock").text = pad2(d.GetHours()) + ":" + pad2(d.GetMinutes())
end sub

sub render()
    if m.data = invalid then return
    topo = m.zone <> "rows"
    nav = m.top.findNode("nav")
    nav.visible = true
    if topo then nav.opacity = 1.0 else nav.opacity = 0.55
    drawNav()
    if topo then
        m.top.findNode("rotateTimer").control = "start"
        if m.data.destaques.Count() > 0 then setHero(m.data.destaques[m.heroIdx])
    else
        m.top.findNode("rotateTimer").control = "stop"
        it = currentItem()
        if it <> invalid then heroForItem(it)
    end if
    layoutHero()
    drawRows()
    ' os dados foram refeitos com o menu aberto: só fica se o foco segue no mesmo título
    if m.menuItem <> invalid then
        it = currentItem()
        if not naContinuar() or it = invalid or it.t <> m.menuItem.t or it.id <> m.menuItem.id then fecharMenu() else drawMenuCartao()
    end if
end sub

' ---------- carregando ----------

sub mostrarCarga()
    m.top.findNode("cargaEtapa").text = "Preparando"
    m.top.findNode("cargaDetalhe").text = ""
    m.top.findNode("carga").visible = true
    for each id in ["pulsoR", "pulsoG", "pulsoB"]
        m.top.findNode(id).control = "start"
    end for
    t = m.top.findNode("cargaTimer")
    t.observeField("fire", "pedirEstado")
    t.control = "start"
end sub

sub esconderCarga()
    m.top.findNode("carga").visible = false
    m.top.findNode("cargaTimer").control = "stop"
    for each id in ["pulsoR", "pulsoG", "pulsoB"]
        m.top.findNode(id).control = "stop"
    end for
end sub

' a etapa vem do motor: "Baixando filmes e séries, 18 de 45 categorias"
sub pedirEstado()
    if m.tasks.DoesExist("estado") then return
    api("estado", "/estado", "onEstado")
end sub

sub onEstado(ev as object)
    m.tasks.Delete("estado")
    res = ev.getData()
    if not res.ok or not m.top.findNode("carga").visible then return
    if m.prePend <> invalid and m.prePend > 0 then return ' já está em "Preparando filmes e séries"
    m.top.findNode("cargaEtapa").text = safeStr(res.data.etapa)
    m.top.findNode("cargaDetalhe").text = safeStr(res.data.detalhe)
end sub

' erro que trava a abertura (E4 de design/plasma-avisos.html); só Tentar de novo, Voltar fecha o app
sub showMsg(a as string, b as string)
    av = m.top.findNode("aviso")
    av.modo = "erro"
    av.etiqueta = "Sem internet"
    av.titulo = a
    av.texto = b
    av.visible = true
end sub

sub hideMsg()
    m.top.findNode("aviso").visible = false
end sub

' menu: o item da seção atual em branco com traço vermelho; com foco, pílula branca
sub buildNav()
    g = m.top.findNode("navItems")
    m.navNodes = []
    f = mkFont(true, 28)
    x = 0
    for each d in m.navDefs
        item = g.createChild("Group")
        item.translation = [x, 0]
        l = CreateObject("roSGNode", "Label")
        l.font = f
        l.text = d.label
        tw = l.boundingRect().width
        iconW = 0
        if d.icon <> invalid then iconW = 44
        w = tw + iconW + 48
        ' só ícone (Buscar): círculo do tamanho da pílula, ícone no meio
        if d.label = "" then w = 60
        ic = invalid
        if d.icon <> invalid then
            ic = item.createChild("Poster")
            ic.uri = d.icon
            ic.width = 32
            ic.height = 32
            if d.label = "" then ic.translation = [14, 14] else ic.translation = [24, 10] ' centrado na altura das letras
        end if
        l.translation = [24 + iconW, 0]
        l.height = 60
        l.vertAlign = "center"
        item.appendChild(l)
        ' foco do menu: traço azul embaixo do item (opção E de design/plasma-menu-foco.html)
        bar = rrect(item, 24 + iconW, 60, tw, 6, "0x0A84FFFF", "traco")
        ' item com ícone e texto (Ao vivo): o traço pega os dois
        if d.label <> "" and d.icon <> invalid then
            bar.translation = [24, 60]
            bar.width = tw + iconW
        end if
        if d.label = "" then
            bar.translation = [12, 60]
            bar.width = 36
        end if
        m.navNodes.Push({ label: l, icon: ic, bar: bar })
        x = x + w + 14
    end for
    ' seções no meio do espaço entre o logo e o relógio, como no mock B (espaços iguais dos
    ' dois lados). Medido na TV: o logo termina em x = 253 e o relógio (alinhado à direita
    ' em 1824) tem a largura de "00:00". O texto do primeiro item começa 24 px dentro dele e
    ' a lupa termina 14 px antes do fim do último.
    rl = CreateObject("roSGNode", "Label")
    rl.font = m.top.findNode("clock").font
    rl.text = "00:00"
    inicioRelogio = 1824 - rl.boundingRect().width
    meio = (253 + inicioRelogio) / 2
    larg = x - 14 - 24 - 14
    ' + 6: diferença medida na TV entre as caixas e o desenho visível das letras e da lupa
    g.translation = [meio - larg / 2 - 24 - 96 + 6, 0]
end sub

sub drawNav()
    for i = 0 to m.navNodes.Count() - 1
        n = m.navNodes[i]
        foc = m.zone = "nav" and i = m.navSel
        atual = m.navDefs[i].id = m.sec
        n.bar.visible = foc
        c = "0xFFFFFFA6"
        if atual or foc then c = "0xFFFFFFFF"
        n.label.color = c
        if n.icon <> invalid then
            ' o símbolo de transmissão do Ao vivo fica sempre vermelho
            if m.navDefs[i].cor <> invalid then n.icon.blendColor = m.navDefs[i].cor else n.icon.blendColor = c
        end if
    end for
end sub

' ---------- destaque ----------

sub setHero(d as object)
    m.hero = d
    if d.t = "c" then
        ' fundo da categoria do canal, o mesmo do cartão
        cat = safeStr(d.cat)
        if cat = "" then cat = "geral"
        u = "libpkg:/images/canais/" + cat + ".jpg"
        if m.heroImg.uri <> u then m.heroImg.uri = u
        m.heroLogo.canal = d
        m.heroLogo.visible = true
    else
        m.heroLogo.visible = false
        u = safeStr(d.fundo)
        if u = "" then u = safeStr(d.capa)
        if m.heroImg.uri <> u then m.heroImg.uri = u
    end if
    tag = "FILME"
    if d.t = "s" then tag = "SÉRIE"
    if d.t = "c" then tag = "AO VIVO"
    if d.rec = true then tag = "RECOMENDADO PARA VOCÊ" ' destaque que veio das curtidas
    m.top.findNode("hTagTxt").text = tag
    m.hTitle.text = cleanText(d.nome)
    parts = []
    if d.t = "c" then
        parts.Push({ text: "Canal " + safeStr(d.num), bold: true })
        if safeStr(d.catNome) <> "" then parts.Push({ text: UCase(d.catNome), bold: true, color: corCategoria(safeStr(d.cat)) })
        parts.Push({ text: "OK para assistir" })
    else
        if safeStr(d.nota) <> "" then parts.Push({ text: "Nota " + d.nota, bold: true, color: "0x4ADE80FF" })
        if safeStr(d.ano) <> "" then parts.Push({ text: d.ano })
        if safeStr(d.dur) <> "" then parts.Push({ text: d.dur })
        if safeStr(d.genero) <> "" then parts.Push({ text: cleanText(d.genero) })
        ' versões do título (como no mock): as duas quando existem, senão a que existir
        if d.idiomas <> invalid then
            parts.Push({ chip: "DUB" })
            parts.Push({ chip: "LEG" })
        else if d.idioma = "leg" then
            parts.Push({ chip: "LEG" })
        else if d.idioma = "dub" then
            parts.Push({ chip: "DUB" })
        end if
    end if
    drawMeta(m.top.findNode("hMeta"), parts)
    m.hSyn.text = cleanText(safeStr(d.sinopse))
end sub

sub drawMeta(g as object, parts as object)
    g.removeChildrenIndex(g.getChildCount(), 0)
    x = 0
    for each p in parts
        if p.chip <> invalid then
            ' selo com contorno (DUB/LEG), centrado na altura das letras do texto de 28
            if m.fChip = invalid then m.fChip = mkFont(true, 20)
            c = g.createChild("Group")
            l = c.createChild("Label")
            l.font = m.fChip
            l.text = p.chip
            l.color = "0xD6D6DCFF"
            w = l.boundingRect().width + 22
            l.width = w
            l.height = 30
            l.horizAlign = "center"
            l.vertAlign = "center"
            l.translation = [0, 1]
            rrect(c, 0, 0, w, 30, "0x8A8A93FF", "contorno6")
            ' medido na TV: o texto de 28 ocupa de 3 a 25 dentro da linha, centro em 14
            c.translation = [x, -1]
            x = x + w + 14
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

' posição e tamanho do destaque conforme o modo
sub layoutHero()
    topo = m.zone <> "rows"
    temHero = m.data.destaques.Count() > 0 or not topo
    m.top.findNode("heroArt").visible = temHero
    m.heroText.visible = temHero
    tag = m.top.findNode("hTagTxt")
    if topo then
        tag.color = "0xFFFFFFCC"
    else if m.hero <> invalid then
        tag.color = corTipo(m.hero.t)
    end if
    b = m.top.findNode("hButtons")
    b.visible = topo
    if topo then
        m.heroImg.translation = [0, 0]
        m.heroImg.width = 1920
        m.heroImg.height = 1080
        m.shadeL.translation = [0, 0]
        m.shadeL.width = 1500
        m.shadeL.height = 1080
        m.shadeB.translation = [0, 380]
        m.shadeB.width = 1920
        m.shadeB.height = 700
        m.heroLogo.translation = [1350, 300]
        m.hTitle.font = m.fTitleBig
        m.hTitle.width = 1300
        m.hTitle.lineSpacing = -39
        m.hSyn.visible = false
        ' medidas do mock B em 1920x1080: o título termina na linha de base 668 (se tiver duas
        ' linhas, cresce para cima), dados em 709 e botões de 779 a 851
        m.heroText.translation = [96, 0]
        h = m.hTitle.boundingRect().height
        topoTit = 706 - h
        m.hTitle.translation = [0, topoTit]
        m.top.findNode("hTag").translation = [0, topoTit - 13]
        m.top.findNode("hMeta").translation = [0, 709]
        b.translation = [0, 779]
        drawHeroButtons()
    else
        m.heroImg.translation = [620, 0]
        m.heroImg.width = 1300
        m.heroImg.height = 640
        m.shadeL.translation = [620, 0]
        m.shadeL.width = 1300
        m.shadeL.height = 640
        m.shadeB.translation = [620, 320]
        m.shadeB.width = 1300
        m.shadeB.height = 320
        m.heroLogo.translation = [1250, 130]
        m.heroText.translation = [96, 180] ' respiro entre o menu e os dados do título
        m.top.findNode("hTag").translation = [0, 0]
        ' título da fileira "Para você": a etiqueta diz por que ele apareceu
        it = currentItem()
        if it <> invalid and it.motivo <> invalid and m.hero <> invalid and m.hero.t = it.t then
            m.top.findNode("hTagTxt").text = "PARA VOCÊ  ·  PORQUE VOCÊ CURTIU " + UCase(it.motivo)
        end if
        ' Continuar assistindo (mock 1): de onde continua e quanto falta
        if it <> invalid and it.falta <> invalid and m.hero <> invalid and m.hero.t = it.t then
            tx = "CONTINUAR"
            if safeStr(it.sub) <> "" then tx = tx + "  ·  " + it.sub
            if it.falta >= 60 then tx = tx + "  ·  " + textoFalta(it.falta)
            m.top.findNode("hTagTxt").text = tx
        end if
        m.hTitle.font = m.fTitleSmall
        m.hTitle.width = 1000
        m.hTitle.lineSpacing = -6
        m.hTitle.translation = [0, 40]
        h = m.hTitle.boundingRect().height
        y = 40 + h + 14
        m.top.findNode("hMeta").translation = [0, y]
        y = y + 52
        ' título em duas linhas: a sinopse encurta para não encostar nas fileiras
        if h > 100 then m.hSyn.maxLines = 2 else m.hSyn.maxLines = 3
        m.hSyn.translation = [0, y]
        m.hSyn.visible = true
    end if
    drawDots()
end sub

' traços dos destaques que giram e a seta para baixo, só no topo
sub drawDots()
    g = m.top.findNode("dots")
    g.removeChildrenIndex(g.getChildCount(), 0)
    hint = m.top.findNode("hint")
    topo = m.zone <> "rows"
    n = m.data.destaques.Count()
    g.visible = topo and n > 1
    hint.visible = topo and n > 0 and m.data.fileiras.Count() > 0
    anim = m.top.findNode("hintAnim")
    if hint.visible then
        if anim.state <> "running" then anim.control = "start"
    else
        anim.control = "stop"
    end if
    if not g.visible then return
    if n > 10 then n = 10
    x = 0
    for i = 0 to n - 1
        if i = m.heroIdx mod 10 then
            rrect(g, x, 0, 40, 12, "0xFFFFFFFF", 6)
            x = x + 50
        else
            rrect(g, x, 0, 12, 12, "0xFFFFFF59", 6)
            x = x + 22
        end if
    end for
end sub

' botões do destaque (mock B): Assistir branco com play escuro, Detalhes translúcido;
' o foco é um contorno azul em volta
sub drawHeroButtons()
    g = m.top.findNode("hButtons")
    g.removeChildrenIndex(g.getChildCount(), 0)
    foc = m.zone = "hero"
    primeiro = "Assistir"
    if m.hero <> invalid and m.hero.t = "s" then primeiro = "Ver episódios"
    if m.fBtn = invalid then m.fBtn = mkFont(true, 30)
    defs = [{ label: primeiro, play: true, bg: "0xFFFFFFFF", tc: "0x0B0B0CFF" }, { label: "Detalhes", play: false, bg: "0xFFFFFF33", tc: "0xFFFFFFFF" }]
    h = 72
    x = 0
    for i = 0 to 1
        d = defs[i]
        l = CreateObject("roSGNode", "Label")
        l.font = m.fBtn
        l.text = d.label
        iconW = 0
        if d.play then iconW = 26 + 14
        w = l.boundingRect().width + iconW + 84
        if foc and m.heroBtn = i then rrect(g, x - 8, -8, w + 16, h + 16, "0x0A84FFFF", "foco22")
        rrect(g, x, 0, w, h, d.bg, 14)
        cx = x + 42
        if d.play then
            ic = g.createChild("Poster")
            ic.uri = "libpkg:/images/icons/play.png"
            ic.blendColor = d.tc
            ic.width = 26
            ic.height = 26
            ic.translation = [cx, (h - 26) / 2]
            cx = cx + iconW
        end if
        l.color = d.tc
        l.height = h
        l.vertAlign = "center"
        l.translation = [cx, 0]
        g.appendChild(l)
        x = x + w + 18
    end for
end sub

sub onRotate()
    if m.zone <> "nav" or m.stack.Count() > 0 then return
    n = m.data.destaques.Count()
    if n < 2 then return
    m.heroIdx = (m.heroIdx + 1) mod n
    setHero(m.data.destaques[m.heroIdx])
    layoutHero()
end sub

' no modo fileiras: o título em foco no destaque (detalhes chegam um instante depois)
sub heroForItem(it as object)
    if it.t = "c" then
        setHero(it)
        return
    end if
    k = it.t + ":" + it.id
    if m.infos[k] <> invalid then
        setHero(m.infos[k])
        return
    end if
    d = { t: it.t, nome: it.nome, capa: it.capa, fundo: "", sinopse: "" }
    if m.hero <> invalid and m.hero.fundo <> invalid then d.fundo = m.hero.fundo ' a imagem anterior fica até chegar a nova
    setHero(d)
    m.focusSeq = m.focusSeq + 1
    m.top.findNode("focusTimer").control = "stop"
    m.top.findNode("focusTimer").control = "start"
end sub

sub onFocusTimer()
    it = currentItem()
    if it = invalid or it.t = "c" then return
    api("foco", "/vod/info?t=" + it.t + "&id=" + it.id, "onFocusInfo")
    m.focusKey = it.t + ":" + it.id
end sub

sub onFocusInfo(ev as object)
    m.tasks.Delete("foco")
    res = ev.getData()
    if not res.ok or res.data.id = invalid then return
    d = res.data
    k = d.t + ":" + d.id
    ' pode vir a outra versão (dublado/legendado): vale pelo id pedido
    if d.pedido <> invalid then k = d.t + ":" + d.pedido
    m.infos[k] = d
    if m.zone <> "rows" then return
    it = currentItem()
    if it <> invalid and it.t + ":" + it.id = k then
        setHero(d)
        layoutHero()
    end if
end sub

' ---------- fileiras ----------

' duas fileiras visíveis, cada uma com um conjunto fixo de cartões que só troca de conteúdo
sub buildRows()
    g = m.top.findNode("rows")
    m.slots = []
    for s = 0 to 1
        slot = g.createChild("Group")
        t = slot.createChild("Label")
        t.font = m.fRow
        t.color = "0xF2F2F4FF"
        cards = []
        cg = slot.createChild("Group")
        cg.translation = [0, 56]
        for i = 0 to 9
            cards.Push(createCard(cg))
        end for
        m.slots.Push({ g: slot, title: t, cards: cards })
    end for
end sub

function createCard(parent as object) as object
    c = {}
    c.g = parent.createChild("Group")
    ' foco: anel azul com respiro, o mesmo dos botões (opção P1 de design/plasma-cartoes.html)
    c.ring = c.g.createChild("Nove")
    c.ring.nome = "foco22"
    c.ring.blendColor = "0x0A84FFFF"
    c.bg = rrect(c.g, 0, 0, 10, 10, "0x232327FF", 12)
    c.img = c.g.createChild("Poster")
    c.img.loadDisplayMode = "scaleToZoom"
    c.logo = c.g.createChild("PlasmaLogo") ' canal: logo sobre o fundo claro do cartão, ou monograma
    c.logo.cartao = false
    c.logo.visible = false
    ' Continuar assistindo: escurece a imagem toda um pouco, além do degradê embaixo
    c.dim = c.g.createChild("Rectangle")
    c.dim.color = "0x00000066"
    c.dim.visible = false
    c.shade = c.g.createChild("Poster")
    c.shade.uri = "libpkg:/images/ui/grad_bottom.png"
    c.shade.blendColor = "0x000000FF"
    c.shade2 = c.g.createChild("Poster")
    c.shade2.uri = "libpkg:/images/ui/grad_bottom.png"
    c.shade2.blendColor = "0x000000FF"
    c.shade2.visible = false
    c.name = c.g.createChild("Label")
    c.name.font = m.fName
    c.name.color = "0xF2F2F4FF"
    c.name.wrap = true
    c.name.maxLines = 2
    c.sub = c.g.createChild("Label")
    c.sub.font = m.fSmall
    c.sub.color = "0xD4D4DAFF"
    ' progresso: barra fina arredondada dentro da imagem (C1)
    c.progBg = c.g.createChild("Nove")
    c.progBg.nome = "traco"
    c.progBg.blendColor = "0xFFFFFF4D"
    c.prog = c.g.createChild("Nove")
    c.prog.nome = "traco"
    c.prog.blendColor = "0x0A84FFFF"
    ' cantos na cor do fundo por cima da foto: deixa a capa arredondada como a borda de foco
    c.mask = c.g.createChild("Nove")
    c.mask.nome = "cantos15"
    c.mask.blendColor = "0x0B0B0CFF"
    ' textos embaixo do cartão (Continuar assistindo e canais): nome e detalhe
    c.baixo = c.g.createChild("Group")
    c.dot = c.baixo.createChild("Poster")
    c.dot.uri = "libpkg:/images/ui/ponto.png"
    c.dot.blendColor = "0xFF3B30FF"
    c.dot.width = 12
    c.dot.height = 12
    c.b1 = c.baixo.createChild("Label")
    c.b1.font = m.fName
    c.b1.color = "0xF2F2F4FF"
    c.b1.maxLines = 1
    c.b2 = c.baixo.createChild("Label")
    if m.fInfo = invalid then m.fInfo = mkFont(false, 20)
    c.b2.font = m.fInfo
    c.b2.color = "0x9A9AA4FF"
    c.b2.maxLines = 1
    c.live = c.g.createChild("Group")
    rrect(c.live, 0, 0, 112, 30, "0xFF3B30FF", 6) ' ao vivo segue vermelho
    ll = c.live.createChild("Label")
    ll.font = m.fSmall
    ll.text = "AO VIVO"
    ll.color = "0xFFFFFFFF"
    ll.width = 112
    ll.height = 30
    ll.horizAlign = "center"
    ll.vertAlign = "center"
    ' Continuar assistindo: selo do episódio no canto (T1:E3)
    c.ep = c.g.createChild("Group")
    c.epBg = rrect(c.ep, 0, 0, 60, 30, "0x000000B3", 8)
    c.epTx = c.ep.createChild("Label")
    if m.fSelo = invalid then m.fSelo = mkFont(true, 17)
    c.epTx.font = m.fSelo
    c.epTx.color = "0xFFFFFFFF"
    c.epTx.height = 30
    c.epTx.vertAlign = "center"
    ' título que só existe legendado
    c.leg = c.g.createChild("Group")
    rrect(c.leg, 0, 0, 60, 30, "0x000000C0", 6)
    lg = c.leg.createChild("Label")
    lg.font = m.fSmall
    lg.text = "LEG"
    lg.color = "0xFFFFFFFF"
    lg.width = 60
    lg.height = 30
    lg.horizAlign = "center"
    lg.vertAlign = "center"
    return c
end function

' todos do mesmo tamanho; o em foco fica 6% maior, crescendo a partir do centro
function cardSize(tipo as string, foc as boolean) as object
    if tipo = "capa" then
        w = 196
        h = 294
    else if tipo = "largo" then
        w = 400
        h = 225
    else
        w = 300
        h = 170
    end if
    if foc then return [Int(w * 1.06 + 0.5), Int(h * 1.06 + 0.5)]
    return [w, h]
end function


' altura dos textos embaixo do cartão (0 nos pôsteres)
function alturaBaixo(tipo as string) as integer
    if tipo = "capa" or tipo = "largo" then return 0
    return 76
end function

sub setCard(c as object, it as object, tipo as string, w as integer, h as integer, foc as boolean, dx = 0 as integer, dy = 0 as integer)
    c.g.visible = true
    c.ring.visible = foc
    ' 4 px de respiro + 4 px de anel; px() alinha em 720p (ver utils)
    c.ring.translation = [px(-8), px(-8)]
    c.ring.width = px(w + 8) - px(-8)
    c.ring.height = px(h + 8) - px(-8)
    ' textos embaixo: na mesma linha dos outros cartões, mesmo com este crescido
    c.baixo.visible = tipo = "canal"
    c.ep.visible = false
    c.name.font = m.fName
    c.name.vertAlign = "top"
    c.name.height = 0
    c.baixo.translation = [dx, h - dy + 16]
    c.dot.visible = tipo = "canal"
    if foc then c.b1.color = "0xF2F2F4FF" else c.b1.color = "0xC9C9CFFF"
    c.bg.width = px(w)
    c.bg.height = px(h)
    c.img.width = px(w)
    c.img.height = px(h)
    c.img.translation = [0, 0]
    c.mask.width = px(w)
    c.mask.height = px(h)
    c.live.visible = false
    c.leg.visible = tipo = "capa" and it.leg = true
    c.leg.translation = [10, 10]
    c.shade.visible = false
    c.shade2.visible = false
    c.dim.visible = false
    if tipo <> "canal" then c.logo.visible = false
    c.sub.visible = false
    c.progBg.visible = false
    c.prog.visible = false
    uri = ""
    nome = cleanText(it.nome)
    if tipo = "canal" then
        ' fundo da categoria e o logo num quadrado no meio; embaixo número, nome e categoria (C5 de
        ' design/plasma-canais-categoria.html, com o logo quadrado)
        cat = safeStr(it.cat)
        if cat = "" then cat = "geral"
        uri = "libpkg:/images/canais/" + cat + ".jpg"
        c.bg.blendColor = "0x16181BFF"
        t = Int(h * 0.74)
        c.logo.visible = true
        c.logo.quadrado = true
        c.logo.largura = t
        c.logo.altura = t
        c.logo.translation = [Int((w - t) / 2), Int((h - t) / 2)]
        c.logo.canal = it
        c.name.text = ""
        c.dot.visible = false
        c.b1.translation = [0, 0]
        c.b1.width = 300
        c.b1.text = safeStr(it.num) + "  " + nome
        if m.fCat = invalid then m.fCat = mkFont(true, 17)
        c.b2.font = m.fCat
        c.b2.text = UCase(safeStr(it.catNome))
        c.b2.color = corCategoria(cat)
        c.b2.translation = [0, 38]
        c.b2.width = 300
    else if tipo = "largo" then
        uri = safeStr(it.img)
        if uri = "" then uri = safeStr(it.capa)
        ' opção C de design/plasma-continuar.html: nome em Space Grotesk sobre degradê, episódio
        ' num selo no canto, quanto falta embaixo e a barra colada na base
        c.bg.blendColor = "0x232327FF"
        c.shade.visible = true
        c.shade.translation = [0, Int(h * 0.25)]
        c.shade.width = w
        c.shade.height = h - Int(h * 0.25)
        c.shade.opacity = 1
        ' segundo degradê só na metade de baixo: o nome não briga com o texto da arte
        c.shade2.visible = true
        c.shade2.translation = [0, Int(h * 0.5)]
        c.shade2.width = w
        c.shade2.height = h - Int(h * 0.5)
        c.dim.visible = true
        c.dim.width = w
        c.dim.height = h
        if m.fCont = invalid then m.fCont = fonteTitulo(28)
        c.name.font = m.fCont
        c.name.text = nome
        c.name.maxLines = 2
        c.name.lineSpacing = -4
        c.name.width = w - 36
        c.name.height = 80
        c.name.vertAlign = "bottom"
        c.name.translation = [18, h - 44 - 80]
        if safeStr(it.sub) <> "" then
            c.ep.visible = true
            c.epTx.text = it.sub
            c.epTx.width = 0
            ew = Int(c.epTx.boundingRect().width) + 20
            c.epTx.width = ew
            c.epTx.horizAlign = "center"
            c.epBg.width = ew
            c.ep.translation = [14, 14]
        end if
        if it.falta <> invalid and it.falta >= 60 then
            if m.fFalta = invalid then m.fFalta = mkFont(false, 18)
            c.sub.visible = true
            c.sub.font = m.fFalta
            c.sub.text = LCase(textoFalta(it.falta))
            c.sub.color = "0xD4D4DAFF"
            c.sub.horizAlign = "left"
            c.sub.width = w - 36
            c.sub.translation = [18, h - 38]
        end if
        p = 0
        if it.prog <> invalid then p = it.prog
        c.progBg.visible = true
        c.progBg.translation = [0, px(h) - 6]
        c.progBg.width = px(w)
        c.progBg.height = 6
        c.prog.visible = p > 0
        c.prog.translation = [0, px(h) - 6]
        pw = Int(w * p / 100)
        if pw < 6 then pw = 6
        c.prog.width = pw
        c.prog.height = 6
    else
        uri = safeStr(it.capa)
        c.bg.blendColor = "0x232327FF"
        ' sem capa: o nome no cartão
        c.name.maxLines = 3
        c.name.width = w - 28
        c.name.translation = [14, 20]
        if uri = "" then c.name.text = nome else c.name.text = ""
    end if
    c.img.loadDisplayMode = "scaleToZoom"
    if tipo <> "canal" then
        c.b2.color = "0x9A9AA4FF"
        c.b2.font = m.fInfo
    end if
    if c.img.uri <> uri then c.img.uri = uri
end sub

sub drawRows()
    fs = m.data.fileiras
    topo = m.zone <> "rows"
    for s = 0 to 1
        slot = m.slots[s]
        r = m.row + s
        if topo then r = s
        mostra = r < fs.Count() and (not topo or m.data.destaques.Count() = 0)
        slot.g.visible = mostra
        if mostra then
            f = fs[r]
            ' posição da fileira na tela
            if topo then
                y = 808
                if m.data.destaques.Count() = 0 then y = 170 + s * 430
            else
                y = 560
                if s = 1 then y = m.proxY
            end if
            slot.g.translation = [96, y]
            slot.title.text = f.titulo
            focRow = not topo and s = 0
            base = cardSize(f.tipo, false)
            m.proxY = y + 56 + base[1] + alturaBaixo(f.tipo) + 44
            x = 0
            start = m.offs[r]
            ' a fileira já andou: o cartão anterior aparece cortado na margem esquerda (como o
            ' da direita), mostrando que dá para voltar
            if start > 0 then
                start = start - 1
                x = -(base[0] + 20)
            end if
            for i = 0 to 9
                c = slot.cards[i]
                idx = start + i
                if idx < f.itens.Count() and x < 1830 then
                    foc = focRow and idx = m.cols[r]
                    sz = cardSize(f.tipo, foc)
                    dx = Int((sz[0] - base[0]) / 2)
                    dy = Int((sz[1] - base[1]) / 2)
                    ' posição na tela alinhada em 720p (px), descontando onde a fileira está;
                    ' antes do setCard, que mede as bordas a partir dela
                    c.g.translation = [px(96 + x - dx) - 96, px(y + 56 - dy) - y - 56]
                    setCard(c, f.itens[idx], f.tipo, sz[0], sz[1], foc, dx, dy)
                    x = x + base[0] + 20
                else
                    c.g.visible = false
                end if
            end for
        end if
    end for
    dica = m.top.findNode("dicaMenu")
    dica.visible = naContinuar()
    if dica.visible then
        w = 48 + Int(m.top.findNode("dicaTxt").boundingRect().width)
        dica.translation = [px(1824 - w), px(560)]
    end if
end sub

function currentItem() as dynamic
    if m.data = invalid or m.row >= m.data.fileiras.Count() then return invalid
    f = m.data.fileiras[m.row]
    if m.cols[m.row] >= f.itens.Count() then return invalid
    return f.itens[m.cols[m.row]]
end function

sub moveCol(delta as integer)
    f = m.data.fileiras[m.row]
    n = f.itens.Count()
    c = m.cols[m.row] + delta
    if c < 0 then c = 0
    if c > n - 1 then c = n - 1
    if c = m.cols[m.row] then return
    m.cols[m.row] = c
    ajustaOff(m.row)
    ' perto do fim: pede mais títulos da categoria
    if n - c < 12 and f.total > n and m.loadingMore[f.id] <> true then
        m.loadingMore[f.id] = true
        api("mais-" + f.id, "/vod/mais?fileira=" + f.id.EncodeUriComponent() + "&de=" + n.ToStr(), "onMais")
    end if
    focusChanged()
end sub

' quantos cartões cabem inteiros na tela (a partir de x = 96, com folga na direita)
function cabem(tipo as string) as integer
    w = cardSize(tipo, false)[0] + 20
    return Int((1920 - 96 - 60 + 20) / w)
end function

' mantém o foco dentro dos cartões visíveis: a fileira só anda quando ele chega na beirada
sub ajustaOff(r as integer)
    f = m.data.fileiras[r]
    n = cabem(f.tipo)
    if m.cols[r] < m.offs[r] then m.offs[r] = m.cols[r]
    if m.cols[r] > m.offs[r] + n - 1 then m.offs[r] = m.cols[r] - n + 1
    if m.offs[r] < 0 then m.offs[r] = 0
end sub

sub onMais(ev as object)
    t = ev.getRoSGNode()
    m.tasks.Delete(t.tag)
    res = ev.getData()
    fid = Mid(t.tag, 6)
    m.loadingMore[fid] = false
    if not res.ok then return
    for each f in m.data.fileiras
        if f.id = fid then f.itens.Append(res.data.itens)
    end for
end sub

sub focusChanged()
    it = currentItem()
    if it <> invalid then heroForItem(it)
    layoutHero()
    drawRows()
end sub

' ---------- ações ----------

sub enterRows()
    if m.data.fileiras.Count() = 0 then return
    m.zone = "rows"
    render()
end sub

sub goTop()
    m.zone = "nav"
    if m.data.destaques.Count() = 0 then
        drawNav()
        m.top.findNode("nav").visible = true
        return
    end if
    m.row = 0
    render()
end sub

' Início, Filmes e Séries abrem só de passar o foco; Ao vivo e a busca continuam no OK
sub agendarNav()
    t = m.top.findNode("navTimer")
    t.control = "stop"
    id = m.navDefs[m.navSel].id
    if id = "inicio" or id = "filmes" or id = "series" then
        ' já guardada: troca na hora; senão espera um instante (pode estar só passando)
        if m.secCache[id] <> invalid then loadSection(id) else t.control = "start"
    end if
end sub

sub onNavTimer()
    if m.zone <> "nav" or m.stack.Count() > 0 then return
    id = m.navDefs[m.navSel].id
    if (id = "inicio" or id = "filmes" or id = "series") and id <> m.sec then loadSection(id)
end sub

sub activateNav()
    id = m.navDefs[m.navSel].id
    if id = "live" then
        openLive("")
    else if id = "busca" then
        openSearch()
    else if id <> m.sec then
        loadSection(id)
    end if
end sub

sub heroAction()
    d = m.hero
    if d = invalid then return
    if m.heroBtn = 0 and d.t = "f" and d.url <> invalid then
        sb = safeStr(d.ano)
        if safeStr(d.dur) <> "" then sb = sb + "  ·  " + d.dur
        play({ url: d.url, onde: d.pos, titulo: d.nome, t: "f", id: d.id, nome: d.nome, sub: sb, sinopse: safeStr(d.sinopse) })
    else
        openDetail({ t: d.t, id: d.id, nome: d.nome })
    end if
end sub

sub openItem()
    it = currentItem()
    if it = invalid then return
    if it.t = "c" then
        openLive(it.id)
    else
        openDetail(it)
    end if
end sub

' ---------- menu do cartão (Continuar assistindo) ----------

function naContinuar() as boolean
    if m.data = invalid or m.zone <> "rows" or m.row >= m.data.fileiras.Count() then return false
    return m.data.fileiras[m.row].id = "continuar"
end function

sub pararSegurar()
    m.segurando = false
    m.top.findNode("segurarTimer").control = "stop"
end sub

sub onSegurou()
    if not m.segurando then return
    m.segurando = false
    it = currentItem()
    if m.stack.Count() > 0 or it = invalid or not naContinuar() then return
    m.menuItem = it
    m.menuSel = 0
    drawMenuCartao()
end sub

sub fecharMenu()
    m.menuItem = invalid
    m.top.findNode("menuCartao").visible = false
end sub

function menuDefs() as object
    tocar = "Continuar"
    if safeStr(m.menuItem.sub) <> "" then
        ' episódio já no fim: o que toca é o seguinte
        if m.menuItem.prog >= 92 then tocar = "Próximo episódio" else tocar = tocar + " " + m.menuItem.sub
    end if
    return [{ id: "play", label: tocar, icon: "play" }, { id: "detalhes", label: "Detalhes", icon: "info" }, { id: "remover", label: "Remover da fileira", icon: "x" }]
end function

' ao lado do cartão em foco; no fim da tela abre para a esquerda dele
sub drawMenuCartao()
    g = m.top.findNode("menuCartao")
    g.removeChildrenIndex(g.getChildCount(), 0)
    if m.fMenuCartao = invalid then m.fMenuCartao = mkFont(true, 27)
    w = 526
    h = 250
    base = cardSize("largo", false)
    foco = cardSize("largo", true)
    sobra = Int((foco[0] - base[0]) / 2)
    cx = 96 + (m.cols[m.row] - m.offs[m.row]) * (base[0] + 20)
    x = cx + base[0] + sobra + 20
    if x + w > 1824 then x = cx - sobra - 20 - w
    y = 560 + 56 + Int((base[1] - h) / 2)
    g.translation = [px(x), px(y)]
    rrect(g, 0, 0, w, h, "0x3A3A42FF", 14)
    rrect(g, 2, 2, w - 4, h - 4, "0x17171AFF", 12)
    defs = menuDefs()
    for i = 0 to defs.Count() - 1
        iy = 11 + i * 76
        cor = "0xF2F2F4FF"
        if i = m.menuSel then
            rrect(g, 11, iy, w - 22, 76, "0xF2F2F4FF", 8)
            cor = "0x111111FF"
        end if
        ic = g.createChild("Poster")
        ic.uri = "libpkg:/images/icons/" + defs[i].icon + ".png"
        ic.blendColor = cor
        ic.width = 30
        ic.height = 30
        ic.translation = [34, iy + 23]
        l = g.createChild("Label")
        l.font = m.fMenuCartao
        l.text = defs[i].label
        l.color = cor
        l.height = 76
        l.vertAlign = "center"
        l.translation = [84, iy]
    end for
    g.visible = true
end sub

sub teclaMenu(key as string)
    if key = "up" and m.menuSel > 0 then
        m.menuSel = m.menuSel - 1
        drawMenuCartao()
    else if key = "down" and m.menuSel < menuDefs().Count() - 1 then
        m.menuSel = m.menuSel + 1
        drawMenuCartao()
    else if key = "back" then
        fecharMenu()
    else if key = "OK" then
        id = menuDefs()[m.menuSel].id
        it = m.menuItem
        fecharMenu()
        if id = "remover" then removerContinuar(it) else openDetail(it, id = "play")
    end if
end sub

' some na hora da fileira em todas as seções guardadas; o motor grava em seguida
sub removerContinuar(it as object)
    for each sec in m.secCache
        fs = m.secCache[sec].data.fileiras
        for r = fs.Count() - 1 to 0 step -1
            if fs[r].id = "continuar" then
                for i = fs[r].itens.Count() - 1 to 0 step -1
                    x = fs[r].itens[i]
                    if x.t = it.t and x.id = it.id then fs[r].itens.Delete(i)
                end for
                fs[r].total = fs[r].itens.Count()
                if fs[r].total = 0 then
                    fs.Delete(r)
                    if sec = m.sec then
                        m.cols.Delete(r)
                        m.offs.Delete(r)
                    end if
                end if
            end if
        end for
    end for
    api("tirar", "/vod/tirar?t=" + it.t + "&id=" + it.id, "onTirou")
    n = m.data.fileiras.Count()
    if n = 0 then
        m.row = 0
        m.zone = "nav"
    else
        if m.row > n - 1 then m.row = n - 1
        ult = m.data.fileiras[m.row].itens.Count() - 1
        if m.cols[m.row] > ult then m.cols[m.row] = ult
        ' sem buraco no fim: a fileira anda de volta quando sobra espaço
        maxOff = ult + 1 - cabem(m.data.fileiras[m.row].tipo)
        if maxOff < 0 then maxOff = 0
        if m.offs[m.row] > maxOff then m.offs[m.row] = maxOff
        ajustaOff(m.row)
    end if
    render()
end sub

' pede a seção de novo: confirma o que foi gravado (se falhou, o título reaparece) e traz o
' próximo título quando há mais de 20
sub onTirou()
    m.tasks.Delete("tirar")
    if m.stack.Count() = 0 and m.loadingSec = m.sec then loadSection(m.sec)
end sub

' ---------- telas por cima ----------

sub push(node as object)
    m.top.findNode("rotateTimer").control = "stop"
    m.top.appendChild(node)
    m.stack.Push(node)
    if node.hasField("sair") then node.observeField("sair", "onSair") ' Voltar dos avisos de erro
    node.setFocus(true)
end sub

sub pop()
    if m.stack.Count() = 0 then return
    node = m.stack.Pop()
    m.top.removeChild(node)
    if m.stack.Count() > 0 then
        top = m.stack.Peek()
        top.setFocus(true)
        if top.hasField("refresh") then top.refresh = true
    else
        m.top.setFocus(true)
        loadSection(m.sec) ' o progresso e a Minha lista podem ter mudado
    end if
end sub

sub openLive(id as string)
    if id <> "" then
        m.reg.Write("canal", id)
        m.reg.Flush()
    end if
    push(CreateObject("roSGNode", "PlasmaScreen"))
end sub

sub openDetail(it as object, tocar = false as boolean)
    d = CreateObject("roSGNode", "PlasmaDetail")
    d.observeField("play", "onDetailPlay")
    d.observeField("abrir", "onDetailAbrir")
    d.tocar = tocar
    d.item = { t: it.t, id: it.id, nome: safeStr(it.nome) }
    push(d)
end sub

' um Parecido escolhido nos detalhes abre os detalhes dele por cima
sub onDetailAbrir(ev as object)
    openDetail(ev.getData())
end sub

sub onDetailPlay(ev as object)
    play(ev.getData())
end sub

sub play(item as object)
    p = CreateObject("roSGNode", "PlasmaPlayer")
    p.observeField("fechado", "onPlayerClosed")
    push(p)
    p.item = item
end sub

sub onSair()
    pop()
end sub

sub onPlayerClosed()
    pop()
end sub

sub openSearch()
    s = CreateObject("roSGNode", "PlasmaSearch")
    s.observeField("escolhidoCanal", "onSearchCanal")
    s.observeField("escolhidoVod", "onSearchVod")
    s.observeField("fechar", "onSearchClose")
    push(s)
    s.modo = "tudo"
end sub

sub onSearchCanal(ev as object)
    id = ev.getData()
    pop()
    openLive(id)
end sub

sub onSearchVod(ev as object)
    it = ev.getData()
    pop()
    openDetail(it)
end sub

sub onSearchClose()
    pop()
end sub

' ---------- teclas ----------

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then
        ' soltou o OK antes do menu abrir: toque curto, abre os detalhes
        if key = "OK" and m.segurando then
            pararSegurar()
            if m.stack.Count() = 0 and naContinuar() then openItem()
            return true
        end if
        return false
    end if
    if m.segurando then pararSegurar()
    if m.menuItem <> invalid and m.stack.Count() = 0 then
        teclaMenu(key)
        return true
    end if
    if key = "options" and m.stack.Count() = 0 then return false ' o * abre as Configurações do Cabral Hub
    if m.stack.Count() > 0 then
        ' a tela de cima não usou a tecla: voltar fecha essa tela
        if key = "back" then pop()
        return true
    end if
    av = m.top.findNode("aviso")
    if av.visible then
        if key = "back" then return false
        if av.callFunc("tecla", key) = "tentar" then
            hideMsg()
            m.prePend = invalid
            mostrarCarga()
            loadSection(m.sec)
        end if
        return true
    end if
    if m.data = invalid then return false

    if m.zone = "nav" then
        n = m.navDefs.Count()
        if key = "left" and m.navSel > 0 then
            m.navSel = m.navSel - 1
            drawNav()
            agendarNav()
        else if key = "right" and m.navSel < n - 1 then
            m.navSel = m.navSel + 1
            drawNav()
            agendarNav()
        else if key = "OK" then
            activateNav()
        else if key = "down" then
            if m.data.destaques.Count() > 0 then
                m.zone = "hero"
                m.heroBtn = 0
                drawNav()
                layoutHero()
            else
                enterRows()
            end if
        else if key = "back" then
            if m.sec <> "inicio" then
                m.navSel = 1
                drawNav()
                loadSection("inicio")
                return true
            end if
            return false ' fecha o Plasma
        end if
        return true
    end if

    if m.zone = "hero" then
        if key = "left" or key = "right" then
            m.heroBtn = 1 - m.heroBtn
            drawHeroButtons()
        else if key = "up" or key = "back" then
            m.zone = "nav"
            drawNav()
            layoutHero()
        else if key = "down" then
            enterRows()
        else if key = "OK" then
            heroAction()
        else if key = "play" then
            m.heroBtn = 0
            heroAction()
        end if
        return true
    end if

    ' fileiras
    if key = "left" then
        moveCol(-1)
    else if key = "right" then
        moveCol(1)
    else if key = "rewind" then
        moveCol(-6)
    else if key = "fastforward" then
        moveCol(6)
    else if key = "up" then
        if m.row > 0 then
            m.row = m.row - 1
            focusChanged()
        else if m.data.destaques.Count() > 0 then
            m.zone = "hero"
            render()
        else
            m.zone = "nav"
            drawNav()
            m.top.findNode("nav").visible = true
        end if
    else if key = "down" then
        if m.row < m.data.fileiras.Count() - 1 then
            m.row = m.row + 1
            focusChanged()
        end if
    else if key = "OK" and naContinuar() then
        ' decide ao soltar (toque curto) ou quando o tempo de segurar acaba (menu)
        m.segurando = true
        m.top.findNode("segurarTimer").control = "start"
    else if key = "OK" or key = "play" then
        openItem()
    else if key = "back" then
        goTop()
    end if
    return true
end function
