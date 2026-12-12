module Frevo.AST where

-- Arquivo, linha e coluna em que um comando começa.
data Pos = Pos FilePath Int Int
  deriving (Show, Eq)

formatPos :: Pos -> String
formatPos (Pos "" line col) = "linha " ++ show line ++ ", coluna " ++ show col
formatPos (Pos file line col) = file ++ ", linha " ++ show line ++ ", coluna " ++ show col

data Type = TInt | TFloat | TStr | TBool | TArray Type | TUnit
  deriving (Show, Eq)

data Op = Add | Sub | Mul | Div | Mod | Eq | Le | Ge | Lt | Gt | And | Or
  deriving (Show, Eq)

data Expr
  = EInt Integer
  | EFloat Double
  | EStr String
  | EBool Bool
  | EVar String
  | EList [Expr]
  | ECall String [Expr]
  | ENeg Expr
  | ENot Expr
  | EBinOp Op Expr Expr
  deriving (Show, Eq)

data Stmt
  = SDecl Type String Expr
  | SAssign String Expr
  | SCall String [Expr]
  | SIf Expr [Stmt] (Maybe [Stmt])
  | SWhile Expr [Stmt]
  | SFor String Expr [Stmt]
  | SReturn Expr
  | SBreak
  | SContinue
  | SFun String [(Type, String)] Type [Stmt]
  | SImportMod String
  | SImportFile FilePath
  -- O parser embrulha cada comando com a posição dele; quem monta a AST à mão
  -- pode omitir.
  | SAt Pos Stmt
  deriving (Show, Eq)
