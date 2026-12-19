' Testa os links da grade, vários ao mesmo tempo. Um canal está no ar quando o link
' devolve uma playlist HLS com pedaços; na playlist principal, confere também a primeira
' variante. Link que não é HLS conta como fora do ar: a Roku não toca vídeo corrido.

sub init()
    m.top.functionName = "testar"
end sub

sub testar()
    lista = m.top.lista
    status = {}
    p = CreateObject("roMessagePort")
    ativos = {}      ' identidade do pedido -> { c, x, ini, etapa }
    prox = 0
    relogio = CreateObject("roTimespan")
    while prox < lista.Count() or ativos.Count() > 0
        while ativos.Count() < 10 and prox < lista.Count()
            c = lista[prox]
            prox = prox + 1
            ztPedir(ativos, p, c, c.url, 1, relogio)
        end while
        msg = wait(500, p)
        if type(msg) = "roUrlEvent" then
            k = msg.GetSourceIdentity().ToStr()
            a = ativos[k]
            if a <> invalid then
                ativos.Delete(k)
                corpo = ""
                if msg.GetResponseCode() = 200 then corpo = msg.GetString()
                ok = Left(corpo.Trim(), 7) = "#EXTM3U"
                if ok and a.etapa = 1 and Instr(1, corpo, "#EXT-X-STREAM-INF") > 0 then
                    variante = ztPrimeiraVariante(corpo)
                    if variante <> "" then
                        ztPedir(ativos, p, a.c, ztJuntar(a.c.url, variante), 2, relogio)
                    else
                        status[a.c.id] = false
                    end if
                else if ok and a.etapa = 1 then
                    status[a.c.id] = Instr(1, corpo, "#EXTINF") > 0
                else
                    status[a.c.id] = ok
                end if
            end if
        end if
        ' quem passou de 8 s sem responder está fora do ar
        agora = relogio.TotalMilliseconds()
        for each k in ativos.Keys()
            if agora - ativos[k].ini > 8000 then
                ativos[k].x.AsyncCancel()
                status[ativos[k].c.id] = false
                ativos.Delete(k)
            end if
        end for
    end while
    n = 0
    for each k in status
        if status[k] then n = n + 1
    end for
    print "Plasma: teste dos links, "; n; " de "; lista.Count(); " no ar ("; Int(relogio.TotalMilliseconds() / 1000); " s)"
    m.top.status = status
end sub

sub ztPedir(ativos as object, p as object, c as object, url as string, etapa as integer, relogio as object)
    x = zuTransfer(url, c.hdr)
    x.SetMessagePort(p)
    if x.AsyncGetToString() then
        ativos[x.GetIdentity().ToStr()] = { c: c, x: x, ini: relogio.TotalMilliseconds(), etapa: etapa }
    end if
end sub

function ztPrimeiraVariante(corpo as string) as string
    achou = false
    for each linha in corpo.Tokenize(Chr(10))
        linha = linha.Trim()
        if Left(linha, 18) = "#EXT-X-STREAM-INF:" or linha = "#EXT-X-STREAM-INF" then
            achou = true
        else if achou and linha <> "" and Left(linha, 1) <> "#" then
            return linha
        end if
    end for
    return ""
end function

' endereço relativo da variante -> completo
function ztJuntar(base as string, rel as string) as string
    if LCase(Left(rel, 4)) = "http" then return rel
    re = CreateObject("roRegex", "^(https?://[^/]+)([^?#]*)", "i")
    mt = re.Match(base)
    if mt.Count() < 3 then return rel
    if Left(rel, 2) = "//" then return Left(base, Instr(1, base, ":")) + rel
    if Left(rel, 1) = "/" then return mt[1] + rel
    caminho = mt[2]
    i = 0
    for j = 1 to Len(caminho)
        if Mid(caminho, j, 1) = "/" then i = j
    end for
    if i = 0 then return mt[1] + "/" + rel
    return mt[1] + Left(caminho, i) + rel
end function
