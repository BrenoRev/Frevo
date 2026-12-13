import frevo_runtime as _rt

def _frevo_main():
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 3, coluna 1")
    @_rt._frevo_func
    def _fn_somaTudo(_v_precos_0):
        _rt._frevo_set_pos("examples\\03_feira.frevo, linha 4, coluna 5")
        _v_total_1 = 0.0
        _rt._frevo_set_pos("examples\\03_feira.frevo, linha 5, coluna 5")
        for _v_preco_2 in _v_precos_0:
            _rt._frevo_set_pos("examples\\03_feira.frevo, linha 6, coluna 9")
            _v_total_1 = (_v_total_1 + _v_preco_2)
        _rt._frevo_set_pos("examples\\03_feira.frevo, linha 8, coluna 5")
        return _v_total_1
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 11, coluna 1")
    @_rt._frevo_func
    def _fn_avisa(_v_total_3, _v_limite_4):
        _rt._frevo_set_pos("examples\\03_feira.frevo, linha 12, coluna 5")
        if (_v_total_3 > _v_limite_4):
            _rt._frevo_set_pos("examples\\03_feira.frevo, linha 13, coluna 9")
            _rt._frevo_espia("Vixe, painho vai reclamar")
        else:
            _rt._frevo_set_pos("examples\\03_feira.frevo, linha 15, coluna 9")
            _rt._frevo_espia("T\u00e1 massa, deu pra tudo")
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 19, coluna 1")
    _v_precos_5 = [4.5, 6.0, 3.25]
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 20, coluna 1")
    _v_nome_6 = _rt._frevo_pergunta("Quem vai pra feira? ")
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 22, coluna 1")
    _rt._frevo_espia(_rt._frevo_encanga("Bora, ", _v_nome_6))
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 23, coluna 1")
    _rt._frevo_espia(_rt._frevo_quantoTem(_v_precos_5))
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 24, coluna 1")
    _fn_avisa(_fn_somaTudo(_v_precos_5), 10.0)

_rt._frevo_run(_frevo_main)
