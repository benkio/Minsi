module Dom.Window where

import Prelude
import Web.DOM.NonElementParentNode (NonElementParentNode)
import Effect (Effect)
import Web.HTML (window)
import Web.HTML.HTMLDocument (toNonElementParentNode)
import Web.HTML.Location (setHash)
import Web.HTML.Window (confirm, document, location)

getDocument :: Effect NonElementParentNode
getDocument = do
  w <- window
  d <- document w
  pure $ toNonElementParentNode d

-- Ask the user to confirm a destructive action; true when they accept.
confirmAction :: String -> Effect Boolean
confirmAction msg = window >>= confirm msg

scrollToElement :: String -> Effect Unit
scrollToElement elementId = do
  w <- window
  loc <- location w
  setHash ("#" <> elementId) loc
