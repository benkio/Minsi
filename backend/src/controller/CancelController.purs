module Controller.CancelController where

import Prelude

import Api.HttpLog (respondJsonPost)
import Constants (files, outputPath)
import Control.Monad.Except (runExcept)
import Data.Either (either)
import Data.Foldable (traverse_)
import Data.Maybe (Maybe(..))
import Data.String (length)
import Data.String.CodeUnits (take)
import Data.Time.Duration (Milliseconds(..))
import Domain.ProcessStatus (ProcessStatus(..))
import Effect.Aff (Aff, apathize, delay)
import Effect.Aff.Class (liftAff)
import Effect.Class (liftEffect)
import Effect.Console (log)
import InMemoryDB (StateProcessStatus, Store, insertProcessStatus, killProcesses, lookupProcessStatus)
import Node.Express.Handler (Handler)
import Node.Express.Request (getBody)
import Node.FS.Aff (rm)

cancelController :: Store -> Handler
cancelController store = do
  bodyResult <- getBody
  either badRequest (handleCancel store) (runExcept bodyResult)

badRequest :: forall a. Show a => a -> Handler
badRequest errors = do
  liftEffect $ log ("Failed to parse request body: " <> show errors)
  respondJsonPost "/cancel" 400 { error: "Bad Request" }

-- | A cancel only acts on a run that can still be stopped. Once a run has
-- | succeeded (or has already been cancelled) its outputs must be preserved.
shouldCancel :: StateProcessStatus -> Boolean
shouldCancel { processStatus: Succeed } = false
shouldCancel { processStatus: Cancelled } = false
shouldCancel _ = true

handleCancel :: Store -> { filename :: String } -> Handler
handleCancel store body = do
  maybeStatus <- liftEffect $ lookupProcessStatus body.filename store
  case maybeStatus of
    Nothing -> respondJsonPost "/cancel" 404 { error: "Not found" }
    Just status | not (shouldCancel status) -> do
      liftEffect $ log ("[Cancel Controller] Nothing to cancel for " <> body.filename <> "; keeping existing outputs")
      respondJsonPost "/cancel" 200 { status: "ok" }
    Just _ -> do
      -- Mark first so the running pipeline stops before another step starts.
      liftEffect $ insertProcessStatus body.filename Cancelled store
      liftAff $ killProcesses body.filename store
      liftAff do
        -- Let pipeline `finally` handlers finish before removing partial files.
        delay (Milliseconds 100.0)
        deleteOutputFiles body.filename
      liftEffect $ log ("[Cancel Controller] Cancelled computation: " <> body.filename)
      respondJsonPost "/cancel" 200 { status: "ok" }

deleteOutputFiles :: String -> Aff Unit
deleteOutputFiles filename = do
  dir <- liftEffect outputPath
  paths <- liftEffect $ files filename
  let prefix = dir <> "/"
  traverse_
    ( \path ->
        if take (length prefix) path == prefix then apathize (rm path)
        else liftEffect $ log ("[Cancel Controller] Refusing to delete path outside output dir: " <> path)
    )
    paths
