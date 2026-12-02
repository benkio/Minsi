module Handlers.Buttons.CopyTranscriptButtonHandler where

import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_clipboardOutputModalContent, _copyTranscriptButton, _filename)
import Components.HtmlIdAndClasses (clipboardOutputModalId, copyTranscriptButtonId)
import Components.Modal (showModal)
import Conversion.OutputFilename (normalizeOutputFilename)
import Data.Lens (view)
import Data.Maybe (Maybe(..))
import Data.Tuple (fst)
import Effect (Effect)
import Data.Either (either)
import Effect.Aff (Aff, attempt, runAff_)
import Effect.Exception (Error, message)
import Effect.Class (liftEffect)
import Endpoints.Transcript (callTranscript)
import Handlers.Buttons.ClipboardOutputModalCopyClipboardButtonHandler (copyTextToClipboardAff, getClipboardOrThrow)
import Handlers.Global.ErrorHandlers (genericErrorsHandler, genericErrorsHandlerEither)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Model.State.State (State(..))
import Model.State.ValidatedState (getValidatedState)
import Prelude
import Web.DOM.Element (toEventTarget)
import Web.DOM.Node (setTextContent)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLPreElement as HP

setCopyTranscriptButtonHandler :: Effect Unit
setCopyTranscriptButtonHandler = do
  components <- loadComponents
  let copyTranscriptButton = view _copyTranscriptButton components
  evL <- eventListener (copyTranscriptButtonEventListener)
  addEventListener E.click evL false (toEventTarget (HB.toElement copyTranscriptButton))

copyTranscriptButtonEventListener :: Event -> Effect Unit
copyTranscriptButtonEventListener _ = genericErrorsHandler $ do
  stateTuple <- getValidatedState copyTranscriptButtonId
  components <- loadComponents
  let
    copyTranscriptButton = view _copyTranscriptButton components
    requestedFilename = case fst stateTuple of
      State { filename } -> filename
  HB.setDisabled true copyTranscriptButton
  runAff_
    ( \result -> do
        HB.setDisabled false copyTranscriptButton
        genericErrorsHandlerEither result
    )
    (copyTranscriptFromBackendAff requestedFilename)

copyTranscriptFromBackendAff :: String -> Aff Unit
copyTranscriptFromBackendAff requestedFilename = do
  { markdown } <- callTranscript requestedFilename
  currentRawFilename <- liftEffect currentRawOutputFilename
  when (isStaleTranscriptRequestForInput requestedFilename currentRawFilename)
    $ liftEffect
    $ throwMinsiError (InvalidInput "copyTranscriptButton" "Selected transcript changed while copying. Please retry.")
  -- Any clipboard problem is a transcript copy failure; the dialog follows only a successful write.
  clipboardOutcome <- attempt (liftEffect getClipboardOrThrow >>= \cb -> copyTextToClipboardAff cb markdown)
  either
    (\err -> liftEffect $ throwMinsiError (TranscriptCopyFailed (clipboardFailureReason err)))
    pure
    clipboardOutcome
  liftEffect do
    components <- loadComponents
    let clipboardContentEl = view _clipboardOutputModalContent components
    setTextContent markdown (HP.toNode clipboardContentEl)
    showModal clipboardOutputModalId (Just 5000)

-- | Reads only the output filename input, so unrelated invalid fields cannot abort the copy.
currentRawOutputFilename :: Effect String
currentRawOutputFilename = do
  components <- loadComponents
  HI.value (view _filename components)

-- | Stale check against the raw filename input: it is normalised before comparing.
isStaleTranscriptRequestForInput :: String -> String -> Boolean
isStaleTranscriptRequestForInput requestedFilename rawCurrentFilename =
  isStaleTranscriptRequest requestedFilename (normalizeOutputFilename rawCurrentFilename)

isStaleTranscriptRequest :: String -> String -> Boolean
isStaleTranscriptRequest requestedFilename currentFilename = requestedFilename /= currentFilename

-- | The reason shown for a failed copy: the clipboard error's own text.
clipboardFailureReason :: Error -> String
clipboardFailureReason = message
