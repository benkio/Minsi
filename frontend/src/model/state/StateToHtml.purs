module Model.State.StateToHtml where

import Prelude
import Handlers.Inputs.ApplyAvailability (refreshApplyAvailability)
import Handlers.Inputs.CutRangeSummary (refreshCutRangeSummary)
import Handlers.Subtitles.SubtitleRowEnhancements (refreshSubtitleDecorations)

import Components.HTMLTableElement (setRows)
import Dom.HTMLTableRowElement (setTableCellValue)
import Dom.HTMLTemplateElement (getRow)
import Components.HtmlIdAndClasses (autoEndAttribute, explicitEndAttribute)
import Components.HtmlComponents (HtmlInputs(..), loadComponents, localFileInputSourceValue, setInputSource, youtubeUrlInputSourceValue)
import Data.Int (floor)
import Data.Maybe (maybe)
import Data.Number as Number
import Data.Time.Duration (Milliseconds(..))
import Data.Traversable (traverse, traverse_)
import Data.URL (toString)
import Effect (Effect)
import Handlers.Buttons.ApplyButtonHandler (revealComputedResultPanels)
import Handlers.Subtitles.RemoveSubtitleButtonHandler (addRemoveSubtitleListenerToRow)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Model.RenderedResult (recordRenderedResult)
import Model.State.State (State(..), DurationRange(..), Subtitle(..), Source(..), WURL(..))
import Parse.Font (formatFontAndColor, formatPosition)
import Web.DOM.Element (fromNode, removeAttribute, setAttribute)
import Web.DOM.Node (deepClone)
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLTableRowElement as HTR

loadCurrentState :: State -> Effect Unit
loadCurrentState (State imported) = do
  -- fractional cut values are floored everywhere they are read: the inputs, the recorded result_cut and the ceilings
  let s = imported { cutVideo = floorDurationRange imported.cutVideo }
  components <- loadComponents
  let inputs = components.htmlInputs
  applyShiftVideoSyncToHtml s.shiftVideoSync inputs
  applyLoopbackSpeedToHtml s.loopbackSpeed inputs
  applyCutVideoToHtml s.cutVideo inputs
  applySourceToHtml s.source inputs
  clearChosenLocalFile inputs
  refreshApplyAvailability
  -- The "upload local file" flag is deliberately left as it is on import.
  applyFilenameToHtml s.filename inputs
  applyReverseLoopToHtml s.reverseLoop inputs
  applyTitleToHtml s.title inputs
  applyArtistToHtml s.artist inputs
  applySubtitlesToHtml s.subtitles inputs
  recordRenderedResult (State s)
  revealComputedResultPanels components $ State s

floorDurationRange :: DurationRange -> DurationRange
floorDurationRange (DurationRange { start: Milliseconds startMs, end: Milliseconds endMs }) =
  DurationRange { start: Milliseconds (Number.floor startMs), end: Milliseconds (Number.floor endMs) }

applyShiftVideoSyncToHtml :: Milliseconds -> HtmlInputs -> Effect Unit
applyShiftVideoSyncToHtml (Milliseconds value) (HtmlInputs { shiftVideoSync }) =
  HI.setValue (show value) shiftVideoSync

applyLoopbackSpeedToHtml :: Number -> HtmlInputs -> Effect Unit
applyLoopbackSpeedToHtml value (HtmlInputs { loopbackSpeed }) =
  HI.setValue (show value) loopbackSpeed

applyCutVideoToHtml :: DurationRange -> HtmlInputs -> Effect Unit
applyCutVideoToHtml (DurationRange { start: startMs, end: endMs }) (HtmlInputs { cutStart, cutEnd }) = do
  HI.setValue (millisecondsInputString startMs) cutStart
  HI.setValue (millisecondsInputString endMs) cutEnd
  -- an imported End is not the automatic video length, even when it equals it
  removeAttribute autoEndAttribute (HI.toElement cutEnd)
  setAttribute explicitEndAttribute "true" (HI.toElement cutEnd)
  refreshCutRangeSummary

applySourceToHtml :: Source -> HtmlInputs -> Effect Unit
applySourceToHtml source inputs@(HtmlInputs { youtubeUrl }) =
  case source of
    WebURL (WURL url) -> do
      HI.setValue (toString url) youtubeUrl
      setInputSource youtubeUrlInputSourceValue inputs
    LocalFile _ ->
      -- Cannot repopulate the file picker for security reasons; align mode with empty YouTube URL.
      do
        HI.setValue "" youtubeUrl
        setInputSource localFileInputSourceValue inputs

-- | An imported state cannot re-select a file: no local file is chosen afterwards.
clearChosenLocalFile :: HtmlInputs -> Effect Unit
clearChosenLocalFile (HtmlInputs { localFile }) = HI.setValue "" localFile

applyFilenameToHtml :: String -> HtmlInputs -> Effect Unit
applyFilenameToHtml filename (HtmlInputs { filename: filenameInput }) =
  HI.setValue filename filenameInput

applyReverseLoopToHtml :: Boolean -> HtmlInputs -> Effect Unit
applyReverseLoopToHtml flag (HtmlInputs { reverseLoop: reverseLoopInput }) =
  HI.setChecked flag reverseLoopInput

applyTitleToHtml :: String -> HtmlInputs -> Effect Unit
applyTitleToHtml titleText (HtmlInputs { title: titleInput }) =
  HI.setValue titleText titleInput

applyArtistToHtml :: String -> HtmlInputs -> Effect Unit
applyArtistToHtml artistText (HtmlInputs { artist: artistInput }) =
  HI.setValue artistText artistInput

applySubtitlesToHtml :: Array Subtitle -> HtmlInputs -> Effect Unit
applySubtitlesToHtml subtitles (HtmlInputs { subtitleTable, subtitleRow }) = do
  subtitleTemplateRow <- getRow subtitleRow
  newRows <- traverse (cloneAndFillSubtitleRow subtitleTemplateRow) subtitles
  setRows newRows subtitleTable
  traverse_ addRemoveSubtitleListenerToRow newRows
  refreshSubtitleDecorations subtitleTable

millisecondsInputString :: Milliseconds -> String
millisecondsInputString (Milliseconds n) = show $ floor n

cloneAndFillSubtitleRow :: HTR.HTMLTableRowElement -> Subtitle -> Effect HTR.HTMLTableRowElement
cloneAndFillSubtitleRow templateRow sub = do
  clonedNode <- deepClone (HTR.toNode templateRow)
  row <-
    maybe (throwMinsiError (HTMLElementNotFound "subtitleRowClone")) pure
      (fromNode clonedNode >>= HTR.fromElement)
  subtitleToRowValues sub row
  pure row

subtitleToRowValues :: Subtitle -> HTR.HTMLTableRowElement -> Effect Unit
subtitleToRowValues
  (Subtitle { videoPosition, value, font, fontSize, color, screenPosition })
  row =
  do
    let
      DurationRange { start: s, end: e } = videoPosition
    setTableCellValue "Start" (millisecondsInputString s) row
    setTableCellValue "End" (millisecondsInputString e) row
    setTableCellValue "Content" value row
    setTableCellValue "FontColor" (formatFontAndColor font color) row
    setTableCellValue "Size" (show fontSize) row
    setTableCellValue "Position" (formatPosition screenPosition) row
