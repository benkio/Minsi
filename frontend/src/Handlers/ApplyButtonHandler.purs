module Handlers.ApplyButtonHandler
  ( setApplyButtonHandler
  , applyButtonEventListener
  , revealComputedResultPanels
  , syncApplyResultMediaAndSubtitleCeilings
  ) where

import Prelude

import Components.HTMLTitle (setNormalTitle, setWIPTitle)
import Components.HtmlComponents (HtmlComponents, loadComponents)
import Components.HtmlComponents.Lenses (_applyButton, _pageTitle, _resultAudio, _resultVideo, _subtitleRowTemplate, _subtitleTable, _uploadLocalFile, _videoSource)
import Components.HtmlIdAndClasses (loadingModalId, videoSourceId)
import Components.HtmlVisualElements (showHiddenElements)
import Components.LoadingModal (loadingModalExtraContentRotation)
import Components.Modal (hideModal, showModal)
import Components.Window (scrollToElement)
import Data.Array (dropWhile)
import Data.Either (either)
import Data.Lens (view)
import Data.Maybe (Maybe(..), maybe)
import Data.String.CodeUnits (fromCharArray, toCharArray)
import Data.Tuple (fst, snd)
import Domain.ProcessStatus (ProcessStatus(..))
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay, launchAff_, runAff_)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Effect.Ref as Ref
import Effect.Unsafe (unsafePerformEffect)
import Endpoints.Compute (callCompute)
import Endpoints.StatusPolling (PollingResult(..), waitForStatus)
import Endpoints.Upload (callUpload)
import Handlers.ErrorHandlers (genericErrorsHandler, genericErrorHandlerLogic)
import Handlers.ResultMedia.MediaSrc (setResultMediaSrc)
import Handlers.Subtitles.SubtitleMaxValues (setSubtitleTableMaxValues)
import Main.MinsiErrors (MinsiError(..), throwMinsiError)
import Model.State.State (Source(..), State(..), isLocalFile)
import Model.State.StateFromHtml (getCurrentState)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.File.File (name)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLTitleElement (HTMLTitleElement)

-- | Identity of the most recent Apply operation. A stale poll result must not
-- | close the modal or reset the title of a newer computation.
activeApplyRef :: Ref.Ref (Maybe Int)
activeApplyRef = unsafePerformEffect (Ref.new Nothing)

setApplyButtonHandler :: Effect Unit
setApplyButtonHandler = genericErrorsHandler $ do
  components <- loadComponents
  let applyButton = view _applyButton components
  applyButtonEvL <- eventListener applyButtonEventListener
  addEventListener E.click applyButtonEvL false (toEventTarget (HB.toElement applyButton))

applyButtonEventListener :: Event -> Effect Unit
applyButtonEventListener _ = genericErrorsHandler $ do
  opId <- liftEffect do
    current <- Ref.read activeApplyRef
    let next = maybe 1 (_ + 1) current
    Ref.write (Just next) activeApplyRef
    pure next
  stateComponents <- getCurrentState
  let state = fst stateComponents
  let components = snd stateComponents
  let uploadLocalFileInput = view _uploadLocalFile components
  let pageTitle = view _pageTitle components
  let
    uploadWasRequested = case state of
      State { uploadLocalFile: true, source: LocalFile _ } -> true
      _ -> false
  showModal loadingModalId (Just 15240)
  setWIPTitle pageTitle
  runAff_
    ( either
        ( \e -> do
            ownsActive <- liftEffect $ (_ == Just opId) <$> Ref.read activeApplyRef
            when ownsActive $ liftEffect do
              setNormalTitle pageTitle
              genericErrorHandlerLogic e
        )
        ( \result -> case result of
            PollingCancelled -> do
              ownsActive <- liftEffect $ (_ == Just opId) <$> Ref.read activeApplyRef
              when ownsActive $ liftEffect do
                setNormalTitle pageTitle
                log "[ApplyButtonHandler] Computation cancelled; closing loading modal"
                hideModal loadingModalId
                -- The backend removes the uploaded input on cancel, while the
                -- upload checkbox was cleared at upload time. Restore it so the
                -- next Apply uploads the file again instead of computing on a
                -- deleted input.
                when uploadWasRequested do
                  log "[ApplyButtonHandler] Restore upload checkbox after cancellation"
                  HI.setChecked true uploadLocalFileInput
            PollingCompleted -> do
              ownsActive <- liftEffect $ (_ == Just opId) <$> Ref.read activeApplyRef
              when ownsActive $ do
                liftEffect $ setNormalTitle pageTitle
                genericErrorsHandler (finallyHandlersSuccess opId components state)
        )
    )
    (applyButtonLogic state uploadLocalFileInput pageTitle)

applyButtonLogic :: State -> HI.HTMLInputElement -> HTMLTitleElement -> Aff PollingResult
applyButtonLogic state@(State rec) uploadLocalFileInput pageTitle = do
  let
    uploadLocalFile = rec.uploadLocalFile
    filename = rec.filename
    source = rec.source
  uploadOutcome <-
    if uploadLocalFile && isLocalFile source then do
      liftEffect $ log "[ApplyButtonHandler] Uploading Local File"
      uploadLocalFileLogic source filename uploadLocalFileInput
      waitForStatus filename (LocalFileUploaded "") (Just (\_ _ -> liftEffect (setWIPTitle pageTitle)))
    else
      pure PollingCompleted
  case uploadOutcome of
    PollingCancelled -> pure PollingCancelled
    PollingCompleted -> do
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
  let diskFilename = name file
  let
    diskFileExt = fromCharArray $ dropWhile (_ /= '.') (toCharArray diskFilename)
    fullFileName = filename <> diskFileExt
  liftEffect $ log $ "[ApplyButtonHandler] Upload Local File " <> fullFileName
  void $ callUpload file fullFileName
  liftEffect do
    log "[ApplyButtonHandler] Set uploadLocalFileInput to False"
    HI.setChecked false uploadLocalFileInput
uploadLocalFileLogic x _ _ = liftEffect $ throwMinsiError (InvalidInput "StateSource" ("Expected LocalFile, got " <> show x))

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

finallyHandlersSuccess :: Int -> HtmlComponents -> State -> Effect Unit
finallyHandlersSuccess opId components state@(State rec) = do
  finallyHandlersError opId
  log "[ApplyButtonHandler] Show elements and set src"
  showHiddenElements components.htmlVisualElements rec.reverseLoop
  log "[ApplyButtonHandler] Scroll to the editor elements"
  syncApplyResultMediaAndSubtitleCeilings components state

-- | The delayed modal hide must also check ownership: a newer Apply may have
-- | taken over the UI during the one-second delay.
finallyHandlersError :: Int -> Effect Unit
finallyHandlersError opId =
  launchAff_ do
    delay (Milliseconds 1000.0)
    liftEffect do
      ownsActive <- (_ == Just opId) <$> Ref.read activeApplyRef
      when ownsActive do
        log "[ApplyButtonHandler] Hide loading modal"
        hideModal loadingModalId
