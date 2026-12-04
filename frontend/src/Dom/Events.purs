module Dom.Events (dispatchBubbling) where

import Prelude

import Effect (Effect)
import Web.Event.EventTarget (EventTarget)

-- | Fires a bubbling event of the given type, so the delegated listeners (draft autosave,
-- | subtitle overlay) notice a change made by script.
foreign import dispatchBubbling :: String -> EventTarget -> Effect Unit
