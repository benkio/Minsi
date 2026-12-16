module Components.Clipboard
  ( copyText
  ) where

import Prelude

import Effect (Effect)
import Effect.Aff (Aff)
import Promise (Promise)
import Promise.Aff (toAffE)

foreign import copyTextImpl :: String -> Effect (Promise Unit)

-- | Writes the text to the clipboard: the Clipboard API where the page is a secure context, the
-- | legacy copy command otherwise (e.g. a phone on http://<lan-ip>).
copyText :: String -> Aff Unit
copyText text = toAffE (copyTextImpl text)
