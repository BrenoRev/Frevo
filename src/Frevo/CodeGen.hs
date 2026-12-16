module Frevo.CodeGen (generatePython) where

import Control.Monad.Except (Except, runExcept, throwError)
import Control.Monad.State.Strict (StateT, evalStateT, get, gets, modify')
import Data.Char (isAlphaNum, isAscii, ord)
import Data.List (intercalate)
import qualified Data.Map.Strict as M
import qualified Data.Set as S
import Frevo.AST (Op (..), Pos, Type (..), formatPos)
import Frevo.TypedAST
import Numeric (showHex)

data CGState = CGState
  { nextVariable :: Integer
  , variableScopes :: [M.Map String String]
  , userFunctions :: S.Set String
  }

type CG = StateT CGState (Except String)

runtimeFunctions :: S.Set String
runtimeFunctions =
  S.fromList
    [ "espia"
    , "pergunta"
    , "encanga"
    , "quantoTem"
    , "bota"
    , "tira"
    , "pega"
    , "aplica"
    , "enxuga"
    , "raiz"
    , "potencia"
    , "arredonda"
    , "chao"
    , "teto"
    , "absoluto"
    , "maiuscula"
    , "minuscula"
    , "parte"
    , "troca"
    , "temTexto"
    ]

generatePython :: [TStmt] -> Either String String
generatePython stmts = runExcept $ evalStateT generate initial
  where
    initial = CGState 0 [] (S.fromList (collectFunctions stmts))
    generate = do
      body <- withNewScope (genBlock 1 stmts)
      return $
        unlines
          [ "import frevo_runtime as _rt"
          , ""
          , "def _frevo_main():"
          , body
          , ""
          , "_rt._frevo_run(_frevo_main)"
          ]

collectFunctions :: [TStmt] -> [String]
collectFunctions = concatMap collect
  where
    collect (TSFun name _ _ body) = name : collectFunctions body
    collect (TSIf _ thenBody elseBody) =
      collectFunctions thenBody ++ maybe [] collectFunctions elseBody
    collect (TSWhile _ body) = collectFunctions body
    collect (TSFor _ _ _ body) = collectFunctions body
    collect (TSAt _ stmt) = collect stmt
    collect _ = []

genBlock :: Int -> [TStmt] -> CG String
genBlock n [] = return (ind n ++ "pass")
genBlock n stmts = intercalate "\n" <$> mapM (genStmt n) stmts

genStmt :: Int -> TStmt -> CG String
genStmt n (TSAt pos (TSWhile cond body)) = genWhile n (Just pos) cond body
genStmt n (TSAt pos stmt) = do
  generated <- genStmt n stmt
  return (setPos n pos ++ generated)
genStmt n (TSDecl _ name expr) = do
  value <- genExpr expr
  pythonName <- freshVariable name
  bindVariable name pythonName
  return (ind n ++ pythonName ++ " = " ++ value)
genStmt n (TSAssign _ name expr) = do
  pythonName <- lookupVariable name
  value <- genExpr expr
  return (ind n ++ pythonName ++ " = " ++ value)
genStmt n (TSCall expr) = do
  call <- genExpr expr
  return (ind n ++ call)
genStmt n (TSIf cond thenBody elseBody) = do
  condition <- genExpr cond
  thenCode <- withNewScope (genBlock (n + 1) thenBody)
  elseCode <- case elseBody of
    Nothing -> return ""
    Just stmts -> do
      generated <- withNewScope (genBlock (n + 1) stmts)
      return ("\n" ++ ind n ++ "else:\n" ++ generated)
  return (ind n ++ "if " ++ condition ++ ":\n" ++ thenCode ++ elseCode)
genStmt n (TSWhile cond body) = genWhile n Nothing cond body
genStmt n (TSFor _ name iterable body) = do
  iterableCode <- genExpr iterable
  (pythonName, bodyCode) <- withNewScope $ do
    loopName <- freshVariable name
    bindVariable name loopName
    generated <- genBlock (n + 1) body
    return (loopName, generated)
  return (ind n ++ "for " ++ pythonName ++ " in " ++ iterableCode ++ ":\n" ++ bodyCode)
genStmt n (TSReturn _ expr) = do
  value <- genExpr expr
  return (ind n ++ "return " ++ value)
genStmt n TSBreak = return (ind n ++ "break")
genStmt n TSContinue = return (ind n ++ "continue")
genStmt n (TSFun name params _ body) = do
  (paramNames, bodyCode) <- withIsolatedScope $ do
    generatedParams <- mapM bindParameter params
    generatedBody <- genBlock (n + 1) body
    return (generatedParams, generatedBody)
  return $
    ind n ++ "@_rt._frevo_func\n"
      ++ ind n ++ "def " ++ functionIdent name
      ++ "(" ++ intercalate ", " paramNames ++ "):\n"
      ++ bodyCode
genStmt n (TSImportMod _) = return (ind n ++ "pass")

setPos :: Int -> Pos -> String
setPos n pos = ind n ++ "_rt._frevo_set_pos(" ++ pythonString (formatPos pos) ++ ")\n"

-- A condição roda de novo a cada volta. Com a posição, ela é marcada antes de
-- cada teste: senão um erro nela apontaria o último comando do corpo.
genWhile :: Int -> Maybe Pos -> TExpr -> [TStmt] -> CG String
genWhile n mPos cond body = do
  condition <- genExpr cond
  generated <- withNewScope (genBlock (n + 1) body)
  return $ case mPos of
    Nothing -> ind n ++ "while " ++ condition ++ ":\n" ++ generated
    Just pos ->
      ind n ++ "while True:\n"
        ++ setPos (n + 1) pos
        ++ ind (n + 1) ++ "if not " ++ condition ++ ":\n"
        ++ ind (n + 2) ++ "break\n"
        ++ generated

bindParameter :: (Type, String) -> CG String
bindParameter (_, name) = do
  pythonName <- freshVariable name
  bindVariable name pythonName
  return pythonName

genExpr :: TExpr -> CG String
genExpr (TEInt n) = return (show n)
genExpr (TEFloat x) = return (show x)
genExpr (TEStr s) = return (pythonString s)
genExpr (TEBool True) = return "True"
genExpr (TEBool False) = return "False"
genExpr (TEVar _ name) = lookupVariable name
genExpr (TEList _ elems) = do
  values <- mapM genExpr elems
  return ("[" ++ intercalate ", " values ++ "]")
genExpr (TECall _ name args) = genCall name args
genExpr (TEAplica _ _ listExpr name) = do
  listCode <- genExpr listExpr
  function <- genFuncRef name
  return ("_rt._frevo_aplica(" ++ listCode ++ ", " ++ function ++ ")")
genExpr (TEEnxuga _ _ listExpr initExpr name) = do
  listCode <- genExpr listExpr
  initCode <- genExpr initExpr
  function <- genFuncRef name
  return $
    "_rt._frevo_enxuga("
      ++ listCode ++ ", " ++ initCode ++ ", " ++ function ++ ")"
genExpr (TENeg _ expr) = ("(-" ++) . (++ ")") <$> genExpr expr
genExpr (TENot expr) = ("(not " ++) . (++ ")") <$> genExpr expr
genExpr (TEBinOp TInt Div left right) =
  genRuntimeBinary "_frevo_div_int" left right
genExpr (TEBinOp TFloat Div left right) =
  genRuntimeBinary "_frevo_div_float" left right
genExpr (TEBinOp TInt Mod left right) =
  genRuntimeBinary "_frevo_mod" left right
genExpr (TEBinOp _ Div _ _) = failCG "divisão com tipo sem tradução"
genExpr (TEBinOp _ Mod _ _) = failCG "resto com tipo sem tradução"
genExpr (TEBinOp _ op left right) = do
  pythonOp <- case genOp op of
    Just symbol -> return symbol
    Nothing -> failCG ("operador sem tradução: " ++ show op)
  leftCode <- genExpr left
  rightCode <- genExpr right
  return ("(" ++ leftCode ++ " " ++ pythonOp ++ " " ++ rightCode ++ ")")

genRuntimeBinary :: String -> TExpr -> TExpr -> CG String
genRuntimeBinary helper left right = do
  leftCode <- genExpr left
  rightCode <- genExpr right
  return ("_rt." ++ helper ++ "(" ++ leftCode ++ ", " ++ rightCode ++ ")")

genOp :: Op -> Maybe String
genOp op =
  lookup
    op
    [ (Add, "+")
    , (Sub, "-")
    , (Mul, "*")
    , (Eq, "==")
    , (Le, "<=")
    , (Ge, ">=")
    , (Lt, "<")
    , (Gt, ">")
    , (And, "and")
    , (Or, "or")
    ]

genCall :: String -> [TExpr] -> CG String
genCall name args = do
  userFunction <- isUserFunction name
  function <-
    if userFunction
      then return (functionIdent name)
      else runtimeIdent name
  values <- mapM genExpr args
  return (function ++ "(" ++ intercalate ", " values ++ ")")

genFuncRef :: String -> CG String
genFuncRef name = do
  userFunction <- isUserFunction name
  if userFunction
    then return (functionIdent name)
    else runtimeIdent name

runtimeIdent :: String -> CG String
runtimeIdent name
  | name `S.member` runtimeFunctions = return (runtimeIdentUnchecked name)
  | otherwise = failCG ("função sem tradução: " ++ name)

runtimeIdentUnchecked :: String -> String
runtimeIdentUnchecked name = "_rt._frevo_" ++ name

isUserFunction :: String -> CG Bool
isUserFunction name = gets (S.member name . userFunctions)

withNewScope :: CG a -> CG a
withNewScope action = do
  modify' (\state -> state { variableScopes = M.empty : variableScopes state })
  result <- action
  modify' (\state -> state { variableScopes = dropScope (variableScopes state) })
  return result

withIsolatedScope :: CG a -> CG a
withIsolatedScope action = do
  state <- get
  modify' (\current -> current { variableScopes = [M.empty] })
  result <- action
  modify' (\current -> current { variableScopes = variableScopes state })
  return result

dropScope :: [M.Map String String] -> [M.Map String String]
dropScope [] = []
dropScope (_ : scopes) = scopes

freshVariable :: String -> CG String
freshVariable name = do
  index <- gets nextVariable
  modify' (\state -> state { nextVariable = index + 1 })
  return ("_v_" ++ encodeIdentifier name ++ "_" ++ show index)

bindVariable :: String -> String -> CG ()
bindVariable name pythonName = do
  state <- get
  case variableScopes state of
    [] -> failCG "declaração sem escopo de variável"
    scope : outerScopes ->
      modify'
        (\current ->
           current { variableScopes = M.insert name pythonName scope : outerScopes }
        )

lookupVariable :: String -> CG String
lookupVariable name = do
  scopes <- gets variableScopes
  case lookupInScopes name scopes of
    Just pythonName -> return pythonName
    Nothing -> failCG ("variável sem tradução: " ++ name)

lookupInScopes :: String -> [M.Map String String] -> Maybe String
lookupInScopes _ [] = Nothing
lookupInScopes name (scope : outerScopes) =
  case M.lookup name scope of
    Just pythonName -> Just pythonName
    Nothing -> lookupInScopes name outerScopes

failCG :: String -> CG a
failCG = throwError

functionIdent :: String -> String
functionIdent name = "_fn_" ++ encodeIdentifier name

encodeIdentifier :: String -> String
encodeIdentifier = concatMap encodeChar
  where
    encodeChar char
      | isAscii char && isAlphaNum char = [char]
      | otherwise = "_u" ++ padHex 4 (ord char) ++ "_"

pythonString :: String -> String
pythonString value = "\"" ++ concatMap escapeChar value ++ "\""
  where
    escapeChar '"' = "\\\""
    escapeChar '\\' = "\\\\"
    escapeChar '\a' = "\\a"
    escapeChar '\b' = "\\b"
    escapeChar '\t' = "\\t"
    escapeChar '\n' = "\\n"
    escapeChar '\v' = "\\v"
    escapeChar '\f' = "\\f"
    escapeChar '\r' = "\\r"
    escapeChar char
      | ord char < 0x20 || ord char == 0x7f = hexEscape 'x' 2 char
      | ord char < 0x80 = [char]
      | ord char <= 0xffff = hexEscape 'u' 4 char
      | otherwise = hexEscape 'U' 8 char

hexEscape :: Char -> Int -> Char -> String
hexEscape prefix width char =
  '\\' : prefix : padHex width (ord char)

padHex :: Int -> Int -> String
padHex width value =
  let digits = showHex value ""
   in replicate (max 0 (width - length digits)) '0' ++ digits

ind :: Int -> String
ind n = replicate (n * 4) ' '
