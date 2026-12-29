module Handlers.Subtitles.RemoveSubtitleButtonHandler where

import Prelude
import Components.HTMLTableElement (getRows)
import Data.Array (head)
import Control.Monad.Loops (iterateUntilM)
import Control.Monad.Trans.Class (lift)
import Control.Monad.Maybe.Trans (MaybeT(..), runMaybeT)
import Data.Foldable (traverse_)
import Components.FormLock (isFormLocked)
import Components.Toast (showActionToast)
import Data.Maybe (Maybe(..), fromMaybe, isJust, maybe)
import Effect (Effect)
import Dom.Events (dispatchBubbling)
import Effect.Console (log)
import Effect.Exception (try)
import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_subtitleTable)
import Data.Lens (view)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Web.DOM.DOMTokenList (contains)
import Web.DOM.Element (classList, fromNode, tagName, toEventTarget, toNode)
import Web.DOM.Internal.Types (Node)
import Web.DOM.Node (appendChild, insertBefore, nextSibling, parentNode, removeChild)
import Web.DOM.Node as Node
import Web.Event.Event (target)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLTableElement as HT
import Web.HTML.HTMLTableRowElement as HR

setRemoveSubtitleButtonHandler :: Effect Unit
setRemoveSubtitleButtonHandler = genericErrorsHandler $ do
  components <- loadComponents
  let subtitleTable = view _subtitleTable components
  log "Setting up remove subtitle button handlers"
  evl <- eventListener removeSubtitleButtonEventListener
  rows <- getRows subtitleTable
  traverse_ (\r -> addEventListener E.click evl false (tableRowEventTarget r)) rows
  log "Remove subtitle button handler set up successfully"
  where
  tableRowEventTarget r = toEventTarget (HR.toElement r)

addRemoveSubtitleListenerToRow :: HR.HTMLTableRowElement -> Effect Unit
addRemoveSubtitleListenerToRow row = do
  evl <- eventListener removeSubtitleButtonEventListener
  addEventListener E.click evl false (toEventTarget (HR.toElement row))

removeSubtitleButtonEventListener :: Event -> Effect Unit
removeSubtitleButtonEventListener ev = genericErrorsHandler $
  runMaybeT (removeSubtitleButtonEventListenerTrans ev)
    *> pure unit

removeSubtitleButtonEventListenerTrans :: Event -> MaybeT Effect Unit
removeSubtitleButtonEventListenerTrans ev = do
  lift $ log "Remove subtitle button clicked"
  buttonTarget <- MaybeT $ pure $ target ev >>= HB.fromEventTarget
  hasRemoveClass <- lift $ classList (HB.toElement buttonTarget) >>= flip contains "removeSubtitleButton"
  when (not hasRemoveClass) (MaybeT $ pure Nothing)
  let buttonNode = toNode (HB.toElement buttonTarget)
  tableRow <- findTrAncestor buttonNode
  removeRowFromDom tableRow

isTrElement :: Node -> Boolean
isTrElement node =
  fromMaybe false
    $ (_ == "TR") <<< tagName
        <$> fromNode node

getParentNode :: Node -> MaybeT Effect Node
getParentNode node = MaybeT $ parentNode node

findTrAncestor :: Node -> MaybeT Effect HR.HTMLTableRowElement
findTrAncestor node = do
  trNode <- iterateUntilM isTrElement getParentNode node
  MaybeT $ pure $ fromNode trNode >>= HR.fromElement

-- | Removes the row and offers an "Undo" toast that puts the same row back where it was.
removeRowFromDom :: HR.HTMLTableRowElement -> MaybeT Effect Unit
removeRowFromDom tableRow = do
  let rowNode = HR.toNode tableRow
  parentNode' <- MaybeT $ parentNode rowNode
  lift do
    next <- nextSibling rowNode
    removeChild rowNode parentNode'
    notifyRowsChanged parentNode'
    -- the removal is done: a failing toast must not turn it into an error
    void $ try $ showActionToast "Subtitle row removed" "Undo" (restoreRow rowNode parentNode' next)

-- | Puts a removed row back before the sibling it had (or at the end when that sibling is gone).
restoreRow :: Node -> Node -> Maybe Node -> Effect Unit
restoreRow rowNode parent next = do
  locked <- isFormLocked
  alreadyBack <- isJust <$> parentNode rowNode
  unless (locked || alreadyBack) do
    anchorStillThere <- maybe (pure false) (Node.contains parent) next
    case next of
      Just anchor | anchorStillThere -> insertBefore rowNode anchor parent
      _ -> appendChild rowNode parent
    notifyRowsChanged parent

-- | Tells the table's delegated listeners (counter, overlay) and the draft autosave that rows changed.
notifyRowsChanged :: Node -> Effect Unit
notifyRowsChanged parent = case fromNode parent of
  Just el -> dispatchBubbling "change" (toEventTarget el)
  Nothing -> pure unit

-- | Remove the first (top) row of the subtitle table. Reuses removeRowFromDom.
-- | No-op if the table has no rows.
removeFirstSubtitleRow :: HT.HTMLTableElement -> Effect Unit
removeFirstSubtitleRow subtitleTable = do
  rows <- getRows subtitleTable
  maybe (pure unit) (\row -> runMaybeT (removeRowFromDom row) *> pure unit) (head rows)
