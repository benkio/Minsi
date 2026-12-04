module Persistence.LocalStore
  ( readItem
  , writeItem
  ) where

import Prelude

import Data.Either (either)
import Data.Maybe (Maybe(..))
import Effect (Effect)
import Effect.Exception (try)
import Web.HTML (window)
import Web.HTML.Window (localStorage)
import Web.Storage.Storage (getItem, setItem)

-- | The browser storage can be missing or refuse access (private windows, blocked site data),
-- | so every access is guarded: a failed read is "nothing stored" and a failed write is skipped.
readItem :: String -> Effect (Maybe String)
readItem key = either (const Nothing) identity <$> try (window >>= localStorage >>= getItem key)

writeItem :: String -> String -> Effect Unit
writeItem key value = void $ try (window >>= localStorage >>= setItem key value)
