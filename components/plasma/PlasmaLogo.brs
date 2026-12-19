sub init()
    m.bg = m.top.findNode("bg")
    m.img = m.top.findNode("img")
    m.sigla = m.top.findNode("sigla")
    m.miolo = m.top.findNode("miolo")
    m.corte = m.top.findNode("corte")
    m.cantos = m.top.findNode("cantos")
    ' logos do painel: quadrado preto com borda verde; no modo quadrado a borda é cortada
    m.reCheio = CreateObject("roRegex", "\.r2\.dev/", "i")
    m.img.observeField("loadStatus", "onCarregou")
end sub

sub desenhar()
    if m.top.quadrado then
        desenharQuadrado()
        return
    end if
    m.bg.uri = "libpkg:/images/ui/rr12.9.png"
    m.miolo.visible = false
    m.cantos.visible = false
    m.corte.translation = [0, 0]
    c = m.top.canal
    w = m.top.largura
    h = m.top.altura
    m.corte.clippingRect = [0, 0, w, h] ' modo cartão: o logo já cabe inteiro
    m.bg.width = w
    m.bg.height = h
    m.sigla.width = w
    m.sigla.height = h
    ' margem em volta do logo, na proporção 256x180
    m.img.translation = [w * 18 / 256, h * 16 / 180]
    m.img.width = w * 220 / 256
    m.img.height = h * 148 / 180
    logo = ""
    if c <> invalid then logo = safeStr(c.logo)
    if logo = "" then
        monograma()
        return
    end if
    m.sigla.visible = false
    m.bg.visible = m.top.cartao
    m.bg.blendColor = "0xF2F2F5FF"
    m.img.visible = true
    if m.img.uri <> logo then m.img.uri = logo
    if m.img.loadStatus = "failed" then monograma()
end sub

'  moldura escura arredondada; dentro, o logo cortado (logo do painel) ou sobre fundo claro (logo transparente)
sub desenharQuadrado()
    c = m.top.canal
    t = m.top.largura
    b = 6 ' espessura da moldura
    d = t - 2 * b
    m.bg.uri = "libpkg:/images/ui/rr14.9.png"
    m.bg.visible = true
    m.bg.blendColor = "0x0B0B0CFF"
    m.bg.width = t
    m.bg.height = t
    m.corte.translation = [b, b]
    m.corte.clippingRect = [0, 0, d, d]
    m.miolo.translation = [b, b]
    m.miolo.width = d
    m.miolo.height = d
    m.miolo.visible = true
    m.cantos.translation = [b, b]
    m.cantos.width = d
    m.cantos.height = d
    m.cantos.visible = true
    m.sigla.translation = [b, b]
    m.sigla.width = d
    m.sigla.height = d
    logo = ""
    if c <> invalid then logo = safeStr(c.logo)
    if logo = "" then
        monogramaQuadrado()
        return
    end if
    m.sigla.visible = false
    m.img.visible = true
    if m.img.uri <> logo then m.img.uri = logo
    if m.img.loadStatus = "failed" then
        monogramaQuadrado()
        return
    end if
    ajustarQuadrado()
end sub

' imagem quadrada = logo de painel (fundo preto e moldura própria): corta a moldura;
' outra proporção = logo transparente: vai inteiro sobre fundo claro
sub ajustarQuadrado()
    d = m.top.largura - 12
    cheio = m.reCheio.IsMatch(m.img.uri)
    if m.img.loadStatus = "ready" and m.img.bitmapWidth > 0 then
        cheio = Abs(m.img.bitmapWidth - m.img.bitmapHeight) <= m.img.bitmapWidth * 0.02
    end if
    if cheio then
        m.miolo.color = "0x0B0F11FF"
        z = Int(d * 1.12 + 0.5)
        m.img.translation = [-(z - d) / 2, -(z - d) / 2]
        m.img.width = z
        m.img.height = z
    else
        m.miolo.color = "0xF1EFE8FF"
        m.img.translation = [d * 0.12, d * 0.12]
        m.img.width = d * 0.76
        m.img.height = d * 0.76
    end if
end sub

sub monogramaQuadrado()
    c = m.top.canal
    nome = ""
    if c <> invalid then nome = safeStr(c.nome)
    m.img.visible = false
    m.miolo.color = corDoNome(nome)
    letras = siglaDoNome(nome)
    tam = m.top.largura * 0.34
    if Len(letras) >= 3 then tam = m.top.largura * 0.26
    m.sigla.font = mkFont(true, Int(tam))
    m.sigla.text = letras
    m.sigla.visible = true
end sub

sub onCarregou()
    if m.img.loadStatus = "failed" and m.img.uri <> "" then
        if m.top.quadrado then monogramaQuadrado() else monograma()
    end if
    if m.img.loadStatus = "ready" and m.top.quadrado and m.img.visible then ajustarQuadrado()
end sub

sub monograma()
    c = m.top.canal
    nome = ""
    if c <> invalid then nome = safeStr(c.nome)
    m.img.visible = false
    m.bg.visible = true
    m.bg.blendColor = corDoNome(nome)
    letras = siglaDoNome(nome)
    tam = m.top.altura * 64 / 180
    if Len(letras) >= 3 then tam = m.top.altura * 52 / 180
    m.sigla.font = mkFont(true, Int(tam))
    m.sigla.text = letras
    m.sigla.visible = true
end sub

function siglaDoNome(nome as string) as string
    palavras = CreateObject("roRegex", "[^A-Za-z0-9À-ú]+", "").Split(nome)
    letras = ""
    primeira = ""
    for each p in palavras
        if p <> "" then
            if primeira = "" then primeira = p
            if Len(letras) < 3 then letras = letras + Left(p, 1)
        end if
    end for
    letras = UCase(letras)
    if letras = "" then return "?"
    ' sigla que vira palavrão: usa o começo do nome
    if letras = "CU" or letras = "PQP" or letras = "FDP" or letras = "VTC" then letras = UCase(Left(primeira, 3))
    return letras
end function

' cor fixa por nome, escura o bastante para a letra branca
function corDoNome(nome as string) as string
    cores = ["0x9F2B2BFF", "0x9A5B13FF", "0x6F7A12FF", "0x2F7D32FF", "0x167A6EFF", "0x1B6C9AFF",
        "0x2F4FA8FF", "0x5B3FA8FF", "0x8A2F92FF", "0x9C2A62FF", "0x4E5560FF", "0x7A4E2DFF"]
    soma = 0
    for i = 1 to Len(nome)
        soma = (soma * 31 + Asc(Mid(nome, i, 1))) mod 1000003
    end for
    return cores[soma mod cores.Count()]
end function
