module Handlers.InputVideo.CutButtonsHandlers where

import Prelude

import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_cutEnd, _cutStart)
import Data.Lens (view)
import Control.Monad.Loops (whileM_)
import Data.Int (floor, toNumber)
import Data.Time.Duration (Milliseconds(..))
import Effect (Effect)
import Effect.Aff (delay, launchAff_)
import Effect.Class (liftEffect)
import Handlers.Inputs.CutRangeSummary (refreshCutRangeSummary)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Handlers.InputVideo.Foreign (getPlayerCurrentTime, getVideoDuration, isPlayerReady)
import Web.Event.Internal.Types (Event)
import Web.HTML.HTMLInputElement as HI

setCutStartInputButtonEvL :: Event -> Effect Unit
setCutStartInputButtonEvL _ = genericErrorsHandler $ do
  components <- loadComponents
  let cutStart = view _cutStart components
  currentTimeSeconds <- getPlayerCurrentTime
  let currentTimeMs = currentTimeSeconds * 1000.0
  HI.setValue (show (floor currentTimeMs)) cutStart
  refreshCutRangeSummary

setCutEndInputButtonEvL :: Event -> Effect Unit
setCutEndInputButtonEvL _ = genericErrorsHandler $ do
  components <- loadComponents
  let cutEnd = view _cutEnd components
  currentTimeSeconds <- getPlayerCurrentTime
  let currentTimeMs = currentTimeSeconds * 1000.0
  HI.setValue (show (floor currentTimeMs)) cutEnd
  refreshCutRangeSummary

initializeCutInputs :: Int -> Effect Unit
initializeCutInputs startTime = launchAff_ $ do
  components <- liftEffect loadComponents
  whileM_ (liftEffect (not <$> isPlayerReady)) (delay (Milliseconds 500.0))
  durationSeconds <- liftEffect getVideoDuration
  liftEffect $ setCutInputValues components durationSeconds
  where
  setCutInputValues components durationSeconds = do
    let
      cutStart = view _cutStart components
      cutEnd = view _cutEnd components
      durationMs = durationSeconds * 1000.0
      startTimeMs = toNumber startTime * 1000.0
    HI.setMax (show (floor durationMs)) cutStart
    HI.setValue (show (floor startTimeMs)) cutStart
    HI.setMax (show (floor durationMs)) cutEnd
    replaceDefaultEnd durationMs cutEnd
    refreshCutRangeSummary

-- | The 100000 ms placeholder default is arbitrary: use the real video length instead.
replaceDefaultEnd :: Number -> HI.HTMLInputElement -> Effect Unit
replaceDefaultEnd durationMs cutEnd = do
  currentEnd <- HI.value cutEnd
  when (currentEnd == defaultCutEnd) $ HI.setValue (show (floor durationMs)) cutEnd

defaultCutEnd :: String
defaultCutEnd = "100000"
