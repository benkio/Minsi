module Command.ExecaHelpers where

import Prelude

import Control.Monad.Error.Class (catchError, throwError)
import Control.Monad.Except (ExceptT(..))
import Data.Either (Either(..))
import Data.Traversable (traverse_)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Exception (Error, message)
import Node.ChildProcess.Types (Exit(..))
import Node.FS.Sync as FSSync
import Node.Library.Execa (ExecaResult)
import Node.Path (FilePath)

isSuccessExit :: Exit -> Boolean
isSuccessExit (Normally 0) = true
isSuccessExit _ = false

execaResultToEither :: String -> ExecaResult -> Either String Unit
execaResultToEither label r =
  if isSuccessExit r.exit then Right unit else Left (label <> " failed. Command: " <> r.escapedCommand <> " - stderr: " <> r.stderr)

checkExecaResult :: String -> ExecaResult -> ExceptT String Aff Unit
checkExecaResult label r = ExceptT $ pure $ execaResultToEither label r

exceptTStep :: String -> Aff ExecaResult -> ExceptT String Aff Unit
exceptTStep label aff =
  ExceptT $
    (aff >>= \r -> pure $ execaResultToEither label r)
      `catchError` (\e -> pure $ Left (label <> ": " <> message e))

-- | Like `exceptTStep`, for steps that signal failure by throwing in `Aff`
-- | rather than by returning an `ExecaResult` (e.g. the node-id3 FFI).
exceptTAff :: String -> Aff Unit -> ExceptT String Aff Unit
exceptTAff label aff =
  ExceptT $
    (aff *> pure (Right unit))
      `catchError` (\e -> pure $ Left (label <> ": " <> message e))

exceptTMultiple :: String -> Aff (Array ExecaResult) -> ExceptT String Aff Unit
exceptTMultiple label affs = do
  steps <- ExceptT $
    (Right <$> affs)
      `catchError` (\e -> pure $ Left (label <> ": " <> message e))
  traverse_ (checkExecaResult label) steps

-- | Run a stage that rewrites its output in place. On success (zero exit) run
-- | `commit`; on a failed exit, a thrown error, or an error thrown by `commit`
-- | itself run `discard`, so a failing stage never leaves partial output
-- | behind, and rethrow.
inPlaceStage :: Effect Unit -> Effect Unit -> Aff ExecaResult -> Aff ExecaResult
inPlaceStage onSuccess onFailure run = do
  result <- run `catchError` discardAndRethrow
  if isSuccessExit result.exit then
    liftEffect onSuccess `catchError` discardAndRethrow
  else
    liftEffect onFailure
  pure result
  where
  discardAndRethrow :: forall a. Error -> Aff a
  discardAndRethrow e = liftEffect onFailure *> throwError e

-- | Run a stage that writes its own output file (not in place). On a failed
-- | exit (including a timeout kill) or a thrown error, remove any partial
-- | output at `path` and propagate the same failure unchanged.
discardOutputOnFailure :: FilePath -> Aff ExecaResult -> Aff ExecaResult
discardOutputOnFailure path = inPlaceStage (pure unit) (removeIfExists path)

-- | Like `discardOutputOnFailure` for stages that signal failure only by
-- | throwing (file writes, the node-id3 FFI): on any thrown error remove the
-- | file at `path` and rethrow the same error.
discardOnThrow :: forall a. FilePath -> Aff a -> Aff a
discardOnThrow path run =
  run `catchError` \e -> liftEffect (removeIfExists path) *> throwError e

removeIfExists :: FilePath -> Effect Unit
removeIfExists path = do
  present <- FSSync.exists path
  when present (FSSync.rm path)
