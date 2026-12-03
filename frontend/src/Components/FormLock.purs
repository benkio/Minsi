module Components.FormLock (lockForm, unlockForm, isFormLocked) where

import Prelude

import Components.HtmlIdAndClasses (loadingModalId)
import Data.Maybe (Maybe(..), maybe)
import Dom.Window (getDocument)
import Effect (Effect)
import Web.DOM.Element (Element, getAttribute, removeAttribute, setAttribute)
import Web.DOM.NonElementParentNode (getElementById)

-- | While a run is uploading or computing the non-closable loading dialog covers the page and
-- | blocks pointer input. Keyboard shortcuts bypass the dialog, so the lock is also recorded on
-- | the dialog element and checked by the global keyboard handler.
lockedAttribute :: String
lockedAttribute = "data-form-locked"

lockForm :: Effect Unit
lockForm = withLoadingModal (setAttribute lockedAttribute "true")

unlockForm :: Effect Unit
unlockForm = withLoadingModal (removeAttribute lockedAttribute)

isFormLocked :: Effect Boolean
isFormLocked = do
  doc <- getDocument
  modal <- getElementById loadingModalId doc
  maybe (pure false) (\el -> (_ == Just "true") <$> getAttribute lockedAttribute el) modal

withLoadingModal :: (Element -> Effect Unit) -> Effect Unit
withLoadingModal act = do
  doc <- getDocument
  modal <- getElementById loadingModalId doc
  maybe (pure unit) act modal
