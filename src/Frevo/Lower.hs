module Frevo.Lower (lowerProgram) where

import Control.Monad (void, when)
import Control.Monad.Except (Except, runExcept, throwError)
import Control.Monad.State.Strict (StateT, execStateT, gets, modify')
import qualified Data.Map.Strict as M
import Data.Maybe (mapMaybe)
import Frevo.AST (Op (..), Pos, Type (..))
import Frevo.TAC
import Frevo.TypedAST
import Frevo.Value (Value (..))

-- Um contador só para temporários, labels e variáveis: todo nome sai único no
-- programa inteiro, inclusive entre funções.
data LowerState = LowerState
  { counter :: Int
  , scopes :: [M.Map String Name]
  -- Destinos de segue e poparrar do laço mais interno.
  , loops :: [(Label, Label)]
  , currentPos :: Maybe Pos
  -- Código em ordem invertida: emitir é pôr na cabeça da lista.
  , code :: [Instr]
  , units :: [Unit]
  }

type Lower = StateT LowerState (Except String)

lowerProgram :: [TStmt] -> Either String Program
lowerProgram stmts = do
  final <- runExcept (execStateT (lowerBlock stmts) initial)
  return (Program (finish (code final)) (reverse (units final)))
  where
    initial = LowerState 0 [M.empty] [] Nothing [] []

emit :: Instr -> Lower ()
emit instr = modify' (\s -> s { code = instr : code s })

fresh :: Lower Int
fresh = do
  n <- gets counter
  modify' (\s -> s { counter = n + 1 })
  return (n + 1)

newTemp :: Lower Name
newTemp = ("t" ++) . show <$> fresh

newLabel :: Lower Label
newLabel = ("L" ++) . show <$> fresh

-- Alfa-renomeação: cada declaração ganha um nome próprio, então o TAC não
-- precisa de escopo de bloco.
declare :: String -> Lower Name
declare name = do
  renamed <- rename name
  bind name renamed
  return renamed

rename :: String -> Lower Name
rename name = ((name ++ ".") ++) . show <$> fresh

bind :: String -> Name -> Lower ()
bind name renamed = modify' (\s -> s { scopes = bindTop (scopes s) })
  where
    bindTop (top : outer) = M.insert name renamed top : outer
    bindTop [] = [M.singleton name renamed]

lookupName :: String -> Lower Name
lookupName name = do
  frames <- gets scopes
  case mapMaybe (M.lookup name) frames of
    renamed : _ -> return renamed
    [] -> throwError ("variável sem tradução: " ++ name)

inScope :: Lower a -> Lower a
inScope action = do
  modify' (\s -> s { scopes = M.empty : scopes s })
  result <- action
  modify' (\s -> s { scopes = drop 1 (scopes s) })
  return result

inLoop :: Label -> Label -> Lower a -> Lower a
inLoop continueTo breakTo action = do
  modify' (\s -> s { loops = (continueTo, breakTo) : loops s })
  result <- inScope action
  modify' (\s -> s { loops = drop 1 (loops s) })
  return result

loopTarget :: ((Label, Label) -> Label) -> Lower Label
loopTarget pick = do
  stack <- gets loops
  case stack of
    top : _ -> return (pick top)
    [] -> throwError "segue ou poparrar fora de laço"

-- A condição do enquanto é avaliada de novo a cada volta; a marca repetida
-- faz o erro dela apontar para o enquanto, não para o último comando do corpo.
markCurrent :: Lower ()
markCurrent = gets currentPos >>= mapM_ (emit . Mark)

finish :: [Instr] -> [Instr]
finish = dropUselessMarks . reverse

lowerBlock :: [TStmt] -> Lower ()
lowerBlock = mapM_ lowerStmt

lowerStmt :: TStmt -> Lower ()
lowerStmt (TSAt pos stmt) = do
  saved <- gets currentPos
  modify' (\s -> s { currentPos = Just pos })
  emit (Mark pos)
  lowerStmt stmt
  modify' (\s -> s { currentPos = saved })
-- O nome só entra no escopo depois da expressão: em "Numero x = x + 1"
-- dentro de um bloco, o x da direita é o de fora.
lowerStmt (TSDecl _ name expr) = do
  renamed <- rename name
  lowerInto renamed expr
  bind name renamed
lowerStmt (TSAssign _ name expr) = do
  renamed <- lookupName name
  lowerInto renamed expr
lowerStmt (TSCall (TECall _ name args)) = do
  values <- mapM lowerExpr args
  emit (Call Nothing name values)
lowerStmt (TSCall expr) = void (lowerExpr expr)
lowerStmt (TSIf cond thenBody Nothing) = do
  end <- newLabel
  c <- lowerExpr cond
  emit (IfFalse c end)
  inScope (lowerBlock thenBody)
  emit (Label end)
lowerStmt (TSIf cond thenBody (Just elseBody)) = do
  elseLabel <- newLabel
  end <- newLabel
  c <- lowerExpr cond
  emit (IfFalse c elseLabel)
  inScope (lowerBlock thenBody)
  emit (Goto end)
  emit (Label elseLabel)
  inScope (lowerBlock elseBody)
  emit (Label end)
lowerStmt (TSWhile cond body) = do
  start <- newLabel
  end <- newLabel
  emit (Label start)
  markCurrent
  c <- lowerExpr cond
  emit (IfFalse c end)
  inLoop start end (lowerBlock body)
  emit (Goto start)
  emit (Label end)
lowerStmt (TSFor _ var iterable body) = do
  items <- lowerExpr iterable
  indexLoop items (declare var) (lowerBlock body)
lowerStmt (TSReturn _ expr) = do
  value <- lowerExpr expr
  emit (Return (Just value))
lowerStmt TSBreak = loopTarget snd >>= emit . Goto
lowerStmt TSContinue = loopTarget fst >>= emit . Goto
lowerStmt (TSFun name params ret body) = lowerFunction name params ret body
lowerStmt (TSImportMod _) = return ()

-- O corpo é traduzido com código, escopos e laços vazios, e vira uma unidade
-- à parte; o estado de quem estava sendo traduzido volta no fim.
lowerFunction :: String -> [(Type, String)] -> Type -> [TStmt] -> Lower ()
lowerFunction name params ret body = do
  saved <- gets id
  modify' (\s -> s { code = [], scopes = [M.empty], loops = [], currentPos = Nothing })
  renamed <- mapM (declare . snd) params
  lowerBlock body
  -- Função com retorno sempre termina num devolve (o type checker garante);
  -- só a Nadica pode chegar ao fim do corpo.
  when (ret == TUnit) (emit (Return Nothing))
  bodyCode <- gets (finish . code)
  modify' $ \s ->
    s
      { code = code saved
      , scopes = scopes saved
      , loops = loops saved
      , currentPos = currentPos saved
      , units = Unit name renamed bodyCode : units s
      }

-- Laço por índice sobre uma ruma já avaliada. A ruma é copiada para um
-- temporário: se o corpo reatribuir a variável, as voltas seguem na ruma
-- original, como no interpretador. bindItem roda dentro do escopo da volta e
-- diz onde guardar o item.
indexLoop :: Operand -> Lower Name -> Lower () -> Lower ()
indexLoop items bindItem body = do
  list <- newTemp
  size <- newTemp
  index <- newTemp
  test <- newTemp
  start <- newLabel
  step <- newLabel
  end <- newLabel
  emit (Copy list items)
  emit (Call (Just size) "quantoTem" [OVar list])
  emit (Copy index (OConst (VInt 0)))
  emit (Label start)
  emit (Bin test Lt (OVar index) (OVar size))
  emit (IfFalse (OVar test) end)
  inLoop step end $ do
    item <- bindItem
    emit (Call (Just item) "pega" [OVar list, OVar index])
    body
  emit (Label step)
  emit (Bin index Add (OVar index) (OConst (VInt 1)))
  emit (Goto start)
  emit (Label end)

-- Folhas viram operando direto; o resto é calculado num temporário novo.
lowerExpr :: TExpr -> Lower Operand
lowerExpr expr = case leaf expr of
  Just operand -> operand
  Nothing -> do
    temp <- newTemp
    compute temp expr
    return (OVar temp)

leaf :: TExpr -> Maybe (Lower Operand)
leaf (TEInt n) = Just (return (OConst (VInt n)))
leaf (TEFloat x) = Just (return (OConst (VFloat x)))
leaf (TEStr s) = Just (return (OConst (VStr s)))
leaf (TEBool b) = Just (return (OConst (VBool b)))
leaf (TEList _ []) = Just (return (OConst (VList [])))
leaf (TEVar _ name) = Just (OVar <$> lookupName name)
leaf _ = Nothing

-- Calcula direto na variável de destino, sem temporário no meio. Não vale
-- para e/ou, aplica e enxuga: eles escrevem no destino antes de terminar de
-- ler os operandos, e em "x = y e x" o segundo x já estaria trocado.
lowerInto :: Name -> TExpr -> Lower ()
lowerInto dest expr = case leaf expr of
  Just operand -> operand >>= emit . Copy dest
  Nothing
    | writesEarly expr -> lowerExpr expr >>= emit . Copy dest
    | otherwise -> compute dest expr
  where
    writesEarly (TEBinOp _ And _ _) = True
    writesEarly (TEBinOp _ Or _ _) = True
    writesEarly TEAplica {} = True
    writesEarly TEEnxuga {} = True
    writesEarly _ = False

compute :: Name -> TExpr -> Lower ()
compute dest (TEList _ elems) = do
  values <- mapM lowerExpr elems
  emit (MkList dest values)
compute dest (TECall _ name args) = do
  values <- mapM lowerExpr args
  emit (Call (Just dest) name values)
compute dest (TENeg _ expr) = do
  value <- lowerExpr expr
  emit (Neg dest value)
compute dest (TENot expr) = do
  value <- lowerExpr expr
  emit (Not dest value)
-- Curto-circuito com salto: o lado direito só roda se o esquerdo não decidir.
compute dest (TEBinOp _ And left right) = do
  end <- newLabel
  lowerInto dest left
  emit (IfFalse (OVar dest) end)
  lowerInto dest right
  emit (Label end)
compute dest (TEBinOp _ Or left right) = do
  end <- newLabel
  lowerInto dest left
  emit (IfTrue (OVar dest) end)
  lowerInto dest right
  emit (Label end)
compute dest (TEBinOp _ op left right) = do
  l <- lowerExpr left
  r <- lowerExpr right
  emit (Bin dest op l r)
-- aplica e enxuga viram laço: a função é um nome conhecido na compilação,
-- então a chamada é direta e o TAC não precisa de valor-função.
compute dest (TEAplica _ _ listExpr funName) = do
  items <- lowerExpr listExpr
  emit (Copy dest (OConst (VList [])))
  item <- newTemp
  result <- newTemp
  indexLoop items (return item) $ do
    emit (Call (Just result) funName [OVar item])
    emit (Call (Just dest) "bota" [OVar dest, OVar result])
compute dest (TEEnxuga _ _ listExpr initExpr funName) = do
  items <- lowerExpr listExpr
  initial <- lowerExpr initExpr
  emit (Copy dest initial)
  item <- newTemp
  indexLoop items (return item) $
    emit (Call (Just dest) funName [OVar dest, OVar item])
compute dest expr = case leaf expr of
  Just operand -> operand >>= emit . Copy dest
  Nothing -> throwError "expressão sem tradução"
