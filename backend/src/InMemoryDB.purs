module InMemoryDB where

import Prelude

import Data.Array (filter, null)
import Data.Foldable (traverse_)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Time.Duration (Milliseconds(..))
import Domain.ProcessStatus (ProcessStatus(..))
import Effect (Effect)
import Effect.Aff (Aff, apathize)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Model.State.State (State)

foreign import refEq :: forall a. a -> a -> Boolean

type Filename = String
type StateProcessStatus = { state :: Maybe State, processStatus :: ProcessStatus }

-- | The only operation cancellation needs from a running child process.
-- | A newtype keeps identity-based unregistration stable: construct it once
-- | per process and reuse the same value at register/unregister time.
newtype KillableProcess = KillableProcess
  { killForced :: Milliseconds -> Aff Boolean
  }

runKillableProcess :: KillableProcess -> Milliseconds -> Aff Boolean
runKillableProcess (KillableProcess process) = process.killForced

-- | Statuses and the child processes spawned for each active computation.
-- | Processes are tracked so a cancellation can terminate only that job.
type Store =
  { statuses :: Ref.Ref (Map.Map Filename StateProcessStatus)
  , processes :: Ref.Ref (Map.Map Filename (Array KillableProcess))
  }

initStore :: Effect Store
initStore = do
  statuses <- Ref.new Map.empty
  processes <- Ref.new Map.empty
  pure { statuses, processes }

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

registerProcess :: Filename -> KillableProcess -> Store -> Effect Unit
registerProcess filename process store =
  Ref.modify_ (Map.insertWith (\new old -> new <> old) filename [ process ]) store.processes

-- | Remove one specific process handle, leaving handles of concurrent runs
-- | for the same filename untouched.
unregisterProcess :: Filename -> KillableProcess -> Store -> Effect Unit
unregisterProcess filename process store =
  Ref.modify_
    ( Map.update
        ( \processes ->
            let
              remaining = filter (\p -> not (refEq p process)) processes
            in
              if null remaining then Nothing else Just remaining
        )
        filename
    )
    store.processes

lookupProcesses :: Filename -> Store -> Effect (Array KillableProcess)
lookupProcesses filename store =
  fromMaybe [] <<< Map.lookup filename <$> Ref.read store.processes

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
