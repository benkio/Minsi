module Handlers.Inputs.ApplyAvailability
  ( refreshApplyAvailability
  , setApplyAvailabilityHandlers
  , setApplyBusy
  ) where

import Prelude

import Components.FormLock (isFormLocked)
import Components.HtmlComponents (localFileInputSourceValue)
import Components.HtmlIdAndClasses (applyId, applySummaryId, cutEndId, cutStartId, inputSourceId, localFileId, videoSourceId, youtubeUrlId)
import Data.Foldable (for_, traverse_)
import Data.Int (floor)
import Data.Number (isNaN)
import Data.Number as Number
import Data.Maybe (fromMaybe, isJust, maybe)
import Data.String (toUpper, trim)
import Data.Tuple (Tuple(..))
import Dom.Window (getDocument)
import Effect (Effect)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Handlers.Inputs.DraftAvailability (refreshDraftControl)
import Validations.ClipValidation (isValidRange)
import Web.DOM.Element (removeAttribute, setAttribute, toEventTarget, toNode)
import Web.DOM.Node (setTextContent)
import Web.DOM.NonElementParentNode (NonElementParentNode, getElementById)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.File.FileList (item)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLSelectElement as HS

applyLabel :: String
applyLabel = "Apply"

processingLabel :: String
processingLabel = "Processing…"

noSourceHint :: String
noSourceHint = "Enter a video URL or choose a local file first"

-- | Why Apply is disabled, shown under the button. In local-file mode the file is never
-- | restored (after an import or a reload), so the user has to pick it again.
disabledReason :: Boolean -> String
disabledReason localMode =
  if localMode then "Choose the local file again to enable Apply"
  else "Enter a video URL to enable Apply"

-- | Apply is only usable once there is a source to cut: a non-empty video URL, or a chosen
-- | local file. It also shows what Apply will produce, e.g. `Clip 0:12 → 0:19 · MP4`.
-- | While a run is in progress the button belongs to `setApplyBusy`, so this leaves it alone.
refreshApplyAvailability :: Effect Unit
refreshApplyAvailability = do
  doc <- getDocument
  hasSource <- sourceAvailable doc
  refreshDraftControl hasSource
  locked <- isFormLocked
  unless locked do
    mButton <- (_ >>= HB.fromElement) <$> getElementById applyId doc
    for_ mButton \button -> do
      HB.setDisabled (not hasSource) button
      if hasSource then removeAttribute "title" (HB.toElement button)
      else setAttribute "title" noSourceHint (HB.toElement button)
    localMode <- isLocalFileMode doc
    summary <- if hasSource then summaryText doc else pure (disabledReason localMode)
    setText applySummaryId summary doc

-- | Shows the inline "Processing…" state for the run, and restores the button afterwards.
setApplyBusy :: Boolean -> Effect Unit
setApplyBusy busy = do
  doc <- getDocument
  mButton <- (_ >>= HB.fromElement) <$> getElementById applyId doc
  for_ mButton \button -> do
    let element = HB.toElement button
    HB.setDisabled busy button
    setTextContent (if busy then processingLabel else applyLabel) (toNode element)
    if busy then setAttribute "aria-busy" "true" element else removeAttribute "aria-busy" element
  sourceAvailable doc >>= refreshDraftControl
  unless busy refreshApplyAvailability

sourceAvailable :: NonElementParentNode -> Effect Boolean
sourceAvailable doc = do
  localMode <- isLocalFileMode doc
  if localMode then localFileChosen doc else urlEntered doc

isLocalFileMode :: NonElementParentNode -> Effect Boolean
isLocalFileMode doc = do
  mSelect <- (_ >>= HS.fromElement) <$> getElementById inputSourceId doc
  maybe (pure false) (\select -> (_ == localFileInputSourceValue) <$> HS.value select) mSelect

urlEntered :: NonElementParentNode -> Effect Boolean
urlEntered doc = do
  mInput <- (_ >>= HI.fromElement) <$> getElementById youtubeUrlId doc
  maybe (pure false) (\input -> (_ /= "") <<< trim <$> HI.value input) mInput

localFileChosen :: NonElementParentNode -> Effect Boolean
localFileChosen doc = do
  mInput <- (_ >>= HI.fromElement) <$> getElementById localFileId doc
  maybe (pure false) (\input -> maybe false (isJust <<< item 0) <$> HI.files input) mInput

summaryText :: NonElementParentNode -> Effect String
summaryText doc = do
  mStart <- (_ >>= HI.fromElement) <$> getElementById cutStartId doc
  mEnd <- (_ >>= HI.fromElement) <$> getElementById cutEndId doc
  mFormat <- (_ >>= HS.fromElement) <$> getElementById videoSourceId doc
  fromMaybe (pure "") (clipSummary <$> mStart <*> mEnd <*> mFormat)

clipSummary :: HI.HTMLInputElement -> HI.HTMLInputElement -> HS.HTMLSelectElement -> Effect String
clipSummary startInput endInput formatSelect = do
  start <- Number.floor <$> HI.valueAsNumber startInput
  end <- Number.floor <$> HI.valueAsNumber endInput
  format <- HS.value formatSelect
  pure
    if isNaN start || isNaN end || not (isValidRange start end) then ""
    else "Clip " <> shortClock start <> " → " <> shortClock end <> " · " <> toUpper format

-- | `m:ss` (the form's millisecond inputs have the exact value).
shortClock :: Number -> String
shortClock ms =
  let
    totalSeconds = floor (ms / 1000.0)
    minutes = totalSeconds / 60
    seconds = totalSeconds `mod` 60
  in
    show minutes <> ":" <> (if seconds < 10 then "0" else "") <> show seconds

setText :: String -> String -> NonElementParentNode -> Effect Unit
setText id text doc = getElementById id doc >>= traverse_ (setTextContent text <<< toNode)

setApplyAvailabilityHandlers :: Effect Unit
setApplyAvailabilityHandlers = genericErrorsHandler $ do
  doc <- getDocument
  listener <- eventListener (\_ -> refreshApplyAvailability)
  for_
    [ Tuple E.input youtubeUrlId
    , Tuple E.change inputSourceId
    , Tuple E.change localFileId
    , Tuple E.change videoSourceId
    ]
    \(Tuple eventType id) ->
      getElementById id doc >>= traverse_ (addEventListener eventType listener false <<< toEventTarget)
  refreshApplyAvailability
