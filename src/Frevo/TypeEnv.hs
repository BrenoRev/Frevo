module Frevo.TypeEnv
  ( Env (..)
  , TypeError (..)
  , TC
  , emptyEnv
  , stdlibEnv
  , polymorphicBuiltins
  , runTC
  , expect
  , atPos
  , withVar
  , withRetType
  , inLoopScope
  , withFun
  , withFunScope
  , withModule
  ) where

import Control.Monad.Except
import Control.Monad.Reader
import qualified Data.Map as M
import qualified Data.Set as S
import Frevo.AST
import Frevo.Stdlib (polymorphicBuiltins, preludeFuns)

data Env = Env
  { varEnv :: M.Map String Type
  , funEnv :: M.Map String ([Type], Type)
  , retType :: Maybe Type
  , inLoop :: Bool
  , importedMods :: S.Set String
  } deriving (Show, Eq)

emptyEnv :: Env
emptyEnv = Env M.empty M.empty Nothing False S.empty

-- pergunta e encanga têm assinatura fixa e entram em Γ como função comum.
stdlibEnv :: Env
stdlibEnv = emptyEnv { funEnv = preludeFuns }

data TypeError
  = TypeMismatch Type Type
  | InvalidOp Op Type Type
  | InvalidUnaryOp Op Type
  | UndefinedVar String
  | UndefinedFun String
  | DuplicateFun String
  | ArityMismatch String Int Int
  | ArrayHeterogeneousType Type Type
  | EmptyList
  | EmptyListMismatch Type
  | VoidListElement
  | NoIterable Type
  | BreakOutsideLoop
  | ContinueOutsideLoop
  | ReturnOutsideFunction
  | DuplicateParam String String
  | MissingReturn String
  | InvalidArg String Type
  | ArgMismatch String Int Type Type
  | VoidReturn
  | UnknownModule String
  | UnresolvedImport FilePath
  | ExpectedFunArg String Int
  | UnsupportedHigherOrderFun String
  | FunArgArityMismatch String String Int Int
  | InvalidFoldFun String Type Type
  | TypeAt Pos TypeError
  deriving (Show, Eq)

type TC a = ReaderT Env (Except TypeError) a

runTC :: TC a -> Env -> Either TypeError a
runTC checker env = runExcept (runReaderT checker env)

expect :: Type -> Type -> TC ()
expect expected found =
  if expected == found
  then return ()
  else throwError $ TypeMismatch expected found

-- Só marca o erro que ainda não tem posição: vale a do comando mais interno.
atPos :: Pos -> TC a -> TC a
atPos pos checker = catchError checker (throwError . locate)
  where
    locate err@(TypeAt _ _) = err
    locate err = TypeAt pos err

-- local desfaz a inserção ao sair do bloco: é isso que dá o escopo léxico.
withVar :: String -> Type -> TC a -> TC a
withVar name ttype = local (\e -> e { varEnv = M.insert name ttype (varEnv e) })

withRetType :: Type -> TC a -> TC a
withRetType returnType = local (\e -> e { retType = Just returnType })

inLoopScope :: TC a -> TC a
inLoopScope = local (\e -> e { inLoop = True })

withFun :: String -> [Type] -> Type -> TC a -> TC a
withFun name params ret = local (\e -> e { funEnv = M.insert name (params, ret) (funEnv e) })

withModule :: String -> M.Map String ([Type], Type) -> TC a -> TC a
withModule modName funs = local addMod
  where
    addMod e = e
      { funEnv = M.union funs (funEnv e)
      , importedMods = S.insert modName (importedMods e)
      }

-- O corpo só enxerga os parâmetros: uma global pode ser redeclarada com outro
-- tipo depois da definição, e o corpo teria sido checado com o tipo antigo.
-- inLoop volta a False para poparrar no corpo nunca sair por um laço de fora.
withFunScope :: [(Type, String)] -> Type -> TC a -> TC a
withFunScope params ret = local enterBody
  where
    paramVars = M.fromList [(name, ty) | (ty, name) <- params]
    enterBody e = e { varEnv = paramVars, retType = Just ret, inLoop = False }
