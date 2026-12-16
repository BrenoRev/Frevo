import os
from pathlib import Path
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[1]


def run(command, input_text="", env=None, encoding="utf-8"):
    return subprocess.run(
        command,
        cwd=ROOT,
        env=env,
        input=input_text,
        capture_output=True,
        text=True,
        encoding=encoding,
    )


def assert_equivalent(executable, runtime_env, source, input_text=""):
    with tempfile.TemporaryDirectory() as temp_dir:
        generated = Path(temp_dir) / "gerado.py"
        compile_result = run(
            [str(executable), "-o", str(generated), str(source)]
        )
        if compile_result.returncode != 0:
            raise AssertionError(
                f"Falha ao gerar Python para {source}:\n{compile_result.stderr}"
            )

        interpreted = run([str(executable), str(source)], input_text)
        executed = run([sys.executable, str(generated)], input_text, runtime_env)
        expected = (
            interpreted.returncode,
            interpreted.stdout,
            interpreted.stderr,
        )
        actual = (executed.returncode, executed.stdout, executed.stderr)
        if expected != actual:
            raise AssertionError(
                f"Interpretador e Python divergiram para {source}:\n"
                f"interpretador={expected!r}\nPython={actual!r}"
            )


def main():
    bin_encoding = "cp850" if os.name == "nt" else "utf-8"
    executable_result = run(
        ["cabal", "list-bin", "exe:Frevo"], encoding=bin_encoding
    )
    if executable_result.returncode != 0:
        raise AssertionError(executable_result.stderr)
    executable = Path(executable_result.stdout.strip())

    runtime_env = os.environ.copy()
    python_paths = [str(ROOT / "runtime")]
    if runtime_env.get("PYTHONPATH"):
        python_paths.append(runtime_env["PYTHONPATH"])
    runtime_env["PYTHONPATH"] = os.pathsep.join(python_paths)

    for source in sorted((ROOT / "examples").glob("*.frevo")):
        assert_equivalent(executable, runtime_env, source, "Painho\n")

    with tempfile.TemporaryDirectory() as temp_dir:
        temp = Path(temp_dir)
        shadowing = temp / "sombra.frevo"
        shadowing.write_text(
            'Numero x = 7\n'
            'se Certo então\n'
            ' Prosa x = "ação"\n'
            ' espia(x)\n'
            'cabousse\n'
            'espia(x)\n',
            encoding="utf-8",
        )
        assert_equivalent(executable, runtime_env, shadowing)

        namespaces = temp / "funcoes.frevo"
        namespaces.write_text(
            "função raiz(Numero x) -> Numero devolve x * x cabousse\n"
            "Numero raiz = 99\n"
            "espia(raiz(5))\n"
            "espia(raiz)\n"
            "espia(aplica([2, 3], raiz))\n",
            encoding="utf-8",
        )
        assert_equivalent(executable, runtime_env, namespaces)

        unicode_source = temp / "ação.frevo"
        unicode_source.write_text(
            'Numero ﬁ = 7\n'
            'Numero fi = 2\n'
            'espia("ação — café")\n'
            'espia(ﬁ / fi)\n'
            'espia(7.0 / 2.0)\n',
            encoding="utf-8",
        )
        assert_equivalent(executable, runtime_env, unicode_source)

        escaped_source = temp / "escapes.frevo"
        escaped_source.write_text(
            r'espia("aspas: \" e barra: \\")' + "\n"
            + r'espia("linha\nquebrada")' + "\n",
            encoding="utf-8",
        )
        assert_equivalent(executable, runtime_env, escaped_source)

        # A condição roda de novo a cada volta: o erro nela aponta o
        # enquanto, não o último comando do corpo.
        while_error = temp / "enquanto.frevo"
        while_error.write_text(
            "Numero i = 2\n"
            "enquanto 10 / i > 0 faça\n"
            "    espia(i)\n"
            "    i = i - 1\n"
            "cabousse\n",
            encoding="utf-8",
        )
        assert_equivalent(executable, runtime_env, while_error)

        unicode_error = temp / "divisão-ação.frevo"
        unicode_error.write_text(
            'espia("antes")\nespia(1 / 0)\n', encoding="utf-8"
        )
        assert_equivalent(executable, runtime_env, unicode_error)

    print("Equivalência do interpretador e do Python gerado: tudo certo.")


if __name__ == "__main__":
    main()
