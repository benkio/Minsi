module InMemoryDB where

import Prelude

import Data.Array as Array
import Data.Foldable (traverse_)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.Time.Duration (Milliseconds(..))
import Domain.ProcessStatus (ProcessStatus(..))
import Effect (Effect)
import Effect.Aff (Aff, apathize)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Model.State.State (State)

type Filename = String
type StateProcessStatus = { state :: Maybe State, processStatus :: ProcessStatus }

-- | The only operation cancellation needs from a running child process.
newtype KillableProcess = KillableProcess
  { killForced :: Milliseconds -> Aff Boolean
  }

runKillableProcess :: KillableProcess -> Milliseconds -> Aff Boolean
runKillableProcess (KillableProcess process) = process.killForced

-- | Statuses and the child processes spawned for each active computation.
-- | Processes are tracked so a cancellation can terminate only that job.
type Store =
  { statuses :: Ref.Ref (Map.Map Filename StateProcessStatus)
  , processes :: Ref.Ref (Map.Map Filename (Map.Map Int KillableProcess))
  , nextProcessId :: Ref.Ref Int
  }

initStore :: Effect Store
initStore = do
  statuses <- Ref.new Map.empty
  processes <- Ref.new Map.empty
  nextProcessId <- Ref.new 0
  pure { statuses, processes, nextProcessId }

insert :: Filename -> Maybe State -> ProcessStatus -> Store -> Effect Unit
insert file state processStatus store =
  Ref.modify_ (Map.insert file { state, processStatus }) store.statuses

insertProcessStatus :: Filename -> ProcessStatus -> Store -> Effect Unit
insertProcessStatus file processStatus store =
  Ref.modify_
    ( Map.update
        ( \stateProcessStatus ->
            Just { state: stateProcessStatus.state, processStatus: processStatus }
        )
        file
    )
    store.statuses

clearStore :: Store -> Effect Unit
clearStore store = do
  Ref.write Map.empty store.statuses
  Ref.write Map.empty store.processes

lookupProcessStatus :: Filename -> Store -> Effect (Maybe StateProcessStatus)
lookupProcessStatus filename store =
  Map.lookup filename <$> Ref.read store.statuses

-- | True when the run for this filename has been cancelled.
isCancelled :: Filename -> Store -> Effect Boolean
isCancelled filename store = do
  status <- lookupProcessStatus filename store
  pure $ case status of
    Just { processStatus: Cancelled } -> true
    _ -> false

-- | Register a running process for a computation. The returned action
-- | releases exactly this registration, so concurrent runs sharing a filename
-- | never drop each other's handles. Releasing twice is harmless.
registerProcess :: Filename -> KillableProcess -> Store -> Effect (Effect Unit)
registerProcess filename process store = do
  processId <- Ref.modify (_ + 1) store.nextProcessId
  Ref.modify_ (Map.alter (Just <<< Map.insert processId process <<< fromMaybe Map.empty) filename) store.processes
  pure $ Ref.modify_ (Map.update (nonEmpty <<< Map.delete processId) filename) store.processes
  where
  nonEmpty m = if Map.isEmpty m then Nothing else Just m

lookupProcesses :: Filename -> Store -> Effect (Array KillableProcess)
lookupProcesses filename store =
  maybe [] (Array.fromFoldable <<< Map.values) <<< Map.lookup filename <$> Ref.read store.processes

clearProcesses :: Filename -> Store -> Effect Unit
clearProcesses filename store =
  Ref.modify_ (Map.delete filename) store.processes

-- | Terminate every child process still running for the given computation.
-- | Errors from already-finished processes are ignored.
killProcesses :: Filename -> Store -> Aff Unit
killProcesses filename store = do
  processes <- liftEffect $ lookupProcesses filename store
  liftEffect $ clearProcesses filename store
  traverse_ (\process -> apathize (runKillableProcess process (Milliseconds 2000.0))) processes
