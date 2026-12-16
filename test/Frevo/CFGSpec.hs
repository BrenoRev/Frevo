{-# LANGUAGE OverloadedStrings #-}
module Frevo.CFGSpec (spec) where

import qualified Data.Map.Strict as M
import qualified Data.Set as S
import Frevo.AST (Op (..))
import Frevo.CFG
import Frevo.Liveness
import Frevo.TAC
import Frevo.TACHelper
import Frevo.Value (Value (..))
import Test.Hspec

int :: Integer -> Operand
int = OConst . VInt

-- i.1 = 0 / L2: teste / corpo / L3: fim.
loopCode :: [Instr]
loopCode =
  [ Copy "i.1" (int 0)
  , Label "L2"
  , Bin "t4" Lt (OVar "i.1") (int 3)
  , IfFalse (OVar "t4") "L3"
  , Bin "i.1" Add (OVar "i.1") (int 1)
  , Goto "L2"
  , Label "L3"
  , Call Nothing "espia" [OVar "i.1"]
  ]

spec :: Spec
spec = do
  describe "blocos básicos" $ do
    it "um bloco começa em cada label e depois de cada salto" $
      map blockInstrs (cfgBlocks (buildCFG loopCode))
        `shouldBe` [ [Copy "i.1" (int 0)]
                   , [Label "L2", Bin "t4" Lt (OVar "i.1") (int 3), IfFalse (OVar "t4") "L3"]
                   , [Bin "i.1" Add (OVar "i.1") (int 1), Goto "L2"]
                   , [Label "L3", Call Nothing "espia" [OVar "i.1"]]
                   ]

    it "o salto condicional tem dois sucessores e o goto, um" $
      cfgSuccs (buildCFG loopCode) `shouldBe` M.fromList [(0, [1]), (1, [3, 2]), (2, [1]), (3, [])]

    it "return encerra o bloco sem sucessor" $ do
      let cfg = buildCFG [Return Nothing, Copy "x.1" (int 1)]
      cfgSuccs cfg `shouldBe` M.fromList [(0, []), (1, [])]
      reachable cfg `shouldBe` S.fromList [0]

    it "código vazio não tem bloco" $
      cfgBlocks (buildCFG []) `shouldBe` []

    it "juntar os blocos devolve o código original" $
      flatten (buildCFG loopCode) `shouldBe` loopCode

    it "o laço do programa traduzido fecha um ciclo no grafo" $ do
      (_, tac) <- compileText "Numero i = 0\nenquanto i < 3 faça\n i = i + 1\ncabousse\nespia(i)"
      cfgSuccs (buildCFG (mainOf tac)) `shouldBe` cfgSuccs (buildCFG loopCode)

  describe "vivacidade" $ do
    let live = liveness (buildCFG loopCode)

    it "a variável do laço está viva no teste, no corpo e depois do laço" $ do
      M.lookup 1 (liveIn live) `shouldBe` Just (S.fromList ["i.1"])
      M.lookup 2 (liveOut live) `shouldBe` Just (S.fromList ["i.1"])
      M.lookup 3 (liveIn live) `shouldBe` Just (S.fromList ["i.1"])

    it "nada está vivo na entrada nem no fim do programa" $ do
      M.lookup 0 (liveIn live) `shouldBe` Just S.empty
      M.lookup 3 (liveOut live) `shouldBe` Just S.empty

    it "o temporário do teste morre dentro do próprio bloco" $
      M.lookup 1 (liveOut live) `shouldBe` Just (S.fromList ["i.1"])

    it "use conta só o que é lido antes de ser escrito no bloco" $
      useDef [Bin "a" Add (OVar "b") (int 1), Copy "b" (OVar "a")]
        `shouldBe` (S.fromList ["b"], S.fromList ["a", "b"])

    it "uma variável lida só no sinão está viva na saída do bloco do se" $ do
      let code =
            [ Copy "x.1" (int 1)
            , IfFalse (OVar "c.2") "L3"
            , Call Nothing "espia" [int 0]
            , Goto "L4"
            , Label "L3"
            , Call Nothing "espia" [OVar "x.1"]
            , Label "L4"
            ]
      let result = liveness (buildCFG code)
      M.lookup 0 (liveOut result) `shouldBe` Just (S.fromList ["x.1"])
      M.lookup 0 (liveIn result) `shouldBe` Just (S.fromList ["c.2"])

    it "antes de uma instrução, o que ela lê fica vivo e o que ela escreve morre" $
      liveBefore (Bin "a" Add (OVar "b") (OVar "c")) (S.fromList ["a", "d"])
        `shouldBe` S.fromList ["b", "c", "d"]
