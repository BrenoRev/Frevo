import frevo_runtime as _rt

def _frevo_main():
    _rt._frevo_set_pos("examples\\02_passos.frevo, linha 3, coluna 1")
    _v_passos_0 = 0
    _rt._frevo_set_pos("examples\\02_passos.frevo, linha 4, coluna 1")
    _v_energia_1 = 100
    _rt._frevo_set_pos("examples\\02_passos.frevo, linha 5, coluna 1")
    _v_cansado_2 = False
    _rt._frevo_set_pos("examples\\02_passos.frevo, linha 7, coluna 1")
    while (_v_passos_0 < 5):
        _rt._frevo_set_pos("examples\\02_passos.frevo, linha 8, coluna 5")
        _v_passos_0 = (_v_passos_0 + 1)
        _rt._frevo_set_pos("examples\\02_passos.frevo, linha 9, coluna 5")
        _v_energia_1 = (_v_energia_1 - 10)
    _rt._frevo_set_pos("examples\\02_passos.frevo, linha 12, coluna 1")
    if ((_v_energia_1 > 50) and (not _v_cansado_2)):
        _rt._frevo_set_pos("examples\\02_passos.frevo, linha 13, coluna 5")
        _rt._frevo_espia("Massa demais! O frevo continua!")
    else:
        _rt._frevo_set_pos("examples\\02_passos.frevo, linha 15, coluna 5")
        _rt._frevo_espia("Hora de tomar um caldinho e descansar")
    _rt._frevo_set_pos("examples\\02_passos.frevo, linha 19, coluna 1")
    _v_volta_3 = 0
    _rt._frevo_set_pos("examples\\02_passos.frevo, linha 20, coluna 1")
    while True:
        _rt._frevo_set_pos("examples\\02_passos.frevo, linha 21, coluna 5")
        _v_volta_3 = (_v_volta_3 + 1)
        _rt._frevo_set_pos("examples\\02_passos.frevo, linha 22, coluna 5")
        if (_v_volta_3 == 3):
            _rt._frevo_set_pos("examples\\02_passos.frevo, linha 23, coluna 9")
            continue
        _rt._frevo_set_pos("examples\\02_passos.frevo, linha 25, coluna 5")
        if (_v_volta_3 > 5):
            _rt._frevo_set_pos("examples\\02_passos.frevo, linha 26, coluna 9")
            break
        _rt._frevo_set_pos("examples\\02_passos.frevo, linha 28, coluna 5")
        _rt._frevo_espia(_v_volta_3)

_rt._frevo_run(_frevo_main)
