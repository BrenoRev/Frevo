module Main where

import Data.IORef
import qualified Data.Map.Strict as M
import qualified Data.Set as S
import Frevo.AST (Stmt)
import Frevo.CFG (Block (..), CFG (..), buildCFG)
import Frevo.CodeGen (generatePython)
import Frevo.Interpreter (Console (..), RuntimeError, runProgram, runtimeErrorMessage)
import Frevo.Liveness (Liveness (..), liveness)
import Frevo.Loader (LoadError, loadErrorDetail, loadErrorTitle, loadProgram, parseFile)
import Frevo.Lower (lowerProgram)
import Frevo.Optimize (optimizeProgram)
import Frevo.TAC
import Frevo.TACInterpreter (runTAC)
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
    ["--tac", path] -> loadTAC path >>= putStr . showProgram
    ["--tac-opt", path] -> loadTAC path >>= putStr . showProgram . optimizeProgram
    ["--cfg", path] -> loadTAC path >>= putStr . showCFGs
    ["--run-tac", path] -> loadTAC path >>= runAndReport . runTAC terminal
    ["--run-tac-opt", path] -> loadTAC path >>= runAndReport . runTAC terminal . optimizeProgram
    ["--stats", path] -> loadTAC path >>= printStats
    [path] -> runLoader (loadProgram path) >>= checkAndRun
    _ -> failWith usage ""

usage :: String
usage =
  "Uso: Frevo [--ast | --typed-ast | --py | -o saida.py | --tac | --tac-opt\n"
    ++ "            | --cfg | --run-tac | --run-tac-opt | --stats] <arquivo.frevo>"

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
  runProgram terminal typed >>= reportRun

reportRun :: Either RuntimeError () -> IO ()
reportRun (Right ()) = return ()
reportRun (Left err) = failWith "Eita, deu ruim rodando o programa:" (runtimeErrorMessage err ++ "\n")

runAndReport :: IO (Either RuntimeError (), Int) -> IO ()
runAndReport run = run >>= reportRun . fst

loadTAC :: FilePath -> IO Program
loadTAC path = do
  typed <- runLoader (loadProgram path) >>= typecheckOrFail
  case lowerProgram typed of
    Left err -> failWith "Vixe, num deu pra gerar TAC:" (err ++ "\n")
    Right tac -> return tac

-- Cada unidade com seus blocos, sucessores e variáveis vivas na entrada e na
-- saída de cada bloco.
showCFGs :: Program -> String
showCFGs (Program code units) =
  concat [showCFG (unitName u) (unitBody u) | u <- units] ++ showCFG "principal" code

showCFG :: String -> [Instr] -> String
showCFG name code = unlines (("== " ++ name ++ " ==") : concatMap showBlock (cfgBlocks cfg)) ++ "\n"
  where
    cfg = buildCFG code
    live = liveness cfg
    showBlock b =
      [ "B" ++ show (blockId b) ++ " -> " ++ unwords (map (("B" ++) . show) (M.findWithDefault [] (blockId b) (cfgSuccs cfg)))
      , "  vivas na entrada: " ++ showSet (liveIn live) (blockId b)
      ]
        ++ map showInstr (blockInstrs b)
        ++ ["  vivas na saída: " ++ showSet (liveOut live) (blockId b)]
    showSet sets i = unwords (S.toList (M.findWithDefault S.empty i sets))

-- Lê a entrada inteira uma vez e roda as duas versões com ela; a saída dos
-- programas é descartada e só os números aparecem.
printStats :: Program -> IO ()
printStats tac = do
  input <- lines <$> getContents
  let optimized = optimizeProgram tac
  before <- runQuiet input tac
  after <- runQuiet input optimized
  putStrLn ("instruções no código:    " ++ show (programSize tac) ++ " -> " ++ show (programSize optimized))
  putStrLn ("instruções executadas:   " ++ before ++ " -> " ++ after)

runQuiet :: [String] -> Program -> IO String
runQuiet input tac = do
  remaining <- newIORef input
  let quiet = Console { writeOut = const (return ()), readIn = nextLine remaining }
  (result, steps) <- runTAC quiet tac
  return (show steps ++ either (const " (parou em erro de execução)") (const "") result)

nextLine :: IORef [String] -> IO (Maybe String)
nextLine ref = do
  remaining <- readIORef ref
  case remaining of
    [] -> return Nothing
    line : rest -> do
      writeIORef ref rest
      return (Just line)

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
