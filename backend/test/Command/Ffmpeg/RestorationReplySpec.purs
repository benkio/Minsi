module Test.Command.Ffmpeg.RestorationReplySpec where

import Prelude

import Command.Ffmpeg.TranscriptRestoration (decodeReply)
import Data.Either (Either(..))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

reply :: Int -> Boolean -> String -> { status :: Int, ok :: Boolean, statusText :: String, body :: String }
reply status ok body = { status, ok, statusText: "Status Text", body }

spec :: Spec Unit
spec = describe "decodeReply" do
  it "returns the restored text" do
    decodeReply (reply 200 true """{"text":"Ciao, mondo."}""") `shouldEqual` Right "Ciao, mondo."

  it "reports the service error of a failed reply" do
    decodeReply (reply 500 false """{"error":"boom"}""")
      `shouldEqual` Left "[Transcription] Restoration failed (500): boom"

  it "falls back to detail, then to the status text" do
    decodeReply (reply 422 false """{"detail":"bad text"}""")
      `shouldEqual` Left "[Transcription] Restoration failed (422): bad text"
    decodeReply (reply 502 false "")
      `shouldEqual` Left "[Transcription] Restoration failed (502): Status Text"

  it "rejects invalid JSON and a reply without text" do
    decodeReply (reply 200 true "nope")
      `shouldEqual` Left "[Transcription] Restoration service returned invalid JSON (200)."
    decodeReply (reply 200 true "{}")
      `shouldEqual` Left "[Transcription] Restoration service response missing `text`."
