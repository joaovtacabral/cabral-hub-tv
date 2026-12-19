' Busca: teclado da Roku (voz e celular de graça) e resultados enquanto digita.
' Os nomes vêm do motor sem acento e em minúsculas; quem começa com o texto vem antes de quem só contém.

sub init()
    m.kb = m.top.findNode("kb")
    m.text = ""
    m.inResults = false
    m.res = []      ' resultados mostrados: { k: "c", i } ou { k: "v", it }
    m.canalRes = [] ' índices em canais
    m.resIdx = 0
    m.resTop = 0
    m.resLbl = ""
    m.chaves = []
    m.canais = []
    m.vod = []      ' filmes e séries que o motor achou
    m.tasks = {}
    m.vodSeq = 0
    m.top.findNode("vodTimer").observeField("fire", "onVodTimer")
    m.fNome = mkFont(true, 28)
    m.fNomeP = mkFont(true, 22)
    m.fSub = mkFont(true, 18)
    m.fRot = mkFont(true, 18)
    m.fNum = CreateObject("roSGNode", "Font")
    m.fNum.uri = "libpkg:/fonts/SpaceGrotesk-Bold.ttf"
    m.fNum.size = 22

    ' cores do teclado da Roku puxadas para a identidade
    pal = CreateObject("roSGNode", "RSGPalette")
    pal.colors = {
        PrimaryTextColor: "0xF2F2F4FF", SecondaryTextColor: "0x9A9AA4FF",
        InputFieldColor: "0x18181BFF", KeyboardColor: "0x1A1A1EFF",
        FocusColor: "0xFFFFFFFF", FocusItemColor: "0x0B0B0CFF",
        DialogBackgroundColor: "0x0B0B0CFF", DialogItemColor: "0xF2F2F4FF", DialogTextColor: "0xF2F2F4FF",
        DialogFocusColor: "0xFFFFFFFF", DialogFocusItemColor: "0x0B0B0CFF", DialogSecondaryTextColor: "0x9A9AA4FF",
        DialogSecondaryItemColor: "0x9A9AA4FF", DialogInputFieldColor: "0x18181BFF", DialogKeyboardColor: "0x1A1A1EFF",
        DialogFootprintColor: "0x0A84FFFF"
    }
    m.kb.palette = pal
    tb = m.kb.textEditBox
    if tb <> invalid then
        tb.hintText = "Nome do canal"
        tb.voiceEnabled = true
    end if
    m.kb.observeField("text", "onTexto")
    m.top.observeField("focusedChild", "onFoco")

    ' resultados começam depois do teclado, seja qual for o tamanho dele
    kbW = m.kb.boundingRect().width
    if kbW < 200 then kbW = 760
    m.rx = 96 + Int(kbW) + 80
    m.rw = 1824 - m.rx
    m.top.findNode("rows").translation = [m.rx, 190]
    m.top.findNode("empty").translation = [m.rx, 190]
    m.top.findNode("empty").width = m.rw
    hints()
end sub

' quem abre a busca dá o foco ao componente; ele passa para o teclado
sub onFoco()
    if m.top.hasFocus() and not m.inResults then m.kb.setFocus(true)
end sub

sub onTexto()
    m.text = m.kb.text
    buscar()
end sub

' menu do início: canais e filmes/séries vêm do motor
sub onModo()
    if m.top.modo <> "tudo" then return
    tb = m.kb.textEditBox
    if tb <> invalid then tb.hintText = "Canal, filme ou série"
    m.top.findNode("empty").text = "Digite ou fale o nome. Aparecem canais ao vivo, filmes e séries enquanto você digita."
    api("canais", "/canais", "onCanaisPc")
end sub

sub api(tag as string, path as string, callback as string)
    t = CreateObject("roSGNode", "PlasmaApi")
    t.tag = tag
    t.path = path
    t.timeout = 20
    t.observeField("result", callback)
    t.control = "RUN"
    m.tasks[tag] = t
end sub

sub onCanaisPc(ev as object)
    m.tasks.Delete("canais")
    res = ev.getData()
    if res.ok then m.top.canais = res.data.canais
end sub

sub onVodTimer()
    q = LCase(m.text).Trim()
    m.vodSeq = m.vodSeq + 1
    if Len(q) < 2 then return
    api("vod" + m.vodSeq.ToStr(), "/vod/buscar?q=" + q.EncodeUriComponent(), "onVod")
end sub

sub onVod(ev as object)
    t = ev.getRoSGNode()
    m.tasks.Delete(t.tag)
    res = ev.getData()
    if t.tag <> "vod" + m.vodSeq.ToStr() or not res.ok then return ' resposta de um texto antigo
    m.vod = res.data.itens
    montar()
end sub

sub onCanais()
    m.canais = m.top.canais ' cópia única: ler o campo copia a lista inteira toda vez
    m.chaves = []
    for each c in m.canais
        ' adultos não aparecem na busca (chave vazia nunca casa; a posição na lista se mantém)
        if c.cat = "adultos" then
            m.chaves.Push("")
        else
            m.chaves.Push(safeStr(c.busca)) ' o motor já manda sem acento: tirar aqui estoura o tempo da Roku
        end if
    end for
    buscar()
end sub


sub hints()
    if m.inResults then
        h = [{ key: "left", label: "escolher" }, { key: "ok", label: "abrir" }, { key: "back", label: "teclado" }]
    else
        h = [{ key: "ok", label: "digitar" }, { key: "right", label: "resultados" }, { key: "back", label: "voltar" }]
    end if
    hb = m.top.findNode("hint")
    hb.hints = h
    hb.translation = [Int((1920 - hb.boundingRect().width) / 2), 1004]
end sub

' tira acento do que veio do teclado da Roku (os nomes do motor já vêm sem)
function semAcento(t as string) as string
    de = ["á","à","â","ã","ä","é","è","ê","ë","í","ì","î","ï","ó","ò","ô","õ","ö","ú","ù","û","ü","ç","ñ"]
    pa = ["a","a","a","a","a","e","e","e","e","i","i","i","i","o","o","o","o","o","u","u","u","u","c","n"]
    for i = 0 to de.Count() - 1
        t = t.Replace(de[i], pa[i])
    end for
    return t
end function

' ---------- resultados ----------

sub buscar()
    q = semAcento(LCase(m.text).Trim())
    m.canalRes = []
    if q <> "" then
        comeca = []
        contem = []
        for i = 0 to m.chaves.Count() - 1
            p = Instr(1, m.chaves[i], q)
            if p = 1 then
                comeca.Push(i)
            else if p > 1 then
                contem.Push(i)
            end if
        end for
        m.canalRes = comeca
        m.canalRes.Append(contem)
    end if
    if m.top.modo = "tudo" then
        if Len(q) < 2 then m.vod = []
        m.top.findNode("vodTimer").control = "stop"
        m.top.findNode("vodTimer").control = "start"
    end if
    m.resIdx = 0
    zerarFoco()
    montar()
end sub

' resultados: canais primeiro, depois filmes e séries. Cada um é { k: "c", i } ou { k: "v", it }
sub montar()
    q = LCase(m.text).Trim()
    m.res = []
    for each i in m.canalRes
        m.res.Push({ k: "c", i: i })
    end for
    if q <> "" then
        for each it in m.vod
            m.res.Push({ k: "v", it: it })
        end for
    end if
    if m.resIdx >= m.res.Count() then m.resIdx = 0
    if m.resIdx = 0 then m.resTop = 0
    if m.res.Count() = 0 and m.inResults then irTeclado()
    m.top.findNode("empty").visible = q = ""
    lbl = ""
    cnt = ""
    nc = m.canalRes.Count()
    nv = m.vod.Count()
    if q <> "" then
        if m.res.Count() = 0 then
            lbl = "NADA COM ESSE NOME"
            if m.top.modo <> "tudo" then lbl = "NENHUM CANAL COM ESSE NOME"
        else
            lbl = "RESULTADOS"
            partes = []
            if nc = 1 then partes.Push("1 canal")
            if nc > 1 then partes.Push(nc.ToStr() + " canais")
            if nv = 1 then partes.Push("1 título")
            if nv > 1 then partes.Push(nv.ToStr() + " títulos")
            cnt = partes.Join(" · ")
        end if
    end if
    m.resLbl = lbl
    m.top.findNode("count").text = cnt
    drawResults()
end sub

' S2 de design/plasma-busca.html: canais numa fileira de cartões (fundo da categoria e logo),
' filmes e séries numa fileira de capas. No guia (só canais) os cartões viram uma grade.
' Foco: m.sec ("c" ou "v") e m.ci / m.vi; as fileiras só andam quando o foco chega na ponta.
sub drawResults()
    g = m.top.findNode("rows")
    g.removeChildrenIndex(g.getChildCount(), 0)
    nc = m.canalRes.Count()
    nv = m.res.Count() - nc
    if nc + nv = 0 then
        if m.resLbl <> "" then rotulo(g, m.resLbl, "", 0)
        return
    end if
    if m.ci = invalid then zerarFoco()
    CW = 300
    CH = 170
    PW = 196
    PH = 294
    GAP = 24
    cabeC = Int((m.rw + GAP) / (CW + GAP))
    cabeV = Int((m.rw + 20) / (PW + 20))
    y = 0
    if nc > 0 then
        rotulo(g, "CANAIS", nc.ToStr(), y)
        y = y + 44
        if m.top.modo = "tudo" then
            m.cOff = ajustaOff(m.cOff, m.ci, cabeC, nc)
            for k = 0 to cabeC - 1
                i = m.cOff + k
                if i >= nc then exit for
                cartaoCanal(g, m.canais[m.canalRes[i]], k * (CW + GAP), y, CW, CH, m.inResults and m.sec = "c" and m.ci = i)
            end for
            y = y + CH + 60 + 30
        else
            ' grade: 3 linhas visíveis, rola de linha em linha
            lin = Int(m.ci / cabeC)
            if m.gTopo = invalid then m.gTopo = 0
            if lin < m.gTopo then m.gTopo = lin
            if lin > m.gTopo + 2 then m.gTopo = lin - 2
            for k = 0 to cabeC * 3 - 1
                i = m.gTopo * cabeC + k
                if i >= nc then exit for
                cartaoCanal(g, m.canais[m.canalRes[i]], (k mod cabeC) * (CW + GAP), y + Int(k / cabeC) * (CH + 76), CW, CH, m.inResults and m.ci = i)
            end for
        end if
    end if
    if nv > 0 then
        rotulo(g, "FILMES E SÉRIES", nv.ToStr(), y)
        y = y + 44
        m.vOff = ajustaOff(m.vOff, m.vi, cabeV, nv)
        for k = 0 to cabeV - 1
            i = m.vOff + k
            if i >= nv then exit for
            capa(g, m.res[nc + i].it, k * (PW + 20), y, PW, PH, m.inResults and m.sec = "v" and m.vi = i)
        end for
    end if
end sub

sub zerarFoco()
    m.ci = 0
    m.vi = 0
    m.cOff = 0
    m.vOff = 0
    m.gTopo = 0
    m.sec = "c"
    if m.canalRes.Count() = 0 then m.sec = "v"
end sub

' a fileira só anda quando o foco passa da ponta (como no início)
function ajustaOff(off as integer, idx as integer, cabe as integer, n as integer) as integer
    if idx < off then off = idx
    if idx > off + cabe - 1 then off = idx - cabe + 1
    if off > n - cabe then off = n - cabe
    if off < 0 then off = 0
    return off
end function

sub cartaoCanal(g as object, c as object, x as integer, y as integer, w as integer, h as integer, foc as boolean)
    grp = g.createChild("Group")
    grp.translation = [x, y]
    if foc then anel(grp, w, h)
    bg = grp.createChild("Poster")
    bg.uri = "libpkg:/images/canais/" + safeStr(c.cat) + ".jpg"
    bg.width = w
    bg.height = h
    bg.loadDisplayMode = "scaleToZoom"
    mk = grp.createChild("Poster")
    mk.uri = "libpkg:/images/ui/cantos15.9.png"
    mk.blendColor = "0x0B0B0CFF"
    mk.width = w
    mk.height = h
    t = Int(h * 0.74)
    p = grp.createChild("PlasmaLogo")
    p.quadrado = true
    p.largura = t
    p.altura = t
    p.translation = [Int((w - t) / 2), Int((h - t) / 2)]
    p.canal = c
    n = grp.createChild("Label")
    n.font = m.fNum
    n.text = c.num.ToStr()
    n.color = corCategoria(safeStr(c.cat))
    n.translation = [2, h + 13]
    nw = Int(n.boundingRect().width) + 12
    lab(grp, cleanText(c.nome), 2 + nw, h + 15, w - nw - 2, m.fNomeP, "0xFFFFFFFF")
end sub

sub capa(g as object, v as object, x as integer, y as integer, w as integer, h as integer, foc as boolean)
    grp = g.createChild("Group")
    grp.translation = [x, y]
    if foc then anel(grp, w, h)
    rrect(grp, 0, 0, w, h, "0x1A1A1EFF", 14)
    p = grp.createChild("Poster")
    p.uri = safeStr(v.capa)
    p.width = w
    p.height = h
    p.loadDisplayMode = "scaleToZoom"
    mk = grp.createChild("Poster")
    mk.uri = "libpkg:/images/ui/cantos15.9.png"
    mk.blendColor = "0x0B0B0CFF"
    mk.width = w
    mk.height = h
    if foc then
        ' o nome do título em foco embaixo da capa
        lab(grp, cleanText(v.nome), 0, h + 14, w + 120, m.fNomeP, "0xFFFFFFFF")
        sub1 = safeStr(v.tipo)
        if safeStr(v.ano) <> "" then sub1 = sub1 + "  ·  " + v.ano
        lab(grp, sub1, 0, h + 48, w + 120, m.fSub, "0x9A9AA4FF")
    end if
end sub

sub anel(grp as object, w as integer, h as integer)
    r = grp.createChild("Poster")
    r.uri = "libpkg:/images/ui/foco22.9.png"
    r.blendColor = "0x0A84FFFF"
    r.translation = [-8, -8]
    r.width = w + 16
    r.height = h + 16
end sub

sub rotulo(g as object, t as string, n as string, y as integer)
    l = g.createChild("Label")
    l.font = m.fRot
    l.text = t
    l.color = "0x9A9AA4FF"
    l.translation = [10, y + 6]
    if n <> "" then
        w = l.boundingRect().width
        k = g.createChild("Label")
        k.font = l.font
        k.text = n
        k.color = "0x6E6E78FF"
        k.translation = [10 + w + 14, y + 6]
    end if
end sub

sub lab(parent as object, text as string, x as integer, y as integer, w as integer, font as object, color as string)
    l = parent.createChild("Label")
    l.font = font
    l.text = text
    l.width = w
    l.maxLines = 1
    l.translation = [x, y]
    l.color = color
end sub

sub irTeclado()
    m.inResults = false
    m.kb.setFocus(true)
    drawResults()
    hints()
end sub

' ---------- teclas ----------
' o teclado da Roku trata as próprias setas; aqui só chega o que ele não usa
' (direita na última coluna, voltar)

sub resTecla(key as string)
    nc = m.canalRes.Count()
    nv = m.res.Count() - nc
    grade = m.top.modo <> "tudo"
    cols = Int((m.rw + 24) / 324)
    if key = "back" then
        irTeclado()
        return
    end if
    if key = "OK" then
        if m.sec = "v" then
            it = m.res[nc + m.vi].it
            m.top.escolhidoVod = { t: it.t, id: it.id, nome: it.nome }
        else if m.top.modo = "tudo" then
            m.top.escolhidoCanal = m.canais[m.canalRes[m.ci]].id
        else
            m.top.escolhido = m.canalRes[m.ci]
        end if
        return
    end if
    if m.sec = "c" then
        if key = "left" then
            if grade then
                if m.ci mod cols = 0 then
                    irTeclado()
                    return
                end if
            else if m.ci = 0 then
                irTeclado()
                return
            end if
            m.ci = m.ci - 1
        else if key = "right" then
            if m.ci < nc - 1 and not (grade and m.ci mod cols = cols - 1) then m.ci = m.ci + 1
        else if key = "down" then
            if grade then
                if m.ci + cols < nc then m.ci = m.ci + cols
            else if nv > 0 then
                m.sec = "v"
            end if
        else if key = "up" and grade then
            if m.ci - cols >= 0 then m.ci = m.ci - cols
        end if
    else
        if key = "left" then
            if m.vi = 0 then
                irTeclado()
                return
            end if
            m.vi = m.vi - 1
        else if key = "right" then
            if m.vi < nv - 1 then m.vi = m.vi + 1
        else if key = "up" and nc > 0 then
            m.sec = "c"
        end if
    end if
    drawResults()
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    n = m.res.Count()
    if m.inResults then
        resTecla(key)
        return true
    end if
    if key = "right" and n > 0 then
        m.inResults = true
        ' o foco precisa sair do teclado: senão ele continua andando com as setas
        m.top.findNode("rows").setFocus(true)
        drawResults()
        hints()
        return true
    else if key = "back" then
        m.top.fechar = true
        return true
    end if
    return false
end function
