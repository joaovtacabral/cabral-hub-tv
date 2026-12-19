' Funções usadas por várias telas. Incluir com:
' <script type="text/brightscript" uri="libpkg:/components/common/utils.brs" />

function safeStr(v as dynamic) as string
    if v = invalid then return ""
    t = type(v)
    if t = "roString" or t = "String" then return v
    return v.ToStr()
end function

' A fonte da Roku não tem emoji: tira caracteres fora do básico (viram quadradinhos).
function cleanText(t as dynamic) as string
    t = safeStr(t)
    out = ""
    for i = 1 to Len(t)
        ch = Mid(t, i, 1)
        if Asc(ch) < &h2000 then out = out + ch else out = out + " "
    end for
    ' junta espaços repetidos que sobram quando tiramos emojis
    while Instr(1, out, "  ") > 0
        out = out.Replace("  ", " ")
    end while
    return out.Trim()
end function

function oneDecimal(x as float) as string
    r = Int(x * 10 + 0.5)
    whole = r \ 10
    dec = r MOD 10
    if dec = 0 then return whole.ToStr()
    return whole.ToStr() + "," + dec.ToStr()
end function

' 12400 -> "12,4 mil"
function fmtCount(n as dynamic) as string
    if n = invalid then return "0"
    n = n * 1.0
    if n >= 1000000 then return oneDecimal(n / 1000000) + " mi"
    if n >= 1000 then return oneDecimal(n / 1000) + " mil"
    return Int(n).ToStr()
end function

function pad2(n as integer) as string
    if n < 10 then return "0" + n.ToStr()
    return n.ToStr()
end function

' 30867 -> "8:34:27"
function fmtDuration(sec as dynamic) as string
    if sec = invalid then return ""
    s = Int(sec)
    h = s \ 3600
    mnt = (s MOD 3600) \ 60
    sc = s MOD 60
    if h > 0 then return h.ToStr() + ":" + pad2(mnt) + ":" + pad2(sc)
    return mnt.ToStr() + ":" + pad2(sc)
end function

function isoToSeconds(iso as dynamic) as integer
    if iso = invalid or iso = "" then return 0
    d = CreateObject("roDateTime")
    d.FromISO8601String(iso)
    return d.AsSeconds()
end function

function nowSeconds() as integer
    return CreateObject("roDateTime").AsSeconds()
end function

' "há 3 dias"
function timeAgo(iso as dynamic) as string
    s = isoToSeconds(iso)
    if s = 0 then return ""
    diff = nowSeconds() - s
    if diff < 3600 then return "há " + (diff \ 60).ToStr() + " min"
    if diff < 86400 then
        h = diff \ 3600
        if h = 1 then return "há 1 hora"
        return "há " + h.ToStr() + " horas"
    end if
    days = diff \ 86400
    if days = 1 then return "ontem"
    if days < 7 then return "há " + days.ToStr() + " dias"
    if days < 14 then return "há 1 semana"
    if days < 31 then return "há " + (days \ 7).ToStr() + " semanas"
    return "há " + (days \ 30).ToStr() + " meses"
end function

' tempo de live a partir do início: "2h14"
function liveTime(iso as dynamic) as string
    s = isoToSeconds(iso)
    if s = 0 then return ""
    diff = nowSeconds() - s
    h = diff \ 3600
    mnt = (diff MOD 3600) \ 60
    if h > 0 then return h.ToStr() + "h" + pad2(mnt)
    return mnt.ToStr() + " min"
end function

function mkFont(bold as boolean, size as integer) as object
    f = CreateObject("roSGNode", "Font")
    if bold then f.uri = "font:BoldSystemFontFile" else f.uri = "font:SystemFontFile"
    f.size = size
    return f
end function

function bust(url as string) as string
    if url = "" then return url
    sep = "?"
    if Instr(1, url, "?") > 0 then sep = "&"
    return url + sep + "t=" + (nowSeconds() \ 60).ToStr()
end function

' --- acabamento: cantos arredondados e pílulas ---

' retângulo arredondado (9-patch branco tingido). radius: 6, 8, 12, 14, 18, 20 ou "pill"
' TV com interface 720p (o app, feito em 1080p, é reduzido a 2/3)
function telaHD() as boolean
    if m.telaHD = invalid then m.telaHD = CreateObject("roDeviceInfo").GetUIResolution().name = "HD"
    return m.telaHD
end function

' Em 720p, medida ou posição que não cai em pixel inteiro deixa emendas nas bordas. Lá, arredonda para múltiplo
' de 1,5 (pixel inteiro depois da redução); em 1080p devolve o mesmo valor.
function px(v as float) as float
    if not telaHD() then return v
    return Int(v / 1.5 + 0.5) * 1.5
end function

function rrect(parent as object, x as float, y as float, w as float, h as float, color as string, radius as dynamic) as object
    p = parent.createChild("Nove") ' 9-patch que também fica certa em 720p (common/Nove.xml)
    if type(radius) = "roString" or type(radius) = "String" then
        p.nome = radius
    else
        p.nome = "rr" + radius.ToStr()
    end if
    p.blendColor = color
    p.translation = [x, y]
    p.width = w
    p.height = h
    return p
end function

' pílulas lado a lado: [{ text, style: "live"|"dark"|"chip"|"purple" }]. Devolve a largura total.
function drawChips(g as object, chips as object, h = 40 as integer, fontSize = 20 as integer) as integer
    g.removeChildrenIndex(g.getChildCount(), 0)
    fb = mkFont(true, fontSize)
    fr = mkFont(false, fontSize + 1)
    x = 0
    for each c in chips
        if c.text <> invalid and c.text <> "" then
            bold = c.style = "live" or c.style = "dark" or c.style = "purple"
            l = CreateObject("roSGNode", "Label")
            if bold then l.font = fb else l.font = fr
            l.text = c.text
            tw = l.boundingRect().width
            w = tw + h * 0.7
            color = "0x1F1F23FF"
            tcolor = "0xADADB8FF"
            shape = "pill"
            if c.style = "live" then
                color = "0xEB0400FF"
                tcolor = "0xFFFFFFFF"
                shape = 6
            else if c.style = "dark" then
                color = "0x000000AA"
                tcolor = "0xFFFFFFFF"
                shape = 6
            else if c.style = "purple" then
                color = "0x9146FFFF"
                tcolor = "0xFFFFFFFF"
            end if
            rrect(g, x, 0, w, h, color, shape)
            l.color = tcolor
            l.width = w
            l.height = h
            l.horizAlign = "center"
            l.vertAlign = "center"
            l.translation = [x, 0]
            g.appendChild(l)
            x = x + w + 12
        end if
    end for
    return x
end function

' botões em pílula com ícone de tecla opcional: [{ label, key, focused, primary }]
function drawButtons(g as object, defs as object, h = 72 as integer) as integer
    g.removeChildrenIndex(g.getChildCount(), 0)
    f = mkFont(true, 26)
    x = 0
    for each d in defs
        l = CreateObject("roSGNode", "Label")
        l.font = f
        l.text = d.label
        tw = l.boundingRect().width
        iconW = 0
        if d.key <> invalid and d.key <> "" then iconW = 30 + 12
        w = tw + iconW + 68
        if d.focused = true then
            bg = "0xFFFFFFFF"
            tc = "0x000000FF"
        else if d.primary = true then
            bg = "0x9146FFFF"
            tc = "0xFFFFFFFF"
        else
            bg = "0x2A2A30FF"
            tc = "0xEFEFF1FF"
        end if
        rrect(g, x, 0, w, h, bg, 12)
        cx = x + 34
        if iconW > 0 then
            ' ícone sem fundo, na cor do texto
            ic = g.createChild("Poster")
            ic.uri = "libpkg:/images/icons/" + d.key + ".png"
            ic.blendColor = tc
            ic.width = 30
            ic.height = 30
            ic.translation = [cx, (h - 30) / 2]
            cx = cx + iconW
        end if
        l.color = tc
        l.height = h
        l.vertAlign = "center"
        l.translation = [cx, 0]
        g.appendChild(l)
        x = x + w + 20
    end for
    return x
end function

' cor de cada categoria de canal (a mesma dos fundos em images/canais)
function corCategoria(cat as string) as string
    cores = { geral: "0x8E9BB0FF", noticias: "0xFF3B30FF", esportes: "0x34C759FF", infantil: "0xFFCC00FF",
        filmes: "0x0A84FFFF", variedades: "0xFF9500FF", musica: "0xFF2D78FF", educacao: "0x30C0D8FF",
        religiao: "0xAF52DEFF", adultos: "0xC0182AFF" }
    cores["24h"] = "0x5E5CE6FF"
    if cores.DoesExist(cat) then return cores[cat]
    return "0x8E9BB0FF"
end function

' "1.10.0" > "1.9.2" (o Boot tem a mesma, no pacote)
function versaoMaior(a as string, b as string) as boolean
    pa = a.Tokenize(".")
    pb = b.Tokenize(".")
    for i = 0 to 2
        x = 0
        y = 0
        if i < pa.Count() then x = pa[i].ToInt()
        if i < pb.Count() then y = pb[i].ToInt()
        if x <> y then return x > y
    end for
    return false
end function
