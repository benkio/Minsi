module Handlers.Inputs.RecentArtists
  ( setRecentArtistsHandler
  , recordRecentArtist
  , mergeRecent
  ) where

import Prelude

import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_artist)
import Data.Array (cons, filter, take)
import Data.Array as Array
import Data.Foldable (for_, traverse_)
import Data.Lens (view)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Traversable (traverse)
import Data.String (toLower, trim)
import Dom.Window (getDocument)
import Effect (Effect)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Persistence.LocalStore (readItem, writeItem)
import Web.DOM.Document (createElement)
import Web.DOM.Element (fromNode, setAttribute, toEventTarget, toNode, toParentNode)
import Web.DOM.Node (appendChild, firstChild, insertBefore, removeChild)
import Web.DOM.NodeList as NodeList
import Web.DOM.NonElementParentNode (getElementById)
import Web.DOM.ParentNode (QuerySelector(..), querySelectorAll)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.HTML (window)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLDocument as HD
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLOptionElement as HO
import Web.HTML.Window (document)
import Yoga.JSON (readJSON_, writeJSON)

storeKey :: String
storeKey = "minsi.recentArtists.v1"

maxRecent :: Int
maxRecent = 8

datalistId :: String
datalistId = "artists"

recentClass :: String
recentClass = "recent-artist"

-- | Puts the artist just used first, without duplicates (ignoring case), keeping the newest few.
mergeRecent :: String -> Array String -> Array String
mergeRecent artist old =
  take maxRecent (cons artist (filter (\other -> toLower other /= toLower artist) old))

-- | The datalist starts with the hard-coded artists; the recently used ones are added in front.
setRecentArtistsHandler :: Effect Unit
setRecentArtistsHandler = genericErrorsHandler $ do
  components <- loadComponents
  refreshRecentOptions
  listener <- eventListener (\_ -> genericErrorsHandler (HI.value (view _artist components) >>= recordRecentArtist))
  addEventListener E.change listener false (toEventTarget (HI.toElement (view _artist components)))

recordRecentArtist :: String -> Effect Unit
recordRecentArtist raw = do
  let artist = trim raw
  when (artist /= "") do
    old <- loadRecent
    writeItem storeKey (writeJSON (mergeRecent artist old))
    refreshRecentOptions

loadRecent :: Effect (Array String)
loadRecent = fromMaybe [] <<< (_ >>= readJSON_) <$> readItem storeKey

-- | Rebuilds the recent options: removes the ones added before, then adds those that are not already built in.
refreshRecentOptions :: Effect Unit
refreshRecentOptions = do
  doc <- getDocument
  getElementById datalistId doc >>= traverse_ \list -> do
    let
      listNode = toNode list
      parent = toParentNode list
    oldRecent <- querySelectorAll (QuerySelector ("." <> recentClass)) parent >>= NodeList.toArray
    for_ oldRecent \node -> removeChild node listNode
    builtIn <- optionValues parent
    recent <- loadRecent
    let fresh = filter (\artist -> not (Array.elem (toLower artist) (map toLower builtIn))) recent
    first <- firstChild listNode
    w <- window
    d <- document w
    for_ fresh \artist -> do
      option <- createElement "option" (HD.toDocument d)
      setAttribute "value" artist option
      setAttribute "class" recentClass option
      case first of
        Just anchor -> insertBefore (toNode option) anchor listNode
        Nothing -> appendChild (toNode option) listNode
  where
  optionValues parent = do
    nodes <- querySelectorAll (QuerySelector "option") parent >>= NodeList.toArray
    Array.catMaybes <$> traverse (\n -> traverse HO.value (fromNode n >>= HO.fromElement)) nodes
