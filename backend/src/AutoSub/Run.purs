-- | Helpers for provider implementations: everything runs in
-- | `ExceptT ProviderError Aff`, so failures are contained values and the
-- | providers read top to bottom without nested matches.
module AutoSub.Run
  ( AutoSubM
  , fromAff
  , require
  , liftParse
  , runStep
  , withCleanup
  , withTempDir
  ) where

import Prelude

import AutoSub.Types (ProviderError(..))
import Control.Monad.Error.Class (try)
import Control.Monad.Except (ExceptT(..), except, runExceptT, throwError)
import Control.Monad.Trans.Class (lift)
import Data.Bifunctor (lmap)
import Data.Either (Either, either)
import Data.Maybe (Maybe, fromMaybe, maybe)
import Data.String (trim)
import Effect.Aff (Aff, apathize)
import Effect.Class (liftEffect)
import Effect.Exception (message)
import Node.ChildProcess.Types (Exit(..))
import Node.FS.Aff (mkdtemp, rm')
import Node.Library.Execa (ExecaResult)
import Node.Process (lookupEnv)
import Node.Path (FilePath)
import Node.Path as Path

type AutoSubM = ExceptT ProviderError Aff

-- | Runs an Aff, turning a thrown error into a 'ProviderFailed'.
fromAff :: forall a. Aff a -> AutoSubM a
fromAff aff = ExceptT $ lmap (ProviderFailed <<< message) <$> try aff

-- | A missing input makes the provider unavailable for this clip.
require :: forall a. String -> Maybe a -> AutoSubM a
require why = maybe (throwError (ProviderUnavailable why)) pure

liftParse :: forall a. Either String a -> AutoSubM a
liftParse = either (throwError <<< ProviderFailed) pure

-- | Runs an external command and requires a zero exit. Exit code 127 (the
-- | shell could not find the program) means the provider is unavailable.
runStep :: String -> Aff ExecaResult -> AutoSubM Unit
runStep label step = do
  result <- fromAff step
  case result.exit of
    Normally 0 -> pure unit
    Normally 127 -> throwError (ProviderUnavailable (label <> " not found"))
    _ -> throwError (ProviderFailed (label <> " failed: " <> trim result.stderr))

-- | Runs the action, then the cleanup, whether the action succeeds or fails.
withCleanup :: forall a. Aff Unit -> AutoSubM a -> AutoSubM a
withCleanup cleanup action = do
  outcome <- lift $ runExceptT action
  lift cleanup
  except outcome

-- | Runs the action in a fresh temporary directory, removed afterwards
-- | whether the action succeeds or fails.
withTempDir :: forall a. (FilePath -> AutoSubM a) -> AutoSubM a
withTempDir action = do
  base <- liftEffect $ fromMaybe "/tmp" <$> lookupEnv "TMPDIR"
  dir <- fromAff $ mkdtemp (Path.concat [ base, "minsi-autosub-" ])
  withCleanup (removeDir dir) (action dir)
  where
  removeDir dir = apathize (rm' dir { force: true, recursive: true, maxRetries: 0, retryDelay: 100 })
