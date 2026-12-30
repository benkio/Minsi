-- | "Generate draft subtitles" (#190): asks the service for a draft of the
-- | clip's subtitle rows and fills the table for review. Existing rows are
-- | replaced only after the user confirms, a failure leaves the table as it
-- | was, and the draft never submits a clip request.
module Handlers.Buttons.GenerateDraftButtonHandler (setGenerateDraftButtonHandler) where

import Prelude

import Components.HTMLTableElement (getRows)
import Components.HtmlComponents (HtmlComponents)
import Components.HtmlComponents.Lenses (_subtitleRowTemplate, _subtitleTable)
import Components.HtmlIdAndClasses (generateDraftButtonId)
import Components.HtmlVisualElements (showHiddenElements)
import Contracts.Api (AutoSubDraftResponse)
import Data.Array (null, zipWith)
import Data.Either (either)
import Data.Foldable (for_, sequence_)
import Data.Lens (view)
import Data.Tuple (fst, snd)
import Dom.Window (confirmAction, getDocument)
import Effect (Effect)
import Effect.Aff (Aff, runAff_)
import Endpoints.AutoSub (callAutoSubDraft)
import Endpoints.Timeout (uploadTimeout, withTimeout)
import Endpoints.Upload (callUpload)
import Handlers.Buttons.ApplyButtonHandler (localFileUploadName)
import Handlers.Global.ErrorHandlers (genericErrorHandlerLogic, genericErrorsHandler)
import Handlers.Inputs.ApplyAvailability (refreshApplyAvailability)
import Handlers.Inputs.DraftAvailability (setDraftBusy)
import Handlers.Subtitles.SubtitleConfidence (markRowConfidence)
import Handlers.Subtitles.SubtitleMaxValues (setSubtitleTableMaxValues)
import Handlers.Subtitles.SubtitleRowEnhancements (refreshSubtitleDecorations)
import MinsiErrors (MinsiError(..))
import Model.AutoSubDraft (sortedDraftRows)
import Model.State.State (Source(..), State(..))
import Model.State.StateToHtml (applySubtitlesToHtml)
import Model.State.ValidatedState (getValidatedState)
import Web.DOM.Element (toEventTarget)
import Web.DOM.NonElementParentNode (getElementById)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLTableRowElement as HTR

setGenerateDraftButtonHandler :: Effect Unit
setGenerateDraftButtonHandler = genericErrorsHandler do
  doc <- getDocument
  mButton <- (_ >>= HB.fromElement) <$> getElementById generateDraftButtonId doc
  listener <- eventListener \_ -> genericErrorsHandler do
    for_ mButton \button -> do
      disabled <- HB.disabled button
      unless disabled generateDraft
  for_ mButton (addEventListener E.click listener false <<< toEventTarget <<< HB.toElement)

generateDraft :: Effect Unit
generateDraft = do
  validated <- getValidatedState generateDraftButtonId
  let
    state = fst validated
    components = snd validated
  rows <- getRows (view _subtitleTable components)
  confirmed <- if null rows then pure true else confirmAction replaceMessage
  when confirmed do
    setDraftBusy true
    refreshApplyAvailability
    runAff_ (either failed (filled components state)) (requestDraft state)
  where
  failed e = finish *> genericErrorHandlerLogic e
  filled components state response = finish *> genericErrorsHandler (fillTable components state response)
  finish = setDraftBusy false *> refreshApplyAvailability

replaceMessage :: String
replaceMessage = "Replace the existing subtitle rows with the generated draft?"

-- | A local file is uploaded first when the form asks for it (the service
-- | reads the clip from the upload), exactly like Apply but without
-- | clearing the upload flag, so Apply still uploads under its own name.
requestDraft :: State -> Aff AutoSubDraftResponse
requestDraft state@(State rec) = do
  case rec.source of
    LocalFile file | rec.uploadLocalFile ->
      void $ withTimeout uploadTimeout UploadTimeout (callUpload file (localFileUploadName file rec.filename))
    _ -> pure unit
  callAutoSubDraft state

-- | Replaces the table with the draft (latest start first), flags weak rows
-- | and reveals the result panels so the draft can be reviewed before Apply.
fillTable :: HtmlComponents -> State -> AutoSubDraftResponse -> Effect Unit
fillTable components state@(State rec) response = do
  let
    drafts = sortedDraftRows response.rows
    table = view _subtitleTable components
  applySubtitlesToHtml (_.subtitle <$> drafts) components.htmlInputs
  rows <- getRows table
  sequence_ (zipWith (\row draft -> markRowConfidence draft.confidence (HTR.toElement row)) rows drafts)
  showHiddenElements components.htmlVisualElements rec.reverseLoop
  setSubtitleTableMaxValues state table (view _subtitleRowTemplate components)
  refreshSubtitleDecorations table
