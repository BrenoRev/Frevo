{-# LANGUAGE OverloadedStrings #-}
module Frevo.LoaderSpec (spec) where

import Data.Either (isLeft, isRight)
import Data.Functor.Identity (runIdentity)
import qualified Data.Map as M
import Data.Text (Text)
import Frevo.AST
import Frevo.Loader
import Frevo.Parser (parseProgram)
import Frevo.TypeChecker (typecheckProgram)
import Test.Hspec

resolveMem :: M.Map FilePath Text -> FilePath -> Text -> Either LoadError [Stmt]
resolveMem files root src = case parseProgram root src of
  Left err -> Left (LoadParseError err)
  Right prog -> runIdentity (resolveImportsWith readMem root prog)
  where
    readMem path =
      return (maybe (Left (LoadOpenError Nothing path)) Right (M.lookup path files))

withoutPos :: Stmt -> Stmt
withoutPos (SAt _ stmt) = withoutPos stmt
withoutPos (SFun name params ret body) = SFun name params ret (map withoutPos body)
withoutPos stmt = stmt

spec :: Spec
spec = do
  describe "resolução de caminhos" $ do
    it "resolve caminhos relativos, subdiretórios, ./ e ../" $ do
      resolvePath "main.frevo" "util.frevo" `shouldBe` "util.frevo"
      resolvePath "examples/04.frevo" "lib/calc.frevo" `shouldBe` "examples/lib/calc.frevo"
      resolvePath "examples/04.frevo" "./lib/calc.frevo" `shouldBe` "examples/lib/calc.frevo"
      resolvePath "examples/lib/calc.frevo" "../comum.frevo" `shouldBe` "examples/comum.frevo"
      resolvePath "/tmp/a/main.frevo" "../b.frevo" `shouldBe` "/tmp/b.frevo"
      resolvePath "examples/04.frevo" "" `shouldBe` ""

  describe "carregamento em memória" $ do
    it "importa funções e traz de módulo, ignorando comandos soltos do arquivo importado" $ do
      let files = M.fromList
            [ ( "lib/util.frevo"
              , "traz Matematica\nfunção dobro(Numero x) -> Numero devolve x * 2 cabousse\nespia(\"ignorado\")\n"
              )
            ]
          mainSrc = "traz \"lib/util.frevo\"\nespia(dobro(4))\n"
      fmap (map withoutPos) (resolveMem files "main.frevo" mainSrc) `shouldBe` Right
        [ SImportMod "Matematica"
        , SFun "dobro" [(TInt, "x")] TInt [SReturn (EBinOp Mul (EVar "x") (EInt 2))]
        , SCall "espia" [ECall "dobro" [EInt 4]]
        ]

    it "resolve importação transitiva relativa ao diretório do arquivo importado" $ do
      let files = M.fromList
            [ ("sub/b.frevo", "traz \"c.frevo\"\nfunção usa(Numero x) -> Numero devolve base(x) + 1 cabousse\n")
            , ("sub/c.frevo", "função base(Numero x) -> Numero devolve x * 10 cabousse\n")
            ]
          mainSrc = "traz \"sub/b.frevo\"\nespia(usa(2))\n"
      case resolveMem files "main.frevo" mainSrc of
        Left err -> expectationFailure (show err)
        Right prog -> typecheckProgram prog `shouldSatisfy` isRight

    it "importação em diamante inclui o arquivo comum uma única vez" $ do
      let files = M.fromList
            [ ("comum.frevo", "função um() -> Numero devolve 1 cabousse\n")
            , ("b.frevo", "traz \"comum.frevo\"\nfunção fb() -> Numero devolve um() cabousse\n")
            , ("c.frevo", "traz \"./comum.frevo\"\nfunção fc() -> Numero devolve um() cabousse\n")
            ]
          mainSrc = "traz \"b.frevo\"\ntraz \"c.frevo\"\nespia(fb() + fc())\n"
      case resolveMem files "main.frevo" mainSrc of
        Left err -> expectationFailure (show err)
        Right prog -> typecheckProgram prog `shouldSatisfy` isRight

    it "detecta importação circular direta com posição" $
      resolveMem M.empty "a.frevo" "traz \"a.frevo\"\n"
        `shouldBe` Left (CircularImport (Just (1, 1)) ["a.frevo", "a.frevo"])

    it "detecta importação circular indireta com a cadeia completa" $ do
      let files = M.fromList
            [ ("b.frevo", "traz \"a.frevo\"\n")
            ]
      resolveMem files "a.frevo" "espia(1)\ntraz \"b.frevo\"\n"
        `shouldBe` Left (CircularImport (Just (1, 1)) ["a.frevo", "b.frevo", "a.frevo"])

    it "reporta erro com linha e coluna quando o arquivo importado não existe" $
      resolveMem M.empty "a.frevo" "espia(1)\n  traz \"sumiu.frevo\"\n"
        `shouldBe` Left (LoadOpenError (Just (2, 3)) "sumiu.frevo")

    it "reporta erro de sintaxe dentro do arquivo importado" $ do
      let files = M.fromList [("ruim.frevo", "função f() cabousse\n")]
      resolveMem files "a.frevo" "traz \"ruim.frevo\"\n" `shouldSatisfy` isLeft

  describe "mensagens de erro" $ do
    it "formata importação circular com posição e cadeia" $ do
      let err = CircularImport (Just (2, 1)) ["a.frevo", "b.frevo", "a.frevo"]
      loadErrorTitle err `shouldBe` "Oxe, deu volta em círculo nos arquivos:"
      loadErrorDetail err `shouldBe` "linha 2, coluna 1: importação circular: a.frevo -> b.frevo -> a.frevo\n"

    it "formata erro de abertura com posição do traz" $ do
      let err = LoadOpenError (Just (3, 1)) "falta.frevo"
      loadErrorTitle err `shouldBe` "Oxe, não deu pra abrir falta.frevo."
      loadErrorDetail err `shouldContain` "linha 3, coluna 1:"

  describe "carregamento em disco" $ do
    it "carrega examples/04_oficina.frevo com seus arquivos importados" $ do
      loaded <- loadProgram "examples/04_oficina.frevo"
      case loaded of
        Left err -> expectationFailure (show err)
        Right prog -> typecheckProgram prog `shouldSatisfy` isRight
