module InMemoryDB where

import Prelude

import Data.Int (floor, toNumber)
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

-- | Insert or replace an entry, keeping the run that already owns it.
insert :: Filename -> Maybe State -> ProcessStatus -> Store -> Effect Unit
insert file state processStatus store =
  Ref.modify_
    ( \entries ->
        Map.insert file
          { state, processStatus, run: maybe noRun _.run (Map.lookup file entries) }
          entries
    )
    store.entries

-- | Begin a new compute run for `file`, replacing whatever was there.
startRun :: Filename -> Maybe State -> ProcessStatus -> Store -> Effect Run
startRun file state processStatus store = do
  run <- Ref.modify (_ + 1) store.nextRun
  Ref.modify_ (Map.insert file { state, processStatus, run }) store.entries
  pure run

noRun :: Run
noRun = 0

insertProcessStatus :: Filename -> ProcessStatus -> Store -> Effect Unit
insertProcessStatus file processStatus store =
  Ref.modify_ (Map.update (\rec -> Just rec { processStatus = processStatus }) file) store.entries

-- | Atomically record download progress (whole percent) for the pending step
-- | `description` of `run`. Ignored once another step or run is current, and
-- | unless it moves forward, so frequent progress lines don't churn the store and
-- | a stale writer can't move it backwards (use `clearStepProgress` to start over).
updateStepProgress :: Run -> Filename -> String -> Number -> Store -> Effect Unit
updateStepProgress run file description percent store =
  Ref.modify_ (Map.update step file) store.entries
  where
  step rec = Just case rec.processStatus of
    Pending current previous
      | rec.run == run && current == description && maybe true (_ < whole) previous ->
          rec { processStatus = Pending current (Just whole) }
    _ -> rec
  whole = toNumber (floor percent)

-- | Drop any reported progress for the pending step `description` of `run`.
clearStepProgress :: Run -> Filename -> String -> Store -> Effect Unit
clearStepProgress run file description store =
  Ref.modify_ (Map.update step file) store.entries
  where
  step rec = Just case rec.processStatus of
    Pending current (Just _) | rec.run == run && current == description ->
      rec { processStatus = Pending current Nothing }
    _ -> rec

clearStore :: Store -> Effect Unit
clearStore store = Ref.write Map.empty store.entries

lookupProcessStatus :: Filename -> Store -> Effect (Maybe StateProcessStatus)
lookupProcessStatus filename store =
  Map.lookup filename <$> Ref.read store.entries
