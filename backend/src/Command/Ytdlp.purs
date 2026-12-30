module Command.Ytdlp
  ( module Command.Ytdlp.Types
  , YtdlpDownloadResult(..)
  , ytdlpDownload
  , ytdlpDownloadWithProgress
  , ytdlpBinaryPath
  , toYtdlpResult
  ) where

import Prelude

import Command.Ytdlp.Flags (buildFlags, inputUrlString)
import Command.Ytdlp.Progress (attachProgress)
import Command.Ytdlp.Types
  ( ProgressHandler
  , YtdlpCookieSource(..)
  , YtdlpInput(..)
  , YtdlpProcess(..)
  , YtdlpProgress
  , YtdlpResult
  )
import Constants (mp4)
import Control.Monad.Error.Class (catchError)
import Data.Array (catMaybes, uncons)
import Data.Either (Either(..), either, note)
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.Nullable (Nullable, toMaybe)
import Data.Time.Duration (Milliseconds(..))
import Data.Foldable (sequence_, traverse_)
import Data.Traversable (traverse)
import Effect (Effect)
import Effect.Aff (Aff, apathize, delay, effectCanceler, makeAff)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Effect.Exception (Error, error)
import Foreign (Foreign)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Node.FS.Aff (rm)
import Node.Process (lookupEnv)
import Node.Stream as Stream
import Yoga.JSON (read_)

data YtdlpDownloadResult
  = YtdlpDownloadResult YtdlpResult
  | YtdlpDownloadProcess YtdlpProcess

foreign import data YtdlpSubprocess :: Type

foreign import _execYtdlp :: String -> Foreign -> Effect YtdlpSubprocess
foreign import _spawnStreamingYtdlp :: String -> Foreign -> Effect YtdlpSubprocess
foreign import _onYtdlpResult :: YtdlpSubprocess -> (Foreign -> Effect Unit) -> (Foreign -> Effect Unit) -> Effect Unit
foreign import _killYtdlp :: String -> YtdlpSubprocess -> Effect Boolean
foreign import _subprocessStdout :: YtdlpSubprocess -> Nullable (Stream.Readable ())
foreign import _subprocessStderr :: YtdlpSubprocess -> Nullable (Stream.Readable ())
foreign import _subprocessPid :: YtdlpSubprocess -> Nullable Int
foreign import _ytdlpConstantsPath :: Effect String
foreign import _copyFile :: String -> String -> Effect Unit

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

exportCookiesScriptUrl :: String
exportCookiesScriptUrl = "https://github.com/benkio/minsi/blob/main/start-minsi.sh"

startScriptRawUrl :: String
startScriptRawUrl = "https://raw.githubusercontent.com/benkio/minsi/main/start-minsi.sh"

ytdlpBinaryPath :: Effect String
ytdlpBinaryPath = _ytdlpConstantsPath

ytdlpDownload :: YtdlpInput -> Aff YtdlpDownloadResult
ytdlpDownload = downloadWithProgress Nothing

-- | Download via youtube-dl-exec, trying configured cookies first and then
-- | each supported browser store before giving up.
ytdlpDownloadWithProgress :: ProgressHandler -> YtdlpInput -> Aff YtdlpDownloadResult
ytdlpDownloadWithProgress onProgress = downloadWithProgress (Just onProgress)

downloadWithProgress :: Maybe ProgressHandler -> YtdlpInput -> Aff YtdlpDownloadResult
downloadWithProgress maybeOnProgress input@(YtdlpInput { filename, streaming }) = do
  -- Streaming stores nothing, so it must never touch the output folder: the
  -- filename is a YouTube id that could collide with a clip video's name.
  unless streaming do
    filepath <- liftEffect $ mp4 filename
    liftEffect $ log ("[Ytdlp] Delete " <> show filepath)
    apathize (rm filepath)
  configuredCookie <- liftEffect $ lookupEnv "YTDLP_COOKIES_FILE"
  fallbackCookie <- liftEffect $ lookupEnv "YT_DLP_COOKIES_FILE"
  let
    cookieSources =
      maybe [] (\p -> [ CookieFile p ]) configuredCookie
        <> maybe [] (\p -> [ CookieFile p ]) fallbackCookie
        <> [ NoCookies ]
        <> map BrowserCookies ytdlpSupportedBrowserCookies
  runtimeCookies <- catMaybes <$> traverse (prepareCookieSource filename) cookieSources
  tryCookies maybeOnProgress input streaming runtimeCookies

-- | A bad configured cookie file must not prevent the remaining fallbacks.
prepareCookieSource :: String -> YtdlpCookieSource -> Aff (Maybe YtdlpCookieSource)
prepareCookieSource _ NoCookies = pure (Just NoCookies)
prepareCookieSource _ (BrowserCookies browser) = pure (Just (BrowserCookies browser))
prepareCookieSource outputFilename (CookieFile path) =
  catchError
    ( do
        let runtimePath = "/tmp/minsi-cookies-" <> outputFilename <> ".txt"
        apathize (rm runtimePath)
        liftEffect $ _copyFile path runtimePath
        pure (Just (CookieFile runtimePath))
    )
    (\_ -> pure Nothing)

tryCookies :: Maybe ProgressHandler -> YtdlpInput -> Boolean -> Array YtdlpCookieSource -> Aff YtdlpDownloadResult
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
    ( \{ head: cookie, tail: rest } ->
        catchError
          (if streaming then streamingDownload onProgress cookie input else syncDownload onProgress cookie input)
          (\_ -> tryCookies onProgress input streaming rest)
    )
    (uncons cookies)

syncDownload :: Maybe ProgressHandler -> YtdlpCookieSource -> YtdlpInput -> Aff YtdlpDownloadResult
syncDownload onProgress cookie input = do
  subprocess <- liftEffect $ startYtdlp onProgress cookie input
  result <- waitFor subprocess
  if result.failed || result.exitCode /= 0 then liftEffect $ throwMinsiError (YtdlpError result.stderr)
  else pure $ YtdlpDownloadResult result

streamingDownload :: Maybe ProgressHandler -> YtdlpCookieSource -> YtdlpInput -> Aff YtdlpDownloadResult
streamingDownload onProgress cookie input = do
  subprocess <- liftEffect $ startYtdlp onProgress cookie input
  spawned <- waitSpawned subprocess
  liftEffect $ either
    (\err -> throwMinsiError (YtdlpError ("[Yt-dlp] 🚫 Stream spawned with Error: " <> show err)))
    (\_ -> log "[Yt-dlp] ✅ Stream spawned successfully")
    spawned
  liftEffect $ log "[Yt-dlp] ⏳ Wait 1s to check stream health"
  delay (Milliseconds 1000.0)
  liftEffect $ traverse_ checkStderrNotErrored (toMaybe (_subprocessStderr subprocess))
  liftEffect $ maybe
    (throwMinsiError (YtdlpError "[Yt-dlp] 🚫 Missing stardard output stream for process"))
    (\_ -> log "[Yt-dlp] ✅ Process has a standard ouput stream")
    (toMaybe (_subprocessStdout subprocess))
  pure $ YtdlpDownloadProcess (mkProcess subprocess)

checkStderrNotErrored :: Stream.Readable () -> Effect Unit
checkStderrNotErrored stream = do
  isErrored <- Stream.errored stream
  if isErrored then throwMinsiError (YtdlpError "[Yt-dlp] 🚫 Error Standard Output: errored")
  else log "[Yt-dlp] ✅ Error Standard output not errored"

startYtdlp :: Maybe ProgressHandler -> YtdlpCookieSource -> YtdlpInput -> Effect YtdlpSubprocess
startYtdlp maybeOnProgress cookie input@(YtdlpInput { streaming }) = do
  flags <- buildFlags cookie input
  let url = inputUrlString input
  -- tinyspawn buffers stdout, so streaming uses a direct spawn that only
  -- exposes the live stream and never retains video chunks in memory.
  subprocess <-
    if streaming then _spawnStreamingYtdlp url flags
    else _execYtdlp url flags
  -- Only attach stderr listeners when a caller wants progress: the default
  -- path must not buffer lines that nobody consumes.
  sequence_ (attachProgress <$> maybeOnProgress <*> toMaybe (_subprocessStderr subprocess))
  pure subprocess

waitFor :: YtdlpSubprocess -> Aff YtdlpResult
waitFor subprocess = makeAff \done -> do
  _onYtdlpResult subprocess (done <<< Right <<< toYtdlpResult false) (done <<< Right <<< toYtdlpResult true)
  pure $ effectCanceler $ void $ _killYtdlp "SIGTERM" subprocess

type RawProcessReply =
  { stdout :: Maybe String
  , stderr :: Maybe String
  , message :: Maybe String
  , exitCode :: Maybe Int
  , command :: Maybe String
  }

-- | Shapes a settled subprocess value (a result, or the error it was rejected
-- | with) into a result. A failed process always has a non-zero exit code and
-- | falls back to the error message when it has no stderr.
toYtdlpResult :: Boolean -> Foreign -> YtdlpResult
toYtdlpResult failed raw =
  { stdout: text _.stdout
  , stderr: if stderr == "" && failed then text _.message else stderr
  , exitCode: if failed && exitCode == 0 then 1 else exitCode
  , failed
  , command: text _.command
  }
  where
  reply = readImpl raw
  text field = fromMaybe "" (reply >>= field)
  stderr = text _.stderr
  exitCode = fromMaybe 0 (reply >>= _.exitCode)

  readImpl :: Foreign -> Maybe RawProcessReply
  readImpl = read_

waitSpawned :: YtdlpSubprocess -> Aff (Either Error Int)
waitSpawned subprocess =
  pure $ note (error "[Ytdlp] 🚫 Failed to spawn yt-dlp") (toMaybe (_subprocessPid subprocess) >>= validPid)
  where
  validPid pid = if pid > 0 then Just pid else Nothing

mkProcess :: YtdlpSubprocess -> YtdlpProcess
mkProcess subprocess = YtdlpProcess
  { stdout: map (\stream -> { stream }) (toMaybe (_subprocessStdout subprocess))
  , stderr: map (\stream -> { stream }) (toMaybe (_subprocessStderr subprocess))
  , getResult: waitFor subprocess
  , waitSpawned: waitSpawned subprocess
  , kill: liftEffect $ _killYtdlp "SIGTERM" subprocess
  , killForced: \_ -> liftEffect $ _killYtdlp "SIGKILL" subprocess
  }
