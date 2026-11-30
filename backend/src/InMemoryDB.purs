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
type StateProcessStatus = { state :: Maybe State, processStatus :: ProcessStatus }

type Store = Ref.Ref (Map.Map Filename StateProcessStatus)

initStore :: Effect Store
initStore = Ref.new Map.empty

insert :: Filename -> Maybe State -> ProcessStatus -> Store -> Effect Unit
insert file state processStatus store =
  Ref.modify_ (Map.insert file { state, processStatus }) store

insertProcessStatus :: Filename -> ProcessStatus -> Store -> Effect Unit
insertProcessStatus file processStatus store =
  Ref.modify_
    ( Map.update
        ( \stateProcessStatus ->
            Just { state: stateProcessStatus.state, processStatus: processStatus }
        )
        file
    )
    store

-- | Atomically record download progress (whole percent) for the pending step
-- | `description`. Ignored once another step is current, and unless it moves
-- | forward, so frequent progress lines don't churn the store and a stale
-- | writer can't move it backwards (use `clearStepProgress` to start over).
updateStepProgress :: Filename -> String -> Number -> Store -> Effect Unit
updateStepProgress file description percent store =
  Ref.modify_ (Map.update step file) store
  where
  step rec = Just case rec.processStatus of
    Pending current previous
      | current == description && maybe true (_ < whole) previous ->
          rec { processStatus = Pending current (Just whole) }
    _ -> rec
  whole = toNumber (floor percent)

-- | Drop any reported progress for the pending step `description`.
clearStepProgress :: Filename -> String -> Store -> Effect Unit
clearStepProgress file description store =
  Ref.modify_ (Map.update step file) store
  where
  step rec = Just case rec.processStatus of
    Pending current (Just _) | current == description ->
      rec { processStatus = Pending current Nothing }
    _ -> rec

clearStore :: Store -> Effect Unit
clearStore store = Ref.write Map.empty store

lookupProcessStatus :: Filename -> Store -> Effect (Maybe StateProcessStatus)
lookupProcessStatus filename store =
  Map.lookup filename <$> Ref.read store
