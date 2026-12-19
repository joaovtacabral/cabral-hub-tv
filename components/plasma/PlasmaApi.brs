' Pedido ao motor do Plasma (PlasmaMotor, que roda na própria Roku). As rotas são as mesmas
' a resposta chega pelo campo "resposta" do motor.

sub init()
    m.top.functionName = "run"
end sub

sub run()
    motor = m.global.plasmaMotor
    if motor = invalid then
        m.top.result = { ok: false, error: "o Plasma não iniciou" }
        return
    end if
    p = CreateObject("roMessagePort")
    motor.observeFieldScoped("resposta", p)
    id = CreateObject("roDeviceInfo").GetRandomUUID()
    motor.pedido = { id: id, path: m.top.path }
    relogio = CreateObject("roTimespan")
    while true
        falta = m.top.timeout * 1000 - relogio.TotalMilliseconds()
        if falta <= 0 then exit while
        msg = wait(falta, p)
        if type(msg) = "roSGNodeEvent" then
            r = msg.getData()
            if r <> invalid and r.id = id then
                motor.unobserveFieldScoped("resposta")
                if r.ok = true then
                    m.top.result = { ok: true, data: r.data }
                else
                    m.top.result = { ok: false, error: safeStr(r.error) }
                end if
                return
            end if
        end if
    end while
    motor.unobserveFieldScoped("resposta")
    m.top.result = { ok: false, error: "demorou demais" }
end sub
