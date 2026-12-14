import io
import sys
import unittest
from unittest.mock import patch

import frevo_runtime as rt


class TestRenderEEspia(unittest.TestCase):
    def setUp(self):
        rt._frevo_set_pos("")

    def test_espia_escreve_numero_prosa_certeza_e_nadica(self):
        out = io.StringIO()
        with patch("sys.stdout", out):
            rt._frevo_espia(42)
            rt._frevo_espia("oxe")
            rt._frevo_espia(True)
            rt._frevo_espia(False)
            rt._frevo_espia(None)
        self.assertEqual(out.getvalue(), "42\noxe\nCerto\nErrado\nNadica\n")

    def test_espia_escreve_quebrado_sem_notacao_cientifica(self):
        out = io.StringIO()
        with patch("sys.stdout", out):
            rt._frevo_espia(4.5)
            rt._frevo_espia(0.01)
            rt._frevo_espia(1.0e7)
            rt._frevo_espia(1.0e-5)
        self.assertEqual(out.getvalue(), "4.5\n0.01\n10000000.0\n0.00001\n")

    def test_espia_escreve_ruma_aninhada_e_vazia(self):
        out = io.StringIO()
        with patch("sys.stdout", out):
            rt._frevo_espia([1, 2])
            rt._frevo_espia([["a"], []])
            rt._frevo_espia([])
            rt._frevo_espia([True, 1, False, 0])
        self.assertEqual(
            out.getvalue(),
            '[1, 2]\n[["a"], []]\n[]\n[Certo, 1, Errado, 0]\n',
        )


class TestAritmetica(unittest.TestCase):
    def setUp(self):
        rt._frevo_set_pos("t, linha 1, coluna 1")

    def test_divisao_inteira_arredonda_para_baixo(self):
        self.assertEqual(rt._frevo_div_int(7, 2), 3)
        self.assertEqual(rt._frevo_div_int(-7, 2), -4)

    def test_divisao_quebrado(self):
        self.assertEqual(rt._frevo_div_float(7.0, 2.0), 3.5)

    def test_divisao_gerada_usa_o_helper_especifico_do_tipo(self):
        self.assertEqual(rt._frevo_div_int(7, 2), 3)
        self.assertEqual(rt._frevo_div_int(-7, 2), -4)
        self.assertEqual(rt._frevo_div_float(7.0, 2.0), 3.5)
        with self.assertRaises(rt.FrevoRuntimeError):
            rt._frevo_div_int(7, 0)
        with self.assertRaises(rt.FrevoRuntimeError):
            rt._frevo_div_float(7.0, 0.0)

    def test_resto_segue_sinal_do_divisor(self):
        self.assertEqual(rt._frevo_mod(7, 2), 1)
        self.assertEqual(rt._frevo_mod(-7, 2), 1)
        self.assertEqual(rt._frevo_mod(7, -2), -1)
        self.assertEqual(rt._frevo_mod(6, 3), 0)

    def test_divisao_e_resto_por_zero_falham_com_posicao(self):
        for fn, args in [
            (rt._frevo_div_int, (1, 0)),
            (rt._frevo_div_float, (1.5, 0.0)),
            (rt._frevo_div_float, (1.5, -0.0)),
            (rt._frevo_mod, (5, 0)),
        ]:
            with self.assertRaises(rt.FrevoRuntimeError) as ctx:
                fn(*args)
            self.assertEqual(ctx.exception.format_error(), "t, linha 1, coluna 1: divisão por zero")


class TestPrelude(unittest.TestCase):
    def setUp(self):
        rt._frevo_set_pos("t, linha 1, coluna 1")

    def test_pergunta_mostra_prompt_e_le_linha_com_crlf(self):
        out = io.StringIO()
        inp = io.StringIO("Maria\r\n")
        with patch("sys.stdout", out), patch("sys.stdin", inp):
            resposta = rt._frevo_pergunta("Nome? ")
        self.assertEqual(out.getvalue(), "Nome? ")
        self.assertEqual(resposta, "Maria")

    def test_pergunta_aceita_linha_vazia(self):
        out = io.StringIO()
        inp = io.StringIO("\n")
        with patch("sys.stdout", out), patch("sys.stdin", inp):
            self.assertEqual(rt._frevo_pergunta("? "), "")

    def test_pergunta_sem_entrada_falha(self):
        out = io.StringIO()
        inp = io.StringIO("")
        with patch("sys.stdout", out), patch("sys.stdin", inp):
            with self.assertRaises(rt.FrevoRuntimeError) as ctx:
                rt._frevo_pergunta("? ")
        self.assertEqual(out.getvalue(), "? ")
        self.assertEqual(
            ctx.exception.format_error(),
            "t, linha 1, coluna 1: pergunta ficou sem resposta: a entrada acabou",
        )

    def test_encanga_e_quantoTem(self):
        self.assertEqual(rt._frevo_encanga("Bora, ", "Painho"), "Bora, Painho")
        self.assertEqual(rt._frevo_quantoTem([1, 2, 3]), 3)
        self.assertEqual(rt._frevo_quantoTem("ação"), 4)
        self.assertEqual(rt._frevo_quantoTem(""), 0)

    def test_bota_tira_e_pega_nao_alteram_lista_original(self):
        xs = [10, 20]
        ys = rt._frevo_bota(xs, 30)
        zs = rt._frevo_tira(ys)
        self.assertEqual(xs, [10, 20])
        self.assertEqual(ys, [10, 20, 30])
        self.assertEqual(zs, [10, 20])
        self.assertEqual(rt._frevo_pega(ys, 0), 10)
        self.assertEqual(rt._frevo_pega(ys, 2), 30)
        self.assertEqual(rt._frevo_bota([], 7), [7])

    def test_tira_em_ruma_vazia_falha(self):
        with self.assertRaises(rt.FrevoRuntimeError) as ctx:
            rt._frevo_tira([])
        self.assertEqual(
            ctx.exception.format_error(),
            "t, linha 1, coluna 1: não dá pra tirar de uma ruma vazia",
        )

    def test_pega_fora_dos_limites_rejeita_negativo_e_grande(self):
        for xs, idx, msg in [
            ([10, 20], 2, "índice 2 fora da ruma de tamanho 2"),
            ([10, 20], -1, "índice -1 fora da ruma de tamanho 2"),
            ([10], 18446744073709551616, "índice 18446744073709551616 fora da ruma de tamanho 1"),
        ]:
            with self.assertRaises(rt.FrevoRuntimeError) as ctx:
                rt._frevo_pega(xs, idx)
            self.assertEqual(ctx.exception.format_error(), f"t, linha 1, coluna 1: {msg}")

    def test_aplica_e_enxuga(self):
        dobro = lambda x: x * 2
        sub = lambda acc, x: acc - x
        self.assertEqual(rt._frevo_aplica([1, 2, 3], dobro), [2, 4, 6])
        self.assertEqual(rt._frevo_aplica([], dobro), [])
        self.assertEqual(rt._frevo_aplica([4.0, 9.0, 16.0], rt._frevo_raiz), [2.0, 3.0, 4.0])
        self.assertEqual(rt._frevo_enxuga([1, 2, 3], 10, sub), 4)
        self.assertEqual(rt._frevo_enxuga([], 10, sub), 10)
        self.assertEqual(rt._frevo_enxuga(["a", "b", "c"], "", rt._frevo_encanga), "abc")


class TestModulosStdlib(unittest.TestCase):
    def setUp(self):
        rt._frevo_set_pos("t, linha 2, coluna 1")

    def test_matematica_casos_validos(self):
        self.assertEqual(rt._frevo_raiz(9.0), 3.0)
        self.assertEqual(rt._frevo_potencia(2.0, 3.0), 8.0)
        self.assertEqual(rt._frevo_arredonda(2.6), 3)
        self.assertEqual(rt._frevo_arredonda(2.5), 2)
        self.assertEqual(rt._frevo_arredonda(3.5), 4)
        self.assertEqual(rt._frevo_chao(2.9), 2)
        self.assertEqual(rt._frevo_teto(2.1), 3)
        self.assertEqual(rt._frevo_absoluto(-4.5), 4.5)

    def test_matematica_erros_de_dominio(self):
        casos = [
            (rt._frevo_raiz, (-1.0,), "não dá pra tirar raiz quadrada de número negativo"),
            (rt._frevo_raiz, (float("nan"),), "não dá pra tirar raiz quadrada de número negativo"),
            (rt._frevo_potencia, (0.0, -1.0), "não dá pra elevar zero a expoente negativo"),
            (rt._frevo_potencia, (-2.0, 0.5), "potencia não definida para esses valores"),
            (rt._frevo_potencia, (10.0, 400.0), "resultado de potencia fora da faixa de Quebrado"),
            (rt._frevo_chao, (float("inf"),), "não dá pra converter esse Quebrado para Numero"),
            (rt._frevo_teto, (float("-inf"),), "não dá pra converter esse Quebrado para Numero"),
            (rt._frevo_arredonda, (float("nan"),), "não dá pra converter esse Quebrado para Numero"),
        ]
        for fn, args, msg in casos:
            with self.assertRaises(rt.FrevoRuntimeError) as ctx:
                fn(*args)
            self.assertEqual(ctx.exception.format_error(), f"t, linha 2, coluna 1: {msg}")

    def test_texto_casos_validos_e_separador_vazio(self):
        self.assertEqual(rt._frevo_maiuscula("ação"), "AÇÃO")
        self.assertEqual(rt._frevo_minuscula("AÇÃO"), "ação")
        self.assertEqual(rt._frevo_parte("a,b,c", ","), ["a", "b", "c"])
        self.assertEqual(rt._frevo_troca("banana", "na", "RA"), "baRARA")
        self.assertEqual(rt._frevo_troca("ab", "", "-"), "-a-b-")
        self.assertTrue(rt._frevo_temTexto("recife", "cif"))
        self.assertFalse(rt._frevo_temTexto("recife", "xyz"))

        with self.assertRaises(rt.FrevoRuntimeError) as ctx:
            rt._frevo_parte("a,b", "")
        self.assertEqual(
            ctx.exception.format_error(),
            "t, linha 2, coluna 1: parte não aceita separador vazio",
        )


class TestPosicaoEExecucao(unittest.TestCase):
    def test_erro_dentro_de_funcao_aponta_comando_interno_e_restaura_posicao(self):
        @rt._frevo_func
        def fn_inv(x):
            rt._frevo_set_pos("lib/calc.frevo, linha 2, coluna 3")
            return rt._frevo_div_int(10, x)

        rt._frevo_set_pos("main.frevo, linha 2, coluna 1")
        self.assertEqual(fn_inv(2), 5)
        self.assertEqual(rt._frevo_pos, "main.frevo, linha 2, coluna 1")

        with self.assertRaises(rt.FrevoRuntimeError) as ctx:
            rt._frevo_aplica([2, 0], fn_inv)
        self.assertEqual(
            ctx.exception.format_error(),
            "lib/calc.frevo, linha 2, coluna 3: divisão por zero",
        )
        self.assertEqual(rt._frevo_pos, "main.frevo, linha 2, coluna 1")

    def test_frevo_run_formata_erro_no_stderr_e_encerra_com_codigo_1(self):
        err = io.StringIO()

        def programa():
            rt._frevo_set_pos("t, linha 2, coluna 1")
            rt._frevo_div_int(1, 0)

        with patch("sys.stderr", err):
            with self.assertRaises(SystemExit) as ctx:
                rt._frevo_run(programa)
        self.assertEqual(ctx.exception.code, 1)
        self.assertEqual(
            err.getvalue(),
            "Eita, deu ruim rodando o programa:\nt, linha 2, coluna 1: divisão por zero\n",
        )

    def test_simulacao_exemplo_04_oficina(self):
        @rt._frevo_func
        def fn_dobro(x):
            return x * 2

        @rt._frevo_func
        def fn_soma(acc, x):
            return acc + x

        @rt._frevo_func
        def fn_hipotenusa(a, b):
            return rt._frevo_raiz(rt._frevo_potencia(a, 2.0) + rt._frevo_potencia(b, 2.0))

        out = io.StringIO()
        with patch("sys.stdout", out):
            base = [1, 2, 3]
            aumentada = rt._frevo_bota(base, 4)
            reduzida = rt._frevo_tira(aumentada)
            rt._frevo_espia(rt._frevo_pega(aumentada, 3))
            rt._frevo_espia(reduzida)
            dobrados = rt._frevo_aplica(aumentada, fn_dobro)
            total = rt._frevo_enxuga(dobrados, 0, fn_soma)
            rt._frevo_espia(dobrados)
            rt._frevo_espia(total)
            rt._frevo_espia(rt._frevo_mod(17, 5))
            rt._frevo_espia(fn_hipotenusa(3.0, 4.0))
            rt._frevo_espia(rt._frevo_arredonda(3.6))
            rt._frevo_espia(rt._frevo_chao(3.9))
            rt._frevo_espia(rt._frevo_teto(3.1))
            rt._frevo_espia(rt._frevo_absoluto(-7.5))
            palavras = rt._frevo_parte("recife,olinda,caruaru", ",")
            gritadas = rt._frevo_aplica(palavras, rt._frevo_maiuscula)
            rt._frevo_espia(gritadas)
            rt._frevo_espia(rt._frevo_minuscula("FREVO"))
            rt._frevo_espia(rt._frevo_troca("bom dia, recife", "recife", "olinda"))
            rt._frevo_espia(rt._frevo_temTexto("frevo pernambucano", "frevo"))

        esperado = (
            '4\n[1, 2, 3]\n[2, 4, 6, 8]\n20\n2\n5.0\n4\n3\n4\n7.5\n'
            '["RECIFE", "OLINDA", "CARUARU"]\nfrevo\nbom dia, olinda\nCerto\n'
        )
        self.assertEqual(out.getvalue(), esperado)

class TestEquivalenciaInterpretador(unittest.TestCase):
    def setUp(self):
        rt._frevo_set_pos("")

    def test_espia_numero_com_mais_de_4300_digitos(self):
        out = io.StringIO()
        x = 10
        for _ in range(13):
            x = x * x

        def programa():
            rt._frevo_espia(x)

        old_limit = (
            sys.get_int_max_str_digits()
            if hasattr(sys, "set_int_max_str_digits")
            else None
        )
        try:
            with patch("sys.stdout", out):
                rt._frevo_run(programa)
        finally:
            if old_limit is not None:
                sys.set_int_max_str_digits(old_limit)

        self.assertEqual(out.getvalue(), "1" + "0" * 8192 + "\n")

    def test_recursao_profunda_vira_erro_de_execucao_da_frevo(self):
        err = io.StringIO()

        @rt._frevo_func
        def fn_desce(n):
            if n == 0:
                return 0
            return fn_desce(n - 1)

        def programa():
            rt._frevo_set_pos("t, linha 5, coluna 1")
            fn_desce(100000)

        with patch("sys.stderr", err):
            with self.assertRaises(SystemExit) as ctx:
                rt._frevo_run(programa)
        self.assertEqual(ctx.exception.code, 1)
        self.assertEqual(
            err.getvalue(),
            "Eita, deu ruim rodando o programa:\nt, linha 5, coluna 1: limite de recursão excedido\n",
        )

    def test_pergunta_preserva_cr_sozinho_na_entrada(self):
        raw = io.TextIOWrapper(io.BytesIO(b"a\rb\n"), encoding="utf-8", newline=None)
        out = io.StringIO()
        lido = []

        def programa():
            lido.append(rt._frevo_pergunta(""))

        with patch("sys.stdin", raw), patch("sys.stdout", out):
            rt._frevo_run(programa)

        self.assertEqual(lido, ["a\rb"])
        self.assertEqual(rt._frevo_quantoTem(lido[0]), 3)

        with patch("sys.stdin", io.StringIO("a\r")), patch("sys.stdout", io.StringIO()):
            self.assertEqual(rt._frevo_pergunta(""), "a\r")

    def test_minuscula_nao_aplica_regra_do_sigma_final(self):
        self.assertEqual(rt._frevo_minuscula("ΣΑΣ"), "σασ")
        self.assertEqual(rt._frevo_minuscula("İ"), "i\u0307")

if __name__ == "__main__":
    unittest.main()
