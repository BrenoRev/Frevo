{-# LANGUAGE OverloadedStrings #-}
module Frevo.OptimizeSpec (spec) where

import Control.Monad (forM_)
import Data.Text (Text)
import Frevo.AST (Op (..))
import Frevo.Optimize (optimizeProgram)
import Frevo.TAC
import Frevo.TACHelper
import Frevo.TypedAST (TStmt)
import Frevo.Value (Value (..))
import Test.Hspec

int :: Integer -> Operand
int = OConst . VInt

optimizedMain :: Text -> IO [Instr]
optimizedMain src = mainOf . optimizeProgram . snd <$> compileText src

defines :: Name -> [Instr] -> Bool
defines x = any ((== Just x) . instrDef)

isDivision :: Instr -> Bool
isDivision (Bin _ Div _ _) = True
isDivision _ = False

-- Interpretador da AST, TAC sem otimizar e TAC otimizado: os três precisam
-- dar a mesma saída e o mesmo erro, na mesma posição.
equivalent :: [String] -> IO ([TStmt], Program) -> Expectation
equivalent input compiled = do
  (typed, tac) <- compiled
  expected <- runInterpreter input typed
  runTACProgram input tac `shouldReturn` expected
  runTACProgram input (optimizeProgram tac) `shouldReturn` expected

spec :: Spec
spec = do
  describe "propagação de constantes e folding" $ do
    it "calcula a conta entre constantes na compilação" $
      optimizedMain "espia(2 * 3 + 1)" `shouldReturn` [Call Nothing "espia" [int 7]]

    it "não calcula divisão por zero: o erro fica para a execução" $ do
      code <- optimizedMain "espia(1 / 0)"
      code `shouldSatisfy` any isDivision

    it "leva a constante de antes do laço para dentro dele" $ do
      code <- optimizedMain "Numero n = 3\nNumero i = 0\nenquanto i < n faça\n i = i + 1\ncabousse\nespia(i)"
      code `shouldContain` [Bin "t5" Lt (OVar "i.2") (int 3)]
      code `shouldNotSatisfy` defines "n.1"

    it "não trata como constante a variável que o laço muda" $ do
      code <- optimizedMain "Numero i = 0\nenquanto i < 3 faça\n i = i + 1\ncabousse\nespia(i)"
      code `shouldContain` [Call Nothing "espia" [OVar "i.1"]]

    it "valores diferentes chegando por caminhos diferentes não viram constante" $ do
      code <- optimizedMain "Numero x = 1\nse pergunta(\"\") == \"s\" então\n x = 2\ncabousse\nespia(x)"
      last code `shouldBe` Call Nothing "espia" [OVar "x.1"]

    it "o mesmo valor chegando pelos dois caminhos vira constante" $ do
      code <- optimizedMain "Numero x = 1\nse pergunta(\"\") == \"s\" então\n x = 2\nsinão\n x = 2\ncabousse\nespia(x)"
      last code `shouldBe` Call Nothing "espia" [int 2]

    it "calcula função da stdlib com argumentos constantes" $
      optimizedMain "traz Matematica\nespia(raiz(4.0))" `shouldReturn` [Call Nothing "espia" [OConst (VFloat 2.0)]]

    it "não calcula função do usuário com nome de função da stdlib" $ do
      code <- optimizedMain "função raiz(Numero x) -> Numero\n devolve x * x\ncabousse\nespia(raiz(4))"
      code `shouldContain` [Call (Just "t3") "raiz" [int 4]]

    it "se com condição constante deixa só o lado que roda" $
      optimizedMain "se Errado então\n espia(1)\nsinão\n espia(2)\ncabousse" `shouldReturn` [Call Nothing "espia" [int 2]]

  describe "eliminação de código morto" $ do
    it "tira a conta cujo resultado ninguém lê" $ do
      code <- optimizedMain "Prosa s = pergunta(\"\")\nNumero n = quantoTem(s)\nNumero m = n * 2\nespia(n)"
      code `shouldNotSatisfy` defines "m.3"

    it "mantém a chamada cujo resultado ninguém lê, porque ela pode falhar" $ do
      let src = "Ruma de Numero v = [1]\nNumero x = pega(v, 5)\nespia(1)"
      code <- optimizedMain src
      code `shouldSatisfy` defines "x.2"
      (result, _) <- compileText src >>= runTACProgram [] . optimizeProgram . snd
      either (const True) (const False) result `shouldBe` True

    it "mantém a divisão por variável mesmo sem uso: o divisor pode ser zero" $ do
      code <- optimizedMain "Numero z = quantoTem(pergunta(\"\"))\nNumero d = 1 / z\nespia(z)"
      code `shouldSatisfy` any isDivision

    it "laço infinito continua infinito" $ do
      code <- optimizedMain "enquanto Certo faça\ncabousse"
      code `shouldSatisfy` any isGoto

  describe "resultado da otimização" $ do
    it "nunca aumenta o código dos exemplos" $
      forM_ examples $ \path -> do
        (_, tac) <- compileFile path
        programSize (optimizeProgram tac) `shouldSatisfy` (<= programSize tac)

    it "reduz o exemplo 05 de 17 para 9 instruções" $ do
      (_, tac) <- compileFile "examples/05_bloco.frevo"
      (programSize tac, programSize (optimizeProgram tac)) `shouldBe` (17, 9)

    it "otimizar de novo não muda nada" $ do
      (_, tac) <- compileFile "examples/04_oficina.frevo"
      let once = optimizeProgram tac
      optimizeProgram once `shouldBe` once

  describe "equivalência: interpretador, TAC e TAC otimizado" $ do
    forM_ examples $ \path ->
      it ("executam " ++ path ++ " igual") $
        equivalent ["Painho"] (compileFile path)

    forM_ programs $ \(name, src) ->
      it name (equivalent [] (compileText src))
  where
    isGoto (Goto _) = True
    isGoto _ = False

examples :: [FilePath]
examples =
  [ "examples/01_bom_dia.frevo"
  , "examples/02_passos.frevo"
  , "examples/03_feira.frevo"
  , "examples/04_oficina.frevo"
  , "examples/05_bloco.frevo"
  ]

-- Casos que já quebraram ou que poderiam quebrar uma otimização.
programs :: [(String, Text)]
programs =
  [ ("sombreamento", "Numero x = 1\nse Certo então\n Numero x = x + 1\n espia(x)\ncabousse\nespia(x)")
  , ("e/ou que leem a variável atribuída", "Certeza x = Certo\nCerteza y = Errado\nx = y e x\nespia(x)\nx = Certo\ny = y ou x\nespia(y)")
  , ("pracada que reatribui a própria ruma", "Ruma de Numero xs = [1, 2, 3]\npracada x em xs faça\n xs = bota(xs, x)\n espia(x)\ncabousse\nespia(xs)")
  , ("segue e poparrar em laços aninhados", "pracada x em [1, 2, 3, 4, 5] faça\n se x == 2 então\n  segue\n cabousse\n se x == 4 então\n  poparrar\n cabousse\n Numero i = 0\n enquanto Certo faça\n  i = i + 1\n  se i > x então\n   poparrar\n  cabousse\n cabousse\n espia(i)\ncabousse")
  , ("recursão", "função fib(Numero n) -> Numero\n se n < 2 então\n  devolve n\n sinão\n  devolve fib(n - 1) + fib(n - 2)\n cabousse\ncabousse\nespia(fib(12))")
  , ("erro dentro de função chamada na condição do laço", "função div(Numero a, Numero b) -> Numero\n espia(\"dividindo\")\n devolve a / b\ncabousse\nNumero i = 2\nenquanto div(10, i) > 0 faça\n i = i - 1\ncabousse")
  , ("divisão por zero constante", "espia(\"antes\")\nespia(1 / 0)")
  , ("resto por zero de variável constante", "Numero x = 5\nespia(x % 0)")
  , ("contas com Quebrado e negativos", "espia(0.1 + 0.2)\nespia(-0.0)\nespia(7.0 / 2.0)\nespia(-7 / 2)\nespia(-7 % 2)\nespia(1.0 / 3.0)")
  , ("índice fora da ruma constante", "espia(pega([1, 2], 5))")
  , ("devolve de dentro do pracada", "função acha(Ruma de Numero xs, Numero alvo) -> Numero\n Numero pos = 0\n pracada x em xs faça\n  se x == alvo então\n   devolve pos\n  cabousse\n  pos = pos + 1\n cabousse\n devolve -1\ncabousse\nespia(acha([5, 6, 7], 7))\nespia(acha([5, 6, 7], 9))")
  , ("pergunta sem entrada", "Prosa n = pergunta(\"nome? \")\nespia(n)")
  , ("cópia que perde a origem", "Numero x = 1\nNumero y = x\nx = 5\nespia(y)\nespia(x)")
  , ("aplica e enxuga que reatribuem a ruma", "função d(Numero x) -> Numero\n devolve x * 2\ncabousse\nfunção s(Numero a, Numero b) -> Numero\n devolve a + b\ncabousse\nRuma de Numero xs = [1, 2, 3]\nxs = aplica(xs, d)\nNumero t = 0\nt = enxuga(xs, t, s)\nespia(xs)\nespia(t)")
  , ("erro da stdlib com argumento constante", "traz Matematica\nespia(potencia(2.0, 10.0))\nespia(potencia(0.0, -1.0))")
  , ("declaração repetida a cada volta", "Numero i = 0\nenquanto i < 3 faça\n Numero y = 10\n y = y + i\n espia(y)\n i = i + 1\ncabousse")
  , ("erro na ruma do pracada", "Ruma de Numero v = []\npracada x em bota(tira(v), 1) faça\n espia(x)\ncabousse")
  , ("igualdade de prosa e de ruma", "espia(\"a\" == \"a\")\nespia([[1], []] == [[1], []])")
  , ("cópia cuja origem muda depois", "função id(Numero x) -> Numero\n devolve x\ncabousse\nNumero a = id(1)\nNumero b = a\na = 5\nespia(b)")
  , ("0.0 e -0.0 chegando por caminhos diferentes", "função f() -> Certeza\n devolve Certo\ncabousse\nQuebrado x = 0.0\nse f() então\n x = -0.0\nsinão\n x = 0.0\ncabousse\nespia(x)")
  , ("conta que dá NaN não trava o otimizador", "espia(1.0e308 * 10.0 - 1.0e308 * 10.0)")
  ]
