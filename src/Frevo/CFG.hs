module Frevo.CFG
  ( Block (..)
  , CFG (..)
  , buildCFG
  , flatten
  , reachable
  ) where

import qualified Data.Map.Strict as M
import qualified Data.Set as S
import Frevo.TAC

data Block = Block
  { blockId :: Int
  , blockInstrs :: [Instr]
  }
  deriving (Show, Eq)

-- Blocos na ordem do código: a ordem importa porque o fim de um bloco sem
-- salto cai no seguinte.
data CFG = CFG
  { cfgBlocks :: [Block]
  , cfgSuccs :: M.Map Int [Int]
  }
  deriving (Show, Eq)

buildCFG :: [Instr] -> CFG
buildCFG code = CFG blocks (M.fromList [(blockId b, succs b) | b <- blocks])
  where
    blocks = zipWith Block [0 ..] (splitBlocks code)
    lastId = length blocks - 1
    labelBlock = M.fromList [(l, blockId b) | b <- blocks, Label l <- take 1 (blockInstrs b)]
    target l = maybe [] pure (M.lookup l labelBlock)
    next b = [blockId b + 1 | blockId b < lastId]
    succs b = case reverse (blockInstrs b) of
      Goto l : _ -> target l
      IfTrue _ l : _ -> target l ++ next b
      IfFalse _ l : _ -> target l ++ next b
      Return _ : _ -> []
      _ -> next b

-- Líderes: a primeira instrução, todo label e toda instrução depois de um
-- salto. Cada bloco vai de um líder até antes do seguinte.
splitBlocks :: [Instr] -> [[Instr]]
splitBlocks = filter (not . null) . go []
  where
    go current [] = [reverse current]
    go current (instr@(Label _) : rest) = reverse current : go [instr] rest
    go current (instr : rest)
      | isJump instr = reverse (instr : current) : go [] rest
      | otherwise = go (instr : current) rest

flatten :: CFG -> [Instr]
flatten = concatMap blockInstrs . cfgBlocks

-- Busca em largura a partir do bloco de entrada.
reachable :: CFG -> S.Set Int
reachable cfg = visit S.empty [0 | not (null (cfgBlocks cfg))]
  where
    visit seen [] = seen
    visit seen (b : rest)
      | S.member b seen = visit seen rest
      | otherwise = visit (S.insert b seen) (rest ++ M.findWithDefault [] b (cfgSuccs cfg))
