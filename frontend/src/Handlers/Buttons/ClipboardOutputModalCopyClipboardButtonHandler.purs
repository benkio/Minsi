module Handlers.Buttons.ClipboardOutputModalCopyClipboardButtonHandler where

import Prelude

import Components.Clipboard (copyText)
import Components.HtmlComponents (loadComponents)
import Components.Toast (showSuccessToast)
import Components.HtmlComponents.Lenses (_clipboardOutputModalContent, _clipboardOutputModalCopyClipboardButton)
import Data.Either (either)
import Data.Lens (view)
import Effect (Effect)
import Effect.Aff (Aff, attempt, runAff_)
import Effect.Class (liftEffect)
import Effect.Exception (message, try)
import Handlers.Global.ErrorHandlers (genericErrorsHandler, genericErrorsHandlerEither)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Web.DOM.Element (toEventTarget)
import Web.DOM.Node (textContent)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLPreElement (HTMLPreElement)
import Web.HTML.HTMLPreElement as HP

setClipboardOutputModalCopyClipboardButtonHandler :: Effect Unit
setClipboardOutputModalCopyClipboardButtonHandler = do
  components <- loadComponents
  let
    button = view _clipboardOutputModalCopyClipboardButton components
    contentEl = view _clipboardOutputModalContent components
  evL <- eventListener (clipboardOutputModalCopyButtonEventListener contentEl)
  addEventListener E.click evL false (toEventTarget (HB.toElement button))

clipboardOutputModalCopyButtonEventListener :: HTMLPreElement -> Event -> Effect Unit
clipboardOutputModalCopyButtonEventListener contentEl _ = genericErrorsHandler do
  body <- textContent (HP.toNode contentEl)
  runAff_ genericErrorsHandlerEither (copyTextToClipboardAff body)

copyTextToClipboardAff :: String -> Aff Unit
copyTextToClipboardAff body = do
  eResult <- attempt (copyText body)
  either
    ( \err ->
        liftEffect $ throwMinsiError
          (ClipboardUnavailable ("Could not copy to clipboard: " <> message err))
    )
    -- The copy already succeeded: a failing toast must not be reported as a copy error.
    (const (liftEffect (void (try (showSuccessToast "Copied to clipboard")))))
    eResult
