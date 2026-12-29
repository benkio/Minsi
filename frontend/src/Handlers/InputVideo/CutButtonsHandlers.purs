module Handlers.InputVideo.CutButtonsHandlers where

import Prelude

import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_cutEnd, _cutStart, _uploadLocalFile, _youtubeUrl)
import Components.HtmlIdAndClasses (autoEndAttribute, draftRestoredAttribute, explicitEndAttribute)
import Data.Lens (view)
import Control.Monad.Loops (whileM_)
import Data.Int (floor, toNumber)
import Data.Time.Duration (Milliseconds(..))
import Data.Maybe (Maybe(..), isNothing)
import Effect (Effect)
import Effect.Aff (delay, launchAff_)
import Effect.Class (liftEffect)
import Handlers.Inputs.CutRangeSummary (refreshCutRangeSummary)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Handlers.InputVideo.Foreign (getPlayerCurrentTime, getVideoDuration, isPlayerReady)
import Web.DOM.Element (getAttribute, removeAttribute, setAttribute)
import Web.Event.Internal.Types (Event)
import Web.HTML.HTMLInputElement as HI

setCutStartInputButtonEvL :: Event -> Effect Unit
setCutStartInputButtonEvL _ = genericErrorsHandler $ do
  components <- loadComponents
  let cutStart = view _cutStart components
  currentTimeSeconds <- getPlayerCurrentTime
  let currentTimeMs = currentTimeSeconds * 1000.0
  HI.setValue (show (floor currentTimeMs)) cutStart
  -- the input is set programmatically, so no input event marks the file for upload
  HI.setChecked true (view _uploadLocalFile components)
  refreshCutRangeSummary

setCutEndInputButtonEvL :: Event -> Effect Unit
setCutEndInputButtonEvL _ = genericErrorsHandler $ do
  components <- loadComponents
  let cutEnd = view _cutEnd components
  currentTimeSeconds <- getPlayerCurrentTime
  let currentTimeMs = currentTimeSeconds * 1000.0
  HI.setValue (show (floor currentTimeMs)) cutEnd
  -- an explicitly selected End is never automatic, even if it equals the default or the tracked value
  markEndExplicit cutEnd
  HI.setChecked true (view _uploadLocalFile components)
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
    -- Start and End restored from the saved draft are kept for the video they were saved with (the marker
    -- holds that URL); any other video starts from its own start time and length
    currentUrl <- HI.value (view _youtubeUrl components)
    restoredStartFor <- getAttribute draftRestoredAttribute (HI.toElement cutStart)
    restoredEndFor <- getAttribute draftRestoredAttribute (HI.toElement cutEnd)
    removeAttribute draftRestoredAttribute (HI.toElement cutStart)
    removeAttribute draftRestoredAttribute (HI.toElement cutEnd)
    HI.setMax (show (floor durationMs)) cutStart
    when (restoredStartFor /= Just currentUrl) (HI.setValue (show (floor startTimeMs)) cutStart)
    HI.setMax (show (floor durationMs)) cutEnd
    when (restoredEndFor /= Just currentUrl) (replaceDefaultEnd durationMs cutEnd)
    refreshCutRangeSummary

-- | The End default is arbitrary: use the real video length instead. The value set here is remembered
-- | so it can be replaced when another video is loaded, while a value edited by the user is kept.
replaceDefaultEnd :: Number -> HI.HTMLInputElement -> Effect Unit
replaceDefaultEnd durationMs cutEnd = do
  currentEnd <- HI.value cutEnd
  autoEnd <- getAttribute autoEndAttribute endElement
  explicitEnd <- getAttribute explicitEndAttribute endElement
  when (isNothing explicitEnd && (currentEnd == defaultCutEnd || Just currentEnd == autoEnd)) do
    HI.setValue newEnd cutEnd
    setAttribute autoEndAttribute newEnd endElement
  where
  endElement = HI.toElement cutEnd
  newEnd = show (floor durationMs)

defaultCutEnd :: String
defaultCutEnd = "100000"

-- | An End the user set (typed, dragged, taken from a preview or a result) is never automatic,
-- | whatever its value.
markEndExplicit :: HI.HTMLInputElement -> Effect Unit
markEndExplicit cutEnd = do
  removeAttribute autoEndAttribute (HI.toElement cutEnd)
  setAttribute explicitEndAttribute "true" (HI.toElement cutEnd)
