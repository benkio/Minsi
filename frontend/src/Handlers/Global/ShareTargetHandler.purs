module Handlers.Global.ShareTargetHandler
  ( applySharedLink
  , extractSharedUrl
  ) where

import Prelude

import Components.HtmlComponents (loadComponents, youtubeUrlInputSourceValue)
import Components.HtmlComponents.Lenses (_cutEnd, _cutStart, _inputSource, _youtubeUrl)
import Components.HtmlIdAndClasses (draftRestoredAttribute)
import Data.Array.NonEmpty (head) as NEA
import Data.Array (findMap)
import Data.Foldable (for_)
import Data.Lens (view)
import Data.Maybe (Maybe)
import Data.String.Regex (match)
import Data.String.Regex.Flags (noFlags)
import Data.String.Regex.Unsafe (unsafeRegex)
import Data.Traversable (traverse)
import Dom.Events (dispatchBubbling)
import Effect (Effect)
import Effect.Aff (launchAff_)
import Effect.Class (liftEffect)
import Handlers.Global.DraftHandler (waitForYoutubeApi)
import Handlers.Inputs.ApplyAvailability (refreshApplyAvailability)
import Web.DOM.Element (removeAttribute, toEventTarget)
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLSelectElement as HS

foreign import queryParam :: String -> Effect String
foreign import clearQuery :: Effect Unit

-- | The first http(s) link found in the shared fields, in order. Android apps often put the link
-- | in the shared text ("Title https://youtu.be/...") and leave the url field empty.
extractSharedUrl :: Array String -> Maybe String
extractSharedUrl = findMap firstLink
  where
  linkRegex = unsafeRegex """https?://[^\s]+""" noFlags
  firstLink field = match linkRegex field >>= NEA.head

-- | When Minsi was opened through the Web Share Target (`/?url=...&text=...&title=...`), puts the
-- | shared link in the URL field and loads it. Call after the draft was restored: the shared link
-- | wins over the saved one.
applySharedLink :: Effect Unit
applySharedLink = do
  candidates <- traverse queryParam [ "url", "text", "title" ]
  for_ (extractSharedUrl candidates) \url -> do
    components <- loadComponents
    let
      urlInput = view _youtubeUrl components
      markers = [ view _cutStart components, view _cutEnd components ]
    HS.setValue youtubeUrlInputSourceValue (view _inputSource components)
    HI.setValue url urlInput
    -- the saved draft's cut belongs to its own video, not to the shared one
    for_ markers \input -> removeAttribute draftRestoredAttribute (HI.toElement input)
    refreshApplyAvailability
    clearQuery
    launchAff_ do
      apiReady <- waitForYoutubeApi 60
      liftEffect do
        current <- HI.value urlInput
        when (apiReady && current == url) $
          dispatchBubbling "change" (toEventTarget (HI.toElement urlInput))
