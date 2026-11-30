module Test.Command.YtdlpSpec where

import Prelude

import Command.Ytdlp.Flags (buildFlags, inputUrlString)
import Command.Ytdlp (ytdlpDownloadWithProgress)
import Command.Ytdlp.Progress (aggregateProgress, attachLines, parseFfmpegSeconds, progressStreams)
import Command.Ytdlp.Types (ProgressEvent(..), YtdlpCookieSource(..), YtdlpInput(..))
import Data.Array (last)
import Data.Array as Array
import Data.String.CodeUnits (fromCharArray)
import Data.Either (Either(..), isLeft)
import Data.Foldable (elem, traverse_)
import Data.Maybe (Maybe(..), fromJust)
import Data.String (contains)
import Data.String.Pattern (Pattern(..))
import Data.URL (fromString)
import Effect (Effect)
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff, bracket, delay, makeAff, nonCanceler, try)
import Effect.Ref as Ref
import Node.Stream (Readable)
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

foreign import _passThrough :: Effect (Readable ())
foreign import _write :: Readable () -> String -> Effect Unit
foreign import _writeSplitUtf8 :: Readable () -> String -> Effect Unit
foreign import _stripFfmpegStats :: String -> String
foreign import _end :: Readable () -> Effect Unit
foreign import _setYtdlpBinary :: String -> Effect String
foreign import _restoreYtdlpBinary :: String -> Effect Unit
foreign import _streamingArgs :: String -> Foreign -> Effect (Array String)
foreign import _spawnStreaming :: String -> Foreign -> Effect TestProcess
foreign import _stdoutDataListeners :: TestProcess -> Effect Int
foreign import _collectStdout :: TestProcess -> (String -> Effect Unit) -> (Error -> Effect Unit) -> Effect Unit
foreign import _result :: TestProcess -> (TestYtdlpResult -> Effect Unit) -> Effect Unit

isReset :: ProgressEvent -> Boolean
isReset ProgressReset = true
isReset _ = false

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

withBinary :: forall a. String -> Aff a -> Aff a
withBinary binary action = do
  previous <- liftEffect $ _setYtdlpBinary binary
  bracket (pure unit) (\_ -> liftEffect (_restoreYtdlpBinary previous)) (\_ -> action)

spec :: Spec Unit
spec = do
  describe "ffmpeg progress parsing" do
    it "reads elapsed seconds from a stats line" do
      parseFfmpegSeconds "frame=  89 fps=0.0 size=    1792KiB time=00:01:03.50 bitrate=4001.5kbits/s"
        `shouldEqual` Just 63.5

    it "returns Nothing for other lines" do
      parseFfmpegSeconds "[download] Destination: out.mp4" `shouldEqual` Nothing

  describe "aggregateProgress" do
    let
      collect sectionSeconds lines = liftEffect do
        seen <- Ref.new []
        handler <- aggregateProgress sectionSeconds case _ of
          ProgressUpdate p -> Ref.modify_ (_ <> [ p ]) seen
          ProgressReset -> pure unit
        traverse_ handler lines
        Ref.read seen
      obj name done total = "MINSI_PROGRESS {\"filename\": \"" <> name <> "\", \"downloaded_bytes\": " <> show done <> ", \"total_bytes\": " <> show total <> "}"

    it "computes the percentage from the structured progress object" do
      collect Nothing [ """MINSI_PROGRESS {"downloaded_bytes": 250, "total_bytes": 1000, "_percent_str": " 99.0%"}""" ]
        >>= (_ `shouldEqual` [ 25.0 ])

    it "falls back to the estimated total" do
      collect Nothing [ """MINSI_PROGRESS {"downloaded_bytes": 50, "total_bytes": null, "total_bytes_estimate": 200}""" ]
        >>= (_ `shouldEqual` [ 25.0 ])

    it "ignores a structured object without a total" do
      collect Nothing [ """MINSI_PROGRESS {"downloaded_bytes": 50, "total_bytes": null}""" ] >>= (_ `shouldEqual` [])

    it "ignores free-form yt-dlp text" do
      collect Nothing [ "[download]  42.5% of 10.00MiB", "ffmpeg: 50% of the frames dropped", "[download] Destination: v.mp4" ]
        >>= (_ `shouldEqual` [])

    it "weights separate streams by bytes" do
      collect Nothing [ obj "v.mp4" 400.0 800.0, obj "v.mp4" 800.0 800.0 ] >>= (_ `shouldEqual` [ 50.0, 99.0 ])

    it "holds at the ceiling while a later stream downloads (known limitation)" do
      seen <- collect Nothing [ obj "v.mp4" 800.0 800.0, obj "a.m4a" 0.0 200.0, obj "a.m4a" 200.0 200.0 ]
      seen `shouldEqual` [ 99.0, 99.0, 99.0 ]

    it "never reports a decreasing percentage" do
      seen <- collect Nothing [ obj "v.mp4" 600.0 1000.0, obj "a.m4a" 0.0 4000.0 ]
      seen `shouldEqual` [ 60.0, 60.0 ]

    it "derives the percentage from ffmpeg time for sectioned downloads" do
      seen <- collect (Just 40.0) [ "frame=1 time=00:00:10.00 bitrate=1", "frame=2 time=00:00:20.00 bitrate=1" ]
      seen `shouldEqual` [ 25.0, 50.0 ]

    it "ignores ffmpeg time without a section length" do
      collect Nothing [ "frame=1 time=00:00:10.00 bitrate=1" ] >>= (_ `shouldEqual` [])

  describe "progressStreams" do
    it "reads stdout and stderr for file downloads" do
      progressStreams false (Just "out") (Just "err") `shouldEqual` [ "out", "err" ]

    it "never reads stdout for streaming downloads" do
      progressStreams true (Just "out") (Just "err") `shouldEqual` [ "err" ]

    it "skips missing streams" do
      progressStreams false Nothing (Just "err") `shouldEqual` [ "err" ]

  describe "attachLines" do
    it "emits one event per line from chunked stream data" do
      seen <- liftEffect $ Ref.new []
      stream <- liftEffect _passThrough
      liftEffect $ attachLines (\line -> Ref.modify_ (_ <> [ line ]) seen) stream
      liftEffect do
        _write stream "first\nsec"
        _write stream "ond\r\n\nthird"
        _end stream
      delay (Milliseconds 50.0)
      liftEffect (Ref.read seen) >>= (_ `shouldEqual` [ "first", "second", "third" ])

    it "drops an oversized unterminated line instead of buffering it" do
      seen <- liftEffect $ Ref.new []
      stream <- liftEffect _passThrough
      liftEffect $ attachLines (\line -> Ref.modify_ (_ <> [ line ]) seen) stream
      liftEffect do
        _write stream (fromCharArray (Array.replicate 70000 'x'))
        _write stream "tail\nnext\n"
        _end stream
      delay (Milliseconds 50.0)
      liftEffect (Ref.read seen) >>= (_ `shouldEqual` [ "next" ])

    it "does not corrupt a multi-byte character split across chunks" do
      seen <- liftEffect $ Ref.new []
      stream <- liftEffect _passThrough
      liftEffect $ attachLines (\line -> Ref.modify_ (_ <> [ line ]) seen) stream
      liftEffect do
        _writeSplitUtf8 stream "caf\x00e9"
        _write stream "\n"
        _end stream
      delay (Milliseconds 50.0)
      liftEffect (Ref.read seen) >>= (_ `shouldEqual` [ "caf\x00e9" ])

  describe "stderr diagnostics" do
    it "drops ffmpeg stats lines but keeps real errors" do
      _stripFfmpegStats "frame=  89 fps=0.0 size=1792KiB time=00:00:03.66 bitrate=4001.5kbits/s speed=7x\rERROR: boom\n"
        `shouldEqual` "ERROR: boom\n"

  describe "cookie retries" do
    it "resets progress after every failed attempt and never reports an update" do
      events <- liftEffect $ Ref.new []
      let
        record e = Ref.modify_ (_ <> [ e ]) events
        input = mkInput false "https://www.youtube.com/watch?v=abc123"
      outcome <- withBinary "/usr/bin/false" $ try $ ytdlpDownloadWithProgress (record <<< isReset) input
      isLeft outcome `shouldEqual` true
      seen <- liftEffect $ Ref.read events
      (Array.length seen > 1) `shouldEqual` true
      Array.all identity seen `shouldEqual` true

  describe "yt-dlp progress flags" do
    it "adds structured progress flags only when requested" do
      let input = mkInput false "https://www.youtube.com/watch?v=abc123"
      with <- liftEffect $ buildFlags true NoCookies input >>= _streamingArgs "u"
      without <- liftEffect $ buildFlags false NoCookies input >>= _streamingArgs "u"
      elem "--newline" with `shouldEqual` true
      elem "--progress-template" with `shouldEqual` true
      elem "never" with `shouldEqual` true
      elem "--newline" without `shouldEqual` false
      elem "--progress-template" without `shouldEqual` false

  describe "yt-dlp streaming FFI" do
    it "builds streaming args with stdout output and a terminal -- url" do
      let
        url = "https://www.youtube.com/watch?v=abc123"
        input = mkInput true url
      flags <- liftEffect $ buildFlags false NoCookies input
      args <- liftEffect $ _streamingArgs (inputUrlString input) flags
      elem "-" args `shouldEqual` true
      elem "--no-warnings" args `shouldEqual` true
      elem "--" args `shouldEqual` true
      last args `shouldEqual` Just url

    it "streams stdout without attaching data listeners or buffering output" do
      let
        url = "https://www.youtube.com/watch?v=abc123"
        input = mkInput true url
      flags <- liftEffect $ buildFlags false NoCookies input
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
      flags <- liftEffect $ buildFlags false NoCookies input
      withBinary "/usr/bin/false" do
        process <- liftEffect $ _spawnStreaming (inputUrlString input) flags
        result <- waitResult process
        result.failed `shouldEqual` true
        result.exitCode `shouldEqual` 1
        result.stdout `shouldEqual` ""
        result.stderr `shouldEqual` "[yt-dlp] exited with 1"
        ((Pattern "/usr/bin/false") `contains` result.command) `shouldEqual` true
