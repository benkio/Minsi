module Handlers.Subtitles.ShiftSubtitlesHandler
  ( setShiftSubtitlesHandler
  ) where

import Prelude

import Components.HTMLTableElement (getRows)
import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_subtitleTable)
import Conversion.SubtitleShift (shiftRange)
import Data.Foldable (for_, traverse_)
import Data.Lens (view)
import Data.Maybe (Maybe, fromMaybe)
import Data.Number (fromString, infinity, isNaN)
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
      rows <- getRows (view _subtitleTable components)
      for_ rows \row -> do
        startInput <- getStartInput row
        endInput <- getEndInput row
        start <- HI.valueAsNumber startInput
        end <- HI.valueAsNumber endInput
        maxMs <- maxOf endInput
        unless (isNaN start || isNaN end) do
          let shifted = shiftRange maxMs delta { start, end }
          HI.setValue (show shifted.start) startInput
          HI.setValue (show shifted.end) endInput
          -- Script changes fire no events: notify the overlay and the row validation.
          traverse_ (dispatchBubbling "input" <<< HI.toEventTarget) [ startInput, endInput ]

-- | The clip length, set as the inputs' `max` once a result exists; unbounded before that.
maxOf :: HI.HTMLInputElement -> Effect Number
maxOf input = do
  raw <- HI.max input
  pure (fromMaybe infinity (fromString raw :: Maybe Number))
