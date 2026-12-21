' Lê a playlist do canal a cada 2 s até ter pelo menos 3 pedaços somando 20 s de vídeo
' (a Roku começa perto do fim da playlist; com menos que isso ela fica sem folga e engasga).
' Canal que já estava no ar passa na primeira leitura. Desiste em 35 s.

sub init()
    m.top.functionName = "esperar"
end sub

sub esperar()
    re = CreateObject("roRegex", "#EXTINF:([\d.]+)", "")
    relogio = CreateObject("roTimespan")
    while relogio.TotalMilliseconds() < 35000
        porta = CreateObject("roMessagePort")
        x = zuTransfer(m.top.url, m.top.hdr)
        x.SetMessagePort(porta)
        corpo = ""
        if x.AsyncGetToString() then
            msg = wait(8000, porta)
            if type(msg) = "roUrlEvent" and msg.GetResponseCode() = 200 then
                corpo = msg.GetString()
            else
                x.AsyncCancel()
            end if
        end if
        if Left(corpo.Trim(), 7) <> "#EXTM3U" then exit while ' não é playlist: o player decide
        pedacos = 0
        total = 0.0
        for each linha in corpo.Tokenize(Chr(10))
            mt = re.Match(linha)
            if mt.Count() > 1 then
                pedacos = pedacos + 1
                total = total + Val(mt[1])
            end if
        end for
        if pedacos >= 3 and total >= 20 then exit while
        if Instr(1, corpo, "#EXT-X-ENDLIST") > 0 then exit while
        sleep(2000)
    end while
    m.top.pronto = true
end sub
