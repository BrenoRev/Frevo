module Frevo.Stdlib
  ( preludeFuns
  , polymorphicBuiltins
  , stdlibModules
  , lookupModule
  , moduleOfFun
  ) where

import qualified Data.Map.Strict as M
import Data.Maybe (listToMaybe)
import Frevo.AST (Type (..))

-- Funções do prelude com assinatura fixa entram direto em Γ.
preludeFuns :: M.Map String ([Type], Type)
preludeFuns = M.fromList
  [ ("pergunta", ([TStr], TStr))
  , ("encanga", ([TStr, TStr], TStr))
  ]

-- Aceitam mais de um tipo ou recebem outra função como argumento;
-- Infer trata cada uma como caso à parte.
polymorphicBuiltins :: [String]
polymorphicBuiltins =
  [ "espia"
  , "quantoTem"
  , "bota"
  , "tira"
  , "pega"
  , "aplica"
  , "enxuga"
  ]

stdlibModules :: M.Map String (M.Map String ([Type], Type))
stdlibModules = M.fromList
  [ ( "Matematica"
    , M.fromList
        [ ("raiz", ([TFloat], TFloat))
        , ("potencia", ([TFloat, TFloat], TFloat))
        , ("arredonda", ([TFloat], TInt))
        , ("chao", ([TFloat], TInt))
        , ("teto", ([TFloat], TInt))
        , ("absoluto", ([TFloat], TFloat))
        ]
    )
  , ( "Texto"
    , M.fromList
        [ ("maiuscula", ([TStr], TStr))
        , ("minuscula", ([TStr], TStr))
        , ("parte", ([TStr, TStr], TArray TStr))
        , ("troca", ([TStr, TStr, TStr], TStr))
        , ("temTexto", ([TStr, TStr], TBool))
        ]
    )
  ]

lookupModule :: String -> Maybe (M.Map String ([Type], Type))
lookupModule name = M.lookup name stdlibModules

moduleOfFun :: String -> Maybe String
moduleOfFun name =
  listToMaybe [modName | (modName, funs) <- M.toList stdlibModules, M.member name funs]
