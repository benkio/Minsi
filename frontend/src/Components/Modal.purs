module Components.Modal where

import Dom.HTMLComponentsLoader (loadHtmlElementId)
import Components.HtmlIdAndClasses (minsiBlockingModalBodyId)
import Dom.Window (getDocument)
import Data.Maybe (Maybe)
import Effect (Effect)
import Prelude
import Web.DOM.Node (appendChild)
import Web.HTML.HTMLElement (HTMLElement)
import Web.HTML.HTMLElement as HE

foreign import showModal :: String -> Maybe Int -> Effect Unit
foreign import hideModal :: String -> Effect Unit

-- | Fatal problems are never dismissed, so each one is added below the previous ones.
appendBlockingModalBody :: HTMLElement -> Effect Unit
appendBlockingModalBody bodyEl = do
  doc <- getDocument
  container <- loadHtmlElementId minsiBlockingModalBodyId HE.fromElement doc
  let containerNode = HE.toNode container
  void $ appendChild (HE.toNode bodyEl) containerNode
