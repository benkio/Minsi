-- | Spec obligations of specs/minsi-ui.allium (Workbench surface) exercised on
-- | the real page: public/index.html loaded into jsdom, with the handlers'
-- | listener functions invoked directly (no browser, no network, no Bootstrap).
module Test.Handlers.WorkbenchDomSpec where

import Prelude

import Components.FormLock (isFormLocked, lockForm, unlockForm)
import Components.HTMLTableElement (getFirstRow, getRows, getTBody)
import Components.HtmlComponents (setInputSource, HtmlInputs(..), HtmlVisualElements(..), loadComponents, localFileInputSourceValue, youtubeUrlInputSourceValue)
import Components.HtmlComponents.Lenses (_artist, _cutEnd, _cutStart, _filename, _inputSource, _localFile, _loopbackSpeed, _reverseLoop, _shiftVideoSync, _subtitleTable, _title, _uploadLocalFile, _videoSource, _youtubeUrl)
import Components.HtmlIdAndClasses (applyId, applySummaryId, cutRangeSummaryId, autoEndAttribute, clipboardOutputModalContentId, clipboardOutputModalCopyClipboardButtonId, clipboardOutputModalDownloadButtonId, downloadFilenameAttribute, draftRestoredAttribute, explicitEndAttribute, localFileId, minsiLogId, subtitleOverlayBottomId, subtitleOverlayId, subtitleOverlayTopId, subtitleTableId)
import Conversion.Time (formatClock)
import Conversion.OutputFilename (normalizeOutputFilename)
import Data.Either (Either(..), either)
import Data.Lens (view)
import Data.Maybe (Maybe(..), fromMaybe, isJust, maybe)
import Data.Monoid (power)
import Data.Number as Number
import Data.String as Str
import Data.String.Pattern (Pattern(..))
import Data.Time.Duration (Milliseconds(..))
import Data.Tuple (Tuple(..), fst)
import Dom.HTMLDivElement (addClass, hasClass, removeClass)
import Data.Foldable (elem, for_)
import Data.Traversable (traverse, traverse_)
import Data.Array (length, zip)
import Validations.ClipValidation (isValidRange)
import Validations.Number (flooredValueAsNumber)
import Dom.HTMLTableRowElement (getEndInput, getStartInput, getTableCellValue, setTableCellValue)
import Effect (Effect)
import Effect.Aff (delay)
import Effect.Class (liftEffect)
import Effect.Exception (message, name, try)
import Handlers.InputVideo.InputSourceHandler (inputSourceEventListener)
import Handlers.Global.KeyboardHandler (keyboardEventListener, skipSeconds)
import Handlers.Inputs.CutRangeHandler (rangeToNumberListenerEnd)
import Handlers.Inputs.LoopbackSpeedHandler (loopbackSpeedListener)
import Handlers.Inputs.ReverseLoopHandler (reverseLoopListener)
import Handlers.Inputs.ShiftVideoSyncHandler (shiftVideoSyncListener)
import Handlers.Subtitles.SubtitleRangeValidationHandler (validateAllRows)
import Handlers.Subtitles.SortSubtitlesButtonHandler (sortSubtitlesButtonEventListener)
import Handlers.Subtitles.RemoveSubtitleButtonHandler (removeFirstSubtitleRow, restoreRow)
import Handlers.Subtitles.SubtitleRowEnhancements (refreshSubtitleDecorations, setSubtitleRowEnhancementHandlers)
import Handlers.Global.DraftHandler (restoreDraft, saveDraft)
import Handlers.Global.ShareTargetHandler (applySharedLink)
import Handlers.Buttons.StateFileHandlers (setStateFileHandlers)
import Handlers.Buttons.ClipboardOutputModalCopyClipboardButtonHandler (setClipboardOutputModalCopyClipboardButtonHandler)
import Handlers.InputVideo.CutButtonsHandlers (defaultCutEnd, markEndExplicit, replaceDefaultEnd)
import Model.State.StateToHtml (loadCurrentState)
import Handlers.Inputs.ApplyAvailability (refreshApplyAvailability)
import Web.File.FileList as FileList
import Web.HTML.HTMLButtonElement as HB
import Handlers.Subtitles.ShiftSubtitlesHandler (shiftSubtitlesInputId, shiftSubtitlesListener)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLTableElement as HT
import Effect.Ref as Ref
import Web.DOM.Node (nextSibling, setTextContent)
import Web.DOM.Node as Node
import Web.HTML.HTMLTableRowElement as HTR
import Web.HTML.HTMLTableSectionElement as HTS
import Dom.Window (getDocument)
import Web.DOM.HTMLCollection as HC
import Web.DOM.NonElementParentNode (getElementById)
import Web.DOM.ParentNode (children)
import Handlers.Inputs.TextInputValidationHandler (artistChangeListener, outputFilenameChangeListener, titleChangeListener)
import Handlers.ResultMedia.CutButtonsHandlers (setResultCutEndButtonEvL, setResultCutStartButtonEvL)
import Handlers.ResultMedia.MediaSrc (getMediaElement)
import Model.RenderedResult (recordRenderedResult)
import Model.State.State (DurationRange(..), State(..))
import Model.State.ValidatedState (getValidatedState)
import Test.Components.HtmlComponentsSpec (loadIndexHtmlIntoDom)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (fail, shouldEqual)
import Web.DOM.Element (getAttribute, setAttribute, toParentNode)
import Web.Event.Internal.Types (Event)
import Web.HTML.HTMLMediaElement (HTMLMediaElement)
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLSelectElement as HS
import Web.DOM.DOMTokenList as DOMTokenList
import Web.DOM.Element as Element

foreign import setMediaDuration :: HTMLMediaElement -> Number -> Effect Unit
foreign import setMediaCurrentTime :: HTMLMediaElement -> Number -> Effect Unit
foreign import makeEvent :: String -> Effect Event
foreign import makeKeydown :: String -> Effect Event
foreign import subtitleRowCount :: String -> Effect Int
foreign import minsiLogEntryCount :: String -> Effect Int
foreign import clickRemoveButtonOfRow :: String -> Int -> Effect Unit
foreign import clickButtonOfRow :: String -> String -> Int -> Effect Unit
foreign import clickElementById :: String -> Effect Unit
foreign import clearLocalStorage :: Effect Unit
foreign import setPageUrl :: String -> Effect Unit
foreign import pageSearch :: Effect String
foreign import fakeChosenFile :: String -> Effect Unit
foreign import installYoutubeApiStub :: Effect Unit
foreign import removeYoutubeApiStub :: Effect Unit
foreign import installBootstrapToastStub :: Effect Unit
foreign import removeBootstrapToastStub :: Effect Unit
foreign import shownToasts :: Effect (Array ShownToast)
foreign import clickToastAction :: Int -> Effect Unit
foreign import installDownloadSpy :: Effect Unit
foreign import removeDownloadSpy :: Effect Unit
foreign import startedDownloads :: Effect (Array { name :: String, content :: String })
foreign import installClipboardSpy :: Boolean -> Effect Unit
foreign import removeClipboardSpy :: Effect Unit
foreign import clipboardWrites :: Effect (Array String)

-- | A toast recorded by the Bootstrap stand-in: its kind, message, whether it auto-hides and after how many ms.
type ShownToast = { kind :: String, message :: String, autohide :: Boolean, delay :: Number }

-- | Start values of the subtitle rows, top row first.
rowStarts :: Effect (Array (Maybe Number))
rowStarts = rowValues "Start"

-- | One cell's value (e.g. "Start", "End") of each subtitle row, top row first.
rowValues :: String -> Effect (Array (Maybe Number))
rowValues key = do
  c <- loadComponents
  getRows (view _subtitleTable c) >>= traverse (map Number.fromString <<< getTableCellValue key)

-- | Whether the Apply button is enabled once its availability is refreshed.
applyEnabled :: Effect Boolean
applyEnabled = do
  refreshApplyAvailability
  doc <- getDocument
  mButton <- (_ >>= HB.fromElement) <$> getElementById applyId doc
  maybe (pure false) (map not <<< HB.disabled) mButton

-- | Overwrite the start of each row, top row first.
setRowStarts :: Array String -> Effect Unit
setRowStarts starts = do
  c <- loadComponents
  rs <- getRows (view _subtitleTable c)
  traverse_ (\(Tuple row start) -> getStartInput row >>= HI.setValue start) (zip rs starts)

-- | Fresh page with the "upload local file" flag cleared.
freshPage :: Effect Unit
freshPage = do
  loadIndexHtmlIntoDom
  components <- loadComponents
  HI.setChecked false (view _uploadLocalFile components)

uploadFlag :: Effect Boolean
uploadFlag = loadComponents >>= HI.checked <<< view _uploadLocalFile

press :: String -> Effect Unit
press key = makeKeydown key >>= keyboardEventListener

rows :: Effect Int
rows = subtitleRowCount subtitleTableId

loggedErrors :: Effect Int
loggedErrors = minsiLogEntryCount minsiLogId

topRowValue :: String -> Effect (Maybe Number)
topRowValue key = do
  components <- loadComponents
  row <- getFirstRow (view _subtitleTable components)
  Number.fromString <$> getTableCellValue key row

-- | The `data-color` of each line drawn in one half (top/bottom) of the subtitle overlay.
overlayLines :: String -> Effect (Array String)
overlayLines containerId = do
  doc <- getDocument
  getElementById containerId doc >>= case _ of
    Nothing -> pure [ "<container missing>" ]
    Just el -> do
      kids <- children (toParentNode el) >>= HC.toArray
      traverse (\k -> fromMaybe "" <$> getAttribute "data-color" k) kids

overlayHidden :: Effect Boolean
overlayHidden = do
  doc <- getDocument
  getElementById subtitleOverlayId doc >>= case _ of
    Nothing -> pure false
    Just el -> Element.classList el >>= \l -> DOMTokenList.contains l "d-none"

-- | Fill the form with a valid web-source request.
fillValidForm :: String -> Effect Unit
fillValidForm outputName = do
  c <- loadComponents
  HI.setValue "https://www.youtube.com/watch?v=dQw4w9WgXcQ" (view _youtubeUrl c)
  HI.setValue outputName (view _filename c)
  HI.setValue "Pino Scotto" (view _artist c)
  HI.setValue "a title" (view _title c)
  HI.setValue "0" (view _cutStart c)
  HI.setValue "5000" (view _cutEnd c)
  HI.setValue "1" (view _loopbackSpeed c)
  HI.setValue "0" (view _shiftVideoSync c)

spec :: Spec Unit
spec = do
  describe "FormLockedWhileRunning" do
    it "guarantee Workbench.FormLockedWhileRunning: a run locks the form and its end releases it" $ liftEffect do
      freshPage
      isFormLocked >>= (_ `shouldEqual` false)
      lockForm
      isFormLocked >>= (_ `shouldEqual` true)
      unlockForm
      isFormLocked >>= (_ `shouldEqual` false)

    -- obligation: rule-success.AddSubtitleRow
    it "guarantee Workbench.FormLockedWhileRunning: keyboard shortcuts cannot edit the form while it is locked" $ liftEffect do
      freshPage
      lockForm
      press "="
      press "="
      rows >>= (_ `shouldEqual` 0)
      unlockForm
      press "="
      rows >>= (_ `shouldEqual` 1)

  describe "subtitle table shortcuts" do
    -- obligation: rule-success.AddSubtitleRow
    -- obligation: config-default.new_row_start_offset_ms
    -- obligation: config-default.new_row_end_offset_ms
    it "rule-success.AddSubtitleRow: with a top row, a new top row starts 100 ms and ends 201 ms after the result position" $ liftEffect do
      freshPage
      press "="
      rows >>= (_ `shouldEqual` 1)
      press "="
      rows >>= (_ `shouldEqual` 2)
      -- the result position is 0 ms on a fresh page
      topRowValue "Start" >>= (_ `shouldEqual` Just 100.0)
      topRowValue "End" >>= (_ `shouldEqual` Just 201.0)
      loggedErrors >>= (_ `shouldEqual` 0)

    -- obligation: rule-success.RemoveTopSubtitleRow
    it "rule-success.RemoveTopSubtitleRow: '-' removes the top row" $ liftEffect do
      freshPage
      press "="
      press "="
      press "-"
      rows >>= (_ `shouldEqual` 1)

    -- obligation: rule-failure.RemoveTopSubtitleRow.1
    -- obligation: rule-failure.SetTopSubtitleTime.1
    it "rule-failure.RemoveTopSubtitleRow.1: '-', '/' and '\\' on an empty table do nothing and report nothing" $ liftEffect do
      freshPage
      press "-"
      press "/"
      press "\\"
      rows >>= (_ `shouldEqual` 0)
      loggedErrors >>= (_ `shouldEqual` 0)

    -- obligation: rule-success.SetTopSubtitleTime
    it "rule-success.SetTopSubtitleTime: '/' and '\\' set the top row's start and end to the result position" $ liftEffect do
      freshPage
      press "="
      press "="
      press "/"
      topRowValue "Start" >>= (_ `shouldEqual` Just 0.0)
      press "\\"
      topRowValue "End" >>= (_ `shouldEqual` Just 0.0)

    -- obligation: rule-success.SortSubtitleRows
    it "rule-success.SortSubtitleRows: sorting puts the latest start at the top" $ liftEffect do
      freshPage
      press "="
      press "="
      press "="
      setRowStarts [ "100", "900", "500" ]
      c <- loadComponents
      makeEvent "click" >>= sortSubtitlesButtonEventListener (view _subtitleTable c)
      rowStarts >>= (_ `shouldEqual` [ Just 900.0, Just 500.0, Just 100.0 ])

    -- obligation: rule-success.RemoveSubtitleRow
    it "rule-success.RemoveSubtitleRow: a row's remove button removes exactly that row" $ liftEffect do
      freshPage
      press "="
      press "="
      press "="
      setRowStarts [ "100", "900", "500" ]
      clickRemoveButtonOfRow subtitleTableId 1
      rowStarts >>= (_ `shouldEqual` [ Just 100.0, Just 500.0 ])

    -- obligation: config-default.seek_step_ms
    it "config-default.seek_step_ms: the arrow keys seek by 500 ms" $
      skipSeconds `shouldEqual` 0.5

  describe "source selection" do
    -- obligation: rule-success.SourceKindSelected
    it "rule-success.SourceKindSelected: the source select switches between the URL input and the file picker" $ liftEffect do
      freshPage
      c <- loadComponents
      let HtmlInputs { inputSource, youtubeUrl, localFile } = c.htmlInputs
      let hidden el = Element.classList el >>= \cl -> DOMTokenList.contains cl "d-none"
      HS.setValue localFileInputSourceValue inputSource
      makeEvent "change" >>= inputSourceEventListener c.htmlInputs
      hidden (HI.toElement localFile) >>= (_ `shouldEqual` false)
      hidden (HI.toElement youtubeUrl) >>= (_ `shouldEqual` true)
      uploadFlag >>= (_ `shouldEqual` false)
      HS.setValue youtubeUrlInputSourceValue inputSource
      makeEvent "change" >>= inputSourceEventListener c.htmlInputs
      hidden (HI.toElement localFile) >>= (_ `shouldEqual` true)
      hidden (HI.toElement youtubeUrl) >>= (_ `shouldEqual` false)

  describe "UploadFlagTracksExtractionInputs" do
    -- obligation: rule-success.ReverseLoopToggled
    it "rule-success.ReverseLoopToggled: sets the upload flag and hides the subtitles panel while enabled" $ liftEffect do
      freshPage
      c <- loadComponents
      let HtmlVisualElements { playbackPositionResultRow, subtitlesRow } = c.htmlVisualElements
      removeClass "d-none" playbackPositionResultRow
      HI.setChecked true (view _reverseLoop c)
      makeEvent "change" >>= reverseLoopListener
      uploadFlag >>= (_ `shouldEqual` true)
      hasClass "d-none" subtitlesRow >>= (_ `shouldEqual` true)
      HI.setChecked false (view _reverseLoop c)
      makeEvent "change" >>= reverseLoopListener
      hasClass "d-none" subtitlesRow >>= (_ `shouldEqual` false)

    -- obligation: rule-success.ReverseLoopToggled
    it "rule-success.ReverseLoopToggled: the subtitles panel stays hidden while the results are not shown" $ liftEffect do
      freshPage
      c <- loadComponents
      let HtmlVisualElements { playbackPositionResultRow, subtitlesRow } = c.htmlVisualElements
      addClass "d-none" playbackPositionResultRow
      HI.setChecked false (view _reverseLoop c)
      makeEvent "change" >>= reverseLoopListener
      uploadFlag >>= (_ `shouldEqual` true)
      hasClass "d-none" subtitlesRow >>= (_ `shouldEqual` true)

    -- obligation: rule-success.AudioShiftEdited
    it "rule-success.AudioShiftEdited: an audio shift edit sets the upload flag" $ liftEffect do
      freshPage
      c <- loadComponents
      HI.setValue "-250" (view _shiftVideoSync c)
      makeEvent "input" >>= shiftVideoSyncListener (view _shiftVideoSync c) (view _uploadLocalFile c)
      uploadFlag >>= (_ `shouldEqual` true)

    -- obligation: rule-success.PlaybackSpeedEdited
    it "rule-success.PlaybackSpeedEdited: a valid playback speed edit sets the upload flag" $ liftEffect do
      freshPage
      c <- loadComponents
      HI.setValue "2" (view _loopbackSpeed c)
      makeEvent "input" >>= loopbackSpeedListener (view _loopbackSpeed c) (view _uploadLocalFile c)
      uploadFlag >>= (_ `shouldEqual` true)

    -- obligation: rule-success.CutRangeEdited
    it "rule-success.CutRangeEdited: a valid End edit sets the upload flag and is no longer the automatic length" $ liftEffect do
      freshPage
      c <- loadComponents
      let cutEnd = view _cutEnd c
      setAttribute autoEndAttribute "true" (HI.toElement cutEnd)
      HI.setValue "0" (view _cutStart c)
      HI.setValue "4000" cutEnd
      makeEvent "input" >>= rangeToNumberListenerEnd (view _cutStart c) cutEnd (view _uploadLocalFile c)
      uploadFlag >>= (_ `shouldEqual` true)
      (isJust <$> getAttribute autoEndAttribute (HI.toElement cutEnd)) >>= (_ `shouldEqual` false)

    -- obligation: rule-success.CutRangeEdited
    it "rule-success.CutRangeEdited: a typed fractional Start and End are floored in the request and in the recorded result cut" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip"
      c <- loadComponents
      HI.setValue "100.9" (view _cutStart c)
      HI.setValue "1000.5" (view _cutEnd c)
      State r <- fst <$> getValidatedState "test"
      r.cutVideo `shouldEqual` DurationRange { start: Milliseconds 100.0, end: Milliseconds 1000.0 }
      recordRenderedResult (State r)
      HI.setValue "0" (view _cutStart c)
      HI.setValue "50000" (view _cutEnd c)
      media <- getMediaElement c
      -- position 0 of the result maps to the recorded (floored) cut start
      makeEvent "click" >>= setResultCutStartButtonEvL media (view _cutStart c) (view _cutEnd c) (view _uploadLocalFile c)
      HI.value (view _cutStart c) >>= (_ `shouldEqual` "100")

    -- obligation: rule-success.ImportState
    it "rule-success.ImportState: an imported fractional cut is floored in the inputs and in the recorded result cut" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip"
      c <- loadComponents
      State r <- fst <$> getValidatedState "test"
      loadCurrentState (State r { cutVideo = DurationRange { start: Milliseconds 100.7, end: Milliseconds 1000.5 } })
      HI.value (view _cutStart c) >>= (_ `shouldEqual` "100")
      HI.setValue "0" (view _cutStart c)
      HI.setValue "50000" (view _cutEnd c)
      media <- getMediaElement c
      -- position 0 of the result maps to the recorded (floored) cut start
      makeEvent "click" >>= setResultCutStartButtonEvL media (view _cutStart c) (view _cutEnd c) (view _uploadLocalFile c)
      HI.value (view _cutStart c) >>= (_ `shouldEqual` "100")

    -- obligation: rule-success.CutRangeEdited
    it "rule-success.CutRangeEdited: the Apply summary reads the floored cut, so a range valid only through its fractions is not shown" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip"
      c <- loadComponents
      HI.setValue "0.9" (view _cutStart c)
      HI.setValue "100.95" (view _cutEnd c)
      refreshApplyAvailability
      doc <- getDocument
      mSummary <- getElementById applySummaryId doc
      summary <- maybe (pure "<missing>") (\el -> Node.textContent (Element.toNode el)) mSummary
      -- floored the range is 0 .. 100, not more than 100 ms long
      summary `shouldEqual` ""

    -- obligation: rule-success.OutputNameEdited
    it "rule-success.OutputNameEdited: a valid output name edit sets the upload flag" $ liftEffect do
      freshPage
      c <- loadComponents
      HI.setValue "pino_Clip" (view _filename c)
      makeEvent "change" >>= outputFilenameChangeListener
      uploadFlag >>= (_ `shouldEqual` true)

    -- obligation: rule-success.ArtistEdited
    it "rule-success.ArtistEdited: a known artist replaces the output name with its prefix and leaves the upload flag alone" $ liftEffect do
      freshPage
      c <- loadComponents
      HI.setValue "abc_Old" (view _filename c)
      HI.setValue "Pino Scotto" (view _artist c)
      makeEvent "change" >>= artistChangeListener
      HI.value (view _filename c) >>= (_ `shouldEqual` "pino_")
      uploadFlag >>= (_ `shouldEqual` false)

    -- obligation: rule-success.TitleEdited
    it "rule-success.TitleEdited: a title edit does not set the upload flag" $ liftEffect do
      freshPage
      c <- loadComponents
      HI.setValue "A title" (view _title c)
      makeEvent "change" >>= titleChangeListener
      uploadFlag >>= (_ `shouldEqual` false)

  describe "result preview helpers" do
    -- obligation: rule-success.TrimStartFromResult
    it "rule-success.TrimStartFromResult: maps the result position through the rendered cut, not the edited form, and sets the flag" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip"
      c <- loadComponents
      State r <- fst <$> getValidatedState "test"
      recordRenderedResult (State r { cutVideo = DurationRange { start: Milliseconds 10000.0, end: Milliseconds 20000.0 }, loopbackSpeed = 2.0 })
      HI.setValue "0" (view _cutStart c)
      HI.setValue "30000" (view _cutEnd c)
      media <- getMediaElement c
      -- the result preview is at position 0 on a fresh page
      makeEvent "click" >>= setResultCutStartButtonEvL media (view _cutStart c) (view _cutEnd c) (view _uploadLocalFile c)
      HI.value (view _cutStart c) >>= (_ `shouldEqual` "10000")
      uploadFlag >>= (_ `shouldEqual` true)

    -- obligation: rule-success.TrimEndFromResult
    it "rule-success.TrimEndFromResult: a trimmed End equal to the tracked automatic length is kept by a later URL" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip"
      c <- loadComponents
      State r <- fst <$> getValidatedState "test"
      recordRenderedResult (State r { cutVideo = DurationRange { start: Milliseconds 0.0, end: Milliseconds 20000.0 }, loopbackSpeed = 1.0 })
      HI.setValue "0" (view _cutStart c)
      HI.setValue "30000" (view _cutEnd c)
      media <- getMediaElement c
      -- the result is 10 s long and at position 0, so the trim lands on 20000 - 10000
      setMediaDuration media 10.0
      -- the tracked automatic length happens to equal the End the trim lands on
      setAttribute autoEndAttribute "10000" (HI.toElement (view _cutEnd c))
      makeEvent "click" >>= setResultCutEndButtonEvL media (view _cutStart c) (view _cutEnd c) (view _uploadLocalFile c)
      trimmed <- HI.value (view _cutEnd c)
      trimmed `shouldEqual` "10000"
      replaceDefaultEnd 9000.0 (view _cutEnd c)
      HI.value (view _cutEnd c) >>= (_ `shouldEqual` trimmed)
      getAttribute autoEndAttribute (HI.toElement (view _cutEnd c)) >>= (_ `shouldEqual` Nothing)

    -- obligation: rule-success.ImportState
    it "rule-success.ImportState: an imported End equal to the page default is kept by a later URL" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip"
      c <- loadComponents
      State r <- fst <$> getValidatedState "test"
      setAttribute autoEndAttribute defaultCutEnd (HI.toElement (view _cutEnd c))
      loadCurrentState (State r { cutVideo = DurationRange { start: Milliseconds 0.0, end: Milliseconds 100000.0 } })
      HI.value (view _cutEnd c) >>= (_ `shouldEqual` defaultCutEnd)
      replaceDefaultEnd 9000.0 (view _cutEnd c)
      HI.value (view _cutEnd c) >>= (_ `shouldEqual` defaultCutEnd)
      getAttribute autoEndAttribute (HI.toElement (view _cutEnd c)) >>= (_ `shouldEqual` Nothing)

    -- obligation: rule-success.ImportState
    it "rule-success.ImportState: an imported End equal to the tracked automatic length is kept by a later URL" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip"
      c <- loadComponents
      State r <- fst <$> getValidatedState "test"
      setAttribute autoEndAttribute "5000" (HI.toElement (view _cutEnd c))
      loadCurrentState (State r { cutVideo = DurationRange { start: Milliseconds 0.0, end: Milliseconds 5000.0 } })
      replaceDefaultEnd 9000.0 (view _cutEnd c)
      HI.value (view _cutEnd c) >>= (_ `shouldEqual` "5000")

    -- obligation: rule-success.ImportState
    it "rule-success.ImportState: the imported state switches the source, reveals the results (subtitles panel only without reverse loop) and the trim helpers map through the imported cut and speed" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip"
      c <- loadComponents
      State r <- fst <$> getValidatedState "test"
      let HtmlVisualElements { videoRow, subtitlesRow, playbackPositionResultRow } = c.htmlVisualElements
      -- the form is in local-file mode with no results shown before the import
      HS.setValue localFileInputSourceValue (view _inputSource c)
      HI.setValue "" (view _youtubeUrl c)
      for_ [ videoRow, subtitlesRow, playbackPositionResultRow ] (addClass "d-none")
      loadCurrentState (State r { cutVideo = DurationRange { start: Milliseconds 10000.0, end: Milliseconds 20000.0 }, loopbackSpeed = 2.0, reverseLoop = false })
      HS.value (view _inputSource c) >>= (_ `shouldEqual` youtubeUrlInputSourceValue)
      HI.value (view _youtubeUrl c) >>= (_ `shouldEqual` "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
      HI.value (view _localFile c) >>= (_ `shouldEqual` "")
      hasClass "d-none" videoRow >>= (_ `shouldEqual` false)
      hasClass "d-none" playbackPositionResultRow >>= (_ `shouldEqual` false)
      hasClass "d-none" subtitlesRow >>= (_ `shouldEqual` false)
      getAttribute autoEndAttribute (HI.toElement (view _cutEnd c)) >>= (_ `shouldEqual` Nothing)
      -- result_cut and result_playback_speed follow the import: the result at position 0 maps to the imported Start
      HI.setValue "0" (view _cutStart c)
      HI.setValue "30000" (view _cutEnd c)
      media <- getMediaElement c
      makeEvent "click" >>= setResultCutStartButtonEvL media (view _cutStart c) (view _cutEnd c) (view _uploadLocalFile c)
      HI.value (view _cutStart c) >>= (_ `shouldEqual` "10000")
      -- with reverse loop the results are revealed without the subtitles panel
      for_ [ videoRow, subtitlesRow, playbackPositionResultRow ] (addClass "d-none")
      loadCurrentState (State r { reverseLoop = true })
      hasClass "d-none" videoRow >>= (_ `shouldEqual` false)
      hasClass "d-none" subtitlesRow >>= (_ `shouldEqual` true)

  describe "an End set by the user is never automatic" do
    -- obligation: rule-success.CutRangeEdited
    it "rule-success.CutRangeEdited: an End typed by hand as 100000 is kept by a later URL, a fresh page End is replaced" $ liftEffect do
      freshPage
      c <- loadComponents
      let cutEnd = view _cutEnd c
      HI.value cutEnd >>= (_ `shouldEqual` defaultCutEnd)
      replaceDefaultEnd 9000.0 cutEnd
      HI.value cutEnd >>= (_ `shouldEqual` "9000")
      freshPage
      c2 <- loadComponents
      let cutEnd2 = view _cutEnd c2
      HI.setValue defaultCutEnd cutEnd2
      makeEvent "input" >>= rangeToNumberListenerEnd (view _cutStart c2) cutEnd2 (view _uploadLocalFile c2)
      getAttribute explicitEndAttribute (HI.toElement cutEnd2) >>= (_ `shouldEqual` Just "true")
      replaceDefaultEnd 9000.0 cutEnd2
      HI.value cutEnd2 >>= (_ `shouldEqual` defaultCutEnd)

    -- obligation: rule-success.CutPointTakenFromPreview
    it "rule-success.CutPointTakenFromPreview: marking an End explicit keeps it, even equal to the default or the tracked length" $ liftEffect do
      freshPage
      c <- loadComponents
      let cutEnd = view _cutEnd c
      setAttribute autoEndAttribute defaultCutEnd (HI.toElement cutEnd)
      markEndExplicit cutEnd
      getAttribute autoEndAttribute (HI.toElement cutEnd) >>= (_ `shouldEqual` Nothing)
      replaceDefaultEnd 9000.0 cutEnd
      HI.value cutEnd >>= (_ `shouldEqual` defaultCutEnd)

    -- obligation: rule-success.DraftRestored
    it "rule-success.DraftRestored: a draft round-trip keeps a user-set 100000 End but replaces an untouched one" $ liftEffect do
      freshPage
      c <- loadComponents
      let
        cutEnd = view _cutEnd c
        endEl = HI.toElement cutEnd
      -- user-set 100000
      HI.setValue defaultCutEnd cutEnd
      markEndExplicit cutEnd
      saveDraft
      Element.removeAttribute explicitEndAttribute endEl
      restoreDraft
      getAttribute explicitEndAttribute endEl >>= (_ `shouldEqual` Just "true")
      replaceDefaultEnd 9000.0 cutEnd
      HI.value cutEnd >>= (_ `shouldEqual` defaultCutEnd)
      -- untouched fresh-page End
      freshPage
      c2 <- loadComponents
      let
        cutEnd2 = view _cutEnd c2
        endEl2 = HI.toElement cutEnd2
      saveDraft
      restoreDraft
      getAttribute explicitEndAttribute endEl2 >>= (_ `shouldEqual` Nothing)
      getAttribute autoEndAttribute endEl2 >>= (_ `shouldEqual` Just defaultCutEnd)
      replaceDefaultEnd 9000.0 cutEnd2
      HI.value cutEnd2 >>= (_ `shouldEqual` "9000")

  describe "undo of a subtitle row removal" do
    -- obligation: rule-success.UndoSubtitleRowRemoval
    it "rule-success.UndoSubtitleRowRemoval: undo puts the removed row back where it was" $ liftEffect do
      freshPage
      press "="
      press "="
      c <- loadComponents
      let table = view _subtitleTable c
      rowsBefore <- getRows table
      case rowsBefore of
        [ top, second ] -> do
          setTableCellValue "Start" "111" top
          setTableCellValue "Start" "222" second
          tbody <- getTBody table
          next <- nextSibling (HTR.toNode top)
          removeFirstSubtitleRow table
          rows >>= (_ `shouldEqual` 1)
          rowStarts >>= (_ `shouldEqual` [ Just 222.0 ])
          restoreRow (HTR.toNode top) (HTS.toNode tbody) next
          rows >>= (_ `shouldEqual` 2)
          rowStarts >>= (_ `shouldEqual` [ Just 111.0, Just 222.0 ])
          -- undoing twice does not duplicate the row
          restoreRow (HTR.toNode top) (HTS.toNode tbody) next
          rows >>= (_ `shouldEqual` 2)
        other -> fail ("expected two rows, got " <> show (length other))

  describe "saved draft" do
    -- obligation: rule-success.DraftRestored
    it "rule-success.DraftRestored: the saved fields are restored after they were changed" $ liftEffect do
      freshPage
      c <- loadComponents
      HI.setValue "pino_Saved" (view _filename c)
      HI.setValue "Pino Scotto" (view _artist c)
      HI.setValue "a title" (view _title c)
      HI.setValue "1500" (view _cutStart c)
      HI.setValue "4500" (view _cutEnd c)
      HI.setValue "2" (view _loopbackSpeed c)
      HI.setValue "-200" (view _shiftVideoSync c)
      HI.setChecked true (view _reverseLoop c)
      saveDraft
      HI.setValue "other" (view _filename c)
      HI.setValue "" (view _artist c)
      HI.setValue "0" (view _cutStart c)
      HI.setChecked false (view _reverseLoop c)
      restoreDraft
      HI.value (view _filename c) >>= (_ `shouldEqual` "pino_Saved")
      HI.value (view _artist c) >>= (_ `shouldEqual` "Pino Scotto")
      HI.value (view _title c) >>= (_ `shouldEqual` "a title")
      HI.value (view _cutStart c) >>= (_ `shouldEqual` "1500")
      HI.value (view _cutEnd c) >>= (_ `shouldEqual` "4500")
      HI.value (view _loopbackSpeed c) >>= (_ `shouldEqual` "2")
      HI.value (view _shiftVideoSync c) >>= (_ `shouldEqual` "-200")
      HI.checked (view _reverseLoop c) >>= (_ `shouldEqual` true)

  describe "subtitle row clone, undo lock, shift and draft details" do
    -- obligation: rule-success.AddSubtitleRow
    it "rule-success.AddSubtitleRow: a cloned row starts with an empty text" $ liftEffect do
      freshPage
      press "="
      c <- loadComponents
      row <- getFirstRow (view _subtitleTable c)
      setTableCellValue "Content" "hello" row
      press "="
      top <- getFirstRow (view _subtitleTable c)
      getTableCellValue "Content" top >>= (_ `shouldEqual` "")

    -- obligation: rule-failure.UndoSubtitleRowRemoval.1
    it "rule-failure.UndoSubtitleRowRemoval.1: undo does nothing while the form is locked" $ liftEffect do
      freshPage
      press "="
      press "="
      c <- loadComponents
      let table = view _subtitleTable c
      tbody <- getTBody table
      rs <- getRows table
      case rs of
        [ top, _ ] -> do
          next <- nextSibling (HTR.toNode top)
          removeFirstSubtitleRow table
          lockForm
          restoreRow (HTR.toNode top) (HTS.toNode tbody) next
          rows >>= (_ `shouldEqual` 1)
          unlockForm
          restoreRow (HTR.toNode top) (HTS.toNode tbody) next
          rows >>= (_ `shouldEqual` 2)
        other -> fail ("expected two rows, got " <> show (length other))

    -- obligation: rule-success.ShiftSubtitles
    it "rule-success.ShiftSubtitles: the shift is bounded by the current cut length, before any result exists" $ liftEffect do
      freshPage
      press "="
      c <- loadComponents
      HI.setValue "1000" (view _cutStart c)
      HI.setValue "3000" (view _cutEnd c)
      row <- getFirstRow (view _subtitleTable c)
      setTableCellValue "Start" "1000" row
      setTableCellValue "End" "1900" row
      doc <- getDocument
      mInput <- (_ >>= HI.fromElement) <$> getElementById shiftSubtitlesInputId doc
      case mInput of
        Nothing -> fail "shift input missing"
        Just input -> do
          HI.setValue "5000" input
          makeEvent "click" >>= shiftSubtitlesListener
          topRowValue "End" >>= (_ `shouldEqual` Just 2000.0)

    -- obligation: rule-success.ShiftSubtitles
    it "rule-success.ShiftSubtitles: the shift bound uses the floored typed cut (End 1000.5, Start 100.9 gives 900)" $ liftEffect do
      freshPage
      press "="
      c <- loadComponents
      HI.setValue "100.9" (view _cutStart c)
      HI.setValue "1000.5" (view _cutEnd c)
      row <- getFirstRow (view _subtitleTable c)
      setTableCellValue "Start" "100" row
      setTableCellValue "End" "500" row
      doc <- getDocument
      mInput <- (_ >>= HI.fromElement) <$> getElementById shiftSubtitlesInputId doc
      case mInput of
        Nothing -> fail "shift input missing"
        Just input -> do
          HI.setValue "5000" input
          makeEvent "click" >>= shiftSubtitlesListener
          topRowValue "End" >>= (_ `shouldEqual` Just 900.0)

    -- obligation: rule-success.ShiftSubtitles
    it "rule-success.ShiftSubtitles: shifting notifies the table once, not twice per row" $ liftEffect do
      freshPage
      press "="
      press "="
      press "="
      c <- loadComponents
      count <- Ref.new 0
      counter <- eventListener (\_ -> Ref.modify_ (_ + 1) count)
      let table = view _subtitleTable c
      addEventListener E.input counter false (Element.toEventTarget (HT.toElement table))
      addEventListener E.change counter false (Element.toEventTarget (HT.toElement table))
      doc <- getDocument
      mInput <- (_ >>= HI.fromElement) <$> getElementById shiftSubtitlesInputId doc
      for_ mInput \input -> do
        HI.setValue "10" input
        makeEvent "click" >>= shiftSubtitlesListener
      Ref.read count >>= (_ `shouldEqual` 1)

    -- obligation: rule-success.DraftRestored
    it "rule-success.DraftRestored: an automatic End is restored as automatic, a typed End as not" $ liftEffect do
      freshPage
      c <- loadComponents
      let endEl = HI.toElement (view _cutEnd c)
      HI.setValue "4500" (view _cutEnd c)
      setAttribute autoEndAttribute "4500" endEl
      saveDraft
      Element.removeAttribute autoEndAttribute endEl
      restoreDraft
      getAttribute autoEndAttribute endEl >>= (_ `shouldEqual` Just "4500")
      HI.setValue "4600" (view _cutEnd c)
      saveDraft
      Element.removeAttribute autoEndAttribute endEl
      restoreDraft
      getAttribute autoEndAttribute endEl >>= (_ `shouldEqual` Nothing)

    -- obligation: rule-success.DraftRestored
    it "rule-success.DraftRestored: a local-file draft comes back in local-file mode with no file chosen" $ liftEffect do
      freshPage
      c <- loadComponents
      setInputSource localFileInputSourceValue c.htmlInputs
      HI.setValue "local_Saved" (view _filename c)
      saveDraft
      setInputSource youtubeUrlInputSourceValue c.htmlInputs
      HI.setValue "other" (view _filename c)
      restoreDraft
      HI.value (view _filename c) >>= (_ `shouldEqual` "local_Saved")
      HS.value (case c.htmlInputs of HtmlInputs i -> i.inputSource) >>= (_ `shouldEqual` localFileInputSourceValue)
      chosen <- HI.files (case c.htmlInputs of HtmlInputs i -> i.localFile)
      isJust (chosen >>= FileList.item 0) `shouldEqual` false

    -- obligation: rule-success.DraftRestored
    it "rule-success.DraftRestored: a restored local-file draft with a URL has Apply disabled with the choose-file reason" $ liftEffect do
      freshPage
      c <- loadComponents
      setInputSource localFileInputSourceValue c.htmlInputs
      HI.setValue "https://youtu.be/saved" (view _youtubeUrl c)
      saveDraft
      setInputSource youtubeUrlInputSourceValue c.htmlInputs
      refreshApplyAvailability
      restoreDraft
      -- read the DOM as restoreDraft left it: no refresh in between
      doc <- getDocument
      mButton <- (_ >>= HB.fromElement) <$> getElementById applyId doc
      traverse HB.disabled mButton >>= (_ `shouldEqual` Just true)
      mReason <- getElementById applySummaryId doc
      reason <- maybe (pure "<missing>") (\el -> Node.textContent (Element.toNode el)) mReason
      reason `shouldEqual` "Choose the local file again to enable Apply"

  describe "subtitle overlay on the result video" do
    it "follows the row's position and font, and is only drawn for the Video output" $ liftEffect do
      freshPage
      press "="
      c <- loadComponents
      let table = view _subtitleTable c
      row <- getFirstRow table
      setTableCellValue "Content" "hello" row
      setTableCellValue "Position" "Top" row
      setTableCellValue "FontColor" "ArialBlackYellow" row
      HS.setValue "mp4" (view _videoSource c)
      refreshSubtitleDecorations table
      overlayLines subtitleOverlayTopId >>= (_ `shouldEqual` [ "ArialBlackYellow" ])
      overlayLines subtitleOverlayBottomId >>= (_ `shouldEqual` [])
      overlayHidden >>= (_ `shouldEqual` false)
      -- changing the position moves the line, changing the font restyles it
      setTableCellValue "Position" "Bottom" row
      setTableCellValue "FontColor" "ImpactBlack" row
      refreshSubtitleDecorations table
      overlayLines subtitleOverlayTopId >>= (_ `shouldEqual` [])
      overlayLines subtitleOverlayBottomId >>= (_ `shouldEqual` [ "ImpactBlack" ])
      -- GIF has the subtitles burned in and MP3 has no picture: no overlay
      traverse_
        ( \format -> do
            HS.setValue format (view _videoSource c)
            refreshSubtitleDecorations table
            overlayLines subtitleOverlayBottomId >>= (_ `shouldEqual` [])
            overlayHidden >>= (_ `shouldEqual` true)
        )
        [ "gif", "mp3" ]
      -- back to Video: a row outside its time range (and not being edited) is not drawn
      HS.setValue "mp4" (view _videoSource c)
      setTableCellValue "Start" "5000" row
      setTableCellValue "End" "6000" row
      refreshSubtitleDecorations table
      overlayLines subtitleOverlayBottomId >>= (_ `shouldEqual` [])

  describe "form read used by Apply, Copy Transcript and downloads" do
    -- obligation: rule-success.CopyTranscript
    it "rule-success.CopyTranscript: the form read gives the normalised output name Apply publishes under" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip2go"
      State s <- fst <$> getValidatedState "copyTranscriptButton"
      s.filename `shouldEqual` normalizeOutputFilename "pino_Clip2go"
      s.filename `shouldEqual` "pino_Clip2go"

    -- obligation: rule-success.ApplyRejectedInvalidForm
    it "rule-success.ApplyRejectedInvalidForm: reverse loop with a subtitle row is rejected as invalid_input" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip"
      press "="
      c <- loadComponents
      HI.setChecked true (view _reverseLoop c)
      result <- try (getValidatedState "applyButton")
      ( case result of
          Left e -> name e <> ": " <> message e
          Right _ -> "accepted"
      ) `shouldEqual` "InvalidInput: [applyButton] Invalid Input: ReverseLoop and subtitles not supported"

  describe "draft, shared link, undo toast, row times, dialog download and Apply source" do
    -- obligation: rule-entity-creation.DraftRestored.1
    -- obligation: config-default.toast_autohide
    it "rule-entity-creation.DraftRestored.1: restoring a draft shows a non-sticky success toast that hides after 5 s" $ liftEffect do
      freshPage
      c <- loadComponents
      HI.setValue "pino_Saved" (view _filename c)
      saveDraft
      installBootstrapToastStub
      restoreDraft
      toasts <- shownToasts
      removeBootstrapToastStub
      toasts `shouldEqual` [ { kind: "success", message: "Restored your last session", autohide: true, delay: 5000.0 } ]

    -- obligation: rule-failure.DraftRestored.1
    it "rule-failure.DraftRestored.1: with no saved draft the form keeps its values, stays in web-URL mode and shows no toast" $ liftEffect do
      freshPage
      clearLocalStorage
      c <- loadComponents
      HI.setValue "pino_Typed" (view _filename c)
      HI.setValue "1200" (view _cutStart c)
      installBootstrapToastStub
      restoreDraft
      toasts <- shownToasts
      removeBootstrapToastStub
      toasts `shouldEqual` []
      HI.value (view _filename c) >>= (_ `shouldEqual` "pino_Typed")
      HI.value (view _cutStart c) >>= (_ `shouldEqual` "1200")
      HS.value (view _inputSource c) >>= (_ `shouldEqual` youtubeUrlInputSourceValue)

    -- obligation: rule-success.RemoveSubtitleRow
    -- obligation: rule-success.UndoSubtitleRowRemoval
    -- obligation: config-default.undo_toast_autohide
    it "rule-success.RemoveSubtitleRow: removing a row re-validates the table and offers an Undo for 8 s that puts it back" $ liftEffect do
      freshPage
      press "="
      press "="
      setRowStarts [ "100", "900" ]
      c <- loadComponents
      count <- Ref.new 0
      counter <- eventListener (\_ -> Ref.modify_ (_ + 1) count)
      addEventListener E.change counter false (Element.toEventTarget (HT.toElement (view _subtitleTable c)))
      installBootstrapToastStub
      clickRemoveButtonOfRow subtitleTableId 0
      afterRemoval <- rowStarts
      notifiedAfterRemoval <- Ref.read count
      toasts <- shownToasts
      clickToastAction 0
      removeBootstrapToastStub
      afterRemoval `shouldEqual` [ Just 900.0 ]
      notifiedAfterRemoval `shouldEqual` 1
      toasts `shouldEqual` [ { kind: "success", message: "Subtitle row removed", autohide: true, delay: 8000.0 } ]
      rowStarts >>= (_ `shouldEqual` [ Just 100.0, Just 900.0 ])
      Ref.read count >>= (_ `shouldEqual` 2)

    -- obligation: rule-success.SetSubtitleRowTime
    it "rule-success.SetSubtitleRowTime: a row's Set Start and Set End buttons take the result position, for that row only" $ liftEffect do
      freshPage
      setSubtitleRowEnhancementHandlers
      press "="
      press "="
      c <- loadComponents
      rs <- getRows (view _subtitleTable c)
      for_ rs \row -> do
        setTableCellValue "Start" "700" row
        setTableCellValue "End" "900" row
      -- the result position is 0 ms on a fresh page
      clickButtonOfRow subtitleTableId "setSubtitleRowStartButton" 1
      clickButtonOfRow subtitleTableId "setSubtitleRowEndButton" 0
      rowValues "Start" >>= (_ `shouldEqual` [ Just 700.0, Just 0.0 ])
      rowValues "End" >>= (_ `shouldEqual` [ Just 0.0, Just 900.0 ])

    -- obligation: rule-success.SetSubtitleRowTime
    it "rule-success.SetSubtitleRowTime: a result position of 1000.6 ms is written as 1000 into the row's cells" $ liftEffect do
      freshPage
      setSubtitleRowEnhancementHandlers
      press "="
      c <- loadComponents
      media <- getMediaElement c
      setMediaCurrentTime media 1.0006
      clickButtonOfRow subtitleTableId "setSubtitleRowStartButton" 0
      clickButtonOfRow subtitleTableId "setSubtitleRowEndButton" 0
      rowValues "Start" >>= (_ `shouldEqual` [ Just 1000.0 ])
      rowValues "End" >>= (_ `shouldEqual` [ Just 1000.0 ])

    -- obligation: rule-success.SetTopSubtitleTime
    it "rule-success.SetTopSubtitleTime: a result position of 1000.6 ms is written as 1000 by '/' and '\\'" $ liftEffect do
      freshPage
      press "="
      c <- loadComponents
      media <- getMediaElement c
      setMediaCurrentTime media 1.0006
      press "/"
      press "\\"
      topRowValue "Start" >>= (_ `shouldEqual` Just 1000.0)
      topRowValue "End" >>= (_ `shouldEqual` Just 1000.0)

    -- obligation: rule-success.AddSubtitleRow
    it "rule-success.AddSubtitleRow: at a result position of 1000.6 ms the closed row ends at 1000 and the new row spans whole milliseconds" $ liftEffect do
      freshPage
      press "="
      c <- loadComponents
      media <- getMediaElement c
      setMediaCurrentTime media 1.0006
      press "="
      topRowValue "Start" >>= (_ `shouldEqual` Just 1100.0)
      topRowValue "End" >>= (_ `shouldEqual` Just 1201.0)
      closedEnds <- rowValues "End"
      (Just 1000.0 `elem` closedEnds) `shouldEqual` true

    -- obligation: rule-success.SetSubtitleRowTime
    it "rule-success.SetSubtitleRowTime: live validation and the request read the same whole-millisecond times" $ liftEffect do
      freshPage
      fillValidForm "pino_Clip"
      press "="
      c <- loadComponents
      rs <- getRows (view _subtitleTable c)
      for_ rs \row -> do
        -- typed fractions: 100.3 ms apart unfloored, exactly 100 ms once floored (needs more than 100)
        setTableCellValue "Start" "1000.6" row
        setTableCellValue "End" "1100.9" row
      row <- getFirstRow (view _subtitleTable c)
      -- live validation reads whole milliseconds, exactly what the request carries
      start <- getStartInput row >>= flooredValueAsNumber "test"
      end <- getEndInput row >>= flooredValueAsNumber "test"
      Tuple start end `shouldEqual` Tuple 1000.0 1100.0
      isValidRange start end `shouldEqual` false
      -- and live validation runs over those values without reading anything unfloored
      validateAllRows (view _subtitleTable c)
      result <- try (getValidatedState "applyButton")
      (either (const "rejected") (const "accepted") result) `shouldEqual` "rejected"

    -- obligation: rule-success.DownloadTextDialogContent
    it "rule-success.DownloadTextDialogContent: the text dialog's download button saves its content under the dialog's file name" $ liftEffect do
      freshPage
      setStateFileHandlers
      doc <- getDocument
      getElementById clipboardOutputModalContentId doc >>= case _ of
        Nothing -> fail "text dialog content missing"
        Just content -> do
          installDownloadSpy
          setTextContent "{\"filename\":\"pino_Clip\"}" (Element.toNode content)
          setAttribute downloadFilenameAttribute "minsi-state.json" content
          clickElementById clipboardOutputModalDownloadButtonId
          setTextContent "line one" (Element.toNode content)
          setAttribute downloadFilenameAttribute "pino_Clip.md" content
          clickElementById clipboardOutputModalDownloadButtonId
          downloads <- startedDownloads
          removeDownloadSpy
          downloads `shouldEqual`
            [ { name: "minsi-state.json", content: "{\"filename\":\"pino_Clip\"}" }
            , { name: "pino_Clip.md", content: "line one" }
            ]

    -- obligation: derived.ClipForm.has_source
    it "derived.ClipForm.has_source: Apply is enabled only with a non-empty URL in web-URL mode or a chosen file in local-file mode" $ liftEffect do
      freshPage
      c <- loadComponents
      let HtmlInputs { inputSource, youtubeUrl } = c.htmlInputs
      HI.setValue "" youtubeUrl
      applyEnabled >>= (_ `shouldEqual` false)
      HI.setValue "   " youtubeUrl
      applyEnabled >>= (_ `shouldEqual` false)
      HI.setValue "https://youtu.be/abc123" youtubeUrl
      applyEnabled >>= (_ `shouldEqual` true)
      -- a URL does not count in local-file mode
      HS.setValue localFileInputSourceValue inputSource
      applyEnabled >>= (_ `shouldEqual` false)
      fakeChosenFile localFileId
      applyEnabled >>= (_ `shouldEqual` true)
      -- and a chosen file does not count in web-URL mode
      HS.setValue youtubeUrlInputSourceValue inputSource
      HI.setValue "" youtubeUrl
      applyEnabled >>= (_ `shouldEqual` false)

    -- obligation: config-default.default_cut_end_ms
    it "config-default.default_cut_end_ms: End on a fresh page is 100000 ms, the value the handlers treat as the default" $ liftEffect do
      defaultCutEnd `shouldEqual` "100000"
      freshPage
      c <- loadComponents
      HI.value (view _cutEnd c) >>= (_ `shouldEqual` defaultCutEnd)

    -- obligation: rule-success.PageOpenedWithSharedLink
    it "rule-success.PageOpenedWithSharedLink: the shared link replaces the draft's URL and cut, End goes back to automatic and the URL is entered" $ liftEffect do
      freshPage
      c <- loadComponents
      let
        urlInput = view _youtubeUrl c
        cutInputs = [ view _cutStart c, view _cutEnd c ]
      HS.setValue localFileInputSourceValue (view _inputSource c)
      HI.setValue "https://youtu.be/saved" urlInput
      HI.setValue "4500" (view _cutEnd c)
      -- the draft's End was set by the user (not automatic)
      setAttribute explicitEndAttribute "4500" (HI.toElement (view _cutEnd c))
      for_ cutInputs \input -> setAttribute draftRestoredAttribute "https://youtu.be/saved" (HI.toElement input)
      entered <- Ref.new 0
      onChange <- eventListener (\_ -> Ref.modify_ (_ + 1) entered)
      addEventListener E.change onChange false (HI.toEventTarget urlInput)
      setPageUrl "/?title=Funny&text=Funny%20clip%20https%3A%2F%2Fyoutu.be%2Fabc123"
      installYoutubeApiStub
      applySharedLink
      removeYoutubeApiStub
      HS.value (view _inputSource c) >>= (_ `shouldEqual` youtubeUrlInputSourceValue)
      HI.value urlInput >>= (_ `shouldEqual` "https://youtu.be/abc123")
      HI.value (view _cutEnd c) >>= (_ `shouldEqual` defaultCutEnd)
      getAttribute autoEndAttribute (HI.toElement (view _cutEnd c)) >>= (_ `shouldEqual` Just defaultCutEnd)
      getAttribute explicitEndAttribute (HI.toElement (view _cutEnd c)) >>= (_ `shouldEqual` Nothing)
      for_ cutInputs \input -> getAttribute draftRestoredAttribute (HI.toElement input) >>= (_ `shouldEqual` Nothing)
      -- entered like a typed URL (VideoUrlEntered), once the player API is ready
      Ref.read entered >>= (_ `shouldEqual` 1)
      -- a reload does not apply the same link again
      pageSearch >>= (_ `shouldEqual` "")

    -- obligation: rule-success.PageOpenedWithSharedLink
    it "rule-success.PageOpenedWithSharedLink: a draft in local-file mode shows the URL field and hides the file picker, and the cut summary follows the reset End" $ liftEffect do
      freshPage
      c <- loadComponents
      setInputSource localFileInputSourceValue c.htmlInputs
      HI.setValue "1000" (view _cutStart c)
      HI.setValue "4500" (view _cutEnd c)
      setPageUrl "/?url=https%3A%2F%2Fyoutu.be%2Fabc123"
      installYoutubeApiStub
      applySharedLink
      removeYoutubeApiStub
      let hiddenEl el = Element.classList el >>= \l -> DOMTokenList.contains l "d-none"
      hiddenEl (HI.toElement (view _youtubeUrl c)) >>= (_ `shouldEqual` false)
      hiddenEl (HI.toElement (view _localFile c)) >>= (_ `shouldEqual` true)
      doc <- getDocument
      start <- HI.valueAsNumber (view _cutStart c)
      end <- HI.valueAsNumber (view _cutEnd c)
      mSummary <- getElementById cutRangeSummaryId doc
      summary <- maybe (pure "<missing>") (\el -> Node.textContent (Element.toNode el)) mSummary
      summary `shouldEqual` ("Clip length: " <> formatClock (end - start))

    -- obligation: rule-failure.PageOpenedWithSharedLink.1
    it "rule-failure.PageOpenedWithSharedLink.1: without a link in the shared fields the form is left alone" $ liftEffect do
      freshPage
      c <- loadComponents
      let endEl = HI.toElement (view _cutEnd c)
      HI.setValue "https://youtu.be/saved" (view _youtubeUrl c)
      HI.setValue "4500" (view _cutEnd c)
      autoBefore <- getAttribute autoEndAttribute endEl
      setPageUrl "/?title=a%20title&text=just%20words"
      applySharedLink
      HI.value (view _youtubeUrl c) >>= (_ `shouldEqual` "https://youtu.be/saved")
      HI.value (view _cutEnd c) >>= (_ `shouldEqual` "4500")
      getAttribute autoEndAttribute endEl >>= (_ `shouldEqual` autoBefore)

  describe "output name length, top row removal and text dialog copy" do
    -- obligation: rule-success.OutputNameEdited
    it "rule-success.OutputNameEdited: a name over 50 characters raises invalid_input with the length message, whatever its format, and leaves the upload flag alone" $ liftEffect do
      let
        editName name = do
          freshPage
          c <- loadComponents
          HI.setValue name (view _filename c)
          installBootstrapToastStub
          makeEvent "change" >>= outputFilenameChangeListener
          toasts <- shownToasts
          removeBootstrapToastStub
          flag <- uploadFlag
          pure { toasts, flag }
        has text t = Str.contains (Pattern text) t.message
      -- a well-formed prefix_Name of 55 characters
      long <- editName ("pino_" <> power "A" 50)
      map _.kind long.toasts `shouldEqual` [ "error" ]
      map (has "Length must be max 50 chars. Got: 55") long.toasts `shouldEqual` [ true ]
      map (has "Format must be") long.toasts `shouldEqual` [ false ]
      long.flag `shouldEqual` false
      -- a badly formed name of 57 characters still gets the length message
      longBad <- editName ("abcdef_" <> power "a" 50)
      map (has "Length must be max 50 chars. Got: 57") longBad.toasts `shouldEqual` [ true ]
      map (has "Format must be") longBad.toasts `shouldEqual` [ false ]
      longBad.flag `shouldEqual` false
      -- a badly formed name of at most 50 characters gets the Format message
      shortBad <- editName "abc_hello"
      map _.kind shortBad.toasts `shouldEqual` [ "error" ]
      map (has "Format must be: prefix_Name (1-5 lowercase letters, underscore, then capitalized letters/numbers; must not end in 'Gif')") shortBad.toasts `shouldEqual` [ true ]
      map (has "Length must be") shortBad.toasts `shouldEqual` [ false ]
      shortBad.flag `shouldEqual` false

    -- obligation: rule-success.RemoveTopSubtitleRow
    it "rule-success.RemoveTopSubtitleRow: '-' re-validates the table and offers the same 8 s Undo that puts the top row back" $ liftEffect do
      freshPage
      press "="
      press "="
      setRowStarts [ "100", "900" ]
      c <- loadComponents
      count <- Ref.new 0
      counter <- eventListener (\_ -> Ref.modify_ (_ + 1) count)
      addEventListener E.change counter false (Element.toEventTarget (HT.toElement (view _subtitleTable c)))
      installBootstrapToastStub
      press "-"
      afterRemoval <- rowStarts
      notifiedAfterRemoval <- Ref.read count
      toasts <- shownToasts
      clickToastAction 0
      removeBootstrapToastStub
      afterRemoval `shouldEqual` [ Just 900.0 ]
      notifiedAfterRemoval `shouldEqual` 1
      toasts `shouldEqual` [ { kind: "success", message: "Subtitle row removed", autohide: true, delay: 8000.0 } ]
      rowStarts >>= (_ `shouldEqual` [ Just 100.0, Just 900.0 ])
      Ref.read count >>= (_ `shouldEqual` 2)

    -- obligation: rule-success.CopyTextDialogContent
    -- obligation: rule-success.ClipboardWriteSucceeds
    -- obligation: rule-entity-creation.ClipboardWriteSucceeds.1
    it "rule-success.CopyTextDialogContent: the text dialog's Copy to clipboard button writes its content and shows the non-sticky Copied to clipboard toast" do
      liftEffect do
        freshPage
        setClipboardOutputModalCopyClipboardButtonHandler
        doc <- getDocument
        mContent <- getElementById clipboardOutputModalContentId doc
        for_ mContent \content -> setTextContent "line one\nline two" (Element.toNode content)
        installBootstrapToastStub
        installClipboardSpy true
        clickElementById clipboardOutputModalCopyClipboardButtonId
      delay (Milliseconds 20.0)
      writes <- liftEffect clipboardWrites
      toasts <- liftEffect shownToasts
      liftEffect (removeClipboardSpy *> removeBootstrapToastStub)
      writes `shouldEqual` [ "line one\nline two" ]
      toasts `shouldEqual` [ { kind: "success", message: "Copied to clipboard", autohide: true, delay: 5000.0 } ]

    -- obligation: rule-success.ClipboardWriteFails
    it "rule-success.ClipboardWriteFails: a refused copy raises clipboard_unavailable as a critical error with the reason after 'Could not copy to clipboard: '" do
      liftEffect do
        freshPage
        setClipboardOutputModalCopyClipboardButtonHandler
        doc <- getDocument
        mContent <- getElementById clipboardOutputModalContentId doc
        for_ mContent \content -> setTextContent "some text" (Element.toNode content)
        installBootstrapToastStub
        installClipboardSpy false
        clickElementById clipboardOutputModalCopyClipboardButtonId
      delay (Milliseconds 20.0)
      writes <- liftEffect clipboardWrites
      -- the error reaches the user through the critical toast; the MINSI LOG write needs a browser
      -- (it cannot complete in jsdom) and is not asserted here
      toasts <- liftEffect shownToasts
      liftEffect (removeClipboardSpy *> removeBootstrapToastStub)
      writes `shouldEqual` [ "some text" ]
      map _.kind toasts `shouldEqual` [ "critical" ]
      map (Str.contains (Pattern "Could not copy to clipboard: denied") <<< _.message) toasts `shouldEqual` [ true ]
      map (Str.contains (Pattern "Copied to clipboard") <<< _.message) toasts `shouldEqual` [ false ]
