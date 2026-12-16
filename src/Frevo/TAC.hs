module Frevo.TAC
  ( Name
  , Label
  , Operand (..)
  , Instr (..)
  , Unit (..)
  , Program (..)
  , instrDef
  , instrUses
  , isJump
  , dropUselessMarks
  , countInstrs
  , programSize
  , showProgram
  , showInstr
  ) where

import Data.List (intercalate)
import Frevo.AST (Op (..), Pos, formatPos)
import Frevo.Value (Value (..), render)

-- Variável do programa (x.1, já renomeada) ou temporário (t1). O ponto não
-- existe em nome da Frevo, então os dois nunca colidem.
type Name = String

type Label = String

data Operand = OVar Name | OConst Value
  deriving (Show, Eq)

-- Uma instrução faz no máximo uma operação. Call e MkList são as exceções
-- de aridade, como o "call p, n" do Aho com os param já embutidos.
data Instr
  = Copy Name Operand
  | Bin Name Op Operand Operand
  | Neg Name Operand
  | Not Name Operand
  | MkList Name [Operand]
  | Call (Maybe Name) String [Operand]
  | Label Label
  | Goto Label
  | IfTrue Operand Label
  | IfFalse Operand Label
  | Return (Maybe Operand)
  -- Não executa nada: marca a posição do comando da Frevo que vem a seguir,
  -- para o erro de execução sair com linha e coluna, como o .loc do assembly.
  | Mark Pos
  deriving (Show, Eq)

-- Cada função vira uma unidade independente: o corpo só enxerga os
-- parâmetros, então não há variável livre.
data Unit = Unit
  { unitName :: String
  , unitParams :: [Name]
  , unitBody :: [Instr]
  }
  deriving (Show, Eq)

data Program = Program
  { mainCode :: [Instr]
  , functionUnits :: [Unit]
  }
  deriving (Show, Eq)

instrDef :: Instr -> Maybe Name
instrDef (Copy x _) = Just x
instrDef (Bin x _ _ _) = Just x
instrDef (Neg x _) = Just x
instrDef (Not x _) = Just x
instrDef (MkList x _) = Just x
instrDef (Call dest _ _) = dest
instrDef _ = Nothing

instrUses :: Instr -> [Name]
instrUses instr = [name | OVar name <- operands instr]

operands :: Instr -> [Operand]
operands (Copy _ a) = [a]
operands (Bin _ _ a b) = [a, b]
operands (Neg _ a) = [a]
operands (Not _ a) = [a]
operands (MkList _ items) = items
operands (Call _ _ args) = args
operands (IfTrue a _) = [a]
operands (IfFalse a _) = [a]
operands (Return (Just a)) = [a]
operands _ = []

-- Instruções que encerram um bloco básico.
isJump :: Instr -> Bool
isJump (Goto _) = True
isJump (IfTrue _ _) = True
isJump (IfFalse _ _) = True
isJump (Return _) = True
isJump _ = False

-- Uma marca seguida de outra, só com labels no meio, nunca vale: quem passa
-- por ela chega na seguinte sem executar nada. A do fim do código também não.
dropUselessMarks :: [Instr] -> [Instr]
dropUselessMarks [] = []
dropUselessMarks (Mark pos : rest)
  | overridden rest = dropUselessMarks rest
  | otherwise = Mark pos : dropUselessMarks rest
  where
    overridden (Label _ : more) = overridden more
    overridden (Mark _ : _) = True
    overridden [] = True
    overridden _ = False
dropUselessMarks (instr : rest) = instr : dropUselessMarks rest

-- Label e Mark não executam nada, então não contam como instrução.
countInstrs :: [Instr] -> Int
countInstrs = length . filter counts
  where
    counts (Label _) = False
    counts (Mark _) = False
    counts _ = True

programSize :: Program -> Int
programSize (Program code units) = countInstrs code + sum (map (countInstrs . unitBody) units)

showProgram :: Program -> String
showProgram (Program code units) =
  unlines (concatMap showUnit units ++ ["principal:"] ++ map showInstr code)
  where
    showUnit (Unit name params body) =
      ("função " ++ name ++ "(" ++ intercalate ", " params ++ "):")
        : map showInstr body
        ++ [""]

showInstr :: Instr -> String
showInstr (Label l) = l ++ ":"
showInstr (Mark pos) = "    # " ++ formatPos pos
showInstr (Copy x a) = indent (x ++ " = " ++ showOperand a)
showInstr (Bin x op a b) = indent (x ++ " = " ++ showOperand a ++ " " ++ showOp op ++ " " ++ showOperand b)
showInstr (Neg x a) = indent (x ++ " = - " ++ showOperand a)
showInstr (Not x a) = indent (x ++ " = nam " ++ showOperand a)
showInstr (MkList x items) = indent (x ++ " = [" ++ intercalate ", " (map showOperand items) ++ "]")
showInstr (Call Nothing f args) = indent (showCall f args)
showInstr (Call (Just x) f args) = indent (x ++ " = " ++ showCall f args)
showInstr (Goto l) = indent ("goto " ++ l)
showInstr (IfTrue a l) = indent ("if " ++ showOperand a ++ " goto " ++ l)
showInstr (IfFalse a l) = indent ("ifFalse " ++ showOperand a ++ " goto " ++ l)
showInstr (Return Nothing) = indent "return"
showInstr (Return (Just a)) = indent ("return " ++ showOperand a)

indent :: String -> String
indent = ("    " ++)

showCall :: String -> [Operand] -> String
showCall f args = "call " ++ f ++ "(" ++ intercalate ", " (map showOperand args) ++ ")"

showOperand :: Operand -> String
showOperand (OVar name) = name
showOperand (OConst (VStr s)) = "\"" ++ concatMap escape s ++ "\""
  where
    escape '"' = "\\\""
    escape '\\' = "\\\\"
    escape '\n' = "\\n"
    escape '\t' = "\\t"
    escape c = [c]
showOperand (OConst value) = render value

showOp :: Op -> String
showOp op = case op of
  Add -> "+"
  Sub -> "-"
  Mul -> "*"
  Div -> "/"
  Mod -> "%"
  Eq -> "=="
  Le -> "<="
  Ge -> ">="
  Lt -> "<"
  Gt -> ">"
  And -> "e"
  Or -> "ou"
