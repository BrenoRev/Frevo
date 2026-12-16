module Frevo.TACInterpreter (runTAC) where

import Control.Monad (void)
import Control.Monad.Except (ExceptT, runExceptT, throwError)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Reader (ReaderT, asks, runReaderT)
import Control.Monad.State.Strict (StateT, gets, modify', runStateT)
import qualified Data.Map.Strict as M
import qualified Data.Sequence as Seq
import Frevo.AST (Pos)
import Frevo.Interpreter (Console (..))
import Frevo.TAC
import Frevo.Value

-- Código com acesso por índice e o endereço de cada label, montado uma vez.
data Code = Code
  { instrs :: Seq.Seq Instr
  , labels :: M.Map Label Int
  }

data Context = Context
  { console :: Console
  , functions :: M.Map String ([Name], Code)
  }

-- executed conta as instruções executadas: é a medida dinâmica do antes e
-- depois da otimização.
data Machine = Machine
  { executed :: !Int
  , position :: Maybe Pos
  }

-- O estado fica por fora do ExceptT para a contagem sobreviver a um erro.
type Run a = ReaderT Context (ExceptT RuntimeError (StateT Machine IO)) a

-- As variáveis de uma chamada ficam num Map só dela, passado de instrução em
-- instrução; não existe variável global.
type Frame = M.Map Name Value

runTAC :: Console -> Program -> IO (Either RuntimeError (), Int)
runTAC term (Program mainBody units) = do
  (result, machine) <- runStateT (runExceptT (runReaderT (runCode (assemble mainBody) 0 M.empty) context)) start
  return (void result, executed machine)
  where
    start = Machine 0 Nothing
    context = Context term (M.fromList [(unitName u, (unitParams u, assemble (unitBody u))) | u <- units])

assemble :: [Instr] -> Code
assemble body = Code (Seq.fromList body) (M.fromList [(l, i) | (i, Label l) <- zip [0 ..] body])

runCode :: Code -> Int -> Frame -> Run Value
runCode c pc frame = case Seq.lookup pc (instrs c) of
  Nothing -> return VUnit
  Just instr -> do
    countStep instr
    step c pc frame instr

countStep :: Instr -> Run ()
countStep (Label _) = return ()
countStep (Mark _) = return ()
countStep _ = modify' (\m -> m { executed = executed m + 1 })

step :: Code -> Int -> Frame -> Instr -> Run Value
step c pc frame instr = case instr of
  Copy x a -> do
    v <- operand frame a
    continue (M.insert x v frame)
  Bin x op a b -> do
    l <- operand frame a
    r <- operand frame b
    v <- orFail (applyBinOp op l r)
    continue (M.insert x v frame)
  Neg x a -> do
    v <- operand frame a >>= orFail . negateValue
    continue (M.insert x v frame)
  Not x a -> do
    v <- operand frame a
    case v of
      VBool b -> continue (M.insert x (VBool (not b)) frame)
      _ -> failHere (Stuck "nam em valor que não é Certeza")
  MkList x items -> do
    vs <- mapM (operand frame) items
    continue (M.insert x (VList vs) frame)
  Call dest f args -> do
    vs <- mapM (operand frame) args
    v <- call f vs
    continue (maybe frame (\x -> M.insert x v frame) dest)
  Label _ -> continue frame
  Mark pos -> do
    modify' (\m -> m { position = Just pos })
    continue frame
  Goto l -> jump l frame
  IfTrue a l -> branch True a l
  IfFalse a l -> branch False a l
  Return Nothing -> return VUnit
  Return (Just a) -> operand frame a
  where
    continue = runCode c (pc + 1)
    jump l next = case M.lookup l (labels c) of
      Just target -> runCode c target next
      Nothing -> failHere (Stuck ("label " ++ l))
    branch expected a l = do
      v <- operand frame a
      case v of
        VBool b | b == expected -> jump l frame
        VBool _ -> continue frame
        _ -> failHere (Stuck "condição que não é Certeza")

operand :: Frame -> Operand -> Run Value
operand _ (OConst v) = return v
operand frame (OVar x) = maybe (failHere (Stuck ("variável " ++ x))) return (M.lookup x frame)

call :: String -> [Value] -> Run Value
call "espia" [v] = do
  write (render v ++ "\n")
  return VUnit
call "pergunta" [VStr prompt] = do
  write prompt
  input <- asks (readIn . console)
  answer <- liftIO input
  maybe (failHere NoInput) (return . VStr) answer
call f vs = do
  funs <- asks functions
  case M.lookup f funs of
    Just (params, body) | length params == length vs -> do
      -- A posição de quem chamou volta no fim, para um erro depois da chamada
      -- apontar o comando certo.
      saved <- gets position
      result <- runCode body 0 (M.fromList (zip params vs))
      modify' (\m -> m { position = saved })
      return result
    _ -> orFail (callBuiltin f vs)

write :: String -> Run ()
write text = do
  out <- asks (writeOut . console)
  liftIO (out text)

orFail :: Either RuntimeError a -> Run a
orFail = either failHere return

-- O erro leva a posição do comando em execução, como o atPos do interpretador.
failHere :: RuntimeError -> Run a
failHere err = do
  pos <- gets position
  throwError (maybe err (`RuntimeAt` err) pos)
