module Command.Ytdlp
  ( module Command.Ytdlp.Types
  , YtdlpDownloadResult(..)
  , ytdlpDownload
  , ytdlpDownloadWithProgress
  , ytdlpBinaryPath
  ) where

import Prelude

import Command.Ytdlp.Flags (buildFlags, inputUrlString)
import Command.Ytdlp.Progress (aggregateProgress, attachLines, progressStreams)
import Command.Ytdlp.Types
  ( ProgressEvent(..)
  , ProgressHandler
  , YtdlpCookieSource(..)
  , YtdlpInput(..)
  , YtdlpProcess(..)
  , YtdlpResult
  )
import Constants (mp4)
import Control.Monad.Error.Class (catchError)
import Data.Array (catMaybes, uncons)
import Data.Either (Either(..))
import Data.Foldable (for_, traverse_)
import Data.Maybe (Maybe(..), isJust, maybe)
import Data.Nullable (Nullable, toMaybe)
import Data.Time.Duration (Milliseconds(..))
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

data YtdlpDownloadResult
  = YtdlpDownloadResult YtdlpResult
  | YtdlpDownloadProcess YtdlpProcess

foreign import data YtdlpSubprocess :: Type

foreign import _execYtdlp :: String -> Foreign -> Effect YtdlpSubprocess
foreign import _spawnDirectYtdlp :: String -> Foreign -> Effect YtdlpSubprocess
foreign import _onYtdlpResult :: YtdlpSubprocess -> (YtdlpResult -> Effect Unit) -> Effect Unit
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
-- | each supported browser store before giving up. Because stdout carries the
-- | progress lines, the handler variant never returns captured stdout
-- | (`YtdlpResult.stdout` is ""); use `ytdlpDownload` when stdout is needed.
ytdlpDownloadWithProgress :: ProgressHandler -> YtdlpInput -> Aff YtdlpDownloadResult
ytdlpDownloadWithProgress onProgress = downloadWithProgress (Just onProgress)

downloadWithProgress :: Maybe ProgressHandler -> YtdlpInput -> Aff YtdlpDownloadResult
downloadWithProgress maybeOnProgress input@(YtdlpInput { filename, streaming }) = do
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
          (\_ -> resetProgress onProgress *> tryCookies onProgress input streaming rest)
    )
    (uncons cookies)

-- | A failed attempt must not leave its percentage on screen while the next
-- | cookie source starts over: `ProgressReset` tells the handler to clear it.
resetProgress :: Maybe ProgressHandler -> Aff Unit
resetProgress onProgress = liftEffect $ for_ onProgress \handler -> handler ProgressReset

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
  case spawned of
    Left err -> liftEffect $ throwMinsiError (YtdlpError ("[Yt-dlp] 🚫 Stream spawned with Error: " <> show err))
    Right _ -> liftEffect $ log "[Yt-dlp] ✅ Stream spawned successfully"
  liftEffect $ log "[Yt-dlp] ⏳ Wait 1s to check stream health"
  delay (Milliseconds 1000.0)
  stderrStream <- liftEffect $ pure $ toMaybe (_subprocessStderr subprocess)
  case stderrStream of
    Nothing -> pure unit
    Just stream -> do
      isErrored <- liftEffect $ Stream.errored stream
      if isErrored then liftEffect $ throwMinsiError (YtdlpError "[Yt-dlp] 🚫 Error Standard Output: errored")
      else liftEffect $ log "[Yt-dlp] ✅ Error Standard output not errored"
  stdoutStream <- liftEffect $ pure $ toMaybe (_subprocessStdout subprocess)
  case stdoutStream of
    Nothing -> liftEffect $ throwMinsiError (YtdlpError "[Yt-dlp] 🚫 Missing stardard output stream for process")
    Just _ -> liftEffect $ log "[Yt-dlp] ✅ Process has a standard ouput stream"
  pure $ YtdlpDownloadProcess (mkProcess subprocess)

startYtdlp :: Maybe ProgressHandler -> YtdlpCookieSource -> YtdlpInput -> Effect YtdlpSubprocess
startYtdlp maybeOnProgress cookie input@(YtdlpInput { streaming }) = do
  flags <- buildFlags (isJust maybeOnProgress) cookie input
  let url = inputUrlString input
  -- tinyspawn buffers every stdout chunk, so streaming downloads (media on
  -- stdout) and progress-reporting downloads (one JSON line per update) use a
  -- direct spawn that only exposes the live streams and never retains output.
  subprocess <-
    if streaming || isJust maybeOnProgress then _spawnDirectYtdlp url flags
    else _execYtdlp url flags
  -- Only attach listeners when a caller wants progress: the default path must
  -- not buffer lines that nobody consumes.
  for_ maybeOnProgress \onProgress -> do
    aggregated <- aggregateProgress (sectionSeconds input) onProgress
    traverse_ (attachLines aggregated)
      ( progressStreams streaming
          (toMaybe (_subprocessStdout subprocess))
          (toMaybe (_subprocessStderr subprocess))
      )
  pure subprocess

sectionSeconds :: YtdlpInput -> Maybe Number
sectionSeconds (YtdlpInput { maybeStart, maybeEnd }) = case maybeStart, maybeEnd of
  Just (Milliseconds start), Just (Milliseconds end) -> Just ((end - start) / 1000.0)
  _, _ -> Nothing

waitFor :: YtdlpSubprocess -> Aff YtdlpResult
waitFor subprocess = makeAff \done -> do
  _onYtdlpResult subprocess (done <<< Right)
  pure $ effectCanceler $ void $ _killYtdlp "SIGTERM" subprocess

waitSpawned :: YtdlpSubprocess -> Aff (Either Error Int)
waitSpawned subprocess = do
  let maybePid = toMaybe (_subprocessPid subprocess)
  pure $ case maybePid of
    Just pid | pid > 0 -> Right pid
    _ -> Left (error "[Ytdlp] 🚫 Failed to spawn yt-dlp")

mkProcess :: YtdlpSubprocess -> YtdlpProcess
mkProcess subprocess = YtdlpProcess
  { stdout: map (\stream -> { stream }) (toMaybe (_subprocessStdout subprocess))
  , stderr: map (\stream -> { stream }) (toMaybe (_subprocessStderr subprocess))
  , getResult: waitFor subprocess
  , waitSpawned: waitSpawned subprocess
  , kill: liftEffect $ _killYtdlp "SIGTERM" subprocess
  , killForced: \_ -> liftEffect $ _killYtdlp "SIGKILL" subprocess
  }
