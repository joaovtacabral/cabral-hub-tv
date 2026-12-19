' Abre o app: pergunta ao GitHub pelo último release (até 4 s) e carrega a biblioteca de lá
' se ela for mais nova que a embutida. Sem resposta, usa o último release já visto. Se a do
' GitHub não carregar, cai na embutida.
sub init()
    m.embutida = CreateObject("roAppInfo").GetVersion()
    m.reg = CreateObject("roRegistrySection", "atualizacao")
    m.global.addFields({ appVersao: m.embutida, appOrigem: "embutida", appEmbutida: m.embutida })
    t = CreateObject("roSGNode", "Atualizacao")
    t.observeField("resultado", "onResultado")
    t.control = "RUN"
    m.task = t
end sub

sub onResultado(ev as object)
    r = ev.getData()
    m.task = invalid
    if r.ok then
        m.reg.Write("versao", r.versao)
        m.reg.Write("url", r.url)
        m.reg.Flush()
    end if
    v = m.reg.Read("versao")
    url = m.reg.Read("url")
    if v <> "" and url <> "" and versaoMaior(v, m.embutida) then
        carregar(url, v, "github")
    else
        carregar("pkg:/app.zip", m.embutida, "embutida")
    end if
end sub

sub carregar(uri as string, versao as string, origem as string)
    print "[boot] app "; versao; " ("; origem; ") de "; uri
    m.versao = versao
    m.origem = origem
    l = CreateObject("roSGNode", "ComponentLibrary")
    l.id = "CabralHub"
    l.observeField("loadStatus", "onLib")
    l.uri = uri
    m.top.appendChild(l)
    m.lib = l
end sub

sub onLib(ev as object)
    st = ev.getData()
    if st = "failed" then
        print "[boot] não carregou o app ("; m.origem; ")"
        m.top.removeChild(m.lib)
        if m.origem = "github" then carregar("pkg:/app.zip", m.embutida, "embutida")
        return
    end if
    if st <> "ready" then return
    m.global.appVersao = m.versao
    m.global.appOrigem = m.origem
    hub = CreateObject("roSGNode", "CabralHub:Hub")
    if hub = invalid then
        print "[boot] a biblioteca não tem o Hub"
        if m.origem = "github" then carregar("pkg:/app.zip", m.embutida, "embutida")
        return
    end if
    m.top.appendChild(hub)
    hub.setFocus(true)
    m.top.removeChild(m.top.findNode("abertura"))
end sub

' "1.10.0" > "1.9.2"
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
