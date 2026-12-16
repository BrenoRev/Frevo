import qualified Frevo.ErroSpec
import qualified Frevo.CFGSpec
import qualified Frevo.CodeGenSpec
import qualified Frevo.ExprSpec
import qualified Frevo.InferSpec
import qualified Frevo.InterpreterSpec
import qualified Frevo.LexerSpec
import qualified Frevo.LoaderSpec
import qualified Frevo.LowerSpec
import qualified Frevo.OptimizeSpec
import qualified Frevo.StatementSpec
import qualified Frevo.StmtSpec
import qualified Frevo.TypeCheckerSpec
import qualified Frevo.TypeSpec
import Test.Hspec

main :: IO ()
main = hspec $ do
  describe "léxico" Frevo.LexerSpec.spec
  describe "expressões" Frevo.ExprSpec.spec
  describe "comandos" Frevo.StmtSpec.spec
  describe "erros e casos de borda" Frevo.ErroSpec.spec
  describe "carregamento de arquivos" Frevo.LoaderSpec.spec
  describe "ambiente de tipos" Frevo.TypeSpec.spec
  describe "inferência de tipos" Frevo.InferSpec.spec
  describe "checagem de comandos" Frevo.StatementSpec.spec
  describe "checagem do programa" Frevo.TypeCheckerSpec.spec
  describe "interpretador" Frevo.InterpreterSpec.spec
  describe "geração de Python" Frevo.CodeGenSpec.spec
  describe "tradução para TAC" Frevo.LowerSpec.spec
  describe "blocos básicos, CFG e vivacidade" Frevo.CFGSpec.spec
  describe "otimização do TAC" Frevo.OptimizeSpec.spec
