{-# LANGUAGE OverloadedStrings #-}
module Frevo.LowerSpec (spec) where

import Data.Char (isDigit)
import Data.List (nub)
import Frevo.AST (Op (..), Pos (..))
import Frevo.Interpreter (RuntimeError (..))
import Frevo.TAC
import Frevo.TACHelper
import Frevo.Value (Value (..))
import Test.Hspec

int :: Integer -> Operand
int = OConst . VInt

bool :: Bool -> Operand
bool = OConst . VBool

spec :: Spec
spec = do
  describe "tradução de comandos" $ do
    it "declaração vira cópia para a variável renomeada" $ do
      (_, tac) <- compileText "Numero x = 1"
      mainOf tac `shouldBe` [Copy "x.1" (int 1)]

    it "expressão aninhada guarda o resultado intermediário num temporário" $ do
      (_, tac) <- compileText "Numero x = 1 + 2 * 3"
      mainOf tac `shouldBe` [Bin "t2" Mul (int 2) (int 3), Bin "x.1" Add (int 1) (OVar "t2")]

    it "sombreamento dá nomes diferentes à variável de dentro e à de fora" $ do
      (_, tac) <- compileText "Numero x = 1\nse Certo então\n Numero x = x + 1\n espia(x)\ncabousse\nespia(x)"
      mainOf tac
        `shouldBe` [ Copy "x.1" (int 1)
                   , IfFalse (bool True) "L2"
                   , Bin "x.3" Add (OVar "x.1") (int 1)
                   , Call Nothing "espia" [OVar "x.3"]
                   , Label "L2"
                   , Call Nothing "espia" [OVar "x.1"]
                   ]

    it "se sem sinão salta direto para o fim" $ do
      (_, tac) <- compileText "Numero x = 0\nse x < 1 então\n x = 2\ncabousse"
      mainOf tac
        `shouldBe` [ Copy "x.1" (int 0)
                   , Bin "t3" Lt (OVar "x.1") (int 1)
                   , IfFalse (OVar "t3") "L2"
                   , Copy "x.1" (int 2)
                   , Label "L2"
                   ]

    it "se com sinão pula o sinão no fim do então" $ do
      (_, tac) <- compileText "se Certo então\n espia(1)\nsinão\n espia(2)\ncabousse"
      mainOf tac
        `shouldBe` [ IfFalse (bool True) "L1"
                   , Call Nothing "espia" [int 1]
                   , Goto "L2"
                   , Label "L1"
                   , Call Nothing "espia" [int 2]
                   , Label "L2"
                   ]

    it "enquanto testa no começo e volta para o teste no fim do corpo" $ do
      (_, tac) <- compileText "Numero i = 0\nenquanto i < 3 faça\n i = i + 1\ncabousse"
      mainOf tac
        `shouldBe` [ Copy "i.1" (int 0)
                   , Label "L2"
                   , Bin "t4" Lt (OVar "i.1") (int 3)
                   , IfFalse (OVar "t4") "L3"
                   , Bin "i.1" Add (OVar "i.1") (int 1)
                   , Goto "L2"
                   , Label "L3"
                   ]

    it "poparrar salta para o fim e segue para o teste do enquanto" $ do
      (_, tac) <- compileText "enquanto Certo faça\n se Errado então\n  poparrar\n cabousse\n segue\ncabousse"
      mainOf tac
        `shouldBe` [ Label "L1"
                   , IfFalse (bool True) "L2"
                   , IfFalse (bool False) "L3"
                   , Goto "L2"
                   , Label "L3"
                   , Goto "L1"
                   , Goto "L1"
                   , Label "L2"
                   ]

    it "pracada avalia a ruma uma vez e anda por um índice temporário" $ do
      (_, tac) <- compileText "pracada x em [1, 2] faça\n espia(x)\ncabousse"
      mainOf tac
        `shouldBe` [ MkList "t1" [int 1, int 2]
                   , Copy "t2" (OVar "t1")
                   , Call (Just "t3") "quantoTem" [OVar "t2"]
                   , Copy "t4" (int 0)
                   , Label "L6"
                   , Bin "t5" Lt (OVar "t4") (OVar "t3")
                   , IfFalse (OVar "t5") "L8"
                   , Call (Just "x.9") "pega" [OVar "t2", OVar "t4"]
                   , Call Nothing "espia" [OVar "x.9"]
                   , Label "L7"
                   , Bin "t4" Add (OVar "t4") (int 1)
                   , Goto "L6"
                   , Label "L8"
                   ]

    it "segue no pracada vai para o incremento do índice, não para o teste" $ do
      (_, tac) <- compileText "pracada x em [1] faça\n segue\ncabousse"
      mainOf tac `shouldContain` [Goto "L7", Label "L7"]

  describe "tradução de expressões" $ do
    it "e só calcula o lado direito se o esquerdo for Certo" $ do
      (_, tac) <- compileText "Certeza b = Certo e Errado"
      mainOf tac
        `shouldBe` [ Copy "t2" (bool True)
                   , IfFalse (OVar "t2") "L3"
                   , Copy "t2" (bool False)
                   , Label "L3"
                   , Copy "b.1" (OVar "t2")
                   ]

    it "ou só calcula o lado direito se o esquerdo for Errado" $ do
      (_, tac) <- compileText "Certeza b = Errado ou Certo"
      mainOf tac
        `shouldBe` [ Copy "t2" (bool False)
                   , IfTrue (OVar "t2") "L3"
                   , Copy "t2" (bool True)
                   , Label "L3"
                   , Copy "b.1" (OVar "t2")
                   ]

    it "e numa atribuição não sobrescreve a variável antes de lê-la" $ do
      (_, out) <- compileText "Certeza x = Certo\nCerteza y = Errado\nx = y e x\nespia(x)" >>= runTACProgram [] . snd
      out `shouldBe` "Errado\n"

    it "aplica vira um laço que chama a função direto" $ do
      (_, tac) <- compileText "função d(Numero x) -> Numero\n devolve x * 2\ncabousse\nespia(aplica([1], d))"
      mainOf tac `shouldContain` [Call (Just "t6") "d" [OVar "t5"], Call (Just "t3") "bota" [OVar "t3", OVar "t6"]]

  describe "funções" $ do
    it "cada função vira uma unidade com os parâmetros renomeados" $ do
      (_, tac) <- compileText "função dobro(Numero x) -> Numero\n devolve x * 2\ncabousse\nespia(dobro(3))"
      unitOf "dobro" tac `shouldBe` Just (Unit "dobro" ["x.1"] [Bin "t2" Mul (OVar "x.1") (int 2), Return (Just (OVar "t2"))])
      mainOf tac `shouldBe` [Call (Just "t3") "dobro" [int 3], Call Nothing "espia" [OVar "t3"]]

    it "função Nadica termina com return sem valor" $ do
      (_, tac) <- compileText "função oi() -> Nadica\n espia(1)\ncabousse"
      unitOf "oi" tac `shouldBe` Just (Unit "oi" [] [Call Nothing "espia" [int 1], Return Nothing])

  describe "nomes" $ do
    -- Temporários, variáveis e labels saem do mesmo contador, então dois
    -- nomes diferentes nunca têm o mesmo número.
    it "temporários, variáveis e labels nunca se repetem" $ do
      (_, tac) <- compileFile "examples/04_oficina.frevo"
      let everything = mainCode tac ++ concatMap unitBody (functionUnits tac)
          names = nub (concatMap unitParams (functionUnits tac) ++ [l | Label l <- everything] ++ concatMap (maybe [] pure . instrDef) everything)
          numbers = map (reverse . takeWhile isDigit . reverse) names
      numbers `shouldBe` nub numbers

    it "marca a posição de cada comando para o erro de execução" $ do
      (_, tac) <- compileText "espia(1)\nespia(2)"
      mainCode tac
        `shouldBe` [ Mark (Pos "t" 1 1)
                   , Call Nothing "espia" [int 1]
                   , Mark (Pos "t" 2 1)
                   , Call Nothing "espia" [int 2]
                   ]

    it "erro na condição do enquanto aponta o enquanto, mesmo depois de rodar o corpo" $ do
      (_, tac) <- compileText "Numero i = 1\nenquanto 10 / i > 0 faça\n espia(i)\n i = i - 1\ncabousse"
      runTACProgram [] tac `shouldReturn` (Left (RuntimeAt (Pos "t" 2 1) DivByZero), "1\n")

    it "erro depois de uma chamada aponta o comando de quem chamou" $ do
      (_, tac) <- compileText "função f() -> Numero\n espia(0)\n devolve 0\ncabousse\nespia(1 / f())"
      runTACProgram [] tac `shouldReturn` (Left (RuntimeAt (Pos "t" 5 1) DivByZero), "0\n")
