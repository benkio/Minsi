module Handlers.ResultMedia.CopyPositionButtonHandler where

import Prelude

import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_copyResultPositionButton)
import Conversion.ResultPosition (resultPositionMillisText)
import Data.Lens (view)
import Effect (Effect)
import Effect.Aff (runAff_)
import Effect.Console (log)
import Handlers.ClipboardOutputModalCopyClipboardButtonHandler (copyTextToClipboardAff, getClipboardOrThrow)
import Handlers.ErrorHandlers (genericErrorsHandler, genericErrorsHandlerEither)
import Handlers.ResultMedia.MediaSrc (getMediaElement)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLMediaElement (currentTime)

setCopyResultPositionButtonHandler :: Effect Unit
setCopyResultPositionButtonHandler = genericErrorsHandler $ do
  components <- loadComponents
  let button = view _copyResultPositionButton components
  evL <- eventListener copyResultPositionButtonEventListener
  addEventListener E.click evL false (toEventTarget (HB.toElement button))

copyResultPositionButtonEventListener :: Event -> Effect Unit
copyResultPositionButtonEventListener _ = genericErrorsHandler copyResultPosition

copyResultPosition :: Effect Unit
copyResultPosition = do
  components <- loadComponents
  media <- getMediaElement components
  positionSeconds <- currentTime media
  let positionText = resultPositionMillisText positionSeconds
  cb <- getClipboardOrThrow
  runAff_ genericErrorsHandlerEither (copyTextToClipboardAff cb positionText)
  log ("[ResultMedia] copied current position (" <> positionText <> " ms) to clipboard")
