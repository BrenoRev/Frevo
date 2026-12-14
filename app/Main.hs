module Main where

import Frevo.AST (Stmt)
import Frevo.CodeGen (generatePython)
import Frevo.Interpreter (Console (..), runProgram, runtimeErrorMessage)
import Frevo.Loader (LoadError, loadErrorDetail, loadErrorTitle, loadProgram, parseFile)
import Frevo.TypeChecker (typecheckProgram, typeErrorMessage)
import Frevo.TypedAST (TStmt)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO

main :: IO ()
main = do
  mapM_ (`hSetEncoding` utf8) [stdin, stdout, stderr]
  hSetNewlineMode stdin universalNewlineMode
  args <- getArgs
  case args of
    ["--ast", path] -> runLoader (parseFile path) >>= mapM_ print
    ["--typed-ast", path] -> runLoader (loadProgram path) >>= typecheckOrFail >>= mapM_ print
    ["--py", path] -> runLoader (loadProgram path) >>= checkAndCompile Nothing
    ["-o", outPath, path] -> runLoader (loadProgram path) >>= checkAndCompile (Just outPath)
    [path] -> runLoader (loadProgram path) >>= checkAndRun
    _ -> failWith "Uso: Frevo [--ast | --typed-ast | --py | -o saida.py] <arquivo.frevo>" ""

runLoader :: IO (Either LoadError [Stmt]) -> IO [Stmt]
runLoader action = do
  result <- action
  case result of
    Right prog -> return prog
    Left err -> failWith (loadErrorTitle err) (loadErrorDetail err)

typecheckOrFail :: [Stmt] -> IO [TStmt]
typecheckOrFail prog = case typecheckProgram prog of
  Left err -> failWith "Vixe, os tipos num batem:" (typeErrorMessage err ++ "\n")
  Right typed -> return typed

-- A checagem vem antes de qualquer execução: programa mal tipado não roda
-- nem a primeira linha.
checkAndRun :: [Stmt] -> IO ()
checkAndRun prog = do
  typed <- typecheckOrFail prog
  result <- runProgram terminal typed
  case result of
    Right () -> return ()
    Left err -> failWith "Eita, deu ruim rodando o programa:" (runtimeErrorMessage err ++ "\n")

checkAndCompile :: Maybe FilePath -> [Stmt] -> IO ()
checkAndCompile mOut prog = do
  typed <- typecheckOrFail prog
  case generatePython typed of
    Left err -> failWith "Vixe, num deu pra gerar Python:" (err ++ "\n")
    Right pyCode ->
      case mOut of
        Nothing -> putStrLn pyCode
        Just outPath -> withFile outPath WriteMode $ \handle -> do
          hSetEncoding handle utf8
          hPutStr handle pyCode

terminal :: Console
terminal = Console { writeOut = writeFlushed, readIn = readLineOrEnd }

-- Sem o flush, o texto de pergunta só apareceria depois da resposta.
writeFlushed :: String -> IO ()
writeFlushed text = do
  putStr text
  hFlush stdout

readLineOrEnd :: IO (Maybe String)
readLineOrEnd = do
  end <- isEOF
  if end then return Nothing else Just <$> getLine

failWith :: String -> String -> IO a
failWith title detail = do
  hPutStrLn stderr title
  hPutStr stderr detail
  exitFailure
