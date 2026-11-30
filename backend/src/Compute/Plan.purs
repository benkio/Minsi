-- | Pure decision logic for the compute pipeline: given the previously
-- | computed state and the requested one, decide which stages must run.
module Compute.Plan where

import Prelude

import Data.Maybe (Maybe, maybe)
import Model.State.State (State(..))

-- | The optional stages of the pipeline. MP3, ID3, GIF and transcription
-- | always run, so they are not part of the plan.
type StagePlan =
  { cutDownload :: Boolean
  , audioNormalization :: Boolean
  , loopbackSpeed :: Boolean
  , loop :: Boolean
  }

planStages :: Maybe State -> State -> StagePlan
planStages old new =
  { cutDownload: cutDownloadRequired old new
  , audioNormalization: audioNormalizationRequired old new
  , loopbackSpeed: loopbackSpeedRequired old new
  , loop: loopRequired old new
  }

-- | Has the field selected by `field` changed with respect to the old state?
-- | Without an old state nothing is considered changed.
changedBy :: forall a. Eq a => (State -> a) -> Maybe State -> State -> Boolean
changedBy field old new = maybe false (\o -> field o /= field new) old

shiftVideoSyncChanged :: Maybe State -> State -> Boolean
shiftVideoSyncChanged = changedBy \(State s) -> s.shiftVideoSync

reverseLoopChanged :: Maybe State -> State -> Boolean
reverseLoopChanged = changedBy \(State s) -> s.reverseLoop

loopbackSpeedChanged :: Maybe State -> State -> Boolean
loopbackSpeedChanged = changedBy \(State s) -> s.loopbackSpeed

cutDownloadRequired :: Maybe State -> State -> Boolean
cutDownloadRequired old new =
  maybe true (const sourceOrCutChanged) old
  where
  sourceOrCutChanged =
    changedBy (\(State s) -> s.source) old new
      || changedBy (\(State s) -> s.cutVideo) old new
      || shiftVideoSyncChanged old new
      || reverseLoopChanged old new

videoNormalizationRequired :: Maybe State -> State -> Boolean
videoNormalizationRequired old new =
  cutDownloadRequired old new || loopbackSpeedChanged old new

audioNormalizationRequired :: Maybe State -> State -> Boolean
audioNormalizationRequired = videoNormalizationRequired

loopbackSpeedRequired :: Maybe State -> State -> Boolean
loopbackSpeedRequired old new@(State { loopbackSpeed }) =
  videoNormalizationRequired old new && loopbackSpeed /= 1.0

loopRequired :: Maybe State -> State -> Boolean
loopRequired old new@(State { reverseLoop }) =
  videoNormalizationRequired old new && reverseLoop
