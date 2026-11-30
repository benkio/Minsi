module Test.Command.YtdlpSpec where

import Prelude

import Command.Ytdlp.Flags (buildFlags, inputUrlString)
import Command.Ytdlp.Progress (parsePercent)
import Command.Ytdlp.Types (YtdlpCookieSource(..), YtdlpInput(..))
import Data.Array (last)
import Data.Either (Either(..))
import Data.Foldable (elem)
import Data.Maybe (Maybe(..), fromJust)
import Data.String (contains)
import Data.String.Pattern (Pattern(..))
import Data.URL (fromString)
import Effect (Effect)
import Effect.Aff (Aff, finally, makeAff, nonCanceler)
import Effect.Class (liftEffect)
import Effect.Exception (Error)
import Foreign (Foreign)
import Partial.Unsafe (unsafePartial)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

foreign import data TestProcess :: Type

type TestYtdlpResult =
  { stdout :: String
  , stderr :: String
  , exitCode :: Int
  , failed :: Boolean
  , command :: String
  }

foreign import _setYtdlpBinary :: String -> Effect String
foreign import _restoreYtdlpBinary :: String -> Effect Unit
foreign import _streamingArgs :: String -> Foreign -> Effect (Array String)
foreign import _spawnStreaming :: String -> Foreign -> Effect TestProcess
foreign import _stdoutDataListeners :: TestProcess -> Effect Int
foreign import _collectStdout :: TestProcess -> (String -> Effect Unit) -> (Error -> Effect Unit) -> Effect Unit
foreign import _result :: TestProcess -> (TestYtdlpResult -> Effect Unit) -> Effect Unit

mkInput :: Boolean -> String -> YtdlpInput
mkInput streaming url = YtdlpInput
  { url: unsafePartial fromJust (fromString url)
  , filename: "ytdlp-spec"
  , maybeStart: Nothing
  , maybeEnd: Nothing
  , streaming: streaming
  }

collectStdout :: TestProcess -> Aff String
collectStdout process = makeAff \done -> do
  _collectStdout process (done <<< Right) (done <<< Left)
  pure nonCanceler

waitResult :: TestProcess -> Aff TestYtdlpResult
waitResult process = makeAff \done -> do
  _result process (done <<< Right)
  pure nonCanceler

withBinary :: String -> Aff Unit -> Aff Unit
withBinary binary action = do
  previous <- liftEffect $ _setYtdlpBinary binary
  action `finally` liftEffect (_restoreYtdlpBinary previous)

spec :: Spec Unit
spec = do
  describe "yt-dlp progress parsing" do
    it "reads a percentage from a progress line" do
      parsePercent "[download]  42.5% of 10.00MiB" `shouldEqual` Just 42.5

    it "computes the percentage from the structured progress object" do
      parsePercent """MINSI_PROGRESS {"downloaded_bytes": 250, "total_bytes": 1000, "_percent_str": " 99.0%"}"""
        `shouldEqual` Just 25.0

    it "falls back to the estimated total" do
      parsePercent """MINSI_PROGRESS {"downloaded_bytes": 50, "total_bytes": null, "total_bytes_estimate": 200}"""
        `shouldEqual` Just 25.0

    it "returns Nothing when the structured object has no total" do
      parsePercent """MINSI_PROGRESS {"downloaded_bytes": 50, "total_bytes": null}""" `shouldEqual` Nothing

    it "returns Nothing for lines without a percentage" do
      parsePercent "[download] Destination: video.mp4" `shouldEqual` Nothing

  describe "yt-dlp streaming FFI" do
    it "builds streaming args with stdout output and a terminal -- url" do
      let
        url = "https://www.youtube.com/watch?v=abc123"
        input = mkInput true url
      flags <- liftEffect $ buildFlags NoCookies input
      args <- liftEffect $ _streamingArgs (inputUrlString input) flags
      elem "-" args `shouldEqual` true
      elem "--no-warnings" args `shouldEqual` true
      elem "--" args `shouldEqual` true
      last args `shouldEqual` Just url

    it "streams stdout without attaching data listeners or buffering output" do
      let
        url = "https://www.youtube.com/watch?v=abc123"
        input = mkInput true url
      flags <- liftEffect $ buildFlags NoCookies input
      withBinary "/bin/echo" do
        process <- liftEffect $ _spawnStreaming (inputUrlString input) flags
        listenerCount <- liftEffect $ _stdoutDataListeners process
        listenerCount `shouldEqual` 0
        stdout <- collectStdout process
        ((Pattern url) `contains` stdout) `shouldEqual` true
        result <- waitResult process
        result.stdout `shouldEqual` ""
        result.exitCode `shouldEqual` 0
        result.failed `shouldEqual` false

    it "normalizes failed spawns into a result with bounded stderr" do
      let
        url = "https://www.youtube.com/watch?v=abc123"
        input = mkInput true url
      flags <- liftEffect $ buildFlags NoCookies input
      withBinary "/bin/false" do
        process <- liftEffect $ _spawnStreaming (inputUrlString input) flags
        result <- waitResult process
        result.failed `shouldEqual` true
        result.exitCode `shouldEqual` 1
        result.stdout `shouldEqual` ""
        result.stderr `shouldEqual` "[yt-dlp] exited with 1"
        ((Pattern "/bin/false") `contains` result.command) `shouldEqual` true
