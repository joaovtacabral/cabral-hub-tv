sub init()
    m.sel = 0
    m.fTitG = fonteSG(88)
    m.fTitP = fonteSG(52)
    m.fTxtG = mkFont(false, 30)
    m.fTxtP = mkFont(false, 28)
    m.fBtn = mkFont(true, 30)
    m.top.observeField("visible", "onVisivel")
    montar()
end sub

function fonteSG(size as integer) as object
    f = CreateObject("roSGNode", "Font")
    f.uri = "libpkg:/fonts/SpaceGrotesk-Bold.ttf"
    f.size = size
    return f
end function

sub onVisivel()
    if m.top.visible then
        m.sel = 0
        montar()
    else
        animar(false, false)
    end if
end sub

sub animar(todas as boolean, so0 as boolean)
    for i = 0 to 2
        a = m.top.findNode("p" + i.ToStr())
        liga = m.top.visible and (todas or (so0 and i = 0))
        if liga then
            a.control = "start"
        else
            a.control = "stop"
            m.top.findNode("c" + i.ToStr()).opacity = 1
        end if
    end for
end sub

' as três células: escala, onde fica o topo do corpo e quais estão acesas
sub celulas(k as float, topo as integer, acesas as object)
    w = Int(110 * k)
    h = Int(230 * k)
    passo = Int(60 * k)
    x0 = 960 - Int(55 * k) - passo
    nomes = ["r", "g", "b"]
    for i = 0 to 2
        c = m.top.findNode("c" + i.ToStr())
        c.width = w
        c.height = h
        c.translation = [x0 + i * passo, topo - Int(38 * k)]
        if acesas[i] then
            c.uri = "libpkg:/images/plasma/cel-" + nomes[i] + ".png"
            c.blendColor = "0xFFFFFFFF"
        else
            c.uri = "libpkg:/images/plasma/cel-off.png"
            c.blendColor = "0xFFFFFF1F"
        end if
    end for
end sub

sub montar()
    if m.fTitG = invalid then return
    modo = m.top.modo
    m.top.findNode("bg").visible = m.top.fundo
    br = m.top.findNode("brilho")
    kk = m.top.findNode("kick")
    t = m.top.findNode("tit")
    x = m.top.findNode("txt")
    b = m.top.findNode("btns")
    b.removeChildrenIndex(b.getChildCount(), 0)
    t.text = m.top.titulo
    x.text = m.top.texto
    if modo = "erro" then
        br.visible = true
        br.blendColor = m.top.cor
        celulas(1.0, 300, [true, false, false])
        kk.visible = m.top.etiqueta <> ""
        kk.text = UCase(m.top.etiqueta)
        kk.color = m.top.cor
        kk.translation = [0, 500]
        t.font = m.fTitG
        t.translation = [0, 536]
        x.font = m.fTxtG
        x.translation = [460, 668]
        y = 668
        if x.text <> "" then y = y + Int(x.boundingRect().height)
        b.translation = [0, y + 56]
        drawBtns()
        animar(false, false)
    else
        br.visible = false
        kk.visible = false
        t.font = m.fTitP
        x.font = m.fTxtP
        if modo = "carga" then
            celulas(0.82, 400, [true, true, true])
            t.translation = [0, 540]
            x.translation = [460, 612]
            animar(true, false)
        else
            celulas(0.82, 400, [true, false, false])
            t.translation = [0, 520]
            x.translation = [460, 592]
            animar(false, true)
        end if
    end if
end sub

' Tentar de novo branco, Voltar translúcido, foco com contorno azul; centralizados
sub drawBtns()
    g = m.top.findNode("btns")
    g.removeChildrenIndex(g.getChildCount(), 0)
    defs = ["Tentar de novo"]
    if m.top.voltar then defs.Push("Voltar")
    n = defs.Count()
    if m.sel > n - 1 then m.sel = n - 1
    ls = []
    ws = []
    total = 0
    for i = 0 to n - 1
        l = CreateObject("roSGNode", "Label")
        l.font = m.fBtn
        l.text = defs[i]
        w = Int(l.boundingRect().width) + 84
        ls.Push(l)
        ws.Push(w)
        total = total + w
    end for
    total = total + 18 * (n - 1)
    x = Int((1920 - total) / 2)
    h = 72
    for i = 0 to n - 1
        bg = "0xFFFFFF33"
        tc = "0xFFFFFFFF"
        if i = 0 then
            bg = "0xFFFFFFFF"
            tc = "0x0B0B0CFF"
        end if
        if i = m.sel then rrect(g, x - 8, -8, ws[i] + 16, h + 16, "0x0A84FFFF", "foco22")
        rrect(g, x, 0, ws[i], h, bg, 14)
        l = ls[i]
        l.color = tc
        l.width = ws[i]
        l.height = h
        l.horizAlign = "center"
        l.vertAlign = "center"
        l.translation = [x, 0]
        g.appendChild(l)
        x = x + ws[i] + 18
    end for
end sub

function tecla(key as dynamic) as string
    if m.top.modo <> "erro" then return ""
    if key = "back" then return "voltar"
    if key = "left" and m.sel > 0 then
        m.sel = 0
        drawBtns()
    else if key = "right" and m.sel < 1 and m.top.voltar then
        m.sel = 1
        drawBtns()
    else if key = "OK" then
        if m.sel = 0 then return "tentar"
        return "voltar"
    end if
    return ""
end function
