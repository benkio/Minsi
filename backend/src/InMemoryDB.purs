module InMemoryDB where

import Prelude

import Data.Map as Map
import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..), isFinished)
import Effect (Effect)
import Effect.Ref as Ref
import Model.State.State (State)

type Filename = String
-- | `state` is the latest accepted request; `producedState` is the request the
-- | files on disk were produced for (set on success, cleared on failure and
-- | upload), which incremental planning diffs against.
type StateProcessStatus =
  { state :: Maybe State
  , processStatus :: ProcessStatus
  , producedState :: Maybe State
  }

type Store = Ref.Ref (Map.Map Filename StateProcessStatus)

initStore :: Effect Store
initStore = Ref.new Map.empty

insert :: Filename -> Maybe State -> ProcessStatus -> Store -> Effect Unit
insert file state processStatus store =
  Ref.modify_ (Map.insert file { state, processStatus, producedState: Nothing }) store

-- | Record an accepted compute request as pending, keeping what the files on
-- | disk were produced for.
beginCompute :: Filename -> State -> Store -> Effect Unit
beginCompute file state store =
  Ref.modify_
    ( Map.alter
        ( \existing -> Just
            { state: Just state
            , processStatus: Pending "Starting Computing"
            , producedState: existing >>= _.producedState
            }
        )
        file
    )
    store

-- | Record the end of a compute run. Does nothing if the job is gone or no
-- | longer pending (e.g. the store was reset while the pipeline was running and
-- | the name was uploaded to since).
finishCompute :: Filename -> ProcessStatus -> Maybe State -> Store -> Effect Unit
finishCompute file processStatus producedState store =
  Ref.modify_
    (Map.update (\rec -> if isFinished rec.processStatus then Just rec else Just rec { processStatus = processStatus, producedState = producedState }) file)
    store

-- | Publish a pipeline stage; applies only to a pending job.
insertProcessStatus :: Filename -> ProcessStatus -> Store -> Effect Unit
insertProcessStatus file processStatus store =
  Ref.modify_
    ( Map.update
        ( \stateProcessStatus ->
            if isFinished stateProcessStatus.processStatus then Just stateProcessStatus
            else Just stateProcessStatus { processStatus = processStatus }
        )
        file
    )
    store

clearStore :: Store -> Effect Unit
clearStore store = Ref.write Map.empty store

lookupProcessStatus :: Filename -> Store -> Effect (Maybe StateProcessStatus)
lookupProcessStatus filename store =
  Map.lookup filename <$> Ref.read store

-- | Forget the job for an output name, unless it is pending: a pending job is
-- | never removed. Does nothing when there is no job.
deleteFinished :: Filename -> Store -> Effect Unit
deleteFinished filename store =
  Ref.modify_
    (Map.update (\rec -> if isFinished rec.processStatus then Nothing else Just rec) filename)
    store
