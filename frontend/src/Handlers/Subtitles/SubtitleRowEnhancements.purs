module Handlers.Subtitles.SubtitleRowEnhancements
  ( setSubtitleRowEnhancementHandlers
  , refreshSubtitleDecorations
  ) where

import Prelude

import Components.HTMLTableElement (getRows)
import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_resultVideo, _subtitleTable, _videoSource)
import Components.HtmlIdAndClasses (subtitleOverlayBottomId, subtitleOverlayId, subtitleOverlayTopId)
import Control.Monad.Maybe.Trans (MaybeT(..), runMaybeT)
import Control.Monad.Trans.Class (lift)
import Data.Foldable (for_, traverse_)
import Data.Lens (view)
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.Array (catMaybes)
import Data.Array as Array
import Data.Number as Number
import Data.String.CodeUnits (length)
import Data.Traversable (traverse)
import Data.Tuple (Tuple(..))
import Dom.HTMLMediaElement (currentPositionMs)
import Dom.HTMLTableRowElement (getEndInput, getStartInput, getTableCellValue)
import Dom.Window (getDocument)
import Effect (Effect)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Handlers.ResultMedia.MediaSrc (getMediaElement)
import Handlers.Subtitles.RemoveSubtitleButtonHandler (findTrAncestor)
import Model.State.SubtitleConstraints (maxSubtitleCharsPerLine)
import Web.DOM.DOMTokenList as DTL
import Web.DOM.Document (createElement)
import Web.DOM.Element (Element, classList, setAttribute, toEventTarget, toNode, toParentNode)
import Web.DOM.Node (appendChild, contains, setTextContent)
import Web.DOM.NonElementParentNode (getElementById)
import Web.DOM.ParentNode (QuerySelector(..), querySelector)
import Web.Event.Event (EventType(..), target)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML (window)
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLDocument (activeElement)
import Web.HTML.HTMLDocument as HD
import Web.HTML.HTMLElement as HE
import Web.HTML.HTMLSelectElement as HS
import Web.HTML.HTMLVideoElement as HV
import Web.HTML.Window (document)
import Web.HTML.HTMLInputElement (setValue)
import Web.HTML.HTMLMediaElement (currentTime)
import Web.HTML.HTMLTableElement as HT
import Web.HTML.HTMLTableRowElement as HTR
import Web.HTML.HTMLTextAreaElement as HTA

startButtonClass :: String
startButtonClass = "setSubtitleRowStartButton"

endButtonClass :: String
endButtonClass = "setSubtitleRowEndButton"

-- | One delegated set of listeners on the table, so rows added later (clone, import) need no wiring:
-- | the per-row "set to current position" buttons, and the live counter/overlay refresh on edits.
-- | The overlay also follows the result video (time, seeking) and the output format select.
setSubtitleRowEnhancementHandlers :: Effect Unit
setSubtitleRowEnhancementHandlers = genericErrorsHandler $ do
  components <- loadComponents
  let
    table = view _subtitleTable components
    tableTarget = toEventTarget (HT.toElement table)
    videoTarget = toEventTarget (HV.toElement (view _resultVideo components))
    formatTarget = toEventTarget (HS.toElement (view _videoSource components))
  clickEvL <- eventListener (rowButtonListener table)
  refreshEvL <- eventListener (\_ -> refreshSubtitleDecorations table)
  addEventListener E.click clickEvL false tableTarget
  addEventListener E.input refreshEvL false tableTarget
  addEventListener E.change refreshEvL false tableTarget
  addEventListener (EventType "focusin") refreshEvL false tableTarget
  addEventListener (EventType "focusout") refreshEvL false tableTarget
  for_ [ "timeupdate", "seeked", "loadedmetadata" ] \name ->
    addEventListener (EventType name) refreshEvL false videoTarget
  addEventListener E.change refreshEvL false formatTarget
  refreshSubtitleDecorations table

-- | Mirrors each row's text into its live counter (`n/30`) and redraws the overlay on the result video.
refreshSubtitleDecorations :: HT.HTMLTableElement -> Effect Unit
refreshSubtitleDecorations table = do
  rows <- getRows table
  traverse_ refreshCounter rows
  refreshOverlay rows

refreshCounter :: HTR.HTMLTableRowElement -> Effect Unit
refreshCounter row = do
  let parent = toParentNode (HTR.toElement row)
  mArea <- (_ >>= HTA.fromElement) <$> querySelector (QuerySelector "textarea") parent
  for_ mArea \area -> do
    text <- HTA.value area
    -- maxlength counts UTF-16 code units, so the counter does too
    let count = length text
    mCounter <- querySelector (QuerySelector ".subtitle-char-counter") parent
    for_ mCounter \counter -> do
      setTextContent (show count <> "/" <> show maxSubtitleCharsPerLine) (toNode counter)
      toggleClass (count >= maxSubtitleCharsPerLine) "text-danger" counter
      toggleClass (count < maxSubtitleCharsPerLine) "text-muted" counter

-- | The subtitles drawn over the result video, only while the output format is Video (not GIF, where the
-- | subtitles are already burned in, nor MP3). A row is shown while the playback position is inside its
-- | range, or while it is being edited, so there is always feedback for the row at hand.
refreshOverlay :: Array HTR.HTMLTableRowElement -> Effect Unit
refreshOverlay rows = do
  components <- loadComponents
  doc <- getDocument
  mOverlay <- getElementById subtitleOverlayId doc
  mTop <- getElementById subtitleOverlayTopId doc
  mBottom <- getElementById subtitleOverlayBottomId doc
  format <- HS.value (view _videoSource components)
  case mOverlay, mTop, mBottom of
    Just overlay, Just top, Just bottom -> do
      setTextContent "" (toNode top)
      setTextContent "" (toNode bottom)
      shown <-
        if format /= "mp4" then pure 0
        else do
          seconds <- currentTime (HV.toHTMLMediaElement (view _resultVideo components))
          focused <- focusedElement
          lines <- traverse (rowLine (seconds * 1000.0) focused) rows
          let visible = catMaybes lines
          for_ visible \(Tuple position line) ->
            appendChild (toNode line) (toNode (if position == "Top" then top else bottom))
          pure (length' visible)
      toggleClass (shown == 0) "d-none" overlay
    _, _, _ -> pure unit
  where
  length' = Array.length

focusedElement :: Effect (Maybe Element)
focusedElement = do
  w <- window
  d <- document w
  map HE.toElement <$> activeElement d

-- | The overlay line of one row (with its Top/Bottom position), or Nothing when the row is not shown.
rowLine :: Number -> Maybe Element -> HTR.HTMLTableRowElement -> Effect (Maybe (Tuple String Element))
rowLine positionMs focused row = do
  text <- getTableCellValue "Content" row
  start <- Number.fromString <$> getTableCellValue "Start" row
  end <- Number.fromString <$> getTableCellValue "End" row
  editing <- maybe (pure false) (\el -> contains (HTR.toNode row) (toNode el)) focused
  let inRange = fromMaybe false ((\st en -> positionMs >= st && positionMs <= en) <$> start <*> end)
  if text == "" || not (inRange || editing) then pure Nothing
  else do
    color <- getTableCellValue "FontColor" row
    size <- getTableCellValue "Size" row
    position <- getTableCellValue "Position" row
    w <- window
    d <- document w
    line <- createElement "div" (HD.toDocument d)
    setAttribute "class" "subtitle-overlay-line" line
    setAttribute "data-color" color line
    setAttribute "data-size" size line
    setTextContent text (toNode line)
    pure (Just (Tuple position line))

toggleClass :: Boolean -> String -> Element -> Effect Unit
toggleClass on name el = do
  list <- classList el
  if on then DTL.add list name else DTL.remove list name

rowButtonListener :: HT.HTMLTableElement -> Event -> Effect Unit
rowButtonListener _ ev = genericErrorsHandler $ void $ runMaybeT do
  button <- MaybeT $ pure $ target ev >>= HB.fromEventTarget
  classes <- lift $ classList (HB.toElement button)
  isStart <- lift $ DTL.contains classes startButtonClass
  isEnd <- lift $ DTL.contains classes endButtonClass
  when (isStart || isEnd) do
    row <- findTrAncestor (toNode (HB.toElement button))
    lift do
      components <- loadComponents
      media <- getMediaElement components
      positionMs <- currentPositionMs media
      -- same value the header Start/End buttons write
      input <- if isStart then getStartInput row else getEndInput row
      setValue (show positionMs) input
