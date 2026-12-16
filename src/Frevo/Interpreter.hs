module Frevo.Interpreter
  ( RuntimeError (..)
  , Console (..)
  , runProgram
  , runtimeErrorMessage
  ) where

import Control.Monad (foldM)
import Control.Monad.Except (ExceptT, catchError, liftEither, runExceptT, throwError)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Reader (ReaderT, asks, runReaderT)
import Control.Monad.State.Strict (StateT, evalStateT, gets, modify)
import qualified Data.Map.Strict as M
import Data.Maybe (mapMaybe)
import qualified Data.Set as S
import Frevo.AST (Op (..), Pos)
import Frevo.Stdlib (lookupModule, moduleOfFun)
import Frevo.TypedAST
import Frevo.Value

-- Teclado e tela entram como parâmetro: o Main passa os de verdade e os
-- testes passam listas.
data Console = Console
  { writeOut :: String -> IO ()
  , readIn :: IO (Maybe String)
  }

data Function = Function [String] [TStmt]

-- scopes vai do mais interno ao mais externo.
data Store = Store
  { scopes :: [M.Map String Value]
  , functions :: M.Map String Function
  , loadedModules :: S.Set String
  }

type Eval a = ReaderT Console (StateT Store (ExceptT RuntimeError IO)) a

-- O que sobra de executar um comando: seguir para o próximo ou desviar o fluxo.
data Outcome = Normal | Break | Continue | Return Value

runProgram :: Console -> [TStmt] -> IO (Either RuntimeError ())
runProgram console prog = runExceptT (evalStateT (runReaderT top console) emptyStore)
  where
    emptyStore = Store [M.empty] M.empty S.empty
    top = do
      _ <- execStmts prog
      return ()

execStmts :: [TStmt] -> Eval Outcome
execStmts [] = return Normal
execStmts (stmt : rest) = do
  outcome <- exec stmt
  case outcome of
    Normal -> execStmts rest
    _ -> return outcome

-- Erro não precisa fechar o escopo: ele encerra o programa.
inScope :: Eval a -> Eval a
inScope action = do
  modify (\s -> s { scopes = M.empty : scopes s })
  result <- action
  modify (\s -> s { scopes = drop 1 (scopes s) })
  return result

exec :: TStmt -> Eval Outcome
exec (TSAt pos stmt) = atPos pos (exec stmt)
exec (TSDecl _ name expr) = do
  value <- eval expr
  declare name value
  return Normal
exec (TSAssign _ name expr) = do
  value <- eval expr
  assign name value
  return Normal
exec (TSCall expr) = do
  _ <- eval expr
  return Normal
exec (TSIf cond thenBody elseBody) = do
  c <- evalBool cond
  if c
    then inScope (execStmts thenBody)
    else maybe (return Normal) (inScope . execStmts) elseBody
exec loop@(TSWhile cond body) = do
  c <- evalBool cond
  if c then loopStep (return ()) body (exec loop) else return Normal
exec (TSFor _ var iterable body) = do
  items <- eval iterable
  case items of
    VList values -> forEach var body values
    _ -> throwError (Stuck "pracada fora de Ruma")
exec (TSReturn _ expr) = Return <$> eval expr
exec TSBreak = return Break
exec TSContinue = return Continue
exec (TSFun name params _ body) = do
  let fun = Function (map snd params) body
  modify (\s -> s { functions = M.insert name fun (functions s) })
  return Normal
exec (TSImportMod modName) =
  case lookupModule modName of
    Nothing -> throwError (Stuck ("módulo desconhecido " ++ modName))
    Just _ -> do
      modify (\s -> s { loadedModules = S.insert modName (loadedModules s) })
      return Normal

-- Uma volta do laço: prepara o escopo, roda o corpo e decide entre a próxima
-- volta (next) e a saída.
loopStep :: Eval () -> [TStmt] -> Eval Outcome -> Eval Outcome
loopStep setup body next = do
  outcome <- inScope (setup >> execStmts body)
  case outcome of
    Break -> return Normal
    Return value -> return (Return value)
    _ -> next

-- A lista é avaliada uma vez só, antes da primeira volta.
forEach :: String -> [TStmt] -> [Value] -> Eval Outcome
forEach _ _ [] = return Normal
forEach var body (item : items) =
  loopStep (declare var item) body (forEach var body items)

declare :: String -> Value -> Eval ()
declare name value = modify (\s -> s { scopes = insertTop (scopes s) })
  where
    insertTop (top : outer) = M.insert name value top : outer
    insertTop [] = [M.singleton name value]

-- Atribuição muda a variável no escopo mais interno que a tem, que pode ser
-- um de fora do bloco atual.
assign :: String -> Value -> Eval ()
assign name value = do
  frames <- gets scopes
  case break (M.member name) frames of
    (inner, frame : outer) -> do
      let updated = inner ++ M.insert name value frame : outer
      modify (\s -> s { scopes = updated })
    (_, []) -> throwError (Stuck ("atribuição a " ++ name))

lookupVar :: String -> Eval Value
lookupVar name = do
  frames <- gets scopes
  case mapMaybe (M.lookup name) frames of
    value : _ -> return value
    [] -> throwError (Stuck ("variável " ++ name))

atPos :: Pos -> Eval a -> Eval a
atPos pos action = catchError action (throwError . locate)
  where
    locate err@(RuntimeAt _ _) = err
    locate err = RuntimeAt pos err

eval :: TExpr -> Eval Value
eval (TEInt n) = return (VInt n)
eval (TEFloat x) = return (VFloat x)
eval (TEStr s) = return (VStr s)
eval (TEBool b) = return (VBool b)
eval (TEVar _ name) = lookupVar name
eval (TEList _ elems) = VList <$> mapM eval elems
eval (TECall _ name args) = do
  values <- mapM eval args
  call name values
eval (TEAplica _ _ listExpr funName) = do
  items <- eval listExpr
  case items of
    VList values -> VList <$> mapM (\v -> call funName [v]) values
    _ -> throwError (Stuck "aplica fora de Ruma")
eval (TEEnxuga _ _ listExpr initExpr funName) = do
  items <- eval listExpr
  initVal <- eval initExpr
  case items of
    VList values -> foldM (\acc v -> call funName [acc, v]) initVal values
    _ -> throwError (Stuck "enxuga fora de Ruma")
eval (TENeg _ expr) = do
  value <- eval expr
  liftEither (negateValue value)
eval (TENot expr) = VBool . not <$> evalBool expr
-- e/ou em curto-circuito: o lado direito só é avaliado se decidir o resultado.
eval (TEBinOp _ And left right) = do
  l <- evalBool left
  if l then VBool <$> evalBool right else return (VBool False)
eval (TEBinOp _ Or left right) = do
  l <- evalBool left
  if l then return (VBool True) else VBool <$> evalBool right
eval (TEBinOp _ op left right) = do
  l <- eval left
  r <- eval right
  liftEither (applyBinOp op l r)

evalBool :: TExpr -> Eval Bool
evalBool expr = do
  value <- eval expr
  case value of
    VBool b -> return b
    _ -> throwError (Stuck "condição que não é Certeza")

call :: String -> [Value] -> Eval Value
call "espia" [value] = do
  write (render value ++ "\n")
  return VUnit
call "pergunta" [VStr prompt] = do
  write prompt
  input <- asks readIn
  answer <- liftIO input
  maybe (throwError NoInput) (return . VStr) answer
call name values = do
  funs <- gets functions
  case M.lookup name funs of
    Just (Function params body)
      | length params == length values -> callUser params body values
    _ -> do
      mods <- gets loadedModules
      case moduleOfFun name of
        Just modName | not (S.member modName mods) -> throwError (Stuck ("chamada de " ++ name))
        _ -> liftEither (callBuiltin name values)

-- O corpo roda numa pilha só com os parâmetros, como o type checker supôs; a
-- pilha de quem chamou volta no fim.
callUser :: [String] -> [TStmt] -> [Value] -> Eval Value
callUser params body values = do
  caller <- gets scopes
  modify (\s -> s { scopes = [M.fromList (zip params values)] })
  outcome <- execStmts body
  modify (\s -> s { scopes = caller })
  case outcome of
    Return value -> return value
    _ -> return VUnit

write :: String -> Eval ()
write text = do
  out <- asks writeOut
  liftIO (out text)
