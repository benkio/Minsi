module Command.Ytdlp where

import Prelude

import Constants (mp4)
import Control.Monad.Error.Class (catchError)
import Conversion.Time (millisecondsToSecondsString)
import Conversion.VideoUrlExtraction (toCanonicalYoutubeWatchUrl)
import Data.Array (uncons)
import Data.Either (Either(..))
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.Nullable (Nullable, toMaybe, toNullable)
import Data.Posix (Pid)
import Data.Time.Duration (Milliseconds(..))
import Data.Traversable (traverse)
import Data.URL (URL, toString)
import Effect (Effect)
import Effect.Aff (Aff, apathize, delay)
import Effect.Aff.Compat (EffectFnAff, fromEffectFnAff)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Effect.Exception (Error)
import Foreign (Foreign)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Node.ChildProcess.Types (Exit(..))
import Node.Errors.SystemError (SystemError)
import Node.FS.Aff (rm)
import Node.Library.Execa (ExecaProcess, ExecaResult)
import Node.Process (lookupEnv)
import Node.Stream (Readable)
import Node.Stream as Stream
import Unsafe.Coerce (unsafeCoerce)

newtype YtdlpInput = YtdlpInput
  { url :: URL
  , filename :: String
  , maybeStart :: Maybe Milliseconds
  , maybeEnd :: Maybe Milliseconds
  , streaming :: Boolean
  }

data YtdlpDownloadResult
  = YtdlpDownloadResult ExecaResult
  | YtdlpDownloadProcess ExecaProcess

data YtdlpCookieSource
  = NoCookies
  | BrowserCookies String
  | CookieFile String

type YtdlpProgress =
  { percent :: Maybe Number
  , raw :: String
  }

type RawYtdlpResult =
  { stdout :: String
  , stderr :: String
  , exitCode :: Int
  , failed :: Boolean
  , command :: String
  }

foreign import data YtdlpSubprocess :: Type

foreign import _runYtdlp :: String -> Foreign -> (Nullable Number -> String -> Effect Unit) -> EffectFnAff RawYtdlpResult
foreign import _execYtdlp :: String -> Foreign -> (Nullable Number -> String -> Effect Unit) -> EffectFnAff YtdlpSubprocess
foreign import _subprocessStdout :: YtdlpSubprocess -> Nullable (Readable ())
foreign import _subprocessStderr :: YtdlpSubprocess -> Nullable (Readable ())
foreign import _subprocessPid :: YtdlpSubprocess -> Nullable Int
foreign import _waitSubprocess :: YtdlpSubprocess -> EffectFnAff RawYtdlpResult
foreign import _onSubprocessSpawn :: YtdlpSubprocess -> EffectFnAff Int
foreign import _killSubprocess :: YtdlpSubprocess -> Effect Boolean
foreign import _ytdlpConstantsPath :: Effect String
foreign import _copyFile :: String -> String -> Effect Unit
foreign import processStdout :: Foreign
foreign import processStderr :: Foreign

ytdlpSupportedBrowserCookies :: Array String
ytdlpSupportedBrowserCookies =
  [ "chrome"
  , "chromium"
  , "firefox"
  , "brave"
  , "safari"
  , "edge"
  , "opera"
  , "vivaldi"
  , "whale"
  ]

ytdlpTimeout :: Maybe Milliseconds
ytdlpTimeout = Nothing

exportCookiesScriptUrl :: String
exportCookiesScriptUrl = "https://github.com/benkio/minsi/blob/main/start-minsi.sh"

startScriptRawUrl :: String
startScriptRawUrl = "https://raw.githubusercontent.com/benkio/minsi/main/start-minsi.sh"

ytdlpBinaryPath :: Effect String
ytdlpBinaryPath = _ytdlpConstantsPath

-- | Public API: download using yt-dlp via youtube-dl-exec.
ytdlpDownload :: YtdlpInput -> Aff YtdlpDownloadResult
ytdlpDownload = ytdlpDownloadWithProgress (const (pure unit))

-- | Like 'ytdlpDownload', but emits progress lines/events for future UI use.
ytdlpDownloadWithProgress :: (YtdlpProgress -> Effect Unit) -> YtdlpInput -> Aff YtdlpDownloadResult
ytdlpDownloadWithProgress onProgress input@(YtdlpInput { filename, streaming }) = do
  filepath <- liftEffect do
    fp <- mp4 filename
    log ("[Ytdlp] Delete " <> show fp)
    pure fp
  apathize (rm filepath)
  maybeCookieFile <- liftEffect $ lookupEnv "YTDLP_COOKIES_FILE"
  maybeYtDlpCookieFile <- liftEffect $ lookupEnv "YT_DLP_COOKIES_FILE"
  let
    cookieFileSource = case maybeCookieFile of
      Just cookieFile -> Just (CookieFile cookieFile)
      Nothing -> map CookieFile maybeYtDlpCookieFile
    cookieSources = maybe [] pure cookieFileSource <> [ NoCookies ] <> map BrowserCookies ytdlpSupportedBrowserCookies
  runtimeCookieSources <- traverse (prepareCookieSource filename) cookieSources
  tryCookies onProgress input streaming runtimeCookieSources

-- | Kept for API compatibility.
getYtdlpOutputUrl :: YtdlpCookieSource -> YtdlpInput -> Aff ExecaProcess
getYtdlpOutputUrl cookieSource input = do
  subprocess <- execYtdlp cookieSource input (const (pure unit))
  pure $ mkExecaProcess input subprocess

prepareCookieSource :: String -> YtdlpCookieSource -> Aff YtdlpCookieSource
prepareCookieSource _ NoCookies = pure NoCookies
prepareCookieSource _ (BrowserCookies browser) = pure (BrowserCookies browser)
prepareCookieSource outputFilename (CookieFile cookiePath) = do
  let runtimeCookiePath = "/tmp/minsi-cookies-" <> outputFilename <> ".txt"
  apathize (rm runtimeCookiePath)
  liftEffect $ copyFile cookiePath runtimeCookiePath
  pure (CookieFile runtimeCookiePath)

tryCookies :: (YtdlpProgress -> Effect Unit) -> YtdlpInput -> Boolean -> Array YtdlpCookieSource -> Aff YtdlpDownloadResult
tryCookies onProgress input streaming cookies =
  maybe
    ( liftEffect $ throwMinsiError
        ( YtdlpError
            ( "All yt-dlp cookie attempts failed."
                <> "<br>"
                <> "Download and run start-minsi.sh to export cookies and launch Docker with YTDLP_COOKIES_FILE."
                <> "<br>"
                <> "curl -fsSL "
                <> startScriptRawUrl
                <> " -o start-minsi.sh && chmod +x start-minsi.sh && ./start-minsi.sh"
                <> "<br>"
                <> exportCookiesScriptUrl
            )
        )
    )
    ( \{ head: c, tail: cs } ->
        catchError
          ( if streaming then streamingDownload onProgress c input
            else syncDownload onProgress c input
          )
          (\_ -> tryCookies onProgress input streaming cs)
    )
    (uncons cookies)

syncDownload :: (YtdlpProgress -> Effect Unit) -> YtdlpCookieSource -> YtdlpInput -> Aff YtdlpDownloadResult
syncDownload onProgress cookie input = do
  raw <- runYtdlp cookie input onProgress
  let result = mkExecaResult raw
  case result.exit of
    Normally 0 -> pure $ YtdlpDownloadResult result
    _ -> liftEffect $ throwMinsiError (YtdlpError result.message)

streamingDownload :: (YtdlpProgress -> Effect Unit) -> YtdlpCookieSource -> YtdlpInput -> Aff YtdlpDownloadResult
streamingDownload onProgress cookie input = do
  subprocess <- execYtdlp cookie input onProgress
  spawnedResult <- waitSpawned subprocess
  case spawnedResult of
    Left err -> liftEffect $ throwMinsiError (YtdlpError ("[Yt-dlp] 🚫 Stream spawned with Error: " <> show err))
    Right _ -> liftEffect $ log "[Yt-dlp] ✅ Stream spawned successfully"
  liftEffect $ log "[Yt-dlp] ⏳ Wait 1s to check stream health"
  delay (Milliseconds 1000.0)
  let stderrStream = toMaybe (_subprocessStderr subprocess)
  _ <- liftEffect $ maybe (pure unit)
    ( \s -> do
        isErrored <- Stream.errored s
        if isErrored then throwMinsiError (YtdlpError "[Yt-dlp] 🚫 Error Standard Output: errored")
        else log "[Yt-dlp] ✅ Error Standard output not errored"
    )
    stderrStream
  let stdoutStream = toMaybe (_subprocessStdout subprocess)
  liftEffect $ maybe
    (throwMinsiError (YtdlpError "[Yt-dlp] 🚫 Missing stardard output stream for process"))
    (const $ log "[Yt-dlp] ✅ Process has a standard ouput stream")
    stdoutStream
  pure $ YtdlpDownloadProcess (mkExecaProcess input subprocess)

runYtdlp :: YtdlpCookieSource -> YtdlpInput -> (YtdlpProgress -> Effect Unit) -> Aff RawYtdlpResult
runYtdlp cookieSource input onProgress = do
  flags <- liftEffect $ buildFlags cookieSource input
  let url = inputUrlString input
  fromEffectFnAff (_runYtdlp url flags (mkProgressCb onProgress))

execYtdlp :: YtdlpCookieSource -> YtdlpInput -> (YtdlpProgress -> Effect Unit) -> Aff YtdlpSubprocess
execYtdlp cookieSource input onProgress = do
  flags <- liftEffect $ buildFlags cookieSource input
  let url = inputUrlString input
  fromEffectFnAff (_execYtdlp url flags (mkProgressCb onProgress))

inputUrlString :: YtdlpInput -> String
inputUrlString (YtdlpInput { url }) = toString (fromMaybe url (toCanonicalYoutubeWatchUrl url))

mkProgressCb :: (YtdlpProgress -> Effect Unit) -> Nullable Number -> String -> Effect Unit
mkProgressCb onProgress maybePercent raw =
  onProgress { percent: toMaybe maybePercent, raw }

buildFlags :: YtdlpCookieSource -> YtdlpInput -> Effect Foreign
buildFlags cookieSource (YtdlpInput { filename, maybeStart, maybeEnd, streaming }) = do
  filepath <- mp4 filename
  pure $ toForeignFlags
    { output: if streaming then "-" else filepath
    , format: "bv*[ext=mp4][protocol!=m3u8][protocol!=m3u8_native]+ba[ext=m4a]/b[ext=mp4][protocol!=m3u8][protocol!=m3u8_native]"
    , mergeOutputFormat: "mp4"
    , forceKeyframesAtCuts: true
    , forceOverwrites: true
    , jsRuntimes: "node"
    , noWarnings: true
    , downloadSections: toNullable $ case maybeStart, maybeEnd of
        Just start, Just end -> Just ("*" <> millisecondsToSecondsString start (Just '.') <> "-" <> millisecondsToSecondsString end (Just '.'))
        _, _ -> Nothing
    , cookies: toNullable $ case cookieSource of
        CookieFile p -> Just p
        _ -> Nothing
    , cookiesFromBrowser: toNullable $ case cookieSource of
        BrowserCookies b -> Just b
        _ -> Nothing
    }

foreign import toForeignFlags
  :: { output :: String
     , format :: String
     , mergeOutputFormat :: String
     , forceKeyframesAtCuts :: Boolean
     , forceOverwrites :: Boolean
     , jsRuntimes :: String
     , noWarnings :: Boolean
     , downloadSections :: Nullable String
     , cookies :: Nullable String
     , cookiesFromBrowser :: Nullable String
     }
  -> Foreign

mkExecaResult :: RawYtdlpResult -> ExecaResult
mkExecaResult raw =
  { originalMessage: Nothing
  , message: if raw.failed then raw.stderr else ""
  , shortMessage: if raw.failed then raw.stderr else ""
  , escapedCommand: raw.command
  , exit: Normally raw.exitCode
  , exitCode: Just raw.exitCode
  , pid: Nothing
  , signal: Nothing
  , signalDescription: Nothing
  , stdout: raw.stdout
  , stderr: raw.stderr
  , stdinError: Nothing
  , stdoutError: Nothing
  , stderrError: Nothing
  , timedOut: false
  , canceled: false
  , killed: false
  }

mkExecaProcess :: YtdlpInput -> YtdlpSubprocess -> ExecaProcess
mkExecaProcess (YtdlpInput { filename }) subprocess =
  { cancel: void $ liftEffect $ _killSubprocess subprocess
  , getResult: mkGetResult subprocess
  , getResult': \_ -> mkGetResult subprocess
  , unsafeChannelRef: pure unit
  , unsafeChannelUnref: pure unit
  , connected: pure false
  , disconnect: pure unit
  , kill: liftEffect $ _killSubprocess subprocess
  , killForced: \_ -> liftEffect $ _killSubprocess subprocess
  , killForcedWithSignal: \_ _ -> liftEffect $ _killSubprocess subprocess
  , killWithSignal: \_ -> liftEffect $ _killSubprocess subprocess
  , killed: pure false
  , childProcess: unsafeCoerce subprocess
  , ref: pure unit
  , unref: pure unit
  , spawnArgs: []
  , spawnFile: "youtube-dl-exec"
  , waitSpawned: waitSpawned subprocess
  , stdin: Nothing
  , stdout: mkStdout subprocess
  , stderr: mkStderr subprocess
  }
  where
  _ = filename

mkGetResult :: YtdlpSubprocess -> Aff ExecaResult
mkGetResult subprocess = mkExecaResult <$> fromEffectFnAff (_waitSubprocess subprocess)

waitSpawned :: YtdlpSubprocess -> Aff (Either SystemError Pid)
waitSpawned subprocess = do
  e <- catchError (Right <$> fromEffectFnAff (_onSubprocessSpawn subprocess)) (pure <<< Left <<< unsafeCoerceError)
  pure $ case e of
    Right pidInt -> Right (unsafeCoerce pidInt)
    Left err -> Left err

unsafeCoerceError :: Error -> SystemError
unsafeCoerceError = unsafeCoerce

mkStdout :: YtdlpSubprocess -> Maybe { stream :: Readable (), pipeToParentStdout :: Aff Unit }
mkStdout subprocess = toMaybe (_subprocessStdout subprocess) <#> \stream ->
  { stream
  , pipeToParentStdout: liftEffect $ void $ Stream.pipe stream (unsafeCoerce processStdout)
  }

mkStderr :: YtdlpSubprocess -> Maybe { stream :: Readable (), pipeToParentStderr :: Aff Unit }
mkStderr subprocess = toMaybe (_subprocessStderr subprocess) <#> \stream ->
  { stream
  , pipeToParentStderr: liftEffect $ void $ Stream.pipe stream (unsafeCoerce processStderr)
  }

copyFile :: String -> String -> Effect Unit
copyFile = _copyFile
