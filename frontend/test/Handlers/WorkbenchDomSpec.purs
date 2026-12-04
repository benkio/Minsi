-- | Spec obligations of specs/minsi-ui.allium (Workbench surface) exercised on
-- | the real page: public/index.html loaded into jsdom, with the handlers'
-- | listener functions invoked directly (no browser, no network, no Bootstrap).
module Test.Handlers.WorkbenchDomSpec where

import Prelude

import Components.FormLock (isFormLocked, lockForm, unlockForm)
import Components.HTMLTableElement (getFirstRow, getRows)
import Components.HtmlComponents (HtmlInputs(..), HtmlVisualElements(..), loadComponents, localFileInputSourceValue, youtubeUrlInputSourceValue)
import Components.HtmlComponents.Lenses (_artist, _cutEnd, _cutStart, _filename, _loopbackSpeed, _reverseLoop, _shiftVideoSync, _subtitleTable, _title, _uploadLocalFile, _videoSource, _youtubeUrl)
import Components.HtmlIdAndClasses (autoEndAttribute, minsiLogId, subtitleOverlayBottomId, subtitleOverlayId, subtitleOverlayTopId, subtitleTableId)
import Conversion.OutputFilename (normalizeOutputFilename)
import Data.Either (Either(..))
import Data.Lens (view)
import Data.Maybe (Maybe(..), fromMaybe, isJust)
import Data.Number as Number
import Data.Time.Duration (Milliseconds(..))
import Data.Tuple (Tuple(..), fst)
import Dom.HTMLDivElement (addClass, hasClass, removeClass)
import Data.Traversable (traverse, traverse_)
import Data.Array (length, zip)
import Dom.HTMLTableRowElement (getStartInput, getTableCellValue, setTableCellValue)
import Effect (Effect)
import Effect.Class (liftEffect)
import Effect.Exception (message, name, try)
import Handlers.InputVideo.InputSourceHandler (inputSourceEventListener)
import Handlers.Global.KeyboardHandler (keyboardEventListener, skipSeconds)
import Handlers.Inputs.CutRangeHandler (rangeToNumberListenerEnd)
import Handlers.Inputs.LoopbackSpeedHandler (loopbackSpeedListener)
import Handlers.Inputs.ReverseLoopHandler (reverseLoopListener)
import Handlers.Inputs.ShiftVideoSyncHandler (shiftVideoSyncListener)
import Handlers.Subtitles.SortSubtitlesButtonHandler (sortSubtitlesButtonEventListener)
import Handlers.Subtitles.RemoveSubtitleButtonHandler (removeFirstSubtitleRow, restoreRow)
import Handlers.Subtitles.SubtitleRowEnhancements (refreshSubtitleDecorations)
import Components.HTMLTableElement (getTBody)
import Handlers.Global.DraftHandler (restoreDraft, saveDraft)
import Web.DOM.Node (nextSibling)
import Web.HTML.HTMLTableRowElement as HTR
import Web.HTML.HTMLTableSectionElement as HTS
import Dom.Window (getDocument)
import Web.DOM.HTMLCollection as HC
import Web.DOM.NonElementParentNode (getElementById)
import Web.DOM.ParentNode (children)
import Handlers.Inputs.TextInputValidationHandler (artistChangeListener, outputFilenameChangeListener, titleChangeListener)
import Handlers.ResultMedia.CutButtonsHandlers (setResultCutStartButtonEvL)
import Handlers.ResultMedia.MediaSrc (getMediaElement)
import Model.RenderedResult (recordRenderedResult)
import Model.State.State (DurationRange(..), State(..))
import Model.State.ValidatedState (getValidatedState)
import Test.Components.HtmlComponentsSpec (loadIndexHtmlIntoDom)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (fail, shouldEqual)
import Web.DOM.Element (getAttribute, setAttribute, toParentNode)
import Web.Event.Internal.Types (Event)
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLSelectElement as HS
import Web.DOM.DOMTokenList as DOMTokenList
import Web.DOM.Element as Element

foreign import makeEvent :: String -> Effect Event
foreign import makeKeydown :: String -> Effect Event
foreign import subtitleRowCount :: String -> Effect Int
foreign import minsiLogEntryCount :: String -> Effect Int
foreign import clickRemoveButtonOfRow :: String -> Int -> Effect Unit

-- | Start values of the subtitle rows, top row first.
rowStarts :: Effect (Array (Maybe Number))
rowStarts = do
  c <- loadComponents
  getRows (view _subtitleTable c) >>= traverse (map Number.fromString <<< getTableCellValue "Start")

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

  describe "undo of a subtitle row removal" do
    it "puts the removed row back where it was" $ liftEffect do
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
    it "restores the saved fields after they were changed" $ liftEffect do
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
