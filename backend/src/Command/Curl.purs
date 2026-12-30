-- | The `curl` command: synchronous HTTP GET, to keep dependencies minimal.
module Command.Curl (curlGet) where

import Prelude

import Data.Either (Either(..), either)
import Effect (Effect)
import Effect.Exception (message, try)
import Node.Buffer (toString)
import Node.ChildProcess (execSync)
import Node.Encoding (Encoding(..))

-- | GET a URL with the given User-Agent, following redirects. Left carries the
-- | command failure message.
curlGet :: String -> String -> Effect (Either String String)
curlGet userAgent url =
  try (execSync command) >>= either (pure <<< Left <<< message) (map Right <<< toString UTF8)
  where
  command = "curl -sSL -H " <> show ("User-Agent: " <> userAgent) <> " " <> show url
