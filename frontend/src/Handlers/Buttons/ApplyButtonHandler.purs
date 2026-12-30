module Handlers.Buttons.ApplyButtonHandler
  ( setApplyButtonHandler
  , applyButtonEventListener
  , revealComputedResultPanels
  , syncApplyResultMediaAndSubtitleCeilings
  , localFileUploadName
  ) where

import Prelude

import Dom.HTMLTitle (setNormalTitle, setWIPTitle)
import Components.FormLock (lockForm, unlockForm)
import Components.HtmlComponents (HtmlComponents, loadComponents)
import Components.HtmlComponents.Lenses (_applyButton, _pageTitle, _resultAudio, _resultVideo, _subtitleRowTemplate, _subtitleTable, _uploadLocalFile, _videoSource)
import Components.HtmlIdAndClasses (applyId, loadingModalId, videoSourceId)
import Components.HtmlVisualElements (showHiddenElements)
import Components.LoadingModal (loadingModalExtraContentRotation)
import Components.Modal (hideModal, showModal)
import Dom.Window (scrollToElement)
import Data.Array (dropWhile)
import Data.Either (either)
import Data.Lens (view)
import Data.Maybe (Maybe(..))
import Data.String.CodeUnits (fromCharArray, toCharArray)
import Data.Tuple (fst, snd)
import Domain.ProcessStatus (ProcessStatus(..))
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay, launchAff_, runAff_)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Endpoints.Compute (callCompute)
import Endpoints.StatusPolling (waitForStatus)
import Endpoints.Timeout (uploadTimeout, withTimeout)
import Endpoints.Upload (callUpload)
import Handlers.Global.ErrorHandlers (genericErrorsHandler, genericErrorHandlerLogic)
import Handlers.Inputs.ApplyAvailability (setApplyBusy)
import Handlers.ResultMedia.MediaSrc (setResultMediaSrc)
import Handlers.Subtitles.SubtitleMaxValues (setSubtitleTableMaxValues)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Model.RenderedResult (recordRenderedResult)
import Model.State.State (Source(..), State(..), isLocalFile)
import Model.State.ValidatedState (getValidatedState)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.File.File (File, name)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLTitleElement (HTMLTitleElement)

setApplyButtonHandler :: Effect Unit
setApplyButtonHandler = genericErrorsHandler $ do
  components <- loadComponents
  let applyButton = view _applyButton components
  applyButtonEvL <- eventListener applyButtonEventListener
  addEventListener E.click applyButtonEvL false (toEventTarget (HB.toElement applyButton))

applyButtonEventListener :: Event -> Effect Unit
applyButtonEventListener _ = genericErrorsHandler $ do
  -- Ctrl/⌘ + Enter reaches here too, so honour the disabled state (no source yet / run in progress).
  disabled <- applyDisabled
  unless disabled applyRun

applyDisabled :: Effect Boolean
applyDisabled = do
  components <- loadComponents
  HB.disabled (view _applyButton components)

applyRun :: Effect Unit
applyRun = genericErrorsHandler $ do
  -- Same shared validation the service runs, so its rejections surface as a standard error here.
  stateComponents <- getValidatedState applyId
  let state = fst stateComponents
  let components = snd stateComponents
  let uploadLocalFileInput = view _uploadLocalFile components
  let pageTitle = view _pageTitle components
  lockForm
  setApplyBusy true
  showModal loadingModalId Nothing
  setWIPTitle pageTitle
  runAff_
    ( either
        ( \e -> setNormalTitle pageTitle
            *> finallyHandlersError
            *> genericErrorHandlerLogic e
        )
        (\_ -> setNormalTitle pageTitle *> genericErrorsHandler (finallyHandlersSuccess components state))
    )
    (applyButtonLogic state uploadLocalFileInput pageTitle)

applyButtonLogic :: State -> HI.HTMLInputElement -> HTMLTitleElement -> Aff Unit
applyButtonLogic state@(State rec) uploadLocalFileInput pageTitle = do
  let
    uploadLocalFile = rec.uploadLocalFile
    filename = rec.filename
    source = rec.source
  when (uploadLocalFile && isLocalFile source)
    ( liftEffect (log "[ApplyButtonHandler] Uploading Local File")
        *> withTimeout uploadTimeout UploadTimeout (uploadLocalFileLogic source filename uploadLocalFileInput)
    )
  liftEffect $ log "[ApplyButtonHandler] Calling Compute"
  void (callCompute state)
  liftEffect $ log "[ApplyButtonHandler] Start Polling"
  waitForStatus filename Succeed (Just (computePollingHandler pageTitle))

computePollingHandler :: HTMLTitleElement -> String -> Int -> Aff Unit
computePollingHandler pageTitle description idx =
  loadingModalExtraContentRotation description idx
    *> liftEffect (setWIPTitle pageTitle)

uploadLocalFileLogic :: Source -> String -> HI.HTMLInputElement -> Aff Unit
uploadLocalFileLogic (LocalFile file) filename uploadLocalFileInput = do
  let fullFileName = localFileUploadName file filename
  liftEffect $ log $ "[ApplyButtonHandler] Upload Local File " <> fullFileName
  void $ callUpload file fullFileName
  liftEffect do
    log "[ApplyButtonHandler] Set uploadLocalFileInput to False"
    HI.setChecked false uploadLocalFileInput
uploadLocalFileLogic x _ _ = liftEffect $ throwMinsiError (InvalidInput "StateSource" ("Expected LocalFile, got " <> show x))

-- | The name a local file is stored under on the service: the output name plus the file's extension.
localFileUploadName :: File -> String -> String
localFileUploadName file filename = filename <> fromCharArray (dropWhile (_ /= '.') (toCharArray (name file)))

-- | Scroll to outputs, attach result URLs, clamp subtitle timings — same fragment as Apply’s `finally` after the loading modal hides.
syncApplyResultMediaAndSubtitleCeilings :: HtmlComponents -> State -> Effect Unit
syncApplyResultMediaAndSubtitleCeilings components state@(State rec) = do
  let
    resultVideo = view _resultVideo components
    resultAudio = view _resultAudio components
    videoSourceElement = view _videoSource components
    subtitleTable = view _subtitleTable components
    subtitleRowTemplate = view _subtitleRowTemplate components
  setResultMediaSrc rec.filename videoSourceElement resultVideo resultAudio
  scrollToElement videoSourceId
  setSubtitleTableMaxValues state subtitleTable subtitleRowTemplate

-- | Drops `d-none` on result/toolbar strips (respecting GIF reverse-loop), then runs `syncApplyResultMediaAndSubtitleCeilings`.
revealComputedResultPanels :: HtmlComponents -> State -> Effect Unit
revealComputedResultPanels components (State rec) = do
  showHiddenElements components.htmlVisualElements rec.reverseLoop

finallyHandlersSuccess :: HtmlComponents -> State -> Effect Unit
finallyHandlersSuccess components state@(State rec) = do
  finallyHandlersError
  recordRenderedResult state
  log "[ApplyButtonHandler] Show elements and set src"
  showHiddenElements components.htmlVisualElements rec.reverseLoop
  log "[ApplyButtonHandler] Scroll to the editor elements"
  syncApplyResultMediaAndSubtitleCeilings components state

finallyHandlersError :: Effect Unit
finallyHandlersError =
  launchAff_ do
    delay (Milliseconds 1000.0)
    liftEffect do
      log "[ApplyButtonHandler] Hide loading modal"
      hideModal loadingModalId
      unlockForm
      setApplyBusy false
