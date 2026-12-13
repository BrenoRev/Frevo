import math
import sys
from decimal import Decimal

_frevo_pos = ""


class FrevoRuntimeError(Exception):
    def __init__(self, message: str, pos: str = "") -> None:
        super().__init__(message)
        self.message = message
        self.pos = pos

    def format_error(self) -> str:
        if self.pos:
            return f"{self.pos}: {self.message}"
        return self.message


def _frevo_set_pos(pos: str) -> None:
    global _frevo_pos
    _frevo_pos = pos


def _frevo_func(fn):
    def wrapper(*args):
        global _frevo_pos
        prev_pos = _frevo_pos
        try:
            return fn(*args)
        finally:
            _frevo_pos = prev_pos

    return wrapper


def _frevo_run(main_fn) -> None:
    if hasattr(sys, "set_int_max_str_digits"):
        sys.set_int_max_str_digits(0)

    try:
        sys.stdin.reconfigure(encoding="utf-8", newline="\n")
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    except AttributeError:
        pass

    try:
        main_fn()
    except FrevoRuntimeError as err:
        sys.stderr.write("Eita, deu ruim rodando o programa:\n")
        sys.stderr.write(err.format_error() + "\n")
        sys.exit(1)
    except RecursionError:
        err = FrevoRuntimeError("limite de recursão excedido", _frevo_pos)
        sys.stderr.write("Eita, deu ruim rodando o programa:\n")
        sys.stderr.write(err.format_error() + "\n")
        sys.exit(1)


def _frevo_format_float(x: float) -> str:
    if math.isnan(x):
        return "NaN"
    if math.isinf(x):
        return "-Infinity" if x < 0 else "Infinity"
    text = format(Decimal(str(x)), "f")
    if "." not in text:
        text += ".0"
    return text


def _frevo_render_item(value) -> str:
    if isinstance(value, str):
        return f'"{value}"'
    return _frevo_render(value)


def _frevo_render(value) -> str:
    if value is None:
        return "Nadica"
    # bool é subclasse de int em Python; precisa ser verificado antes.
    if isinstance(value, bool):
        return "Certo" if value else "Errado"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        return _frevo_format_float(value)
    if isinstance(value, str):
        return value
    if isinstance(value, list):
        return "[" + ", ".join(_frevo_render_item(v) for v in value) + "]"
    raise FrevoRuntimeError(
        f"erro interno, valor inesperado: {type(value).__name__}", _frevo_pos
    )


def _frevo_div_int(a: int, b: int) -> int:
    if b == 0:
        raise FrevoRuntimeError("divisão por zero", _frevo_pos)
    return a // b


def _frevo_div_float(a: float, b: float) -> float:
    if b == 0.0:
        raise FrevoRuntimeError("divisão por zero", _frevo_pos)
    return a / b


def _frevo_div(a, b):
    if type(a) is int and type(b) is int:
        return _frevo_div_int(a, b)
    return _frevo_div_float(a, b)


def _frevo_mod(a: int, b: int) -> int:
    if b == 0:
        raise FrevoRuntimeError("divisão por zero", _frevo_pos)
    return a % b


def _frevo_espia(value) -> None:
    sys.stdout.write(_frevo_render(value) + "\n")
    sys.stdout.flush()
    return None


def _frevo_pergunta(prompt: str) -> str:
    sys.stdout.write(prompt)
    sys.stdout.flush()
    line = sys.stdin.readline()
    if line == "":
        raise FrevoRuntimeError(
            "pergunta ficou sem resposta: a entrada acabou", _frevo_pos
        )
    if line.endswith("\r\n"):
        return line[:-2]
    if line.endswith("\n"):
        return line[:-1]
    return line


def _frevo_encanga(a: str, b: str) -> str:
    return a + b


def _frevo_quantoTem(x) -> int:
    return len(x)


def _frevo_bota(xs: list, item) -> list:
    return [*xs, item]


def _frevo_tira(xs: list) -> list:
    if len(xs) == 0:
        raise FrevoRuntimeError("não dá pra tirar de uma ruma vazia", _frevo_pos)
    return xs[:-1]


def _frevo_pega(xs: list, idx: int):
    if idx < 0 or idx >= len(xs):
        raise FrevoRuntimeError(
            f"índice {idx} fora da ruma de tamanho {len(xs)}", _frevo_pos
        )
    return xs[idx]


def _frevo_aplica(xs: list, fn) -> list:
    return [fn(item) for item in xs]


def _frevo_enxuga(xs: list, init, fn):
    acc = init
    for item in xs:
        acc = fn(acc, item)
    return acc


def _frevo_raiz(x: float) -> float:
    if math.isnan(x) or x < 0.0:
        raise FrevoRuntimeError(
            "não dá pra tirar raiz quadrada de número negativo", _frevo_pos
        )
    return math.sqrt(x)


def _frevo_potencia(a: float, b: float) -> float:
    if a == 0.0 and b < 0.0:
        raise FrevoRuntimeError(
            "não dá pra elevar zero a expoente negativo", _frevo_pos
        )
    try:
        res = math.pow(a, b)
    except ValueError:
        raise FrevoRuntimeError(
            "potencia não definida para esses valores", _frevo_pos
        )
    except OverflowError:
        raise FrevoRuntimeError(
            "resultado de potencia fora da faixa de Quebrado", _frevo_pos
        )
    if math.isnan(res):
        raise FrevoRuntimeError(
            "potencia não definida para esses valores", _frevo_pos
        )
    if math.isinf(res):
        raise FrevoRuntimeError(
            "resultado de potencia fora da faixa de Quebrado", _frevo_pos
        )
    return res


def _frevo_to_whole(convert, x: float) -> int:
    if math.isnan(x) or math.isinf(x):
        raise FrevoRuntimeError(
            "não dá pra converter esse Quebrado para Numero", _frevo_pos
        )
    return int(convert(x))


def _frevo_arredonda(x: float) -> int:
    # round() do Python 3 usa round-half-to-even, igual ao round do Haskell.
    return _frevo_to_whole(round, x)


def _frevo_chao(x: float) -> int:
    return _frevo_to_whole(math.floor, x)


def _frevo_teto(x: float) -> int:
    return _frevo_to_whole(math.ceil, x)


def _frevo_absoluto(x: float) -> float:
    return abs(x)


def _frevo_maiuscula(s: str) -> str:
    return s.upper()


def _frevo_minuscula(s: str) -> str:
    return "".join(c.lower() for c in s)


def _frevo_parte(s: str, sep: str) -> list:
    if sep == "":
        raise FrevoRuntimeError("parte não aceita separador vazio", _frevo_pos)
    return s.split(sep)


def _frevo_troca(s: str, old: str, new: str) -> str:
    return s.replace(old, new)


def _frevo_temTexto(s: str, sub: str) -> bool:
    return sub in s
