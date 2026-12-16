module Frevo.CodeGenSpec (spec) where

import Frevo.AST
import Frevo.CodeGen (generatePython)
import Frevo.TypeChecker (typecheckProgram)
import Test.Hspec

generate :: [Stmt] -> IO String
generate program =
  case typecheckProgram program of
    Left err -> expectationFailure (show err) >> pure ""
    Right typed ->
      case generatePython typed of
        Left err -> expectationFailure err >> pure ""
        Right python -> pure python

spec :: Spec
spec = do
  it "gera um ponto de entrada que importa e usa o runtime" $ do
    let program =
          [ SAt
              (Pos "exemplo.frevo" 3 4)
              (SCall "espia" [EBinOp Div (EInt 7) (EInt 2)])
          ]
    python <- generate program
    python `shouldContain` "import frevo_runtime as _rt"
    python `shouldContain` "_rt._frevo_set_pos(\"exemplo.frevo, linha 3, coluna 4\")"
    python `shouldContain` "_rt._frevo_espia(_rt._frevo_div_int(7, 2))"
    python `shouldContain` "_rt._frevo_run(_frevo_main)"

  it "marca a posição do enquanto antes de cada teste da condição" $ do
    let program =
          [ SAt (Pos "t" 1 1) (SDecl TInt "i" (EInt 1))
          , SAt
              (Pos "t" 2 1)
              (SWhile (EBinOp Gt (EBinOp Div (EInt 10) (EVar "i")) (EInt 0))
                [SAt (Pos "t" 3 2) (SAssign "i" (EBinOp Sub (EVar "i") (EInt 1)))])
          ]
    python <- generate program
    python `shouldContain` "    while True:\n        _rt._frevo_set_pos(\"t, linha 2, coluna 1\")\n        if not "

  it "decora funções Frevo para restaurar a posição após a chamada" $ do
    let program =
          [ SAt
              (Pos "exemplo.frevo" 1 1)
              (SFun "dobro" [(TInt, "x")] TInt [SReturn (EBinOp Mul (EVar "x") (EInt 2))])
          ]
    python <- generate program
    python `shouldContain` "@_rt._frevo_func"

  it "usa helpers do runtime para resto e funções de alta ordem" $ do
    let program =
          [ SImportMod "Texto"
          , SCall "espia" [EBinOp Mod (EInt 7) (EInt 2)]
          , SCall "espia" [ECall "aplica" [EList [EStr "oxe"], EVar "maiuscula"]]
          , SCall "espia" [ECall "enxuga" [EList [EStr "oxe"], EStr "", EVar "encanga"]]
          ]
    python <- generate program
    python `shouldContain` "_rt._frevo_mod(7, 2)"
    python `shouldContain` "_rt._frevo_aplica([\"oxe\"], _rt._frevo_maiuscula)"
    python `shouldContain` "_rt._frevo_enxuga([\"oxe\"], \"\", _rt._frevo_encanga)"

  it "escapa prosa e posição com caracteres fora de ASCII" $ do
    let program =
          [ SAt
              (Pos "ação.frevo" 1 1)
              (SCall "espia" [EStr "Tã massa — café"])
          ]
    python <- generate program
    python `shouldContain` "a\\u00e7\\u00e3o.frevo"
    python `shouldContain` "\"T\\u00e3 massa \\u2014 caf\\u00e9\""

  it "dá nomes Python distintos a declarações sombreadas" $ do
    let program =
          [ SDecl TInt "x" (EInt 7)
          , SIf (EBool True) [SDecl TStr "x" (EStr "dentro")] Nothing
          , SCall "espia" [EVar "x"]
          ]
    python <- generate program
    python `shouldContain` "_v_x_0 = 7"
    python `shouldContain` "_v_x_1 = \"dentro\""
    python `shouldContain` "_rt._frevo_espia(_v_x_0)"

  it "separa o namespace de variáveis do de funções" $ do
    let program =
          [ SFun "raiz" [(TInt, "x")] TInt [SReturn (EBinOp Mul (EVar "x") (EVar "x"))]
          , SDecl TInt "raiz" (EInt 99)
          , SCall "espia" [ECall "raiz" [EInt 5]]
          , SCall "espia" [EVar "raiz"]
          ]
    python <- generate program
    python `shouldContain` "def _fn_raiz("
    python `shouldContain` "_fn_raiz(5)"
    python `shouldContain` "_v_raiz_1 = 99"
    python `shouldContain` "_rt._frevo_espia(_v_raiz_1)"

  it "usa o tipo anotado para escolher a divisão do runtime" $ do
    let program =
          [ SCall "espia" [EBinOp Div (EInt 7) (EInt 2)]
          , SCall "espia" [EBinOp Div (EFloat 7.0) (EFloat 2.0)]
          ]
    python <- generate program
    python `shouldContain` "_rt._frevo_div_int(7, 2)"
    python `shouldContain` "_rt._frevo_div_float(7.0, 2.0)"
