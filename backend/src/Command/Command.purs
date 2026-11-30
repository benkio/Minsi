module Command.Command where

import Effect (Effect)

import Effect.Class (liftEffect)
import Data.Time.Duration (Milliseconds(..))
import Control.Monad.Error.Class (catchError)
import Data.Foldable (intercalate)
import Data.Maybe (Maybe(..))
import Effect.Aff (Aff, apathize, finally)
import Effect.Console (log)
import Effect.Exception (error, message, throwException)
import InMemoryDB (Filename, KillableProcess(..), Store, isCancelled, registerProcess, runKillableProcess)
import MinsiErrors (MinsiError, throwMinsiError)
import Node.ChildProcess.Types (stringSignal)
import Node.Library.Execa (ExecaProcess, ExecaResult, execa, ExecaOptions, ExecaSyncOptions)
import Node.Library.Execa.Which (isWindows)
import Prelude

timeout :: Milliseconds
timeout = Milliseconds 30000.0

runCommand :: Maybe Milliseconds -> Array String -> (String -> MinsiError) -> String -> Aff ExecaProcess
runCommand maybeTimeout args errorConstructor commandExecutable =
  catchError
    ( do
        liftEffect $ log ("Execute Command: " <> commandExecutable <> " " <> show (intercalate " " args))
        optionsF <- liftEffect (commandOptions maybeTimeout)
        execa commandExecutable args optionsF
    )
    ( \e -> liftEffect $ throwMinsiError (errorConstructor (message e))
    )

cancelledError :: forall a. Effect a
cancelledError = throwException (error "Computation cancelled")

-- | Fail fast when the computation was cancelled, killing `process` if it was
-- | started in the window between the last check and its registration.
abortIfCancelled :: Store -> Filename -> KillableProcess -> Aff Unit
abortIfCancelled store filename process = do
  cancelled <- liftEffect $ isCancelled filename store
  when cancelled do
    void $ apathize (runKillableProcess process (Milliseconds 2000.0))
    liftEffect cancelledError

-- | Keep `process` registered for the computation while `action` runs, so the
-- | cancel endpoint can terminate it. The registration is always released.
withTrackedProcess :: forall a. Store -> Filename -> KillableProcess -> Aff a -> Aff a
withTrackedProcess store filename process action = do
  release <- liftEffect $ registerProcess filename process store
  finally (liftEffect release) (abortIfCancelled store filename process *> action)

-- | Run a command as part of a compute job and wait for it, remembering the
-- | process while it runs so the job can be cancelled without affecting other
-- | computations.
runTrackedCommand :: Store -> Filename -> Maybe Milliseconds -> Array String -> (String -> MinsiError) -> String -> Aff ExecaResult
runTrackedCommand store filename maybeTimeout args errorConstructor commandExecutable = do
  -- A cancel can land while the previous step is still unwinding (e.g. the
  -- `rm` before this launch). Never start a fresh process for a cancelled run.
  cancelled <- liftEffect $ isCancelled filename store
  when cancelled $ liftEffect cancelledError
  process <- runCommand maybeTimeout args errorConstructor commandExecutable
  withTrackedProcess store filename (KillableProcess { killForced: process.killForced }) process.getResult

shell :: Effect String
shell = isWindows <#> \win -> if win then "cmd.exe" else "/bin/sh"

commandOptions :: Maybe Milliseconds -> Effect (ExecaOptions -> ExecaOptions)
commandOptions maybeTimeout = do
  sh <- shell
  let commandTimeout = maybeTimeout >>= (\t -> Just { killSignal: stringSignal "SIGTERM", milliseconds: t })
  pure (\options -> options { shell = Just sh, timeout = commandTimeout })

commandSyncOptions :: Effect (ExecaSyncOptions -> ExecaSyncOptions)
commandSyncOptions = do
  sh <- shell
  pure (\options -> options { shell = Just sh, timeout = Just { killSignal: stringSignal "SIGTERM", milliseconds: timeout } })
