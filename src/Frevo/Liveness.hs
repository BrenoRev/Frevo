module Frevo.Liveness
  ( Liveness (..)
  , liveness
  , liveBefore
  , useDef
  ) where

import qualified Data.Map.Strict as M
import qualified Data.Set as S
import Frevo.CFG
import Frevo.TAC

-- Análise de vivacidade, para trás e "may": uma variável está viva num ponto
-- se algum caminho dali em diante a lê antes de escrevê-la.
-- Reticulado: conjuntos de variáveis ordenados por ⊆, junção ∪, base ∅.
data Liveness = Liveness
  { liveIn :: M.Map Int (S.Set Name)
  , liveOut :: M.Map Int (S.Set Name)
  }
  deriving (Show, Eq)

-- use: lidas no bloco antes de qualquer escrita nele; def: escritas no bloco.
useDef :: [Instr] -> (S.Set Name, S.Set Name)
useDef = foldr transfer (S.empty, S.empty)
  where
    transfer instr (use, def) =
      let defined = maybe S.empty S.singleton (instrDef instr)
       in (S.fromList (instrUses instr) `S.union` (use S.\\ defined), def `S.union` defined)

-- in[B] = use[B] ∪ (out[B] − def[B]) e out[B] = ∪ in[S] dos sucessores S.
-- Parte de tudo vazio e repete até nada mudar. Termina porque as funções são
-- monótonas e os conjuntos só crescem, limitados pelas variáveis do código.
liveness :: CFG -> Liveness
liveness cfg = iterateUntilStable (Liveness empty empty)
  where
    blocks = cfgBlocks cfg
    empty = M.fromList [(blockId b, S.empty) | b <- blocks]
    summaries = M.fromList [(blockId b, useDef (blockInstrs b)) | b <- blocks]
    iterateUntilStable current =
      let next = foldr update current blocks
       in if next == current then current else iterateUntilStable next
    -- foldr visita do último bloco para o primeiro: a informação anda para
    -- trás, então essa ordem converge em menos voltas.
    update b (Liveness ins outs) =
      let i = blockId b
          out = S.unions [M.findWithDefault S.empty s ins | s <- M.findWithDefault [] i (cfgSuccs cfg)]
          (use, def) = M.findWithDefault (S.empty, S.empty) i summaries
       in Liveness (M.insert i (use `S.union` (out S.\\ def)) ins) (M.insert i out outs)

-- Vivas antes de uma instrução, dadas as vivas depois dela.
liveBefore :: Instr -> S.Set Name -> S.Set Name
liveBefore instr after =
  S.fromList (instrUses instr) `S.union` maybe after (`S.delete` after) (instrDef instr)
