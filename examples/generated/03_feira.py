import frevo_runtime as _rt

def _frevo_main():
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 3, coluna 1")
    @_rt._frevo_func
    def _f_somaTudo(_f_precos):
        _rt._frevo_set_pos("examples\\03_feira.frevo, linha 4, coluna 5")
        _f_total = 0.0
        _rt._frevo_set_pos("examples\\03_feira.frevo, linha 5, coluna 5")
        for _f_preco in _f_precos:
            _rt._frevo_set_pos("examples\\03_feira.frevo, linha 6, coluna 9")
            _f_total = (_f_total + _f_preco)
        _rt._frevo_set_pos("examples\\03_feira.frevo, linha 8, coluna 5")
        return _f_total
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 11, coluna 1")
    @_rt._frevo_func
    def _f_avisa(_f_total, _f_limite):
        _rt._frevo_set_pos("examples\\03_feira.frevo, linha 12, coluna 5")
        if (_f_total > _f_limite):
            _rt._frevo_set_pos("examples\\03_feira.frevo, linha 13, coluna 9")
            _rt._frevo_espia("Vixe, painho vai reclamar")
        else:
            _rt._frevo_set_pos("examples\\03_feira.frevo, linha 15, coluna 9")
            _rt._frevo_espia("T\225 massa, deu pra tudo")
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 19, coluna 1")
    _f_precos = [4.5, 6.0, 3.25]
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 20, coluna 1")
    _f_nome = _rt._frevo_pergunta("Quem vai pra feira? ")
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 22, coluna 1")
    _rt._frevo_espia(_rt._frevo_encanga("Bora, ", _f_nome))
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 23, coluna 1")
    _rt._frevo_espia(_rt._frevo_quantoTem(_f_precos))
    _rt._frevo_set_pos("examples\\03_feira.frevo, linha 24, coluna 1")
    _f_avisa(_f_somaTudo(_f_precos), 10.0)

_rt._frevo_run(_frevo_main)
