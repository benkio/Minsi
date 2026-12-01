module Controller.ComputeController where

import Prelude

import Api.HttpLog (respondEmptyPost, respondJsonPost)
import Compute.Pipeline (runComputePipeline)
import Control.Monad.Error.Class (catchError)
import Data.Array (fromFoldable)
import Data.Bifunctor (lmap)
import Data.Either (Either(..), either)
import Data.Maybe (Maybe(..), maybe)
import Domain.ProcessStatus (ProcessStatus(..), isFinished)
import Effect (Effect)
import Effect.Aff (launchAff_)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Effect.Exception (message)
import InMemoryDB (Store, beginCompute, finishCompute, lookupProcessStatus)
import Model.State.State (State(..), validateState)
import Node.Express.Handler (Handler)
import Node.Express.Request (getBody')
import Yoga.JSON (read)

data ComputeResponse
  = InvalidInput (Array String)
  | PendingComputation
  | Success (Maybe State) State

computeController :: Store -> Handler
computeController store = do
  bodyForeign <- getBody'
  let stateParsingResult = validateState =<< lmap (fromFoldable <<< map show) (read bodyForeign)
  response <- liftEffect $ computeResponse store stateParsingResult
  case response of
    InvalidInput errors ->
      liftEffect (log ("Failed to parse state: " <> show errors))
        *> respondJsonPost "/compute" 400 { error: "Bad Request: Failed to parse state" }
    PendingComputation ->
      liftEffect (log "Pending Computation")
        *> respondJsonPost "/compute" 500 { error: "Pending Computation" }
    Success mayOldState state ->
      liftEffect (compute mayOldState state store) *> respondEmptyPost "/compute" 200

computeResponse :: Store -> Either (Array String) State -> Effect ComputeResponse
computeResponse store =
  either
    (pure <<< InvalidInput)
    ( \state@(State { filename }) -> do
        m <- lookupProcessStatus filename store
        pure $ maybe
          (Success Nothing state)
          (\rec -> if not (isFinished rec.processStatus) then PendingComputation else Success rec.producedState state)
          m
    )

compute :: Maybe State -> State -> Store -> Effect Unit
compute mayOldState state@(State { filename }) store = do
  beginCompute filename state store
  log "Starting video download in background..."
  launchAff_ $ do
    -- Defensive: any error thrown out of the pipeline becomes a failed job.
    result <- runComputePipeline mayOldState state store
      `catchError` (pure <<< Left <<< message)
    liftEffect $ saveComputeResult result
  log "Video download launched, returning HTTP response"
  where
  saveComputeResult result = do
    either
      ( \e -> do
          log ("error during compute: " <> e)
          finishCompute filename (Failed e) Nothing store
      )
      (\_ -> finishCompute filename Succeed (Just state) store)
      result
