module Components.HtmlIdAndClasses where

outputFilenameId :: String
outputFilenameId = "outputFilename"

artistId :: String
artistId = "artist"

pageTitleId :: String
pageTitleId = "pageTitle"

titleId :: String
titleId = "title"

reverseLoopId :: String
reverseLoopId = "reverseLoop"

loopbackSpeedId :: String
loopbackSpeedId = "loopbackSpeed"

cutStartId :: String
cutStartId = "cutStart"

cutStartClockId :: String
cutStartClockId = "cutStartClock"

cutEndClockId :: String
cutEndClockId = "cutEndClock"

autoEndAttribute :: String
autoEndAttribute = "data-auto-end"

-- | Set on End when the user chose it (typed or dragged, taken from the preview, a result trim, a state
-- | import or a restored draft that was not automatic): later URLs keep it, even when it equals the
-- | default or the tracked automatic length.
explicitEndAttribute :: String
explicitEndAttribute = "data-explicit-end"

-- | Set on Start when a saved draft filled the form: the next loaded video must not reset it.
draftRestoredAttribute :: String
draftRestoredAttribute = "data-draft-restored"

cutRangeSummaryId :: String
cutRangeSummaryId = "cutRangeSummary"

cutEndId :: String
cutEndId = "cutEnd"

shiftVideoSyncId :: String
shiftVideoSyncId = "shiftVideoSync"

youtubeUrlId :: String
youtubeUrlId = "youtubeUrl"

downloadFullButtonId :: String
downloadFullButtonId = "downloadFullButton"

localFileId :: String
localFileId = "localFile"

resultPreviewId :: String
resultPreviewId = "resultPreviewId"

applyId :: String
applyId = "applyButton"

applySummaryId :: String
applySummaryId = "applySummary"

addSubtitleId :: String
addSubtitleId = "addSubtitleButton"

sortSubtitlesId :: String
sortSubtitlesId = "sortSubtitlesButton"

videoSourceId :: String
videoSourceId = "videoSource"

autosubProviderId :: String
autosubProviderId = "autosubProviderSelect"

generateDraftButtonId :: String
generateDraftButtonId = "generateDraftButton"

generateDraftHintId :: String
generateDraftHintId = "generateDraftHint"

downloadAllButtonId :: String
downloadAllButtonId = "downloadAllButton"

copyTranscriptButtonId :: String
copyTranscriptButtonId = "copyTranscriptButton"

exportStateButtonId :: String
exportStateButtonId = "exportStateButton"

importStateButtonId :: String
importStateButtonId = "importStateButton"

minsiLogId :: String
minsiLogId = "minsiLog"

playbackPositionYoutubeId :: String
playbackPositionYoutubeId = "playbackPositionYoutube"

playbackPositionResultMediaId :: String
playbackPositionResultMediaId = "playbackPositionResultMedia"

subtitleTableId :: String
subtitleTableId = "subtitleTable"

setCutStartButton :: String
setCutStartButton = "setCutStartButton"

setCutEndButton :: String
setCutEndButton = "setCutEndButton"

setResultCutStartButton :: String
setResultCutStartButton = "setResultCutStartButton"

setResultCutEndButton :: String
setResultCutEndButton = "setResultCutEndButton"

loadingModalId :: String
loadingModalId = "loadingModal"

loadingModalExtraConentId :: String
loadingModalExtraConentId = "loadingModalExtraContent"

minsiErrorModalId :: String
minsiErrorModalId = "minsiErrorModal"

minsiErrorModalContentId :: String
minsiErrorModalContentId = "minsiErrorModalContent"

clipboardOutputModalId :: String
clipboardOutputModalId = "clipboardOutputModal"

clipboardOutputModalTitleId :: String
clipboardOutputModalTitleId = "clipboardOutputModalTitle"

clipboardOutputModalContentId :: String
clipboardOutputModalContentId = "clipboardOutputModalContent"

clipboardOutputModalCopyClipboardButtonId :: String
clipboardOutputModalCopyClipboardButtonId = "clipboardOutputModalCopyClipboardButton"

importStateModalId :: String
importStateModalId = "importStateModal"

importStateModalTitleId :: String
importStateModalTitleId = "importStateModalTitle"

importStateModalTextareaId :: String
importStateModalTextareaId = "importStateModalTextarea"

importStateModalImportButtonId :: String
importStateModalImportButtonId = "importStateModalImportButton"

resultVideoId :: String
resultVideoId = "resultVideo"

copyResultPositionButtonId :: String
copyResultPositionButtonId = "copyResultPositionButton"

resultAudioId :: String
resultAudioId = "resultAudio"

videoSourceRowId :: String
videoSourceRowId = "videoSourceRowId"

videoRowId :: String
videoRowId = "videoRowId"

subtitlesRowId :: String
subtitlesRowId = "subtitlesRowId"

playbackPositionResultRowId :: String
playbackPositionResultRowId = "playbackPositionResultRowId"

setSubtitleStartButtonId :: String
setSubtitleStartButtonId = "setSubtitleStartButton"

setSubtitleEndButtonId :: String
setSubtitleEndButtonId = "setSubtitleEndButton"

subtitleRow :: String
subtitleRow = "subtitleRow"

keyboardShortcutsModalId :: String
keyboardShortcutsModalId = "keyboardShortcutsModal"

keyboardShortcutsButtonId :: String
keyboardShortcutsButtonId = "keyboardShortcutsButton"

resetButtonId :: String
resetButtonId = "resetButton"

inputSourceId :: String
inputSourceId = "inputSource"

uploadLocalFileId :: String
uploadLocalFileId = "uploadLocalFile"

advancedOptionsToggleId :: String
advancedOptionsToggleId = "advancedOptionsToggle"

advancedOptionsToggleLabelId :: String
advancedOptionsToggleLabelId = "advancedOptionsToggleLabel"

collapseAdvancedOptionsId :: String
collapseAdvancedOptionsId = "collapseAdvancedOptions"

minsiLogBoxClass :: String
minsiLogBoxClass = "minsiLogBox"

minsiLogTitleId :: String
minsiLogTitleId = "minsiLogTitle"

minsiBlockingModalId :: String
minsiBlockingModalId = "minsiBlockingModal"

minsiBlockingModalBodyId :: String
minsiBlockingModalBodyId = "minsiBlockingModalBody"

subtitleOverlayId :: String
subtitleOverlayId = "subtitleOverlay"

subtitleOverlayTopId :: String
subtitleOverlayTopId = "subtitleOverlayTop"

subtitleOverlayBottomId :: String
subtitleOverlayBottomId = "subtitleOverlayBottom"

clipboardOutputModalDownloadButtonId :: String
clipboardOutputModalDownloadButtonId = "clipboardOutputModalDownloadButton"

importStateModalFileId :: String
importStateModalFileId = "importStateModalFile"

-- | Set on the clipboard dialog's content by whoever opens it: the name of the file "Download file" saves.
downloadFilenameAttribute :: String
downloadFilenameAttribute = "data-download-filename"
