' Nome do anexo do release que traz o app (a biblioteca de componentes). O release.sh publica
' com esse nome.
function atNomeAnexo() as string
    return "cabral-hub-app.zip"
end function

sub init()
    m.top.functionName = "procurar"
end sub

sub procurar()
    repo = CreateObject("roAppInfo").GetValue("atualizacao_repo")
    if repo = "" then
        m.top.resultado = { ok: false, erro: "sem repositório no manifest" }
        return
    end if
    u = CreateObject("roUrlTransfer")
    u.SetUrl("https://api.github.com/repos/" + repo + "/releases/latest")
    u.SetCertificatesFile("common:/certs/ca-bundle.crt")
    u.InitClientCertificates()
    u.AddHeader("User-Agent", "cabral-hub-tv")
    u.AddHeader("Accept", "application/vnd.github+json")
    port = CreateObject("roMessagePort")
    u.SetMessagePort(port)
    u.RetainBodyOnError(true)
    if not u.AsyncGetToString() then
        m.top.resultado = { ok: false, erro: "não deu para pedir" }
        return
    end if
    msg = wait(m.top.timeout * 1000, port)
    if type(msg) <> "roUrlEvent" then
        u.AsyncCancel()
        m.top.resultado = { ok: false, erro: "sem resposta" }
        return
    end if
    if msg.GetResponseCode() <> 200 then
        m.top.resultado = { ok: false, erro: "GitHub respondeu " + msg.GetResponseCode().ToStr() }
        return
    end if
    j = ParseJson(msg.GetString())
    if j = invalid or j.tag_name = invalid then
        m.top.resultado = { ok: false, erro: "resposta estranha" }
        return
    end if
    url = ""
    if j.assets <> invalid then
        for each a in j.assets
            if a.name = atNomeAnexo() then url = a.browser_download_url
        end for
    end if
    v = j.tag_name
    if Left(v, 1) = "v" then v = Mid(v, 2)
    m.top.resultado = { ok: url <> "", versao: v, url: url, erro: "release sem o " + atNomeAnexo() }
end sub
