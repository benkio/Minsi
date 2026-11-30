module InMemoryDB where

import Prelude

import Data.Int (floor)
import Data.Map as Map
import Data.Maybe (Maybe(..), maybe)
import Domain.ProcessStatus (ProcessStatus(..))
import Effect (Effect)
import Effect.Ref as Ref
import Model.State.State (State)

type Filename = String
-- | `run` identifies the compute run that owns the entry, so late progress
-- | from an abandoned run (e.g. after a reset and re-apply) cannot touch it.
type Run = Int

type StateProcessStatus = { state :: Maybe State, processStatus :: ProcessStatus, run :: Run }

type Store =
  { entries :: Ref.Ref (Map.Map Filename StateProcessStatus)
  , nextRun :: Ref.Ref Run
  }

initStore :: Effect Store
initStore = do
  entries <- Ref.new Map.empty
  nextRun <- Ref.new 1
  pure { entries, nextRun }

-- | Begin a new compute run for `file`, replacing whatever was there. The
-- | returned run owns the entry: every later write for it must present the run.
startRun :: Filename -> Maybe State -> ProcessStatus -> Store -> Effect Run
startRun file state processStatus store = do
  run <- Ref.modify (_ + 1) store.nextRun
  Ref.modify_ (Map.insert file { state, processStatus, run }) store.entries
  pure run

-- | Replace the status of `file` if `run` still owns it. A run that was
-- | superseded or cleared (reset + re-apply) can no longer write.
insertProcessStatus :: Run -> Filename -> ProcessStatus -> Store -> Effect Unit
insertProcessStatus run file processStatus store =
  modifyOwned run file (\rec -> rec { processStatus = processStatus }) store

-- | Final result of `run`, recorded together with the state it computed.
finishRun :: Run -> Filename -> Maybe State -> ProcessStatus -> Store -> Effect Unit
finishRun run file state processStatus store =
  modifyOwned run file (\rec -> rec { state = state, processStatus = processStatus }) store

modifyOwned :: Run -> Filename -> (StateProcessStatus -> StateProcessStatus) -> Store -> Effect Unit
modifyOwned run file f store =
  Ref.modify_ (Map.update (\rec -> Just (if rec.run == run then f rec else rec)) file) store.entries

-- | Atomically record download progress (whole percent) for the pending step
-- | `description` of `run`. Ignored once another step or run is current, and
-- | unless it moves forward, so frequent progress lines don't churn the store and
-- | a stale writer can't move it backwards (use `clearStepProgress` to start over).
updateStepProgress :: Run -> Filename -> String -> Number -> Store -> Effect Unit
updateStepProgress run file description percent store =
  modifyOwned run file step store
  where
  whole = floor percent
  step rec = case rec.processStatus of
    Pending current previous
      | current == description && maybe true (_ < whole) previous ->
          rec { processStatus = Pending current (Just whole) }
    _ -> rec

-- | Drop any reported progress for the pending step `description` of `run`.
clearStepProgress :: Run -> Filename -> String -> Store -> Effect Unit
clearStepProgress run file description store =
  modifyOwned run file step store
  where
  step rec = case rec.processStatus of
    Pending current (Just _) | current == description ->
      rec { processStatus = Pending current Nothing }
    _ -> rec

clearStore :: Store -> Effect Unit
clearStore store = Ref.write Map.empty store.entries

lookupProcessStatus :: Filename -> Store -> Effect (Maybe StateProcessStatus)
lookupProcessStatus filename store =
  Map.lookup filename <$> Ref.read store.entries
