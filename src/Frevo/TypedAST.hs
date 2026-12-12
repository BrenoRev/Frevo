module Frevo.TypedAST where

import Frevo.AST (Op, Pos, Type (..))

-- Expressão já validada pelo type checker, com o tipo anotado em cada nó.
data TExpr
  = TEInt Integer
  | TEFloat Double
  | TEStr String
  | TEBool Bool
  | TEVar Type String
  -- Guarda o tipo dos elementos: lista vazia já sai tipada pelo check.
  | TEList Type [TExpr]
  | TECall Type String [TExpr]
  -- Alta ordem sem lambda: guarda tipo de entrada, saída, ruma e nome da função.
  | TEAplica Type Type TExpr String
  -- Guarda tipo do elemento, tipo do acumulador, ruma, valor inicial e nome da função.
  | TEEnxuga Type Type TExpr TExpr String
  | TENeg Type TExpr
  | TENot TExpr
  | TEBinOp Type Op TExpr TExpr
  deriving (Show, Eq)

-- Comando já validado: não inclui SImportFile, pois o Loader já o resolveu.
data TStmt
  = TSDecl Type String TExpr
  | TSAssign Type String TExpr
  | TSCall TExpr
  | TSIf TExpr [TStmt] (Maybe [TStmt])
  | TSWhile TExpr [TStmt]
  | TSFor Type String TExpr [TStmt]
  | TSReturn Type TExpr
  | TSBreak
  | TSContinue
  | TSFun String [(Type, String)] Type [TStmt]
  | TSImportMod String
  | TSAt Pos TStmt
  deriving (Show, Eq)

exprType :: TExpr -> Type
exprType (TEInt _) = TInt
exprType (TEFloat _) = TFloat
exprType (TEStr _) = TStr
exprType (TEBool _) = TBool
exprType (TEVar ty _) = ty
exprType (TEList elemTy _) = TArray elemTy
exprType (TECall ty _ _) = ty
exprType (TEAplica _ outTy _ _) = TArray outTy
exprType (TEEnxuga _ accTy _ _ _) = accTy
exprType (TENeg ty _) = ty
exprType (TENot _) = TBool
exprType (TEBinOp ty _ _ _) = ty
