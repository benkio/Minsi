module Handlers.Buttons.StateFileHandlers
  ( setStateFileHandlers
  ) where

import Prelude

import Components.FileTransfer (downloadTextFile, readFileText, sameFile)
import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_clipboardOutputModalContent, _importStateModalTextarea)
import Components.HtmlIdAndClasses (clipboardOutputModalDownloadButtonId, downloadFilenameAttribute, importStateModalFileId)
import Data.Foldable (traverse_)
import Data.Lens (view)
import Data.Maybe (fromMaybe, maybe)
import Dom.Window (getDocument)
import Effect (Effect)
import Effect.Aff (runAff_)
import Effect.Class (liftEffect)
import Handlers.Global.ErrorHandlers (genericErrorsHandler, genericErrorsHandlerEither)
import Web.DOM.Element (getAttribute, toEventTarget)
import Web.DOM.Node (textContent)
import Web.DOM.NonElementParentNode (getElementById)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.File.FileList (item)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLPreElement as HP
import Web.HTML.HTMLTextAreaElement as HTA

defaultDownloadName :: String
defaultDownloadName = "minsi-output.txt"

-- | "Download file" on the clipboard dialog (exported state, transcript) and "Load a JSON file"
-- | on the import dialog: the file alternatives to copying and pasting.
setStateFileHandlers :: Effect Unit
setStateFileHandlers = genericErrorsHandler $ do
  components <- loadComponents
  doc <- getDocument
  let content = view _clipboardOutputModalContent components
  downloadEvL <- eventListener (\_ -> genericErrorsHandler (downloadContent content))
  getElementById clipboardOutputModalDownloadButtonId doc
    >>= traverse_ (addEventListener E.click downloadEvL false <<< toEventTarget)
  loadEvL <- eventListener (\_ -> genericErrorsHandler loadFile)
  getElementById importStateModalFileId doc
    >>= traverse_ (addEventListener E.change loadEvL false <<< toEventTarget)
  where
  downloadContent content = do
    body <- textContent (HP.toNode content)
    name <- getAttribute downloadFilenameAttribute (HP.toElement content)
    downloadTextFile (fromMaybe defaultDownloadName name) body

  loadFile = do
    components <- loadComponents
    doc <- getDocument
    let textarea = view _importStateModalTextarea components
    getElementById importStateModalFileId doc >>= traverse_ \el ->
      traverse_
        ( \input -> do
            files <- HI.files input
            traverse_
              ( \file -> runAff_ genericErrorsHandlerEither do
                  text <- readFileText file
                  -- a slow read must not overwrite a newer choice, or refill the box after the dialog was reset
                  liftEffect do
                    stillChosen <- (_ >>= item 0) <$> HI.files input
                    when (maybe false (sameFile file) stillChosen) (HTA.setValue text textarea)
              )
              (files >>= item 0)
        )
        (HI.fromElement el)
