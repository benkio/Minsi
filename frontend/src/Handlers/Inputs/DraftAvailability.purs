-- | Shows, hides and explains the "Generate draft" control (#190).
module Handlers.Inputs.DraftAvailability
  ( refreshDraftControl
  , setDraftBusy
  ) where

import Prelude

import Components.FormLock (isFormLocked)
import Components.HtmlIdAndClasses (cutEndId, cutStartId, generateDraftButtonId, generateDraftHintId)
import Config (getAutoSubClientConfig)
import Data.Foldable (for_)
import Data.Maybe (fromMaybe)
import Dom.Window (getDocument)
import Effect (Effect)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Effect.Unsafe (unsafePerformEffect)
import Model.AutoSubDraft (DraftControl(..), draftControl)
import Web.DOM.Element (Element, classList, removeAttribute, setAttribute, toNode)
import Web.DOM.DOMTokenList as DTL
import Web.DOM.Node (setTextContent)
import Web.DOM.NonElementParentNode (NonElementParentNode, getElementById)
import Web.HTML.HTMLInputElement as HI

draftBusyRef :: Ref Boolean
draftBusyRef = unsafePerformEffect (Ref.new false)

setDraftBusy :: Boolean -> Effect Unit
setDraftBusy = flip Ref.write draftBusyRef

-- | Re-evaluates the control from the backend config, the source, the cut
-- | and the running state. `hasSource` comes from the Apply availability.
refreshDraftControl :: Boolean -> Effect Unit
refreshDraftControl hasSource = do
  doc <- getDocument
  config <- getAutoSubClientConfig
  locked <- isFormLocked
  busy <- Ref.read draftBusyRef
  start <- numberValue cutStartId doc
  end <- numberValue cutEndId doc
  let
    control = draftControl
      { enabled: config.autosubEnabled
      , maxSeconds: config.autosubMaxSeconds
      , hasSource
      , locked
      , busy
      , cutStartMs: start
      , cutEndMs: end
      }
  mButton <- getElementById generateDraftButtonId doc
  mHint <- getElementById generateDraftHintId doc
  for_ mButton (showControl control)
  for_ mHint (showHint control)

numberValue :: String -> NonElementParentNode -> Effect Number
numberValue id doc = do
  mInput <- (_ >>= HI.fromElement) <$> getElementById id doc
  fromMaybe (pure top) (HI.valueAsNumber <$> mInput)

showControl :: DraftControl -> Element -> Effect Unit
showControl control button = do
  classes <- classList button
  case control of
    DraftHidden -> DTL.add classes "d-none"
    DraftDisabled why -> do
      DTL.remove classes "d-none"
      setAttribute "disabled" "" button
      setAttribute "title" why button
    DraftReady -> do
      DTL.remove classes "d-none"
      removeAttribute "disabled" button
      removeAttribute "title" button

-- | The explanation is visible text, not only a tooltip.
showHint :: DraftControl -> Element -> Effect Unit
showHint control hint = do
  classes <- classList hint
  case control of
    DraftDisabled why -> DTL.remove classes "d-none" *> setTextContent why (toNode hint)
    _ -> DTL.add classes "d-none" *> setTextContent "" (toNode hint)
