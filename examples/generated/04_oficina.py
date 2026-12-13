import frevo_runtime as _rt

def _frevo_main():
    _rt._frevo_set_pos("examples\\lib\\calculos.frevo, linha 3, coluna 1")
    pass
    _rt._frevo_set_pos("examples\\lib\\calculos.frevo, linha 5, coluna 1")
    @_rt._frevo_func
    def _f_dobro(_f_x):
        _rt._frevo_set_pos("examples\\lib\\calculos.frevo, linha 6, coluna 5")
        return (_f_x * 2)
    _rt._frevo_set_pos("examples\\lib\\calculos.frevo, linha 9, coluna 1")
    @_rt._frevo_func
    def _f_soma(_f_acc, _f_x):
        _rt._frevo_set_pos("examples\\lib\\calculos.frevo, linha 10, coluna 5")
        return (_f_acc + _f_x)
    _rt._frevo_set_pos("examples\\lib\\calculos.frevo, linha 13, coluna 1")
    @_rt._frevo_func
    def _f_hipotenusa(_f_a, _f_b):
        _rt._frevo_set_pos("examples\\lib\\calculos.frevo, linha 14, coluna 5")
        return _rt._frevo_raiz((_rt._frevo_potencia(_f_a, 2.0) + _rt._frevo_potencia(_f_b, 2.0)))
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 4, coluna 1")
    pass
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 5, coluna 1")
    pass
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 7, coluna 1")
    _f_base = [1, 2, 3]
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 8, coluna 1")
    _f_aumentada = _rt._frevo_bota(_f_base, 4)
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 9, coluna 1")
    _f_reduzida = _rt._frevo_tira(_f_aumentada)
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 11, coluna 1")
    _rt._frevo_espia(_rt._frevo_pega(_f_aumentada, 3))
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 12, coluna 1")
    _rt._frevo_espia(_f_reduzida)
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 14, coluna 1")
    _f_dobrados = _rt._frevo_aplica(_f_aumentada, _f_dobro)
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 15, coluna 1")
    _f_total = _rt._frevo_enxuga(_f_dobrados, 0, _f_soma)
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 16, coluna 1")
    _rt._frevo_espia(_f_dobrados)
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 17, coluna 1")
    _rt._frevo_espia(_f_total)
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 18, coluna 1")
    _rt._frevo_espia(_rt._frevo_mod(17, 5))
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 20, coluna 1")
    _rt._frevo_espia(_f_hipotenusa(3.0, 4.0))
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 21, coluna 1")
    _rt._frevo_espia(_rt._frevo_arredonda(3.6))
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 22, coluna 1")
    _rt._frevo_espia(_rt._frevo_chao(3.9))
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 23, coluna 1")
    _rt._frevo_espia(_rt._frevo_teto(3.1))
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 24, coluna 1")
    _rt._frevo_espia(_rt._frevo_absoluto((-7.5)))
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 26, coluna 1")
    _f_palavras = _rt._frevo_parte("recife,olinda,caruaru", ",")
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 27, coluna 1")
    _f_gritadas = _rt._frevo_aplica(_f_palavras, _rt._frevo_maiuscula)
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 28, coluna 1")
    _rt._frevo_espia(_f_gritadas)
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 29, coluna 1")
    _rt._frevo_espia(_rt._frevo_minuscula("FREVO"))
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 30, coluna 1")
    _rt._frevo_espia(_rt._frevo_troca("bom dia, recife", "recife", "olinda"))
    _rt._frevo_set_pos("examples\\04_oficina.frevo, linha 31, coluna 1")
    _rt._frevo_espia(_rt._frevo_temTexto("frevo pernambucano", "frevo"))

_rt._frevo_run(_frevo_main)
