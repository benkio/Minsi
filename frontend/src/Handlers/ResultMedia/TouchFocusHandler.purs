-- | On a phone, a text field that was just edited stays focused (keyboard open) while the user taps
-- | the result player. Tapping media controls does not move focus, and the browser keeps scrolling the
-- | page back to the focused field whenever the layout changes (the position readout updates every
-- | second), which makes it impossible to scrub to an exact position. Touching the player ends the
-- | editing.
-- |
-- | Closing the keyboard resizes the screen and the browser may scroll the page while it settles, so the
-- | scroll position is held for a moment after the field is released. The hold ends early as soon as
-- | the user scrolls on their own.
module Handlers.ResultMedia.TouchFocusHandler
  ( setTouchFocusHandler
  ) where

import Prelude

import Data.DateTime.Instant (unInstant)
import Data.Foldable (for_)
import Data.Int (round, toNumber)
import Data.Maybe (isJust, maybe)
import Data.Newtype (unwrap)
import Data.Ord (abs)
import Effect (Effect)
import Effect.Now (now)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Web.DOM.Element (closest, fromEventTarget, matches)
import Web.DOM.ParentNode (QuerySelector(..))
import Web.Event.Event (EventType(..), target)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML (window)
import Web.HTML.HTMLDocument (activeElement)
import Web.HTML.HTMLDocument as HTMLDocument
import Web.HTML.HTMLElement as HE
import Web.HTML.Window (Window, document, requestAnimationFrame, scroll, scrollX, scrollY)

foreign import pointerType :: Event -> String

-- | How long the scroll position is held after the field is released.
holdMs :: Number
holdMs = 900.0

type Hold =
  { y :: Int
  , until :: Number
  , running :: Boolean
  }

setTouchFocusHandler :: Effect Unit
setTouchFocusHandler = genericErrorsHandler do
  w <- window
  doc <- document w
  holdRef <- Ref.new { y: 0, until: 0.0, running: false }
  let docTarget = HTMLDocument.toEventTarget doc
  -- A deliberate scroll gesture cancels the hold.
  endL <- eventListener \_ -> Ref.modify_ (_ { until = 0.0 }) holdRef
  addEventListener (EventType "touchmove") endL false docTarget
  addEventListener (EventType "wheel") endL false docTarget
  -- Capture phase: the field must be released before the player handles the tap.
  downL <- eventListener (pointerDownListener holdRef)
  addEventListener (EventType "pointerdown") downL true docTarget

pointerDownListener :: Ref Hold -> Event -> Effect Unit
pointerDownListener holdRef ev = genericErrorsHandler do
  when (pointerType ev == "touch") do
    inPlayer <- maybe (pure false) (map isJust <<< closest (QuerySelector "#videoRowId")) (target ev >>= fromEventTarget)
    when inPlayer (releaseFocusedField holdRef)

-- | Blurs the focused form field and holds the scroll position while the player takes the tap.
releaseFocusedField :: Ref Hold -> Effect Unit
releaseFocusedField holdRef = do
  w <- window
  doc <- document w
  mActive <- activeElement doc
  for_ mActive \active -> do
    isField <- matches (QuerySelector "input, textarea, select") (HE.toElement active)
    when isField do
      y <- scrollY w
      t <- nowMs
      Ref.modify_ (_ { y = round y, until = t + holdMs }) holdRef
      HE.blur active
      startHold w holdRef

startHold :: Window -> Ref Hold -> Effect Unit
startHold w holdRef = do
  st <- Ref.read holdRef
  unless st.running do
    Ref.modify_ (_ { running = true }) holdRef
    void (requestAnimationFrame (holdStep w holdRef) w)

holdStep :: Window -> Ref Hold -> Effect Unit
holdStep w holdRef = do
  st <- Ref.read holdRef
  t <- nowMs
  if t < st.until then do
    y <- scrollY w
    when (abs (y - toNumber st.y) > 1.0) do
      x <- scrollX w
      scroll (round x) st.y w
    void (requestAnimationFrame (holdStep w holdRef) w)
  else
    Ref.modify_ (_ { running = false }) holdRef

nowMs :: Effect Number
nowMs = unwrap <<< unInstant <$> now
