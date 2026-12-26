sub init()
    m.tasks = {}
    m.sel = 0
    m.zona = "lista"
    m.lin = 0
    m.btn = 0
    m.conta = invalid
    m.fItem = mkFont(true, 28)
    m.fSub = mkFont(false, 22)
    m.fKick = mkFont(true, 22)
    m.fTit = CreateObject("roSGNode", "Font")
    m.fTit.uri = "libpkg:/fonts/SpaceGrotesk-Bold.ttf"
    m.fTit.size = 64
    m.fTxt = mkFont(false, 28)
    m.fBtn = mkFont(true, 30)
    m.fLin = mkFont(true, 26)
    m.kb = m.top.findNode("kb")
    p = m.kb.textEditBox
    if p <> invalid then p.hintText = ""
    m.kb.observeField("text", "onTexto")
    m.versao = safeStr(m.global.appVersao)
    m.atual = { estado: "" } ' "procurando", "nova", "em dia", "erro"
    d = CreateObject("roDateTime")
    d.ToLocalTime()
    m.top.findNode("clock").text = pad2(d.GetHours()) + ":" + pad2(d.GetMinutes())
    m.top.observeField("focusedChild", "onFoco")
    api("conta", "/config/conta", "onConta")
    m.cat = invalid ' estado do catálogo de filmes e séries, do motor
    m.catTimer = CreateObject("roSGNode", "Timer")
    m.catTimer.duration = 2
    m.catTimer.repeat = true
    m.catTimer.observeField("fire", "pedirCatalogo")
    m.top.appendChild(m.catTimer)
    pedirCatalogo()
    desenhar()
end sub

' foco no componente vai para o grupo vazio (o teclado só recebe teclas quando está editando)
sub onFoco()
    if m.top.hasFocus() then focar()
end sub

sub focar()
    if m.zona = "teclado" then m.kb.setFocus(true) else m.top.findNode("foco").setFocus(true)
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

sub onConta(ev as object)
    m.tasks.Delete("conta")
    res = ev.getData()
    if res.ok then m.conta = res.data
    desenhar()
end sub

sub onIgnore(ev as object)
    m.tasks.Delete(ev.getRoSGNode().tag)
end sub

' ---------- dados ----------

function listas() as object
    out = []
    l = zuConf().listas
    if type(l) <> "roArray" then return out
    for each b in l
        if type(b) = "roAssociativeArray" then
            if safeStr(b.fonte) <> "" then out.Push({ fonte: b.fonte, testar: b.testar <> false })
        else if safeStr(b) <> "" then
            out.Push({ fonte: b, testar: true })
        end if
    end for
    return out
end function

function nomeLista(f as string) as string
    if Left(f, 4) = "pkg:" then
        partes = f.Split("/")
        return "Arquivo local (" + partes[partes.Count() - 1] + ")"
    end if
    t = f
    if Left(t, 8) = "https://" then t = Mid(t, 9)
    if Left(t, 7) = "http://" then t = Mid(t, 8)
    q = Instr(1, t, "?")
    if q > 0 then t = Left(t, q - 1)
    if Len(t) > 46 then t = Left(t, 44) + "…"
    return t
end function

function itens() as object
    n = listas().Count()
    sl = n.ToStr() + " lista"
    if n <> 1 then sl = sl + "s"
    conta = "Nenhuma"
    if m.conta <> invalid and safeStr(m.conta.base) <> "" then conta = hostDe(m.conta.base)
    tm = "Sem chave"
    if safeStr(zuConf().tmdb) <> "" then tm = "Configurada"
    ad = "Escondido"
    if zuAdultos() then ad = "Aparecendo"
    return [
        { id: "atual", ic: "atualizar", nome: "Atualização", sub: subAtualizacao() },
        { id: "listas", ic: "lista", nome: "Listas de canais", sub: sl },
        { id: "conta", ic: "usuario", nome: "Conta do painel", sub: conta },
        { id: "catalogo", ic: "filme", nome: "Canais, filmes e séries", sub: subCatalogo() },
        { id: "tmdb", ic: "chave", nome: "Chave do TMDB", sub: tm },
        { id: "adultos", ic: "olho", nome: "Conteúdo adulto", sub: ad },
        { id: "sobre", ic: "info", nome: "Sobre", sub: "Créditos e licenças" }
    ]
end function

function hostDe(u as string) as string
    t = u
    if Left(t, 8) = "https://" then t = Mid(t, 9)
    if Left(t, 7) = "http://" then t = Mid(t, 8)
    b = Instr(1, t, "/")
    if b > 0 then t = Left(t, b - 1)
    return t
end function

' ---------- desenho ----------

sub desenhar()
    its = itens()
    g = m.top.findNode("lista")
    g.removeChildrenIndex(g.getChildCount(), 0)
    for i = 0 to its.Count() - 1
        y = i * 104
        f = i = m.sel
        foc = f and m.zona = "lista"
        bg = "0xFFFFFF0F"
        if f then bg = "0xFFFFFF29"
        if foc then bg = "0xFFFFFFFF"
        rrect(g, 0, y, 620, 96, bg, 18)
        c1 = "0xFFFFFFFF"
        c2 = "0x9A9AA4FF"
        if foc then
            c1 = "0x0B0B0CFF"
            c2 = "0x55555EFF"
        end if
        ic = g.createChild("Poster")
        ic.uri = "libpkg:/images/icons/" + its[i].ic + ".png"
        ic.width = 36
        ic.height = 36
        ic.translation = [30, y + 30]
        if foc then ic.blendColor = "0x0B0B0CFF" else ic.blendColor = "0x9A9AA4FF"
        lab(g, its[i].nome, 90, y + 16, 510, m.fItem, c1)
        lab(g, its[i].sub, 90, y + 54, 510, m.fSub, c2)
    end for
    desenharPainel(its[m.sel].id)
    dicas()
end sub

sub lab(g as object, t as string, x as integer, y as integer, w as integer, f as object, c as string)
    l = g.createChild("Label")
    l.font = f
    l.text = t
    l.color = c
    l.width = w
    l.translation = [x, y]
end sub

' cabeçalho do painel: etiqueta azul, título grande e texto; devolve o y livre embaixo
function cabeca(g as object, kick as string, tit as string, txt as string) as integer
    lab(g, kick, 0, 0, 980, m.fKick, "0x0A84FFFF")
    lab(g, tit, 0, 36, 980, m.fTit, "0xFFFFFFFF")
    y = 136
    if txt <> "" then
        l = g.createChild("Label")
        l.font = m.fTxt
        l.color = "0xD0D0D6FF"
        l.width = 940
        l.wrap = true
        l.lineSpacing = 8
        l.text = txt
        l.translation = [0, y]
        y = y + Int(l.boundingRect().height) + 40
    end if
    return y
end function

sub botoes(g as object, y as integer, nomes as object, foc as boolean)
    x = 0
    h = 72
    for i = 0 to nomes.Count() - 1
        l = CreateObject("roSGNode", "Label")
        l.font = m.fBtn
        l.text = nomes[i]
        w = Int(l.boundingRect().width) + 84
        bg = "0xFFFFFF33"
        tc = "0xFFFFFFFF"
        if i = 0 then
            bg = "0xFFFFFFFF"
            tc = "0x0B0B0CFF"
        end if
        if foc and i = m.btn then rrect(g, x - 8, y - 8, w + 16, h + 16, "0x0A84FFFF", "foco22")
        rrect(g, x, y, w, h, bg, 14)
        l.color = tc
        l.width = w
        l.height = h
        l.horizAlign = "center"
        l.vertAlign = "center"
        l.translation = [x, y]
        g.appendChild(l)
        x = x + w + 18
    end for
end sub

' botões do painel de cada item (vazio: o item não tem o que apertar)
function botoesDe(id as string) as object
    if id = "atual" then
        if m.atual.estado = "procurando" then return []
        return ["Procurar agora"]
    else if id = "catalogo" then
        if m.cat = invalid or ocupado() then return []
        return ["Atualizar agora"]
    else if id = "tmdb" then
        if safeStr(zuConf().tmdb) <> "" then return ["Trocar chave", "Remover"]
        return ["Colocar chave"]
    else if id = "adultos" then
        if zuAdultos() then return ["Esconder"]
        return ["Mostrar"]
    end if
    return []
end function

sub desenharPainel(id as string)
    g = m.top.findNode("painel")
    g.removeChildrenIndex(g.getChildCount(), 0)
    foc = m.zona = "painel"
    if id = "atual" then
        y = cabeca(g, "ATUALIZAÇÃO", "Versão " + m.versao, textoAtualizacao())
        botoes(g, y, botoesDe(id), foc)
    else if id = "listas" then
        y = cabeca(g, "LISTAS DE CANAIS", "Listas de canais", "Endereços M3U. Uma lista do tipo get.php também traz os filmes e as séries do painel.")
        ls = listas()
        for i = 0 to ls.Count()
            t = "+  Adicionar lista"
            if i < ls.Count() then t = nomeLista(ls[i].fonte)
            f = foc and i = m.lin
            bg = "0xFFFFFF0F"
            c = "0xFFFFFFFF"
            if f then
                bg = "0xFFFFFFFF"
                c = "0x0B0B0CFF"
            end if
            rrect(g, 0, y, 940, 72, bg, 14)
            lab(g, t, 28, y + 20, 880, m.fLin, c)
            y = y + 82
        end for
    else if id = "conta" then
        txt = "Nenhuma lista do tipo get.php. Sem ela, o Plasma fica só com a TV ao vivo."
        tit = "Sem conta"
        if m.conta <> invalid and safeStr(m.conta.base) <> "" then
            tit = hostDe(m.conta.base)
            txt = "Usuário " + safeStr(m.conta.u) + ". Vem da primeira lista do tipo get.php; para trocar, mude as listas de canais."
        end if
        cabeca(g, "CONTA DO PAINEL", tit, txt)
    else if id = "catalogo" then
        y = cabeca(g, "CANAIS, FILMES E SÉRIES", tituloCatalogo(), textoCatalogo())
        botoes(g, y, botoesDe(id), foc)
    else if id = "tmdb" then
        tit = "Sem chave"
        k = safeStr(zuConf().tmdb)
        if k <> "" then tit = "Configurada"
        y = cabeca(g, "CHAVE DO TMDB", tit, "Usada no Recomendado para você e no Você também pode gostar. A chave é grátis: em themoviedb.org, Configurações, API, a Chave da API (v3).")
        botoes(g, y, botoesDe(id), foc)
    else if id = "adultos" then
        tit = "Escondido"
        if zuAdultos() then tit = "Aparecendo"
        y = cabeca(g, "CONTEÚDO ADULTO", tit, "Canais, filmes e séries das categorias adultas das listas e do painel.")
        botoes(g, y, botoesDe(id), foc)
    else if id = "sobre" then
        cabeca(g, "SOBRE", "Cabral Hub " + m.versao, "Plasma: TV ao vivo, filmes e séries." + Chr(10) + Chr(10) + "Este produto usa a API do TMDB, mas não é endossado nem certificado pelo TMDB." + Chr(10) + Chr(10) + "Fonte Space Grotesk (SIL Open Font License). Ícones Lucide (licença ISC).")
    end if
end sub

sub dicas()
    h = m.top.findNode("hint")
    if m.zona = "teclado" then
        h.hints = [{ key: "down", label: "botões" }, { key: "back", label: "cancelar" }]
    else if m.zona = "edbtn" then
        h.hints = [{ key: "ok", label: "escolher" }, { key: "up", label: "teclado" }, { key: "back", label: "cancelar" }]
    else if m.zona = "painel" then
        h.hints = [{ key: "ok", label: "escolher" }, { key: "back", label: "voltar" }]
    else
        h.hints = [{ key: "ok", label: "abrir" }, { key: "back", label: "fechar" }]
    end if
end sub

' ---------- editor (teclado da Roku) ----------

sub abrirEditor(alvo as string, idx as integer, kick as string, tit as string, texto as string)
    m.edAlvo = alvo
    m.edIdx = idx
    m.top.findNode("edKick").text = kick
    m.top.findNode("edTit").text = tit
    m.kb.text = texto
    m.top.findNode("painel").visible = false
    m.top.findNode("editor").visible = true
    ' o teclado da Roku é largo: encolhe para caber na coluna da direita
    kg = m.top.findNode("kbG")
    w = m.kb.boundingRect().width
    if w > 980 then kg.scale = [980 / w, 980 / w] else kg.scale = [1, 1]
    m.edBtnY = 130 + Int(m.kb.boundingRect().height * kg.scale[1]) + 30
    m.zona = "teclado"
    m.btn = 0
    desenharEdBtns()
    desenhar()
    focar()
end sub

function edNomes() as object
    n = ["Salvar"]
    if m.edIdx >= 0 then n.Push("Remover")
    n.Push("Cancelar")
    return n
end function

sub desenharEdBtns()
    g = m.top.findNode("edBtns")
    g.removeChildrenIndex(g.getChildCount(), 0)
    botoes(g, m.edBtnY, edNomes(), m.zona = "edbtn")
end sub

sub onTexto()
end sub

sub fecharEditor()
    m.top.findNode("editor").visible = false
    m.top.findNode("painel").visible = true
    m.zona = "painel"
    m.btn = 0
    desenhar()
    focar()
end sub

sub acaoEditor(nome as string)
    if nome = "Cancelar" then
        fecharEditor()
        return
    end if
    t = m.kb.text.Trim()
    if m.edAlvo = "lista" then
        ls = listas()
        if nome = "Remover" then
            if m.edIdx >= 0 and m.edIdx < ls.Count() then ls.Delete(m.edIdx)
        else if t <> "" then
            if m.edIdx >= 0 and m.edIdx < ls.Count() then ls[m.edIdx] = { fonte: t, testar: ls[m.edIdx].testar } else ls.Push({ fonte: t, testar: true })
        end if
        zuGravarConf({ listas: ls })
        if m.lin > ls.Count() then m.lin = ls.Count()
    else if m.edAlvo = "tmdb" then
        if nome = "Remover" then t = ""
        zuGravarConf({ tmdb: t })
    end if
    recarregar()
    fecharEditor()
end sub

sub recarregar()
    m.conta = invalid
    api("recarregar", "/config/recarregar", "onIgnore")
    api("conta", "/config/conta", "onConta")
end sub

' ---------- teclas ----------

sub acaoPainel(id as string)
    if id = "atual" then
        if m.atual.estado <> "procurando" then procurarAtualizacao()
    else if id = "catalogo" then
        if botoesDe(id).Count() > 0 then
            m.cat.lendo = true
            m.cat.baixando = m.cat.conta = true
            m.cat.feitas = 0
            m.cat.total = 0
            m.btn = 0
            api("cat", "/catalogo/atualizar", "onCatalogo")
            desenhar()
        end if
    else if id = "listas" then
        ls = listas()
        if m.lin < ls.Count() then
            abrirEditor("lista", m.lin, "LISTA " + (m.lin + 1).ToStr(), "Editar lista", ls[m.lin].fonte)
        else
            abrirEditor("lista", -1, "NOVA LISTA", "Adicionar lista", "https://")
        end if
    else if id = "tmdb" then
        nomes = botoesDe(id)
        if nomes[m.btn] = "Remover" then
            zuGravarConf({ tmdb: "" })
            recarregar()
            m.btn = 0
            desenhar()
        else
            abrirEditor("tmdb", -1, "CHAVE DO TMDB", "Chave da API (v3)", "")
        end if
    else if id = "adultos" then
        zuGravarConf({ adultos: not zuAdultos() })
        recarregar()
        desenhar()
    end if
end sub

function temPainel(id as string) as boolean
    return id = "listas" or botoesDe(id).Count() > 0
end function

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    its = itens()
    id = its[m.sel].id
    if m.zona = "teclado" then
        if key = "down" then
            m.zona = "edbtn"
            m.btn = 0
            desenharEdBtns()
            dicas()
            focar()
        else if key = "back" then
            fecharEditor()
        end if
        return true
    else if m.zona = "edbtn" then
        n = edNomes()
        if key = "left" and m.btn > 0 then
            m.btn = m.btn - 1
        else if key = "right" and m.btn < n.Count() - 1 then
            m.btn = m.btn + 1
        else if key = "up" then
            m.zona = "teclado"
            focar()
        else if key = "OK" then
            acaoEditor(n[m.btn])
            return true
        else if key = "back" then
            fecharEditor()
            return true
        end if
        desenharEdBtns()
        dicas()
        return true
    else if m.zona = "painel" then
        if key = "back" or (key = "left" and (id = "listas" or m.btn = 0)) then
            m.zona = "lista"
        else if id = "listas" then
            n = listas().Count()
            if key = "up" and m.lin > 0 then
                m.lin = m.lin - 1
            else if key = "down" and m.lin < n then
                m.lin = m.lin + 1
            else if key = "OK" then
                acaoPainel(id)
                return true
            end if
        else
            nb = botoesDe(id).Count()
            if key = "left" and m.btn > 0 then
                m.btn = m.btn - 1
            else if key = "right" and m.btn < nb - 1 then
                m.btn = m.btn + 1
            else if key = "OK" then
                acaoPainel(id)
                return true
            end if
        end if
        desenhar()
        return true
    end if
    ' lista
    if key = "up" and m.sel > 0 then
        m.sel = m.sel - 1
    else if key = "down" and m.sel < its.Count() - 1 then
        m.sel = m.sel + 1
    else if (key = "OK" or key = "right") and temPainel(id) then
        m.zona = "painel"
        m.lin = 0
        m.btn = 0
    else if key = "back" or key = "options" then
        m.top.fechar = true
        return true
    end if
    desenhar()
    return true
end function

' ---------- atualização (releases do GitHub; o Boot carrega a mais nova ao abrir) ----------

function subAtualizacao() as string
    if m.atual.estado = "nova" then return "Versão " + m.atual.versao + " disponível"
    return "Versão " + m.versao
end function

function textoAtualizacao() as string
    e = m.atual.estado
    if e = "procurando" then return "Procurando no GitHub..."
    if e = "nova" then return "A versão " + m.atual.versao + " já está no GitHub. Feche e abra o app para usar: ela carrega sozinha."
    if e = "em dia" then return "Esta é a versão mais nova."
    if e = "erro" then return "Não deu para falar com o GitHub agora (" + m.atual.erro + "). O app tenta de novo sempre que abre."
    if m.global.appOrigem = "github" then return "Esta versão veio do GitHub. Sempre que o app abre, ele procura uma mais nova e já usa."
    return "Esta é a versão que veio instalada. Sempre que o app abre, ele procura uma mais nova no GitHub e já usa."
end function

sub procurarAtualizacao()
    m.atual = { estado: "procurando" }
    desenhar()
    t = CreateObject("roSGNode", "Atualizacao")
    t.timeout = 10
    t.observeField("resultado", "onAtualizacao")
    t.control = "RUN"
    m.atualTask = t
end sub

sub onAtualizacao(ev as object)
    r = ev.getData()
    m.atualTask = invalid
    if not r.ok then
        m.atual = { estado: "erro", erro: safeStr(r.erro) }
    else if versaoMaior(r.versao, m.versao) then
        m.atual = { estado: "nova", versao: r.versao }
        ' o Boot usa este endereço na próxima vez, mesmo se o GitHub não responder
        reg = CreateObject("roRegistrySection", "atualizacao")
        reg.Write("versao", r.versao)
        reg.Write("url", r.url)
        reg.Flush()
    else
        m.atual = { estado: "em dia" }
    end if
    m.btn = 0
    desenhar()
end sub

' ---------- catálogo de filmes e séries (o motor baixa do painel; aqui só pede e mostra) ----------

sub pedirCatalogo()
    if m.tasks.DoesExist("cat") then return
    api("cat", "/catalogo", "onCatalogo")
end sub

sub onCatalogo(ev as object)
    m.tasks.Delete("cat")
    res = ev.getData()
    if not res.ok then return
    m.cat = res.data
    ' enquanto baixa, pergunta de novo a cada 2 s para mostrar o andamento
    if ocupado() then m.catTimer.control = "start" else m.catTimer.control = "stop"
    if m.zona <> "teclado" and m.zona <> "edbtn" then desenhar()
end sub

function ocupado() as boolean
    return m.cat <> invalid and (m.cat.lendo = true or m.cat.baixando = true)
end function

' "Lendo os canais" / "Baixando, 18 de 56" (vazio se nada está rodando)
function andamento() as string
    c = m.cat
    if c.lendo = true then return "Lendo os canais"
    if c.baixando = true then
        if c.total > 0 then return "Baixando, " + c.feitas.ToStr() + " de " + c.total.ToStr()
        return "Baixando filmes e séries"
    end if
    return ""
end function

function subCatalogo() as string
    c = m.cat
    if c = invalid then return "..."
    if ocupado() then return andamento()
    t = c.t
    if c.canaisT > t then t = c.canaisT
    if t = 0 then return "Ainda não atualizado"
    return "Atualizado " + quando(t)
end function

function tituloCatalogo() as string
    c = m.cat
    if c = invalid then return "..."
    if ocupado() then return "Atualizando"
    if c.filmes + c.series = 0 then return milhar(c.canais) + " canais"
    return milhar(c.filmes + c.series) + " títulos"
end function

function textoCatalogo() as string
    c = m.cat
    if c = invalid then return ""
    if ocupado() then
        t = andamento()
        if c.baixando = true and c.total > 0 then t = "Baixando filmes e séries: " + c.feitas.ToStr() + " de " + c.total.ToStr() + " categorias"
        return t + ". Dá para usar o app enquanto isso; o que for novo entra quando terminar. Continuar assistindo, Minha lista e Curtidas são mantidos."
    end if
    t = milhar(c.canais) + " canais"
    if c.canaisT > 0 then t = t + ", lidos " + quando(c.canaisT)
    t = t + ". "
    if c.conta <> true then
        t = t + "Filmes e séries vêm da primeira lista do tipo get.php; sem ela, fica só a TV ao vivo. "
    else if c.t > 0 then
        t = t + milhar(c.filmes) + " filmes e " + milhar(c.series) + " séries, baixados " + quando(c.t) + ". "
    end if
    if c.canaisErro = true or c.erro = true then t = t + "A última tentativa falhou em parte; dá para tentar de novo. "
    return t + "O app atualiza sozinho a cada 6 horas; atualize agora se o painel mudou."
end function

' "hoje às 14:20", "ontem às 09:05", "em 24/12 às 18:00"
function quando(t as integer) as string
    d = CreateObject("roDateTime")
    d.FromSeconds(t)
    d.ToLocalTime()
    h = CreateObject("roDateTime")
    h.ToLocalTime()
    hora = " às " + pad2(d.GetHours()) + ":" + pad2(d.GetMinutes())
    dia = d.GetYear() * 1000 + d.GetDayOfMonth() + d.GetMonth() * 40
    hoje = h.GetYear() * 1000 + h.GetDayOfMonth() + h.GetMonth() * 40
    if dia = hoje then return "hoje" + hora
    h.FromSeconds(h.AsSeconds() - 86400)
    if dia = h.GetYear() * 1000 + h.GetDayOfMonth() + h.GetMonth() * 40 then return "ontem" + hora
    return "em " + pad2(d.GetDayOfMonth()) + "/" + pad2(d.GetMonth()) + hora
end function

' 26511 -> "26.511"
function milhar(n as integer) as string
    s = n.ToStr()
    out = ""
    while Len(s) > 3
        out = "." + Right(s, 3) + out
        s = Left(s, Len(s) - 3)
    end while
    return s + out
end function
