module Frevo.CodeGen (generatePython) where

import Data.List (intercalate)
import Frevo.AST

generatePython :: [Stmt] -> String
generatePython stmts =
  unlines
    [ "import frevo_runtime as _rt"
    , ""
    , "def _frevo_main():"
    , genBlock 1 stmts
    , ""
    , "_rt._frevo_run(_frevo_main)"
    ]

-- Tradução de expressões
genExpr :: Expr -> String
genExpr (EInt n) = show n
genExpr (EFloat x) = show x
genExpr (EStr s) = show s
genExpr (EBool True) = "True"
genExpr (EBool False) = "False"
genExpr (EVar name) = safeIdent name
genExpr (EList elems) = "[" ++ intercalate ", " (map genExpr elems) ++ "]"
genExpr (ENeg e) = "(-" ++ genExpr e ++ ")"
genExpr (ENot e) = "(not " ++ genExpr e ++ ")"
genExpr (EBinOp Div l r) = "_rt._frevo_div(" ++ genExpr l ++ ", " ++ genExpr r ++ ")"
genExpr (EBinOp Mod l r) = "_rt._frevo_mod(" ++ genExpr l ++ ", " ++ genExpr r ++ ")"
genExpr (EBinOp op l r) = "(" ++ genExpr l ++ " " ++ genOp op ++ " " ++ genExpr r ++ ")"
genExpr (ECall name args) = genCall name args

-- Tradução de operadores
genOp :: Op -> String
genOp Add = "+"
genOp Sub = "-"
genOp Mul = "*"
genOp Div = "/"
genOp Mod = "%"
genOp Eq  = "=="
genOp Le  = "<="
genOp Ge  = ">="
genOp Lt  = "<"
genOp Gt  = ">"
genOp And = "and"
genOp Or  = "or"

-- Auxiliares de indentação, identificadores e posição
ind :: Int -> String
ind n = replicate (n * 4) ' '

safeIdent :: String -> String
safeIdent s = "_f_" ++ s

-- Geradores de comandos
genBlock :: Int -> [Stmt] -> String
genBlock n [] = ind n ++ "pass"
genBlock n stmts = intercalate "\n" (map (genStmt n) stmts)

genStmt :: Int -> Stmt -> String
genStmt n (SAt pos stmt) =
  ind n ++ "_rt._frevo_set_pos(" ++ show (formatPos pos) ++ ")\n" ++ genStmt n stmt
genStmt n (SDecl _ name expr) =
  ind n ++ safeIdent name ++ " = " ++ genExpr expr
genStmt n (SAssign name expr) =
  ind n ++ safeIdent name ++ " = " ++ genExpr expr
genStmt n (SCall name args) =
  ind n ++ genCall name args
genStmt n (SIf cond thenB elseB) =
  let header = ind n ++ "if " ++ genExpr cond ++ ":\n" ++ genBlock (n + 1) thenB
      elsePart = case elseB of
        Nothing -> ""
        Just stmts -> "\n" ++ ind n ++ "else:\n" ++ genBlock (n + 1) stmts
   in header ++ elsePart
genStmt n (SWhile cond body) =
  ind n ++ "while " ++ genExpr cond ++ ":\n" ++ genBlock (n + 1) body
genStmt n (SFor var iterExpr body) =
  ind n ++ "for " ++ safeIdent var ++ " in " ++ genExpr iterExpr ++ ":\n" ++ genBlock (n + 1) body
genStmt n (SReturn expr) =
  ind n ++ "return " ++ genExpr expr
genStmt n SBreak =
  ind n ++ "break"
genStmt n SContinue =
  ind n ++ "continue"
genStmt n (SFun name params _ body) =
  let paramList = intercalate ", " (map (safeIdent . snd) params)
      header =
        ind n ++ "@_rt._frevo_func\n"
          ++ ind n ++ "def " ++ safeIdent name ++ "(" ++ paramList ++ "):\n"
   in header ++ genBlock (n + 1) body
genStmt n (SImportMod _) = ind n ++ "pass"
genStmt n (SImportFile _) = ind n ++ "pass"

-- Traduz função como argumento de alta ordem
genFuncRef :: Expr -> String
genFuncRef (EVar "maiuscula") = "_rt._frevo_maiuscula"
genFuncRef (EVar "minuscula") = "_rt._frevo_minuscula"
genFuncRef (EVar "encanga")   = "_rt._frevo_encanga"
genFuncRef (EVar "pergunta")  = "_rt._frevo_pergunta"
genFuncRef (EVar "raiz")      = "_rt._frevo_raiz"
genFuncRef (EVar "potencia")  = "_rt._frevo_potencia"
genFuncRef (EVar "arredonda") = "_rt._frevo_arredonda"
genFuncRef (EVar "chao")      = "_rt._frevo_chao"
genFuncRef (EVar "teto")      = "_rt._frevo_teto"
genFuncRef (EVar "absoluto")  = "_rt._frevo_absoluto"
genFuncRef (EVar "quantoTem") = "_rt._frevo_quantoTem"
genFuncRef (EVar "bota")      = "_rt._frevo_bota"
genFuncRef (EVar "tira")      = "_rt._frevo_tira"
genFuncRef (EVar "pega")      = "_rt._frevo_pega"
genFuncRef (EVar "parte")     = "_rt._frevo_parte"
genFuncRef (EVar "troca")     = "_rt._frevo_troca"
genFuncRef (EVar "temTexto")  = "_rt._frevo_temTexto"
genFuncRef expr               = genExpr expr

-- Geradores de funções do Frevo
genCall :: String -> [Expr] -> String
-- Prelude
genCall "quantoTem" [arg] = "_rt._frevo_quantoTem(" ++ genExpr arg ++ ")"
genCall "encanga" [a, b] = "_rt._frevo_encanga(" ++ genExpr a ++ ", " ++ genExpr b ++ ")"
genCall "espia" [arg] = "_rt._frevo_espia(" ++ genExpr arg ++ ")"
genCall "pergunta" [arg] = "_rt._frevo_pergunta(" ++ genExpr arg ++ ")"
genCall "bota" [lista, elemExpr] =
  "_rt._frevo_bota(" ++ genExpr lista ++ ", " ++ genExpr elemExpr ++ ")"
genCall "tira" [lista] = "_rt._frevo_tira(" ++ genExpr lista ++ ")"
genCall "pega" [lista, idx] =
  "_rt._frevo_pega(" ++ genExpr lista ++ ", " ++ genExpr idx ++ ")"
genCall "aplica" [lista, fn] =
  "_rt._frevo_aplica(" ++ genExpr lista ++ ", " ++ genFuncRef fn ++ ")"
genCall "enxuga" [lista, initVal, fn] =
  "_rt._frevo_enxuga(" ++ genExpr lista ++ ", " ++ genExpr initVal ++ ", " ++ genFuncRef fn ++ ")"
-- Módulos Matemática e Texto
genCall "raiz" [arg] = "_rt._frevo_raiz(" ++ genExpr arg ++ ")"
genCall "potencia" [a, b] = "_rt._frevo_potencia(" ++ genExpr a ++ ", " ++ genExpr b ++ ")"
genCall "arredonda" [arg] = "_rt._frevo_arredonda(" ++ genExpr arg ++ ")"
genCall "chao" [arg] = "_rt._frevo_chao(" ++ genExpr arg ++ ")"
genCall "teto" [arg] = "_rt._frevo_teto(" ++ genExpr arg ++ ")"
genCall "absoluto" [arg] = "_rt._frevo_absoluto(" ++ genExpr arg ++ ")"
genCall "maiuscula" [arg] = "_rt._frevo_maiuscula(" ++ genExpr arg ++ ")"
genCall "minuscula" [arg] = "_rt._frevo_minuscula(" ++ genExpr arg ++ ")"
genCall "parte" [a, b] = "_rt._frevo_parte(" ++ genExpr a ++ ", " ++ genExpr b ++ ")"
genCall "troca" [a, b, c] =
  "_rt._frevo_troca(" ++ genExpr a ++ ", " ++ genExpr b ++ ", " ++ genExpr c ++ ")"
genCall "temTexto" [a, b] = "_rt._frevo_temTexto(" ++ genExpr a ++ ", " ++ genExpr b ++ ")"
-- Funções definidas pelo usuário
genCall name args =
  safeIdent name ++ "(" ++ intercalate ", " (map genExpr args) ++ ")"