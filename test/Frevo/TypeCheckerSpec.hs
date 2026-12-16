{-# LANGUAGE OverloadedStrings #-}
module Frevo.TypeCheckerSpec (spec) where

import Control.Monad (void)
import Data.Either (isRight)
import Data.Text (Text)
import qualified Data.Text as T
import Frevo.AST
import Frevo.Loader (loadProgram)
import Frevo.Parser (parseProgram)
import Frevo.TypeChecker
import Frevo.TypeEnv
import Frevo.TypedAST
import Test.Hspec

-- Nothing quando o parser rejeita: a checagem nem começa.
typecheck :: Text -> Maybe (Either TypeError ())
typecheck src = either (const Nothing) (Just . void . typecheckProgram) (parseProgram "t" src)

typecheckTyped :: Text -> Maybe (Either TypeError [TStmt])
typecheckTyped src = either (const Nothing) (Just . typecheckProgram) (parseProgram "t" src)

typedProg :: Text -> Maybe (Either TypeError [TStmt])
typedProg src = fmap (map withoutPos) <$> typecheckTyped src

withoutPos :: TStmt -> TStmt
withoutPos (TSAt _ stmt) = withoutPos stmt
withoutPos (TSIf cond thenBody elseBody) = TSIf cond (map withoutPos thenBody) (map withoutPos <$> elseBody)
withoutPos (TSWhile cond body) = TSWhile cond (map withoutPos body)
withoutPos (TSFor ty var iter body) = TSFor ty var iter (map withoutPos body)
withoutPos (TSFun name params ret body) = TSFun name params ret (map withoutPos body)
withoutPos stmt = stmt

ok :: Maybe (Either TypeError ())
ok = Just (Right ())

rejectsAt :: (Int, Int) -> TypeError -> Maybe (Either TypeError ())
rejectsAt (line, col) err = Just (Left (TypeAt (Pos "t" line col) err))

checkExample :: FilePath -> Expectation
checkExample path = do
  loaded <- loadProgram path
  case loaded of
    Left err -> expectationFailure (show err)
    Right prog -> typecheckProgram prog `shouldSatisfy` isRight

spec :: Spec
spec = do
  describe "stdlib" $ do
    it "espia aceita valor de qualquer tipo" $
      typecheck "espia(1) espia(1.5) espia(\"oi\") espia(Certo) espia([[1]])" `shouldBe` ok

    it "espia rejeita o resultado de função Nadica" $
      typecheck "função f() -> Nadica cabousse\nespia(f())" `shouldBe` rejectsAt (2, 1) (InvalidArg "espia" TUnit)

    it "espia e quantoTem exigem exatamente um argumento" $ do
      typecheck "espia(1, 2)" `shouldBe` rejectsAt (1, 1) (ArityMismatch "espia" 1 2)
      typecheck "Numero n = quantoTem()" `shouldBe` rejectsAt (1, 1) (ArityMismatch "quantoTem" 1 0)

    it "quantoTem aceita Ruma e Prosa e devolve Numero" $
      typecheck "Numero a = quantoTem([1.5])\nNumero b = quantoTem(\"oxe\")" `shouldBe` ok

    it "quantoTem rejeita o que não é Ruma nem Prosa" $
      typecheck "Numero n = quantoTem(42)" `shouldBe` rejectsAt (1, 1) (InvalidArg "quantoTem" TInt)

    it "quantoTem de [] sem tipo é rejeitado" $
      typecheck "espia(quantoTem([]))" `shouldBe` rejectsAt (1, 1) EmptyList

    it "pergunta e encanga seguem a assinatura fixa" $ do
      typecheck "Prosa n = encanga(\"a\", pergunta(\"b\"))" `shouldBe` ok
      typecheck "Prosa n = pergunta(1)" `shouldBe` rejectsAt (1, 1) (ArgMismatch "pergunta" 1 TStr TInt)
      typecheck "Prosa n = encanga(\"a\")" `shouldBe` rejectsAt (1, 1) (ArityMismatch "encanga" 2 1)

    it "rejeita função com nome da stdlib" $ do
      typecheck "função encanga() -> Nadica cabousse" `shouldBe` rejectsAt (1, 1) (DuplicateFun "encanga")
      typecheck "função espia(Numero x) -> Nadica cabousse" `shouldBe` rejectsAt (1, 1) (DuplicateFun "espia")
      typecheck "função bota() -> Nadica cabousse" `shouldBe` rejectsAt (1, 1) (DuplicateFun "bota")
      typecheck "função tira() -> Nadica cabousse" `shouldBe` rejectsAt (1, 1) (DuplicateFun "tira")
      typecheck "função pega() -> Nadica cabousse" `shouldBe` rejectsAt (1, 1) (DuplicateFun "pega")
      typecheck "função aplica() -> Nadica cabousse" `shouldBe` rejectsAt (1, 1) (DuplicateFun "aplica")
      typecheck "função enxuga() -> Nadica cabousse" `shouldBe` rejectsAt (1, 1) (DuplicateFun "enxuga")

    it "permite definir função com nome de módulo não importado e rejeita uso antes do traz" $ do
      typecheck "função raiz(Numero x) -> Numero devolve x cabousse\nespia(raiz(2))" `shouldBe` ok
      typecheck "espia(raiz(9.0))\ntraz Matematica" `shouldBe` rejectsAt (1, 1) (UndefinedFun "raiz")
      typecheck "traz NaoExiste" `shouldBe` rejectsAt (1, 1) (UnknownModule "NaoExiste")

    it "aplica e enxuga funcionam com funções do programa e de módulos trazidos" $ do
      typecheck "traz Matematica\nRuma de Quebrado rs = aplica([4.0, 9.0], raiz)" `shouldBe` ok
      typecheck "traz Texto\nRuma de Prosa ps = aplica([\"oi\"], maiuscula)" `shouldBe` ok
      typecheck "Prosa junta = enxuga([\"a\", \"b\"], \"\", encanga)" `shouldBe` ok
      typecheck "função f(Numero x) -> Numero devolve x cabousse\nRuma de Numero v = aplica([], f)" `shouldBe` ok

  describe "definição de função" $ do
    it "diz qual argumento está com o tipo errado" $
      typecheck "função f(Numero a, Prosa b) -> Nadica cabousse\nf(1, 2)"
        `shouldBe` rejectsAt (2, 1) (ArgMismatch "f" 2 TStr TInt)

    it "não confunde o argumento errado de uma chamada interna com o da externa" $
      typecheck "função g(Numero a) -> Numero devolve a cabousse\nfunção f(Numero a) -> Nadica cabousse\nf(g(\"x\"))"
        `shouldBe` rejectsAt (3, 1) (ArgMismatch "g" 1 TInt TStr)

    it "rejeita devolve em função Nadica, mesmo de valor Nadica" $ do
      typecheck "função f() -> Nadica devolve 1 cabousse" `shouldBe` rejectsAt (1, 22) VoidReturn
      typecheck "função f() -> Nadica devolve espia(1) cabousse" `shouldBe` rejectsAt (1, 22) VoidReturn

    it "rejeita parâmetro repetido" $
      typecheck "função f(Numero x, Prosa x) -> Nadica cabousse" `shouldBe` rejectsAt (1, 1) (DuplicateParam "f" "x")

    it "função Nadica não precisa de devolve" $
      typecheck "função f() -> Nadica cabousse" `shouldBe` ok

    it "rejeita função sem devolve" $
      typecheck "função f() -> Numero cabousse" `shouldBe` rejectsAt (1, 1) (MissingReturn "f")

    it "rejeita se sem sinão como único devolve" $
      typecheck "função f(Certeza c) -> Numero\n se c então devolve 1 cabousse\ncabousse"
        `shouldBe` rejectsAt (1, 1) (MissingReturn "f")

    it "rejeita se em que só um dos ramos devolve" $ do
      typecheck "função f(Certeza c) -> Numero\n se c então devolve 1 sinão espia(1) cabousse\ncabousse"
        `shouldBe` rejectsAt (1, 1) (MissingReturn "f")
      typecheck "função f(Certeza c) -> Numero\n se c então espia(1) sinão devolve 2 cabousse\ncabousse"
        `shouldBe` rejectsAt (1, 1) (MissingReturn "f")

    it "aceita devolve nos dois ramos do se" $
      typecheck "função f(Certeza c) -> Numero\n se c então devolve 1 sinão devolve 2 cabousse\ncabousse"
        `shouldBe` ok

    it "rejeita devolve só dentro de laço" $ do
      typecheck "função f() -> Numero enquanto Certo faça devolve 1 cabousse cabousse"
        `shouldBe` rejectsAt (1, 1) (MissingReturn "f")
      typecheck "função f(Ruma de Numero xs) -> Numero pracada x em xs faça devolve x cabousse cabousse"
        `shouldBe` rejectsAt (1, 1) (MissingReturn "f")

    it "aceita devolve no meio do corpo seguido de mais comandos" $
      typecheck "função f() -> Numero\n devolve 1\n espia(2)\ncabousse" `shouldBe` ok

  describe "posição do erro" $ do
    it "aponta o comando no começo, no meio e no fim do arquivo" $ do
      typecheck "Numero x = \"a\"\nespia(1)\nespia(2)" `shouldBe` rejectsAt (1, 1) (TypeMismatch TInt TStr)
      typecheck "espia(1)\n  Numero x = \"a\"\nespia(2)" `shouldBe` rejectsAt (2, 3) (TypeMismatch TInt TStr)
      typecheck "espia(1)\nespia(2)\nespia(y)" `shouldBe` rejectsAt (3, 1) (UndefinedVar "y")

    it "aponta o comando mais interno, não o bloco que o contém" $
      typecheck "se Certo então\n  enquanto Certo faça\n    x = 1\n  cabousse\ncabousse"
        `shouldBe` rejectsAt (3, 5) (UndefinedVar "x")

    it "erro na condição aponta o se" $
      typecheck "espia(1)\nse 1 então cabousse" `shouldBe` rejectsAt (2, 1) (TypeMismatch TBool TInt)

    it "erro no corpo da função aponta o comando do corpo" $
      typecheck "função f() -> Numero\n  devolve \"a\"\ncabousse" `shouldBe` rejectsAt (2, 3) (TypeMismatch TInt TStr)

  describe "mensagens" $ do
    it "começam pelo arquivo, linha e coluna" $ do
      typeErrorMessage (TypeAt (Pos "" 3 5) (UndefinedVar "x"))
        `shouldBe` "linha 3, coluna 5: a variável x não foi declarada"
      typeErrorMessage (TypeAt (Pos "lib/m.frevo" 4 5) (UndefinedVar "x"))
        `shouldBe` "lib/m.frevo, linha 4, coluna 5: a variável x não foi declarada"

    it "usam o nome do tipo na Frevo" $
      typeErrorMessage (TypeMismatch (TArray TStr) TFloat)
        `shouldBe` "era pra ser Ruma de Prosa, mas veio Quebrado"

    it "concordam o número de argumentos" $ do
      typeErrorMessage (ArityMismatch "f" 1 3) `shouldBe` "f recebe 1 argumento, mas foi chamada com 3"
      typeErrorMessage (ArityMismatch "f" 2 0) `shouldBe` "f recebe 2 argumentos, mas foi chamada com 0"

    it "dizem a posição do argumento errado" $
      typeErrorMessage (ArgMismatch "f" 2 TStr TInt) `shouldBe` "o 2º argumento de f era pra ser Prosa, mas veio Numero"

    it "traduzem os novos erros de módulo e alta ordem para português" $ do
      typeErrorMessage (UnknownModule "Foo") `shouldContain` "módulo Foo"
      typeErrorMessage (UnresolvedImport "a.frevo") `shouldContain` "a.frevo"
      typeErrorMessage (ExpectedFunArg "aplica" 2) `shouldContain` "2º argumento de aplica"
      typeErrorMessage (UnsupportedHigherOrderFun "espia") `shouldContain` "espia"
      typeErrorMessage (FunArgArityMismatch "aplica" "soma" 1 2) `shouldContain` "1 argumento"
      typeErrorMessage (InvalidFoldFun "f" TInt TBool) `shouldContain` "Certeza"
      typeErrorMessage (InvalidOp Mod TFloat TFloat) `shouldBe` "não dá pra usar % entre Quebrado e Quebrado"

  describe "AST tipada" $ do
    it "distingue divisão inteira de divisão real no tipo anotado" $
      typedProg "Numero a = 7 / 2\nQuebrado b = 7.0 / 2.0"
        `shouldBe` Just
          ( Right
              [ TSDecl TInt "a" (TEBinOp TInt Div (TEInt 7) (TEInt 2))
              , TSDecl TFloat "b" (TEBinOp TFloat Div (TEFloat 7.0) (TEFloat 2.0))
              ]
          )

    it "anota o tipo de listas vazias herdado pelo contexto e o elemento do pracada" $
      typedProg "Ruma de Numero xs = []\nCerteza eq = xs == []\npracada x em xs faça espia(x) cabousse"
        `shouldBe` Just
          ( Right
              [ TSDecl (TArray TInt) "xs" (TEList TInt [])
              , TSDecl TBool "eq" (TEBinOp TBool Eq (TEVar (TArray TInt) "xs") (TEList TInt []))
              , TSFor TInt "x" (TEVar (TArray TInt) "xs") [TSCall (TECall TUnit "espia" [TEVar TInt "x"])]
              ]
          )

    it "gera nós específicos TEAplica e TEEnxuga com os tipos resolvidos" $
      typedProg "função dobro(Numero x) -> Numero devolve x * 2 cabousse\nfunção soma(Numero a, Numero b) -> Numero devolve a + b cabousse\nRuma de Numero ys = aplica([], dobro)\nNumero s = enxuga(ys, 0, soma)"
        `shouldBe` Just
          ( Right
              [ TSFun "dobro" [(TInt, "x")] TInt [TSReturn TInt (TEBinOp TInt Mul (TEVar TInt "x") (TEInt 2))]
              , TSFun "soma" [(TInt, "a"), (TInt, "b")] TInt [TSReturn TInt (TEBinOp TInt Add (TEVar TInt "a") (TEVar TInt "b"))]
              , TSDecl (TArray TInt) "ys" (TEAplica TInt TInt (TEList TInt []) "dobro")
              , TSDecl TInt "s" (TEEnxuga TInt TInt (TEVar (TArray TInt) "ys") (TEInt 0) "soma")
              ]
          )

    it "preserva a posição TSAt e a ordem dos elementos em lista mista com []" $
      typecheckTyped "Ruma de Ruma de Numero m = [[], [1], []]"
        `shouldBe` Just
          ( Right
              [ TSAt (Pos "t" 1 1)
                  ( TSDecl
                      (TArray (TArray TInt))
                      "m"
                      (TEList (TArray TInt) [TEList TInt [], TEList TInt [TEInt 1], TEList TInt []])
                  )
              ]
          )

  it "checa ruma com 60 níveis de aninhamento sem custo exponencial" $
    typecheck ("espia(quantoTem(" <> T.replicate 60 "[" <> "1" <> T.replicate 60 "]" <> "))") `shouldBe` ok

  it "rejeita o programa inteiro, mesmo com comandos válidos antes do erro" $
    typecheck "espia(\"antes\")\nNumero x = \"oi\"" `shouldBe` rejectsAt (2, 1) (TypeMismatch TInt TStr)

  it "os programas de examples/ passam na checagem" $
    mapM_ checkExample
      [ "examples/01_bom_dia.frevo"
      , "examples/02_passos.frevo"
      , "examples/03_feira.frevo"
      , "examples/04_oficina.frevo"
      , "examples/05_bloco.frevo"
      ]
