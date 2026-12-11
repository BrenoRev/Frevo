module Frevo.Infer (infer, check, inferTyped, checkTyped) where

import Control.Monad (void, when)
import Control.Monad.Except (throwError)
import Control.Monad.Reader (asks)
import qualified Data.Map as M
import Frevo.AST
import Frevo.TypeEnv
import Frevo.TypedAST

infer :: Expr -> TC Type
infer expr = exprType <$> inferTyped expr

check :: Expr -> Type -> TC ()
check expr expected = void (checkTyped expr expected)

-- Lista vazia não sintetiza o tipo dos elementos sozinha; é verificada
-- quando o contexto já informa o Ruma de T esperado.
checkTyped :: Expr -> Type -> TC TExpr
checkTyped (EList elems) (TArray elemType)
  | all isEmptyList elems =
      TEList elemType <$> mapM (`checkTyped` elemType) elems
checkTyped expr expected
  | isEmptyList expr = throwError (EmptyListMismatch expected)
checkTyped expr expected = do
  typed <- inferTyped expr
  expect expected (exprType typed)
  return typed

inferTyped :: Expr -> TC TExpr
inferTyped (EInt n) = return (TEInt n)
inferTyped (EFloat x) = return (TEFloat x)
inferTyped (EStr s) = return (TEStr s)
inferTyped (EBool b) = return (TEBool b)
inferTyped (EVar name) = do
  vars <- asks varEnv
  case M.lookup name vars of
    Just t -> return (TEVar t name)
    Nothing -> throwError (UndefinedVar name)
inferTyped (EList elems) = inferList elems
inferTyped (ECall name args) = inferCall name args
inferTyped (ENeg expr) = do
  tExpr <- inferTyped expr
  case exprType tExpr of
    TInt -> return (TENeg TInt tExpr)
    TFloat -> return (TENeg TFloat tExpr)
    t -> throwError (InvalidUnaryOp Sub t)
inferTyped (ENot expr) = do
  tExpr <- inferTyped expr
  expect TBool (exprType tExpr)
  return (TENot tExpr)
inferTyped (EBinOp Eq left right)
  | isEmptyList right && not (isEmptyList left) = do
      tLeft <- inferTyped left
      tRight <- checkTyped right (exprType tLeft)
      return (TEBinOp TBool Eq tLeft tRight)
  | isEmptyList left && not (isEmptyList right) = do
      tRight <- inferTyped right
      tLeft <- checkTyped left (exprType tRight)
      return (TEBinOp TBool Eq tLeft tRight)
inferTyped (EBinOp op left right) = do
  tLeft <- inferTyped left
  tRight <- inferTyped right
  tRes <- inferBinOp op (exprType tLeft) (exprType tRight)
  return (TEBinOp tRes op tLeft tRight)

builtinArities :: [(String, Int)]
builtinArities =
  [ ("espia", 1)
  , ("quantoTem", 1)
  , ("bota", 2)
  , ("tira", 1)
  , ("pega", 2)
  , ("aplica", 2)
  , ("enxuga", 3)
  ]

inferCall :: String -> [Expr] -> TC TExpr
inferCall "espia" [arg] = do
  tArg <- inferTyped arg
  let t = exprType tArg
  when (t == TUnit) $ throwError (InvalidArg "espia" t)
  return (TECall TUnit "espia" [tArg])
inferCall "quantoTem" [arg] = do
  tArg <- inferTyped arg
  case exprType tArg of
    TArray _ -> return (TECall TInt "quantoTem" [tArg])
    TStr -> return (TECall TInt "quantoTem" [tArg])
    t -> throwError (InvalidArg "quantoTem" t)
inferCall "bota" [listExpr, elemExpr] = inferBota listExpr elemExpr
inferCall "tira" [listExpr] = inferTira listExpr
inferCall "pega" [listExpr, idxExpr] = inferPega listExpr idxExpr
inferCall "aplica" [listExpr, funExpr] = inferAplica listExpr funExpr
inferCall "enxuga" [listExpr, initExpr, funExpr] = inferEnxuga listExpr initExpr funExpr
inferCall name args = case lookup name builtinArities of
  Just expected -> throwError (ArityMismatch name expected (length args))
  Nothing -> do
    funs <- asks funEnv
    case M.lookup name funs of
      Nothing -> throwError (UndefinedFun name)
      Just (params, ret) -> do
        when (length params /= length args) $
          throwError (ArityMismatch name (length params) (length args))
        tArgs <- sequence (zipWith3 (checkArg name) [1 ..] args params)
        return (TECall ret name tArgs)

inferBota :: Expr -> Expr -> TC TExpr
inferBota listExpr elemExpr
  | isEmptyList listExpr && isEmptyList elemExpr = throwError EmptyList
  | isEmptyList listExpr = do
      tElemExpr <- inferTyped elemExpr
      let tElem = exprType tElemExpr
      when (tElem == TUnit) $ throwError VoidListElement
      tListExpr <- checkTyped listExpr (TArray tElem)
      return (TECall (TArray tElem) "bota" [tListExpr, tElemExpr])
  | otherwise = do
      tListExpr <- inferTyped listExpr
      case exprType tListExpr of
        TArray tElem -> do
          tElemExpr <- checkArg "bota" 2 elemExpr tElem
          return (TECall (TArray tElem) "bota" [tListExpr, tElemExpr])
        tList -> throwError (InvalidArg "bota" tList)

inferTira :: Expr -> TC TExpr
inferTira listExpr = do
  tListExpr <- inferTyped listExpr
  case exprType tListExpr of
    tList@(TArray _) -> return (TECall tList "tira" [tListExpr])
    tList -> throwError (InvalidArg "tira" tList)

inferPega :: Expr -> Expr -> TC TExpr
inferPega listExpr idxExpr = do
  tListExpr <- inferTyped listExpr
  case exprType tListExpr of
    TArray tElem -> do
      tIdxExpr <- checkArg "pega" 2 idxExpr TInt
      return (TECall tElem "pega" [tListExpr, tIdxExpr])
    tList -> throwError (InvalidArg "pega" tList)

-- Funções de alta ordem recebem o nome de uma função com assinatura fixa em Φ.
lookupHigherOrderFun :: String -> Int -> Expr -> TC (String, [Type], Type)
lookupHigherOrderFun _ _ (EVar funName)
  | funName `elem` polymorphicBuiltins = throwError (UnsupportedHigherOrderFun funName)
  | otherwise = do
      funs <- asks funEnv
      case M.lookup funName funs of
        Nothing -> throwError (UndefinedFun funName)
        Just (params, ret) -> return (funName, params, ret)
lookupHigherOrderFun outer idx _ = throwError (ExpectedFunArg outer idx)

inferAplica :: Expr -> Expr -> TC TExpr
inferAplica listExpr funExpr = do
  (funName, params, ret) <- lookupHigherOrderFun "aplica" 2 funExpr
  case params of
    [tIn] -> do
      when (ret == TUnit) $ throwError VoidListElement
      tListExpr <- checkArg "aplica" 1 listExpr (TArray tIn)
      return (TEAplica tIn ret tListExpr funName)
    _ -> throwError (FunArgArityMismatch "aplica" funName 1 (length params))

inferEnxuga :: Expr -> Expr -> Expr -> TC TExpr
inferEnxuga listExpr initExpr funExpr = do
  (funName, params, ret) <- lookupHigherOrderFun "enxuga" 3 funExpr
  case params of
    [tAcc, tElem] -> do
      when (ret /= tAcc) $ throwError (InvalidFoldFun funName tAcc ret)
      tListExpr <- checkArg "enxuga" 1 listExpr (TArray tElem)
      tInitExpr <- checkArg "enxuga" 2 initExpr tAcc
      return (TEEnxuga tElem tAcc tListExpr tInitExpr funName)
    _ -> throwError (FunArgArityMismatch "enxuga" funName 2 (length params))

-- Compara o tipo do próprio argumento, sem capturar erro: um erro dentro de
-- uma chamada interna, como em f(g("x")), continua sendo de g.
checkArg :: String -> Int -> Expr -> Type -> TC TExpr
checkArg fun index arg param
  | isEmptyList arg = checkTyped arg param
  | otherwise = do
      typed <- inferTyped arg
      let found = exprType typed
      when (found /= param) $ throwError (ArgMismatch fun index param found)
      return typed

isEmptyList :: Expr -> Bool
isEmptyList (EList elems) = all isEmptyList elems
isEmptyList _ = False

-- O primeiro elemento concreto é inferido uma vez só e fica fora do mapM:
-- inferi-lo de novo dobraria o custo a cada nível de aninhamento.
inferList :: [Expr] -> TC TExpr
inferList elems =
  case span isEmptyList elems of
    (_, []) -> throwError EmptyList
    (before, firstConcrete : after) -> do
      tFirst <- inferTyped firstConcrete
      let t = exprType tFirst
      when (t == TUnit) $ throwError VoidListElement
      tBefore <- mapM (checkElem t) before
      tAfter <- mapM (checkElem t) after
      return (TEList t (tBefore ++ tFirst : tAfter))

checkElem :: Type -> Expr -> TC TExpr
checkElem expected expr
  | isEmptyList expr = checkTyped expr expected
  | otherwise = do
      typed <- inferTyped expr
      let found = exprType typed
      when (found == TUnit) $ throwError VoidListElement
      when (expected /= found) $
        throwError (ArrayHeterogeneousType expected found)
      return typed

-- Nadica só existe como retorno de função sem valor, nunca como operando de ==.
inferBinOp :: Op -> Type -> Type -> TC Type
inferBinOp op TInt TInt
  | op `elem` [Add, Sub, Mul, Div, Mod] = return TInt
  | op `elem` [Lt, Gt, Le, Ge] = return TBool
inferBinOp op TFloat TFloat
  | op `elem` [Add, Sub, Mul, Div] = return TFloat
  | op `elem` [Lt, Gt, Le, Ge] = return TBool
inferBinOp Eq t1 t2
  | t1 == t2 && t1 /= TUnit = return TBool
inferBinOp And TBool TBool = return TBool
inferBinOp Or TBool TBool = return TBool
inferBinOp op t1 t2 = throwError (InvalidOp op t1 t2)
