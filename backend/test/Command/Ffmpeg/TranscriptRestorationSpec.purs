module Test.Command.Ffmpeg.TranscriptRestorationSpec where

import Prelude

import Command.Ffmpeg.TranscriptRestoration (restoreTranscriptWithFallback)
import Data.Maybe (Maybe(..))
import Effect.Aff (bracket)
import Effect.Class (liftEffect)
import Node.Process (lookupEnv, setEnv, unsetEnv)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

serviceVar :: String
serviceVar = "MINSI_PUNCTUATION_SERVICE_URL"

spec :: Spec Unit
spec = do
  describe "restoreTranscriptWithFallback" do
    it "returns empty text without calling the service" $
      restoreTranscriptWithFallback "" >>= (_ `shouldEqual` "")

    it "falls back to the original text when the service is unreachable" $
      -- port 1 is reserved, so the request fails immediately
      withServiceUrl "http://127.0.0.1:1/restore" do
        restoreTranscriptWithFallback "hello world" >>= (_ `shouldEqual` "hello world")
  where
  withServiceUrl url action =
    bracket
      (liftEffect (lookupEnv serviceVar <* setEnv serviceVar url))
      (\previous -> liftEffect (maybe' previous))
      (const action)
  maybe' = case _ of
    Just v -> setEnv serviceVar v
    Nothing -> unsetEnv serviceVar
