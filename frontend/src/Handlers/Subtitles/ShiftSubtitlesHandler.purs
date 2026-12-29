module Handlers.Subtitles.ShiftSubtitlesHandler
  ( setShiftSubtitlesHandler
  , shiftSubtitlesListener
  , shiftSubtitlesInputId
  ) where

import Prelude

import Components.HTMLTableElement (getRows)
import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_cutEnd, _cutStart, _subtitleTable)
import Conversion.SubtitleShift (shiftRange)
import Data.Foldable (for_)
import Data.Lens (view)
import Data.Number (floor, infinity, isNaN)
import Dom.Events (dispatchBubbling)
import Dom.HTMLTableRowElement (getEndInput, getStartInput)
import Dom.Window (getDocument)
import Effect (Effect)
import Effect.Console (log)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Web.DOM.Element (toEventTarget)
import Web.DOM.NonElementParentNode (getElementById)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLTableElement as HT

shiftSubtitlesButtonId :: String
shiftSubtitlesButtonId = "shiftSubtitlesButton"

shiftSubtitlesInputId :: String
shiftSubtitlesInputId = "shiftSubtitlesInput"

setShiftSubtitlesHandler :: Effect Unit
setShiftSubtitlesHandler = genericErrorsHandler do
  doc <- getDocument
  mButton <- getElementById shiftSubtitlesButtonId doc
  listener <- eventListener shiftSubtitlesListener
  for_ mButton (addEventListener E.click listener false <<< toEventTarget)

shiftSubtitlesListener :: Event -> Effect Unit
shiftSubtitlesListener _ = genericErrorsHandler do
  doc <- getDocument
  mInput <- (_ >>= HI.fromElement) <$> getElementById shiftSubtitlesInputId doc
  for_ mInput \input -> do
    delta <- HI.valueAsNumber input
    -- An empty or non-numeric amount, and 0, change nothing.
    unless (isNaN delta || delta == 0.0) do
      log $ "[ShiftSubtitles] Shifting all rows by " <> show delta <> " ms"
      components <- loadComponents
      let table = view _subtitleTable components
      cutStart <- floor <$> HI.valueAsNumber (view _cutStart components)
      cutEnd <- floor <$> HI.valueAsNumber (view _cutEnd components)
      -- the current cut length bounds the rows; an unreadable cut leaves them unbounded
      let maxMs = if isNaN cutStart || isNaN cutEnd then infinity else cutEnd - cutStart
      rows <- getRows table
      for_ rows \row -> do
        startInput <- getStartInput row
        endInput <- getEndInput row
        start <- HI.valueAsNumber startInput
        end <- HI.valueAsNumber endInput
        unless (isNaN start || isNaN end) do
          let shifted = shiftRange maxMs delta { start, end }
          HI.setValue (show shifted.start) startInput
          HI.setValue (show shifted.end) endInput
      -- Script changes fire no events: one change notifies the overlay, the row validation and the draft.
      dispatchBubbling "change" (toEventTarget (HT.toElement table))
