module Frevo.Statement
  ( checkBlock
  , checkBlockTyped
  ) where

import Control.Monad (void, when)
import Control.Monad.Except (throwError)
import Control.Monad.Reader (asks)
import Data.List (nub, (\\))
import qualified Data.Map as M
import qualified Data.Set as S

import Frevo.AST
import Frevo.Infer (checkTyped, infer, inferTyped)
import Frevo.Stdlib (lookupModule)
import Frevo.TypeEnv
import Frevo.TypedAST

checkBlock :: [Stmt] -> TC ()
checkBlock = void . checkBlockTyped

checkBlockTyped :: [Stmt] -> TC [TStmt]
checkBlockTyped [] = return []
-- O resto do bloco fica dentro do atPos porque a declaração vale para ele;
-- como cada comando do resto tem a própria posição, o erro dele não é afetado.
checkBlockTyped (SAt pos stmt : stmts) = atPos pos (checkStmt (Just pos) stmt stmts)
checkBlockTyped (stmt : stmts) = checkStmt Nothing stmt stmts

wrapPos :: Maybe Pos -> TStmt -> TStmt
wrapPos Nothing stmt = stmt
wrapPos (Just pos) stmt = TSAt pos stmt

checkStmt :: Maybe Pos -> Stmt -> [Stmt] -> TC [TStmt]
checkStmt _ (SAt pos stmt) stmts = atPos pos (checkStmt (Just pos) stmt stmts)

-- Usa checkTyped para que listas vazias herdem o tipo esperado.
checkStmt mPos (SDecl ty name expr) stmts = do
  tExpr <- checkTyped expr ty
  rest <- withVar name ty (checkBlockTyped stmts)
  return (wrapPos mPos (TSDecl ty name tExpr) : rest)

checkStmt mPos (SAssign name expr) stmts = do
  tVar <- infer (EVar name)
  tExpr <- checkTyped expr tVar
  rest <- checkBlockTyped stmts
  return (wrapPos mPos (TSAssign tVar name tExpr) : rest)

checkStmt mPos (SIf cond thenBody maybeElseBody) stmts = do
  tCond <- checkTyped cond TBool
  tThen <- checkBlockTyped thenBody
  tElse <- mapM checkBlockTyped maybeElseBody
  rest <- checkBlockTyped stmts
  return (wrapPos mPos (TSIf tCond tThen tElse) : rest)

checkStmt mPos (SWhile cond body) stmts = do
  tCond <- checkTyped cond TBool
  tBody <- inLoopScope (checkBlockTyped body)
  rest <- checkBlockTyped stmts
  return (wrapPos mPos (TSWhile tCond tBody) : rest)

checkStmt mPos (SFor var iterable body) stmts = do
  tIter <- inferTyped iterable
  case exprType tIter of
    TArray tElem -> do
      tBody <- inLoopScope (withVar var tElem (checkBlockTyped body))
      rest <- checkBlockTyped stmts
      return (wrapPos mPos (TSFor tElem var tIter tBody) : rest)
    tOther -> throwError (NoIterable tOther)

checkStmt mPos SBreak stmts = do
  loop <- asks inLoop
  if loop
    then (wrapPos mPos TSBreak :) <$> checkBlockTyped stmts
    else throwError BreakOutsideLoop

checkStmt mPos SContinue stmts = do
  loop <- asks inLoop
  if loop
    then (wrapPos mPos TSContinue :) <$> checkBlockTyped stmts
    else throwError ContinueOutsideLoop

checkStmt mPos (SCall name args) stmts = do
  tCall <- inferTyped (ECall name args)
  rest <- checkBlockTyped stmts
  return (wrapPos mPos (TSCall tCall) : rest)

checkStmt mPos (SReturn expr) stmts = do
  mRet <- asks retType
  case mRet of
    Nothing -> throwError ReturnOutsideFunction
    -- devolve sempre leva expressão, então numa função Nadica ele só serviria
    -- para o truque devolve espia(x); a função termina no cabousse.
    Just TUnit -> throwError VoidReturn
    Just expectedRet -> do
      tExpr <- checkTyped expr expectedRet
      rest <- checkBlockTyped stmts
      return (wrapPos mPos (TSReturn expectedRet tExpr) : rest)

-- A função entra em Γ antes do corpo, para permitir recursão, e só vale
-- dali em diante: é a ordem em que o interpretador vai executar o programa.
checkStmt mPos (SFun name params ret body) stmts = do
  funs <- asks funEnv
  when (M.member name funs || name `elem` polymorphicBuiltins) $
    throwError (DuplicateFun name)
  checkParams name (map snd params)
  withFun name (map fst params) ret $ do
    tBody <- withFunScope params ret (checkBlockTyped body)
    when (ret /= TUnit && not (alwaysReturns body)) $
      throwError (MissingReturn name)
    rest <- checkBlockTyped stmts
    return (wrapPos mPos (TSFun name params ret tBody) : rest)

checkStmt mPos (SImportMod modName) stmts = do
  imported <- asks importedMods
  if S.member modName imported
    then (wrapPos mPos (TSImportMod modName) :) <$> checkBlockTyped stmts
    else case lookupModule modName of
      Nothing -> throwError (UnknownModule modName)
      Just modFuns -> do
        funs <- asks funEnv
        let hasConflict name = M.member name funs || name `elem` polymorphicBuiltins
        case filter hasConflict (M.keys modFuns) of
          name : _ -> throwError (DuplicateFun name)
          [] -> do
            rest <- withModule modName modFuns (checkBlockTyped stmts)
            return (wrapPos mPos (TSImportMod modName) : rest)

checkStmt _ (SImportFile path) _ =
  throwError (UnresolvedImport path)

checkParams :: String -> [String] -> TC ()
checkParams fun names = case names \\ nub names of
  [] -> return ()
  repeated : _ -> throwError (DuplicateParam fun repeated)

-- Conservadora: um laço pode rodar zero vezes, então devolve dentro de
-- enquanto ou pracada não garante retorno; se sem sinão também não.
alwaysReturns :: [Stmt] -> Bool
alwaysReturns = any returns
  where
    returns (SAt _ stmt) = returns stmt
    returns (SReturn _) = True
    returns (SIf _ thenBody (Just elseBody)) = alwaysReturns thenBody && alwaysReturns elseBody
    returns _ = False
