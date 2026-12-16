module Frevo.TACHelper
  ( compileText
  , compileFile
  , withoutMarks
  , mainOf
  , unitOf
  , Outcome
  , runInterpreter
  , runTACProgram
  ) where

import Data.IORef
import Data.Text (Text)
import Frevo.AST (Stmt)
import Frevo.Interpreter (Console (..), RuntimeError, runProgram)
import Frevo.Loader (loadProgram)
import Frevo.Lower (lowerProgram)
import Frevo.Parser (parseProgram)
import Frevo.TAC
import Frevo.TACInterpreter (runTAC)
import Frevo.TypeChecker (typecheckProgram)
import Frevo.TypedAST (TStmt)
import Text.Megaparsec (errorBundlePretty)

-- O programa passa pelo parser e pela checagem de tipos, como no Main.
compileText :: Text -> IO ([TStmt], Program)
compileText src = case parseProgram "t" src of
  Left err -> failTest (errorBundlePretty err)
  Right prog -> typedAndLowered prog

compileFile :: FilePath -> IO ([TStmt], Program)
compileFile path = do
  loaded <- loadProgram path
  either (failTest . show) typedAndLowered loaded

typedAndLowered :: [Stmt] -> IO ([TStmt], Program)
typedAndLowered prog = case typecheckProgram prog of
  Left err -> failTest (show err)
  Right typed -> either failTest (\tac -> return (typed, tac)) (lowerProgram typed)

-- Programa de teste que não compila é defeito do próprio teste.
failTest :: String -> IO a
failTest = fail

-- As marcas de posição atrapalham comparar o código instrução a instrução.
withoutMarks :: [Instr] -> [Instr]
withoutMarks = filter notMark
  where
    notMark (Mark _) = False
    notMark _ = True

mainOf :: Program -> [Instr]
mainOf = withoutMarks . mainCode

unitOf :: String -> Program -> Maybe Unit
unitOf name prog = case filter ((== name) . unitName) (functionUnits prog) of
  u : _ -> Just u {unitBody = withoutMarks (unitBody u)}
  [] -> Nothing

-- Resultado e tudo o que foi escrito na tela.
type Outcome = (Either RuntimeError (), String)

runInterpreter :: [String] -> [TStmt] -> IO Outcome
runInterpreter input prog = withConsole input (`runProgram` prog)

runTACProgram :: [String] -> Program -> IO Outcome
runTACProgram input prog = withConsole input (\c -> fst <$> runTAC c prog)

withConsole :: [String] -> (Console -> IO (Either RuntimeError ())) -> IO Outcome
withConsole input run = do
  inputRef <- newIORef input
  outputRef <- newIORef ""
  let console = Console {writeOut = \t -> modifyIORef outputRef (++ t), readIn = nextLine inputRef}
  result <- run console
  output <- readIORef outputRef
  return (result, output)

nextLine :: IORef [String] -> IO (Maybe String)
nextLine ref = do
  remaining <- readIORef ref
  case remaining of
    [] -> return Nothing
    line : rest -> do
      writeIORef ref rest
      return (Just line)
