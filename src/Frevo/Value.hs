module Frevo.Value
  ( Value (..)
  , RuntimeError (..)
  , sameValue
  , hasNaN
  , applyBinOp
  , negateValue
  , callBuiltin
  , render
  , runtimeErrorMessage
  ) where

import Data.List (intercalate)
import qualified Data.Text as T
import Frevo.AST (Op (..), Pos, formatPos)
import Numeric (showFFloat)

-- Campos estritos: sem isso, "total = total + 1" num laço longo empilha contas
-- por fazer até estourar a memória.
data Value
  = VInt !Integer
  | VFloat !Double
  | VStr String
  | VBool !Bool
  | VList [Value]
  | VUnit
  deriving (Show, Eq)

-- Stuck é o programa travado da semântica operacional: só acontece se o type
-- checker deixar passar um programa mal tipado.
data RuntimeError
  = DivByZero
  | NoInput
  | EmptyListPop
  | IndexOutOfBounds Integer Int
  | DomainError String
  | Stuck String
  | RuntimeAt Pos RuntimeError
  deriving (Show, Eq)

-- Mesmo valor para quem lê a saída. O == do Double não serve para isso:
-- 0.0 == -0.0, mas os dois imprimem diferente, e NaN /= NaN.
sameValue :: Value -> Value -> Bool
sameValue (VFloat a) (VFloat b) = isNegativeZero a == isNegativeZero b && (a == b || (isNaN a && isNaN b))
sameValue (VList as) (VList bs) = length as == length bs && and (zipWith sameValue as bs)
sameValue a b = a == b

hasNaN :: Value -> Bool
hasNaN (VFloat x) = isNaN x
hasNaN (VList values) = any hasNaN values
hasNaN _ = False

-- Usada pelo interpretador da AST, pelo interpretador de TAC e pelo constant
-- folding: as três precisam dar o mesmo resultado para a mesma conta.
applyBinOp :: Op -> Value -> Value -> Either RuntimeError Value
applyBinOp Eq l r = Right (VBool (l == r))
applyBinOp Div (VInt _) (VInt 0) = Left DivByZero
applyBinOp Div (VFloat _) (VFloat 0) = Left DivByZero
applyBinOp Mod (VInt _) (VInt 0) = Left DivByZero
-- mod acompanha div, batendo com o % do Python inclusive para negativos.
applyBinOp Mod (VInt a) (VInt b) = Right (VInt (mod a b))
applyBinOp Mod _ _ = Left (Stuck "operação entre valores de tipos errados")
applyBinOp op (VInt a) (VInt b) = numOp VInt div op a b
applyBinOp op (VFloat a) (VFloat b) = numOp VFloat (/) op a b
applyBinOp _ _ _ = Left (Stuck "operação entre valores de tipos errados")

-- Numero usa div, que arredonda para baixo como o // do Python.
numOp :: (Num a, Ord a) => (a -> Value) -> (a -> a -> a) -> Op -> a -> a -> Either RuntimeError Value
numOp wrap divide op a b = case op of
  Add -> Right (wrap (a + b))
  Sub -> Right (wrap (a - b))
  Mul -> Right (wrap (a * b))
  Div -> Right (wrap (divide a b))
  Lt -> Right (VBool (a < b))
  Gt -> Right (VBool (a > b))
  Le -> Right (VBool (a <= b))
  Ge -> Right (VBool (a >= b))
  _ -> Left (Stuck "operador lógico entre números")

negateValue :: Value -> Either RuntimeError Value
negateValue (VInt n) = Right (VInt (negate n))
negateValue (VFloat x) = Right (VFloat (negate x))
negateValue _ = Left (Stuck "- em valor que não é número")

-- Funções nativas sem entrada nem saída; espia e pergunta ficam com quem
-- executa, porque mexem no console.
callBuiltin :: String -> [Value] -> Either RuntimeError Value
callBuiltin "encanga" [VStr a, VStr b] = Right (VStr (a ++ b))
callBuiltin "quantoTem" [VList values] = Right (VInt (toInteger (length values)))
callBuiltin "quantoTem" [VStr s] = Right (VInt (toInteger (length s)))
callBuiltin "bota" [VList values, item] = Right (VList (values ++ [item]))
callBuiltin "tira" [VList values] = maybe (Left EmptyListPop) (Right . VList) (dropLast values)
callBuiltin "pega" [VList values, VInt idx] =
  maybe (Left (IndexOutOfBounds idx (length values))) Right (indexAt idx values)
callBuiltin "raiz" [VFloat x] =
  if x < 0 || isNaN x
    then Left (DomainError "não dá pra tirar raiz quadrada de número negativo")
    else Right (VFloat (sqrt x))
callBuiltin "potencia" [VFloat a, VFloat b]
  | a == 0 && b < 0 = Left (DomainError "não dá pra elevar zero a expoente negativo")
  | isNaN res = Left (DomainError "potencia não definida para esses valores")
  | isInfinite res = Left (DomainError "resultado de potencia fora da faixa de Quebrado")
  | otherwise = Right (VFloat res)
  where
    res = a ** b
callBuiltin "arredonda" [VFloat x] = toWhole round x
callBuiltin "chao" [VFloat x] = toWhole floor x
callBuiltin "teto" [VFloat x] = toWhole ceiling x
callBuiltin "absoluto" [VFloat x] = Right (VFloat (abs x))
callBuiltin "maiuscula" [VStr s] = Right (VStr (T.unpack (T.toUpper (T.pack s))))
callBuiltin "minuscula" [VStr s] = Right (VStr (T.unpack (T.toLower (T.pack s))))
callBuiltin "parte" [VStr s, VStr sep] =
  if null sep
    then Left (DomainError "parte não aceita separador vazio")
    else Right (VList (map (VStr . T.unpack) (T.splitOn (T.pack sep) (T.pack s))))
callBuiltin "troca" [VStr s, VStr old, VStr new] =
  if null old
    then Right (VStr (concatMap (\c -> new ++ [c]) s ++ new))
    else Right (VStr (T.unpack (T.replace (T.pack old) (T.pack new) (T.pack s))))
callBuiltin "temTexto" [VStr s, VStr sub] =
  Right (VBool (T.isInfixOf (T.pack sub) (T.pack s)))
callBuiltin name _ = Left (Stuck ("chamada de " ++ name))

toWhole :: (Double -> Integer) -> Double -> Either RuntimeError Value
toWhole convert x =
  if isNaN x || isInfinite x
    then Left (DomainError "não dá pra converter esse Quebrado para Numero")
    else Right (VInt (convert x))

dropLast :: [a] -> Maybe [a]
dropLast [] = Nothing
dropLast [_] = Just []
dropLast (x : xs) = (x :) <$> dropLast xs

indexAt :: Integer -> [a] -> Maybe a
indexAt i _ | i < 0 = Nothing
indexAt _ [] = Nothing
indexAt 0 (x : _) = Just x
indexAt i (_ : xs) = indexAt (i - 1) xs

render :: Value -> String
render (VInt n) = show n
render (VFloat x) = showFFloat Nothing x ""
render (VStr s) = s
render (VBool True) = "Certo"
render (VBool False) = "Errado"
render (VList values) = "[" ++ intercalate ", " (map renderItem values) ++ "]"
render VUnit = "Nadica"

-- Dentro de uma ruma, a prosa aparece entre aspas para não se confundir com
-- a vírgula que separa os itens.
renderItem :: Value -> String
renderItem (VStr s) = "\"" ++ s ++ "\""
renderItem value = render value

runtimeErrorMessage :: RuntimeError -> String
runtimeErrorMessage (RuntimeAt pos err) =
  formatPos pos ++ ": " ++ runtimeErrorMessage err
runtimeErrorMessage DivByZero = "divisão por zero"
runtimeErrorMessage NoInput = "pergunta ficou sem resposta: a entrada acabou"
runtimeErrorMessage EmptyListPop = "não dá pra tirar de uma ruma vazia"
runtimeErrorMessage (IndexOutOfBounds idx len) =
  "índice " ++ show idx ++ " fora da ruma de tamanho " ++ show len
runtimeErrorMessage (DomainError msg) = msg
runtimeErrorMessage (Stuck what) =
  "erro interno, o checador de tipos deixou passar: " ++ what
