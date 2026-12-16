module Frevo.Optimize (optimizeProgram) where

import qualified Data.Map.Strict as M
import Data.Maybe (fromMaybe)
import qualified Data.Set as S
import Frevo.AST (Op (..))
import Frevo.CFG
import Frevo.Liveness
import Frevo.TAC
import Frevo.Value

-- Funções do usuário não entram no folding de chamada: o usuário pode ter a
-- própria raiz, sem traz Matematica.
optimizeProgram :: Program -> Program
optimizeProgram (Program code units) =
  Program (optimize userFuns code) [u { unitBody = optimize userFuns (unitBody u) } | u <- units]
  where
    userFuns = S.fromList (map unitName units)

-- Roda as três passadas até o código parar de mudar: uma abre espaço para a
-- outra (um if constante vira goto, o bloco do outro lado some, o label sem
-- uso sai e dois blocos viram um, o que dá mais o que propagar).
optimize :: S.Set String -> [Instr] -> [Instr]
optimize userFuns code
  | next == code = code
  | otherwise = optimize userFuns next
  where
    next = removeUnreachable (eliminateDeadCode (propagateConstants userFuns code))

-- Propagação de constantes e de cópias com constant folding. Dentro do bloco
-- vale tudo o que se aprende instrução a instrução; entre blocos só passam as
-- constantes que a análise global garante na entrada de cada bloco.
propagateConstants :: S.Set String -> [Instr] -> [Instr]
propagateConstants userFuns code =
  concat [fst (foldBlock userFuns (entryOf (blockId b)) (blockInstrs b)) | b <- cfgBlocks cfg]
  where
    cfg = buildCFG code
    entries = constantsAtEntry userFuns cfg
    entryOf i = M.findWithDefault M.empty i entries

-- known guarda o que se sabe de cada variável: uma constante ou outra
-- variável de que ela é cópia. Devolve o bloco simplificado e o que se sabe
-- no fim dele, que é a função de transferência da análise global.
foldBlock :: S.Set String -> M.Map Name Operand -> [Instr] -> ([Instr], M.Map Name Operand)
foldBlock userFuns = go
  where
    go known [] = ([], known)
    go known (instr : rest) =
      let folded = simplify userFuns (substitute known instr)
          (more, final) = go (learn folded (forget (instrDef instr) known)) rest
       in (folded ++ more, final)
    learn [Copy x value] known
      | value /= OVar x = M.insert x value known
    learn _ known = known

-- Propagação de constantes global (Kildall), para frente. Para cada variável,
-- o reticulado é ⊤ (nenhum caminho analisado ainda) acima de cada constante,
-- acima de ⊥ (não é constante). Na junção de caminhos fica só a constante em
-- que todos os predecessores concordam. Um bloco fora do mapa está em ⊤; uma
-- variável fora do mapa de um bloco está em ⊥. Os mapas só encolhem, então a
-- repetição termina.
constantsAtEntry :: S.Set String -> CFG -> M.Map Int (M.Map Name Operand)
constantsAtEntry userFuns cfg = M.fromList [(blockId b, entry b) | b <- blocks]
  where
    blocks = cfgBlocks cfg
    preds = M.fromListWith (++) [(s, [p]) | (p, ss) <- M.toList (cfgSuccs cfg), s <- ss]
    outs = stable M.empty
    entry b = fromMaybe M.empty (incoming outs b)
    stable current =
      let next = foldl transfer current blocks
       in if next == current then current else stable next
    transfer current b = case incoming current b of
      Nothing -> current
      Just known -> M.insert (blockId b) (M.filter isConstant (snd (foldBlock userFuns known (blockInstrs b)))) current
    -- Nothing: todos os predecessores ainda em ⊤, o bloco espera.
    incoming current b
      | blockId b == 0 = Just M.empty
      | null ps = Just M.empty
      | otherwise = case [m | p <- ps, Just m <- [M.lookup p current]] of
          [] -> Nothing
          m : ms -> Just (M.filterWithKey (\x v -> all (agrees x v) ms) m)
      where
        ps = M.findWithDefault [] (blockId b) preds
    isConstant (OConst _) = True
    isConstant (OVar _) = False
    agrees x v m = case (v, M.lookup x m) of
      (OConst a, Just (OConst b)) -> sameValue a b
      _ -> False

-- Escrever x invalida o que se sabia de x e toda cópia que apontava para x.
forget :: Maybe Name -> M.Map Name Operand -> M.Map Name Operand
forget Nothing known = known
forget (Just x) known = M.filter (/= OVar x) (M.delete x known)

substitute :: M.Map Name Operand -> Instr -> Instr
substitute known instr = case instr of
  Copy x a -> Copy x (sub a)
  Bin x op a b -> Bin x op (sub a) (sub b)
  Neg x a -> Neg x (sub a)
  Not x a -> Not x (sub a)
  MkList x items -> MkList x (map sub items)
  Call dest f args -> Call dest f (map sub args)
  IfTrue a l -> IfTrue (sub a) l
  IfFalse a l -> IfFalse (sub a) l
  Return (Just a) -> Return (Just (sub a))
  _ -> instr
  where
    sub (OVar x) = M.findWithDefault (OVar x) x known
    sub constant = constant

-- O folding usa as mesmas funções do interpretador, então a conta feita na
-- compilação dá o mesmo valor que daria na execução. Se a conta falha (1 / 0),
-- a instrução fica: o erro tem de acontecer na execução, com a posição dele.
simplify :: S.Set String -> Instr -> [Instr]
simplify userFuns instr = case instr of
  Copy x (OVar y) | x == y -> []
  Bin x op (OConst a) (OConst b) -> constantOr (applyBinOp op a b) x
  Neg x (OConst a) -> constantOr (negateValue a) x
  Not x (OConst (VBool b)) -> [Copy x (OConst (VBool (not b)))]
  MkList x items | Just values <- mapM constant items -> [Copy x (OConst (VList values))]
  Call (Just x) f args
    | f `S.notMember` userFuns
    , Just values <- mapM constant args ->
        constantOr (callBuiltin f values) x
  IfTrue (OConst (VBool b)) l -> [Goto l | b]
  IfFalse (OConst (VBool b)) l -> [Goto l | not b]
  _ -> [instr]
  where
    -- NaN não vira constante: como NaN /= NaN, o código nunca pareceria
    -- igual ao da rodada anterior e a repetição até estabilizar não pararia.
    constantOr (Right value) x | not (hasNaN value) = [Copy x (OConst value)]
    constantOr _ _ = [instr]
    constant (OConst value) = Just value
    constant (OVar _) = Nothing

-- Eliminação de código morto guiada pela vivacidade: some a instrução que
-- escreve uma variável que ninguém lê depois e que não tem outro efeito.
eliminateDeadCode :: [Instr] -> [Instr]
eliminateDeadCode code = concatMap sweep (cfgBlocks cfg)
  where
    cfg = buildCFG code
    outs = liveOut (liveness cfg)
    sweep b = snd (foldr keep (M.findWithDefault S.empty (blockId b) outs, []) (blockInstrs b))
    keep instr (live, kept)
      | isDead live instr = (live, kept)
      | otherwise = (liveBefore instr live, instr : kept)

isDead :: S.Set Name -> Instr -> Bool
isDead live instr = case instrDef instr of
  Just x -> x `S.notMember` live && sideEffectFree instr
  Nothing -> False
  where
    -- Chamada nunca sai: pode imprimir, ler, falhar ou não terminar. Divisão
    -- e resto só saem com divisor constante diferente de zero.
    sideEffectFree (Call {}) = False
    sideEffectFree (Bin _ Div _ divisor) = safeDivisor divisor
    sideEffectFree (Bin _ Mod _ divisor) = safeDivisor divisor
    sideEffectFree _ = True
    safeDivisor (OConst (VInt n)) = n /= 0
    safeDivisor (OConst (VFloat x)) = x /= 0
    safeDivisor _ = False

-- Tira os blocos que nenhum caminho alcança, o goto para a linha seguinte, os
-- labels que ninguém usa e as marcas que sobraram sem comando; tirar label
-- junta blocos e dá mais o que propagar na rodada seguinte.
removeUnreachable :: [Instr] -> [Instr]
removeUnreachable code = dropUselessMarks (dropUnusedLabels (dropJumpsToNext live))
  where
    cfg = buildCFG code
    alive = reachable cfg
    live = flatten cfg { cfgBlocks = filter ((`S.member` alive) . blockId) (cfgBlocks cfg) }

dropJumpsToNext :: [Instr] -> [Instr]
dropJumpsToNext (Goto l : rest@(Label l' : _)) | l == l' = dropJumpsToNext rest
dropJumpsToNext (instr : rest) = instr : dropJumpsToNext rest
dropJumpsToNext [] = []

dropUnusedLabels :: [Instr] -> [Instr]
dropUnusedLabels code = filter used code
  where
    targets = S.fromList (concatMap jumpTarget code)
    jumpTarget (Goto l) = [l]
    jumpTarget (IfTrue _ l) = [l]
    jumpTarget (IfFalse _ l) = [l]
    jumpTarget _ = []
    used (Label l) = S.member l targets
    used _ = True
