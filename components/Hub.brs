' Tela inicial do Cabral Hub: apps numa lista à esquerda e a prévia do app em foco à direita.
' Para adicionar um app novo: crie o componente e registre em appList().

function appList() as object
    return [
        {
            id: "plasma", name: "plasma", color: "0x0B0B0CFF",
            icon: "", wordmark: "", art: "libpkg:/images/apps/plasma-tile.png",
            marca: "libpkg:/images/apps/plasma-wordmark.png", marcaW: 204, sub: "TV ao vivo, filmes e séries",
            component: "PlasmaHome"
        }
    ]
end function

' Só o Plasma: o app abre direto nele e o voltar na tela inicial do Plasma fecha o app.
' Com false, abre o hub.
function soPlasma() as boolean
    return false
end function

sub init()
    m.home = m.top.findNode("home")
    m.hero = m.top.findNode("hero")
    m.current = invalid
    m.heroApp = "plasma"      ' o destaque segue o tile focado (o Plasma vem primeiro)
    m.heroData = {}        ' por app: { image, kicker, name, title, chips, fx, t }

    ' Plasma: lê as listas, testa os links e guarda o catálogo enquanto o app estiver aberto
    m.global.addField("plasmaMotor", "node", false)
    zuMigrarRegistro() ' antes do motor, que lê o registro
    motor = CreateObject("roSGNode", "PlasmaMotor")
    motor.control = "RUN"
    m.global.plasmaMotor = motor
    if soPlasma() then
        m.home.visible = false
        m.clockTimer = m.top.findNode("clockTimer")
        openApp("PlasmaHome", invalid)
        return
    end if

    m.lista = appList()
    m.sel = 0
    m.clockTimer = m.top.findNode("clockTimer")
    m.clockTimer.observeField("fire", "updateClock")
    m.clockTimer.control = "start"
    updateClock()

    m.hero.visible = false
    focusApps()
    onAppFocused()
end sub

sub updateClock()
    d = CreateObject("roDateTime")
    d.ToLocalTime()
    m.top.findNode("clock").text = pad2(d.GetHours()) + ":" + pad2(d.GetMinutes())
end sub

sub focusApps()
    drawLista()
    m.top.findNode("foco").setFocus(true)
    m.top.findNode("hint").hints = [{ key: "ok", label: "abrir" }, { key: "star", label: "configurações" }]
end sub

' apps em lista (V4): logo de cada um e uma linha embaixo; o em foco com fundo e contorno azul
sub drawLista()
    g = m.top.findNode("lista")
    g.removeChildrenIndex(g.getChildCount(), 0)
    if m.fSubApp = invalid then m.fSubApp = mkFont(false, 22)
    for i = 0 to m.lista.Count() - 1
        a = m.lista[i]
        y = i * 150
        if i = m.sel then
            rrect(g, -8, y - 8, 616, 140, "0x0A84FFFF", "foco22")
            rrect(g, 0, y, 600, 124, "0x1C1C20FF", 18)
        end if
        mk = g.createChild("Poster")
        mk.uri = a.marca
        mk.height = 44
        mk.width = a.marcaW ' na proporção da imagem, alinhado à esquerda
        mk.translation = [30, y + 22]
        l = g.createChild("Label")
        l.font = m.fSubApp
        l.text = a.sub
        if i = m.sel then l.color = "0xD0D0D6FF" else l.color = "0x8A8A94FF"
        l.translation = [32, y + 80]
    end for
end sub

' ---------- destaque ----------

sub renderHero()
    d = m.heroData[m.heroApp]
    if d = invalid then
        m.hero.visible = false
        return
    end if
    m.top.findNode("heroImg").uri = d.image
    ' montado de baixo para cima, terminando perto de 930
    y = 930
    meta = m.top.findNode("heroMeta")
    drawChips(meta, d.chips)
    if d.chips.Count() > 0 then
        y = y - 52
        meta.translation = [0, y]
    end if
    t = m.top.findNode("heroTitle")
    t.text = safeStr(d.title)
    if t.text <> "" then
        y = y - Int(t.boundingRect().height) - 10
        t.translation = [0, y]
    end if
    n = m.top.findNode("heroName")
    n.text = cleanText(d.name)
    y = y - Int(n.boundingRect().height) - 6
    n.translation = [0, y]
    k = m.top.findNode("heroKicker")
    k.text = d.kicker
    k.translation = [0, y - 34]
    m.hero.visible = true
end sub

sub onAppFocused()
    m.heroApp = m.lista[m.sel].id
    if m.heroApp = "plasma" then
        if m.heroData.plasma = invalid or nowSeconds() - m.heroData.plasma.t > 60 then loadPlasmaHero()
    end if
    renderHero()
end sub

' ---------- destaque do Plasma: o primeiro destaque do Início ----------

sub loadPlasmaHero()
    t = CreateObject("roSGNode", "PlasmaApi")
    t.path = "/vod/inicio"
    t.timeout = 60
    t.observeField("result", "onPlasmaHero")
    t.control = "RUN"
    m.plasmaTask = t
end sub

sub onPlasmaHero(ev as object)
    res = ev.getData()
    m.plasmaTask = invalid
    d = invalid
    if res.ok and res.data.destaques <> invalid and res.data.destaques.Count() > 0 then d = res.data.destaques[0]
    if d = invalid then
        m.heroData.plasma = { image: "", kicker: "PLASMA", name: "TV ao vivo, filmes e séries", fx: false, t: 0, chips: [], acao: "Abrir",
            title: "Abra o Plasma para ver o que está passando." }
        if m.heroApp = "plasma" then renderHero()
        return
    end if
    img = safeStr(d.fundo)
    if img = "" then img = safeStr(d.capa)
    tipo = "Filme"
    if d.t = "s" then tipo = "Série"
    partes = [tipo]
    if safeStr(d.nota) <> "" then partes.Push("Nota " + d.nota)
    if safeStr(d.ano) <> "" then partes.Push(d.ano)
    m.heroData.plasma = {
        image: img, fx: false, t: nowSeconds(), acao: "Abrir o Plasma",
        kicker: "NO PLASMA HOJE", name: safeStr(d.nome), title: partes.Join("  ·  "), chips: []
    }
    if m.heroApp = "plasma" then renderHero()
end sub

' ---------- navegação ----------

sub onAppSelected()
    openApp(m.lista[m.sel].component, invalid)
end sub

sub openApp(component as string, autoplay as dynamic)
    m.current = CreateObject("roSGNode", component)
    m.home.visible = false
    m.clockTimer.control = "stop"
    m.top.appendChild(m.current)
    if autoplay <> invalid then m.current.autoplay = autoplay
    m.current.setFocus(true)
end sub

sub closeApp()
    m.top.removeChild(m.current)
    m.current = invalid
    m.home.visible = true
    m.clockTimer.control = "start"
    updateClock()
    focusApps()
    if m.heroApp = "plasma" then loadPlasmaHero()
end sub

' ---------- configurações (C2 de design/cabral-hub.html), com o * ----------

sub abrirConfig()
    m.config = CreateObject("roSGNode", "Configuracoes")
    m.config.observeField("fechar", "fecharConfig")
    m.top.appendChild(m.config)
    m.config.setFocus(true)
end sub

sub fecharConfig()
    if m.config = invalid then return
    m.top.removeChild(m.config)
    m.config = invalid
    if m.current <> invalid then
        m.current.setFocus(true)
    else
        focusApps()
        loadPlasmaHero() ' listas ou conta podem ter mudado
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "options" and m.config = invalid then
        abrirConfig()
        return true
    end if
    if m.current <> invalid then
        if key = "back" and soPlasma() then return false ' a Roku fecha o app
        if key = "back" then
            closeApp()
            return true
        end if
        return false
    end if
    if key = "up" and m.sel > 0 then
        m.sel = m.sel - 1
        drawLista()
        onAppFocused()
        return true
    else if key = "down" and m.sel < m.lista.Count() - 1 then
        m.sel = m.sel + 1
        drawLista()
        onAppFocused()
        return true
    else if key = "OK" or key = "play" then
        onAppSelected()
        return true
    end if
    return false
end function
