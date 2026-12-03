module Model.RenderedResult (recordRenderedResult, getRenderedResult) where

import Prelude

import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Effect (Effect)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Effect.Unsafe (unsafePerformEffect)
import Model.ResultTrim (RenderedResult)
import Model.State.State (DurationRange(..), State(..))

-- | `result_cut` and `result_playback_speed` of the UI spec: what the displayed result was rendered with.
renderedResultRef :: Ref (Maybe RenderedResult)
renderedResultRef = unsafePerformEffect (Ref.new Nothing)

-- | Called on Apply success and on import, with the state the result is considered rendered from.
recordRenderedResult :: State -> Effect Unit
recordRenderedResult (State s) =
  let
    DurationRange { start: Milliseconds startMs, end: Milliseconds endMs } = s.cutVideo
  in
    Ref.write (Just { cutStartMs: startMs, cutEndMs: endMs, playbackSpeed: s.loopbackSpeed }) renderedResultRef

getRenderedResult :: Effect (Maybe RenderedResult)
getRenderedResult = Ref.read renderedResultRef
