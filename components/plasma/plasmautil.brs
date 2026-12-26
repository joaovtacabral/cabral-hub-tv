' Funções do Plasma que rodam nas Tasks (motor, carga das listas, teste dos links, catálogo).

function zuAgora() as integer
    return CreateObject("roDateTime").AsSeconds()
end function

' Chave para ordenar do mais novo ao mais velho (SortBy "r"). Quando o painel é refeito, todo
' título ganha a mesma data de entrada; o desempate é o id, que o painel dá em ordem de chegada.
function zuOrdem(add as integer, id as string) as string
    return Right("0000000000" + add.ToStr(), 10) + Right("0000000000" + id, 10)
end function

' "São Paulo" -> "sao paulo"
function zuSemAcento(s as string) as string
    if m.zuAcentos = invalid then
        m.zuAcentos = [
            ["á", "a"], ["à", "a"], ["â", "a"], ["ã", "a"], ["ä", "a"], ["å", "a"],
            ["é", "e"], ["è", "e"], ["ê", "e"], ["ë", "e"],
            ["í", "i"], ["ì", "i"], ["î", "i"], ["ï", "i"],
            ["ó", "o"], ["ò", "o"], ["ô", "o"], ["õ", "o"], ["ö", "o"],
            ["ú", "u"], ["ù", "u"], ["û", "u"], ["ü", "u"], ["ç", "c"], ["ñ", "n"], ["ý", "y"],
            ["Á", "a"], ["À", "a"], ["Â", "a"], ["Ã", "a"], ["Ä", "a"], ["Å", "a"],
            ["É", "e"], ["È", "e"], ["Ê", "e"], ["Ë", "e"],
            ["Í", "i"], ["Ì", "i"], ["Î", "i"], ["Ï", "i"],
            ["Ó", "o"], ["Ò", "o"], ["Ô", "o"], ["Õ", "o"], ["Ö", "o"],
            ["Ú", "u"], ["Ù", "u"], ["Û", "u"], ["Ü", "u"], ["Ç", "c"], ["Ñ", "n"]
        ]
        m.zuAscii = CreateObject("roRegex", "^[\x20-\x7E]*$", "")
    end if
    if not m.zuAscii.IsMatch(s) then
        for each par in m.zuAcentos
            if Instr(1, s, par[0]) > 0 then s = s.Replace(par[0], par[1])
        end for
    end if
    return LCase(s)
end function

' 'homem-aranha: de volta' -> 'homem aranha de volta' (o teclado da TV só tem letra e espaço)
function zuChaveBusca(s as string) as string
    if m.zuNaoPalavra = invalid then m.zuNaoPalavra = CreateObject("roRegex", "[\W_]+", "")
    return m.zuNaoPalavra.ReplaceAll(zuSemAcento(s), " ").Trim()
end function

function zuSha1(s as string) as string
    ba = CreateObject("roByteArray")
    ba.FromAsciiString(s)
    d = CreateObject("roEVPDigest")
    d.Setup("sha1")
    return d.Process(ba)
end function

' parâmetros de uma query string: "a=1&b=2" -> { a: "1", b: "2" }
function zuQuery(qs as string) as object
    out = {}
    for each p in qs.Split("&")
        i = Instr(1, p, "=")
        if i > 0 then
            out[Left(p, i - 1).DecodeUriComponent()] = Mid(p, i + 1).Replace("+", " ").DecodeUriComponent()
        else if p <> "" then
            out[p] = ""
        end if
    end for
    return out
end function

function zuEnc(s as string) as string
    return s.EncodeUriComponent()
end function

function zuTransfer(url as string, hdr = invalid as dynamic) as object
    x = CreateObject("roUrlTransfer")
    x.SetUrl(url)
    x.RetainBodyOnError(true)
    x.EnableEncodings(true)
    if LCase(Left(url, 6)) = "https:" then
        x.SetCertificatesFile("common:/certs/ca-bundle.crt")
        x.InitClientCertificates()
    end if
    x.AddHeader("User-Agent", "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36")
    if hdr <> invalid then
        for each k in hdr
            x.AddHeader(k, hdr[k])
        end for
    end if
    return x
end function

' GET bloqueante: { ok, code, body }
function zuGet(url as string, timeout as integer, hdr = invalid as dynamic) as object
    x = zuTransfer(url, hdr)
    p = CreateObject("roMessagePort")
    x.SetMessagePort(p)
    if not x.AsyncGetToString() then return { ok: false, code: 0, body: "" }
    msg = wait(timeout * 1000, p)
    if type(msg) <> "roUrlEvent" then
        x.AsyncCancel()
        return { ok: false, code: 0, body: "" }
    end if
    code = msg.GetResponseCode()
    return { ok: code = 200, code: code, body: msg.GetString() }
end function

function zuGetJson(url as string, timeout as integer) as dynamic
    r = zuGet(url, timeout)
    if not r.ok then return invalid
    return ParseJson(r.body)
end function

' vários GETs ao mesmo tempo: devolve os corpos (invalid no que falhou), na ordem das URLs
function zuGetVarios(urls as object, timeout as integer) as object
    out = []
    pend = {}
    p = CreateObject("roMessagePort")
    for i = 0 to urls.Count() - 1
        out.Push(invalid)
        x = zuTransfer(urls[i])
        x.SetMessagePort(p)
        if x.AsyncGetToString() then pend[x.GetIdentity().ToStr()] = { x: x, i: i }
    end for
    t = CreateObject("roTimespan")
    while pend.Count() > 0
        falta = timeout * 1000 - t.TotalMilliseconds()
        if falta <= 0 then exit while
        msg = wait(falta, p)
        if type(msg) = "roUrlEvent" then
            k = msg.GetSourceIdentity().ToStr()
            if pend.DoesExist(k) then
                if msg.GetResponseCode() = 200 then out[pend[k].i] = msg.GetString()
                pend.Delete(k)
            end if
        end if
    end while
    for each k in pend
        pend[k].x.AsyncCancel()
    end for
    return out
end function

' ---------- arquivos guardados entre aberturas do app ----------

function zuPasta() as string
    fs = CreateObject("roFileSystem")
    if not fs.Exists("cachefs:/plasma") then fs.CreateDirectory("cachefs:/plasma")
    if fs.Exists("cachefs:/plasma") then return "cachefs:/plasma/"
    if not fs.Exists("tmp:/plasma") then fs.CreateDirectory("tmp:/plasma")
    return "tmp:/plasma/"
end function

function zuLerJson(nome as string) as dynamic
    arq = zuPasta() + nome
    if not CreateObject("roFileSystem").Exists(arq) then return invalid
    return ParseJson(ReadAsciiFile(arq))
end function

sub zuGravarJson(nome as string, dados as object)
    WriteAsciiFile(zuPasta() + nome, FormatJson(dados))
end sub

' ---------- painel Xtream ----------

' lista no formato .../get.php?username=U&password=S -> { base, u, p }
function zuConta(fonte as string) as dynamic
    re = CreateObject("roRegex", "^(https?://[^/?#]+)/(?:[^?#]*/)?get\.php\?(.*)$", "i")
    mt = re.Match(fonte)
    if mt.Count() < 3 then return invalid
    qs = zuQuery(mt[2])
    if safeStr(qs.username) = "" or safeStr(qs.password) = "" then return invalid
    return { base: mt[1], u: qs.username, p: qs.password }
end function

function zuApi(conta as object, acao as string, extra = "" as string) as string
    url = conta.base + "/player_api.php?username=" + zuEnc(conta.u) + "&password=" + zuEnc(conta.p)
    if acao <> "" then url = url + "&action=" + acao
    return url + extra
end function

' configuração: a que veio no pacote (deploy.sh) com o que foi mudado nas Configurações da TV
' por cima (registro "conf", chave "plasma": { listas, adultos, tmdb }, só os campos mudados)
function zuConf() as object
    if m.zuConfLida = invalid then
        m.zuConfLida = {}
        ' sem roFileSystem: as Configurações leem isto na thread da tela, onde ele não existe
        txt = ReadAsciiFile("pkg:/config/plasma.json")
        if txt <> "" then
            c = ParseJson(txt)
            if type(c) = "roAssociativeArray" then m.zuConfLida = c
        end if
        tv = invalid
        txt = CreateObject("roRegistrySection", "conf").Read("plasma")
        if txt <> "" then tv = ParseJson(txt)
        if type(tv) = "roAssociativeArray" then
            for each k in tv
                m.zuConfLida[k] = tv[k]
            end for
        end if
    end if
    return m.zuConfLida
end function

' grava só os campos mudados na TV; quem chama avisa o motor (/config/recarregar)
sub zuGravarConf(mudou as object)
    reg = CreateObject("roRegistrySection", "conf")
    tv = invalid
    if reg.Read("plasma") <> "" then tv = ParseJson(reg.Read("plasma"))
    if type(tv) <> "roAssociativeArray" then tv = {}
    for each k in mudou
        tv[k] = mudou[k]
    end for
    reg.Write("plasma", FormatJson(tv))
    reg.Flush()
    m.zuConfLida = invalid
end sub

' conteúdo adulto liberado nesta TV (deploy com PLASMA_ADULTOS=1)
function zuAdultos() as boolean
    return zuConf().adultos = true
end function

' a configuração empacotada pelo deploy.sh: [{ fonte, testar }]
function zuFontes() as object
    out = []
    conf = zuConf()
    listas = invalid
    if conf <> invalid then listas = conf.listas
    if listas = invalid or listas.Count() = 0 then listas = ["https://iptv-org.github.io/iptv/countries/br.m3u"]
    for each b in listas
        if type(b) = "roAssociativeArray" then
            if safeStr(b.fonte) <> "" then out.Push({ fonte: b.fonte, testar: b.testar <> false })
        else if safeStr(b) <> "" then
            out.Push({ fonte: b, testar: true })
        end if
    end for
    return out
end function

' a primeira conta Xtream das listas (ids de painéis diferentes colidem)
function zuContaVod() as dynamic
    for each f in zuFontes()
        c = zuConta(f.fonte)
        if c <> invalid then return c
    end for
    return invalid
end function

' gêneros do TMDB que o painel manda em inglês, mesmo com o resto em português; os pares
' (Action & Adventure) ficam só com o gênero principal
function zuGenero(g as dynamic) as string
    s = safeStr(g)
    if s = "" then return s
    if m.zuGeneros = invalid then
        m.zuGeneros = {
            "action & adventure": "Ação", "sci-fi & fantasy": "Ficção científica",
            "war & politics": "Guerra", "kids": "Infantil", "soap": "Novela",
            "talk": "Talk show", "news": "Notícias", "reality": "Reality show", "thriller": "Suspense"
        }
    end if
    out = []
    for each p in s.Split(",")
        p = p.Trim()
        if p <> "" then
            t = m.zuGeneros[LCase(p)]
            if t <> invalid then p = t
            ' a tradução pode repetir um gênero que já veio (ex.: Ação duas vezes)
            dup = false
            for each o in out
                if o = p then dup = true
            end for
            if not dup then out.Push(p)
        end if
    end for
    return out.Join(", ")
end function

' o Plasma se chamava Zap: copia o que estava salvo nas seções antigas para as novas.
' As antigas ficam, para a versão com o nome velho continuar funcionando na mesma TV.
sub zuMigrarRegistro()
    cf = CreateObject("roRegistrySection", "conf")
    if cf.Exists("migrado") then return
    for each par in [["zap", "plasma"], ["zapvod", "plasmavod"]]
        velho = CreateObject("roRegistrySection", par[0])
        chaves = velho.GetKeyList()
        if chaves.Count() > 0 then
            novo = CreateObject("roRegistrySection", par[1])
            for each k in chaves
                if not novo.Exists(k) then novo.Write(k, velho.Read(k))
            end for
            novo.Flush()
        end if
    end for
    if cf.Exists("zap") and not cf.Exists("plasma") then cf.Write("plasma", cf.Read("zap"))
    cf.Write("migrado", "1")
    cf.Flush()
end sub
