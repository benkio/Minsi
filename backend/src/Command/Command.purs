module Command.Command where

import Effect (Effect)

import Effect.Class (liftEffect)
import Data.Time.Duration (Milliseconds(..))
import Control.Monad.Error.Class (catchError)
import Data.Foldable (intercalate)
import Data.Maybe (Maybe(..))
import Effect.Aff (Aff)
import Effect.Console (log)
import Effect.Exception (error, message, throwException)
import InMemoryDB (Filename, KillableProcess(..), Store, isCancelled, registerProcess)
import MinsiErrors (MinsiError, throwMinsiError)
import Node.ChildProcess.Types (stringSignal)
import Node.Library.Execa (ExecaProcess, execa, ExecaOptions, ExecaSyncOptions)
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

-- | Register an already-launched process for a compute job. The yt-dlp library
-- | wrapper uses this instead of `runTrackedCommand` because it launches the
-- | subprocess through `youtube-dl-exec` rather than through a shell command.
trackProcess :: Maybe Store -> Filename -> KillableProcess -> Aff Unit
trackProcess Nothing _ _ = pure unit
trackProcess (Just store) filename process =
  liftEffect $ registerProcess filename process store

-- | Run a command as part of a compute job and remember the process so the
-- | job can be cancelled later without affecting other computations.
runTrackedCommand :: Store -> Filename -> Maybe Milliseconds -> Array String -> (String -> MinsiError) -> String -> Aff ExecaProcess
runTrackedCommand store filename maybeTimeout args errorConstructor commandExecutable = do
  -- A cancel can land while the previous step is still unwinding (e.g. the
  -- `rm` before this launch). Never start a fresh process for a cancelled run.
  cancelled <- liftEffect $ isCancelled filename store
  when cancelled $ liftEffect $ throwException (error "Computation cancelled")
  process <- runCommand maybeTimeout args errorConstructor commandExecutable
  trackProcess (Just store) filename (KillableProcess { killForced: process.killForced })
  pure process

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
