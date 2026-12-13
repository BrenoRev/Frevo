module Frevo.CodeGenSpec (spec) where

import Frevo.AST
import Frevo.CodeGen (generatePython)
import Test.Hspec

spec :: Spec
spec = do
  it "gera um ponto de entrada que importa e usa o runtime" $ do
    let program =
          [ SAt
              (Pos "exemplo.frevo" 3 4)
              (SCall "espia" [EBinOp Div (EInt 7) (EInt 2)])
          ]
        python = generatePython program
    python `shouldContain` "import frevo_runtime as _rt"
    python `shouldContain` "_rt._frevo_set_pos(\"exemplo.frevo, linha 3, coluna 4\")"
    python `shouldContain` "_rt._frevo_espia(_rt._frevo_div(7, 2))"
    python `shouldContain` "_rt._frevo_run(_frevo_main)"

  it "decora funções Frevo para restaurar a posição após a chamada" $ do
    let program =
          [ SAt
              (Pos "exemplo.frevo" 1 1)
              (SFun "dobro" [(TInt, "x")] TInt [SReturn (EBinOp Mul (EVar "x") (EInt 2))])
          ]
    generatePython program `shouldContain` "@_rt._frevo_func"

  it "usa helpers do runtime para resto e funções de alta ordem" $ do
    let program =
          [ SCall "espia" [EBinOp Mod (EInt 7) (EInt 2)]
          , SCall "espia" [ECall "aplica" [EList [EStr "oxe"], EVar "maiuscula"]]
          , SCall "espia" [ECall "enxuga" [EList [EStr "oxe"], EStr "", EVar "encanga"]]
          ]
        python = generatePython program
    python `shouldContain` "_rt._frevo_mod(7, 2)"
    python `shouldContain` "_rt._frevo_aplica([\"oxe\"], _rt._frevo_maiuscula)"
    python `shouldContain` "_rt._frevo_enxuga([\"oxe\"], \"\", _rt._frevo_encanga)"
