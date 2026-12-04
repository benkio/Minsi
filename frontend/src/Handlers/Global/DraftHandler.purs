module Handlers.Global.DraftHandler
  ( setDraftHandlers
  , restoreDraft
  , saveDraft
  ) where

import Prelude

import Components.HtmlComponents (loadComponents, youtubeUrlInputSourceValue)
import Components.HtmlComponents.Lenses (_artist, _cutEnd, _cutStart, _filename, _inputSource, _loopbackSpeed, _reverseLoop, _shiftVideoSync, _title, _youtubeUrl)
import Components.HtmlIdAndClasses (draftRestoredAttribute)
import Components.Toast (showSuccessToast)
import Data.Foldable (for_)
import Data.Lens (view)
import Data.Maybe (Maybe(..))
import Dom.Events (dispatchBubbling)
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay, launchAff_)
import Effect.Class (liftEffect)
import Effect.Exception (try)
import Effect.Ref as Ref
import Effect.Timer (clearTimeout, setTimeout)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Handlers.Inputs.ApplyAvailability (refreshApplyAvailability)
import Handlers.Inputs.CutRangeSummary (refreshCutRangeSummary)
import Persistence.LocalStore (readItem, writeItem)
import Web.DOM.Element (removeAttribute, setAttribute, toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Event (EventType(..))
import Web.HTML (window)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLSelectElement as HS
import Web.HTML.Window (toEventTarget) as W
import Yoga.JSON (readJSON_, writeJSON)

foreign import youtubeApiReady :: Effect Boolean

-- | The last-used form, kept in the browser so a reload starts where the user left off.
-- | Raw field values, not a validated state: a half-filled form is worth restoring too.
-- | Subtitle rows and local files are not part of it.
type Draft =
  { url :: String
  , filename :: String
  , artist :: String
  , title :: String
  , cutStart :: String
  , cutEnd :: String
  , loopbackSpeed :: String
  , shiftVideoSync :: String
  , reverseLoop :: Boolean
  }

draftKey :: String
draftKey = "minsi.draft.v1"

saveDelayMs :: Int
saveDelayMs = 500

-- | Saves the form when the user stops editing (debounced), and right away when the page is hidden or closed.
setDraftHandlers :: Effect Unit
setDraftHandlers = genericErrorsHandler $ do
  pending <- Ref.new Nothing
  w <- window
  let
    schedule = do
      Ref.read pending >>= traverseTimeout
      timeoutId <- setTimeout saveDelayMs (Ref.write Nothing pending *> saveDraft)
      Ref.write (Just timeoutId) pending
    traverseTimeout = \m -> for_ m clearTimeout
  scheduleEvL <- eventListener (\_ -> schedule)
  flushEvL <- eventListener (\_ -> saveDraft)
  let target = W.toEventTarget w
  addEventListener E.input scheduleEvL false target
  addEventListener E.change scheduleEvL false target
  addEventListener (EventType "pagehide") flushEvL false target
  addEventListener (EventType "visibilitychange") flushEvL false target

saveDraft :: Effect Unit
saveDraft = void $ try do
  components <- loadComponents
  mode <- HS.value (view _inputSource components)
  -- a local file cannot be restored, so only the web URL mode is remembered
  when (mode == youtubeUrlInputSourceValue) do
    url <- HI.value (view _youtubeUrl components)
    filename <- HI.value (view _filename components)
    artist <- HI.value (view _artist components)
    title <- HI.value (view _title components)
    cutStart <- HI.value (view _cutStart components)
    cutEnd <- HI.value (view _cutEnd components)
    loopbackSpeed <- HI.value (view _loopbackSpeed components)
    shiftVideoSync <- HI.value (view _shiftVideoSync components)
    reverseLoop <- HI.checked (view _reverseLoop components)
    writeItem draftKey
      ( writeJSON
          ( { url, filename, artist, title, cutStart, cutEnd, loopbackSpeed, shiftVideoSync, reverseLoop } :: Draft
          )
      )

-- | Puts the saved draft back into the form. Call after the handlers are set up.
restoreDraft :: Effect Unit
restoreDraft = do
  stored <- readItem draftKey
  for_ (stored >>= readJSON_) \(draft :: Draft) -> do
    components <- loadComponents
    let
      urlInput = view _youtubeUrl components
      cutStartInput = view _cutStart components
    HI.setValue draft.filename (view _filename components)
    HI.setValue draft.artist (view _artist components)
    HI.setValue draft.title (view _title components)
    HI.setValue draft.cutStart cutStartInput
    HI.setValue draft.cutEnd (view _cutEnd components)
    HI.setValue draft.loopbackSpeed (view _loopbackSpeed components)
    HI.setValue draft.shiftVideoSync (view _shiftVideoSync components)
    HI.setChecked draft.reverseLoop (view _reverseLoop components)
    HI.setValue draft.url urlInput
    refreshCutRangeSummary
    refreshApplyAvailability
    when (draft.url /= "") do
      -- loading the video would otherwise reset Start and End to the video's own values; the marker
      -- holds the URL they belong to
      let
        cutEndInput = view _cutEnd components
        markers = [ cutStartInput, cutEndInput ]
      for_ markers \input -> setAttribute draftRestoredAttribute draft.url (HI.toElement input)
      launchAff_ do
        apiReady <- waitForYoutubeApi 60
        liftEffect do
          -- the user may have chosen another source or URL while waiting for the API
          mode <- HS.value (view _inputSource components)
          current <- HI.value urlInput
          if apiReady && mode == youtubeUrlInputSourceValue && current == draft.url then
            dispatchBubbling "change" (toEventTarget (HI.toElement urlInput))
          else
            for_ markers \input -> removeAttribute draftRestoredAttribute (HI.toElement input)
    void $ try (showSuccessToast "Restored your last session")
  where
  -- whether the YouTube API became ready within the attempts
  waitForYoutubeApi :: Int -> Aff Boolean
  waitForYoutubeApi attemptsLeft = do
    ready <- liftEffect youtubeApiReady
    if ready then pure true
    else if attemptsLeft <= 0 then pure false
    else do
      delay (Milliseconds 250.0)
      waitForYoutubeApi (attemptsLeft - 1)
