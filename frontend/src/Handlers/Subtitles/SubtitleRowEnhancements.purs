module Handlers.Subtitles.SubtitleRowEnhancements
  ( setSubtitleRowEnhancementHandlers
  , refreshSubtitleDecorations
  ) where

import Prelude

import Components.HTMLTableElement (getRows)
import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_subtitleTable)
import Control.Monad.Maybe.Trans (MaybeT(..), runMaybeT)
import Control.Monad.Trans.Class (lift)
import Data.Foldable (for_, traverse_)
import Data.Lens (view)
import Data.Maybe (Maybe(..))
import Data.String.CodePoints (length)
import Dom.HTMLTableRowElement (getEndInput, getStartInput)
import Effect (Effect)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Handlers.ResultMedia.MediaSrc (getMediaElement)
import Handlers.Subtitles.RemoveSubtitleButtonHandler (findTrAncestor)
import Model.State.SubtitleConstraints (maxSubtitleCharsPerLine)
import Web.DOM.DOMTokenList as DTL
import Web.DOM.Element (Element, classList, toEventTarget, toNode, toParentNode)
import Web.DOM.Node (setTextContent)
import Web.DOM.ParentNode (QuerySelector(..), querySelector)
import Web.Event.Event (target)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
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
-- | the per-row "set to current position" buttons, and the live counter/preview refresh on edits.
setSubtitleRowEnhancementHandlers :: Effect Unit
setSubtitleRowEnhancementHandlers = genericErrorsHandler $ do
  components <- loadComponents
  let
    table = view _subtitleTable components
    tableTarget = toEventTarget (HT.toElement table)
  clickEvL <- eventListener (rowButtonListener table)
  refreshEvL <- eventListener (\_ -> refreshSubtitleDecorations table)
  addEventListener E.click clickEvL false tableTarget
  addEventListener E.input refreshEvL false tableTarget
  addEventListener E.change refreshEvL false tableTarget
  refreshSubtitleDecorations table

-- | Mirrors each row's text into its live counter (`n/30`) and its preview.
refreshSubtitleDecorations :: HT.HTMLTableElement -> Effect Unit
refreshSubtitleDecorations table = getRows table >>= traverse_ refreshRow

refreshRow :: HTR.HTMLTableRowElement -> Effect Unit
refreshRow row = do
  let parent = toParentNode (HTR.toElement row)
  mArea <- (_ >>= HTA.fromElement) <$> querySelector (QuerySelector "textarea") parent
  for_ mArea \area -> do
    text <- HTA.value area
    let count = length text
    mCounter <- querySelector (QuerySelector ".subtitle-char-counter") parent
    for_ mCounter \counter -> do
      setTextContent (show count <> "/" <> show maxSubtitleCharsPerLine) (toNode counter)
      toggleClass (count >= maxSubtitleCharsPerLine) "text-danger" counter
      toggleClass (count < maxSubtitleCharsPerLine) "text-muted" counter
    mPreview <- querySelector (QuerySelector ".subtitle-preview-text") parent
    for_ mPreview (setTextContent text <<< toNode)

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
      seconds <- currentTime media
      -- same value the header Start/End buttons write
      input <- if isStart then getStartInput row else getEndInput row
      setValue (show (seconds * 1000.0)) input
