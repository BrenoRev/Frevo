module Frevo.Loader
  ( LoadError (..)
  , parseFile
  , loadProgram
  , resolveImportsWith
  , resolvePath
  , loadErrorTitle
  , loadErrorDetail
  ) where

import Control.Exception (Handler (..), IOException, catches)
import Control.Monad.Except (ExceptT, runExceptT, throwError)
import Control.Monad.State.Strict (StateT, evalStateT, gets, lift, modify)
import Data.Bifunctor (first)
import Data.List (intercalate)
import qualified Data.Set as S
import Data.Text (Text)
import qualified Data.Text as T
import Data.Text.Encoding.Error (UnicodeException)
import qualified Data.Text.IO.Utf8 as T
import Data.Void (Void)
import Frevo.AST (Pos, Stmt (..), formatPos)
import Frevo.Parser (parseProgram)
import System.FilePath (joinPath, normalise, splitDirectories, splitDrive, takeDirectory, (</>))
import Text.Megaparsec (ParseErrorBundle, errorBundlePretty)

data LoadError
  = LoadOpenError (Maybe Pos) FilePath
  | LoadUtf8Error (Maybe Pos) FilePath
  | LoadParseError (ParseErrorBundle Text Void)
  | CircularImport (Maybe Pos) [FilePath]
  deriving (Show, Eq)

type ReadSource m = FilePath -> m (Either LoadError Text)

type Loader m a = StateT (S.Set FilePath) (ExceptT LoadError m) a

parseFile :: FilePath -> IO (Either LoadError [Stmt])
parseFile path = (>>= parseSource path) <$> readUtf8File Nothing path

loadProgram :: FilePath -> IO (Either LoadError [Stmt])
loadProgram path = do
  parsed <- parseFile path
  case parsed of
    Left err -> return (Left err)
    Right prog -> resolveImportsWith (readUtf8File Nothing) path prog

resolveImportsWith
  :: Monad m
  => ReadSource m
  -> FilePath
  -> [Stmt]
  -> m (Either LoadError [Stmt])
resolveImportsWith readSource rootPath prog =
  runExceptT (evalStateT (resolveBlock readSource False [normalizePath rootPath] rootPath prog) S.empty)

resolveBlock
  :: Monad m
  => ReadSource m
  -> Bool
  -> [FilePath]
  -> FilePath
  -> [Stmt]
  -> Loader m [Stmt]
resolveBlock readSource isImported visiting currentPath stmts =
  concat <$> mapM (resolveStmt readSource isImported visiting currentPath) stmts

resolveStmt
  :: Monad m
  => ReadSource m
  -> Bool
  -> [FilePath]
  -> FilePath
  -> Stmt
  -> Loader m [Stmt]
resolveStmt readSource _ visiting currentPath (SAt pos (SImportFile target)) =
  loadImported readSource (Just pos) visiting currentPath target
resolveStmt readSource _ visiting currentPath (SImportFile target) =
  loadImported readSource Nothing visiting currentPath target
resolveStmt _ True _ _ stmt@(SAt _ (SImportMod _)) = return [stmt]
resolveStmt _ True _ _ stmt@(SImportMod _) = return [stmt]
resolveStmt _ True _ _ stmt@(SAt _ SFun {}) = return [stmt]
resolveStmt _ True _ _ stmt@SFun {} = return [stmt]
-- Arquivo importado só expõe funções e seus traz; comandos soltos não rodam.
resolveStmt _ True _ _ _ = return []
resolveStmt _ False _ _ stmt = return [stmt]

loadImported
  :: Monad m
  => ReadSource m
  -> Maybe Pos
  -> [FilePath]
  -> FilePath
  -> FilePath
  -> Loader m [Stmt]
loadImported readSource mPos visiting currentPath target = do
  let resolved = resolvePath currentPath target
  if resolved `elem` visiting
    then throwError (CircularImport mPos (reverse (resolved : visiting)))
    else do
      alreadyLoaded <- gets (S.member resolved)
      if alreadyLoaded
        then return []
        else do
          srcResult <- lift (lift (readSource resolved))
          src <- either (throwError . attachPos mPos) return srcResult
          stmts <- either throwError return (parseSource resolved src)
          expanded <- resolveBlock readSource True (resolved : visiting) resolved stmts
          modify (S.insert resolved)
          return expanded

attachPos :: Maybe Pos -> LoadError -> LoadError
attachPos mPos (LoadOpenError Nothing path) = LoadOpenError mPos path
attachPos mPos (LoadUtf8Error Nothing path) = LoadUtf8Error mPos path
attachPos _ err = err

parseSource :: FilePath -> Text -> Either LoadError [Stmt]
parseSource path raw =
  -- O Bloco de Notas do Windows grava um BOM no começo do arquivo.
  let source = T.dropWhile (== '\xFEFF') raw
  in first LoadParseError (parseProgram path source)

readUtf8File :: Maybe Pos -> FilePath -> IO (Either LoadError Text)
readUtf8File mPos path =
  (Right <$> T.readFile path) `catches`
    [ Handler (onOpenError mPos path)
    , Handler (onUtf8Error mPos path)
    ]

onOpenError :: Maybe Pos -> FilePath -> IOException -> IO (Either LoadError Text)
onOpenError mPos path _ = return (Left (LoadOpenError mPos path))

onUtf8Error :: Maybe Pos -> FilePath -> UnicodeException -> IO (Either LoadError Text)
onUtf8Error mPos path _ = return (Left (LoadUtf8Error mPos path))

resolvePath :: FilePath -> FilePath -> FilePath
resolvePath _ "" = ""
resolvePath currentFile target =
  normalizePath (takeDirectory currentFile </> target)

-- normalise do filepath não colapsa "..", mas precisamos disso para que
-- "comum.frevo" e "sub/../comum.frevo" sejam tratados como o mesmo arquivo.
normalizePath :: FilePath -> FilePath
normalizePath "" = ""
normalizePath path =
  let (drive, rest) = splitDrive (normalise path)
      parts = collapse (not (null drive)) [] (splitDirectories rest)
  in if null drive && null parts then "." else drive ++ joinPath parts
  where
    collapse _ acc [] = reverse acc
    collapse isAbs acc ("." : xs) = collapse isAbs acc xs
    collapse isAbs (top : restAcc) (".." : xs)
      | top /= ".." = collapse isAbs restAcc xs
    collapse True acc (".." : xs) = collapse True acc xs
    collapse False acc (".." : xs) = collapse False (".." : acc) xs
    collapse isAbs acc (seg : xs) = collapse isAbs (seg : acc) xs

loadErrorTitle :: LoadError -> String
loadErrorTitle (LoadOpenError _ path) = "Oxe, não deu pra abrir " ++ path ++ "."
loadErrorTitle (LoadUtf8Error _ path) = "Oxe, " ++ path ++ " não está em UTF-8."
loadErrorTitle (LoadParseError _) = "Oxe, num entendi essa parte:"
loadErrorTitle (CircularImport _ _) = "Oxe, deu volta em círculo nos arquivos:"

loadErrorDetail :: LoadError -> String
loadErrorDetail (LoadOpenError mPos _) =
  posPrefix mPos ++ "Confira se o arquivo existe e se dá pra ler ele.\n"
loadErrorDetail (LoadUtf8Error mPos _) =
  posPrefix mPos ++ "Salve o arquivo de novo escolhendo a codificação UTF-8.\n"
loadErrorDetail (LoadParseError err) = errorBundlePretty err
loadErrorDetail (CircularImport mPos cycleFiles) =
  posPrefix mPos ++ "importação circular: " ++ intercalate " -> " cycleFiles ++ "\n"

posPrefix :: Maybe Pos -> String
posPrefix Nothing = ""
posPrefix (Just pos) = formatPos pos ++ ": "
