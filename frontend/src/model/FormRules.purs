module Model.FormRules where

import Prelude

-- | The subtitles panel is shown only while the results are visible and reverse loop is off.
subtitlesPanelVisible :: Boolean -> Boolean -> Boolean
subtitlesPanelVisible resultsVisible reverseLoopEnabled = resultsVisible && not reverseLoopEnabled

-- | After a reset the service no longer holds the uploaded source: a local file that is still
-- | selected has to be uploaded again on the next Apply. Web sources are submitted directly.
needsUploadAfterReset :: Boolean -> Boolean -> Boolean
needsUploadAfterReset isLocalFileSource localFileChosen = isLocalFileSource && localFileChosen
