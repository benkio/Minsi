module Command.Ytdlp
  ( module Command.Ytdlp.Types
  , YtdlpDownloadResult(..)
  , ytdlpDownload
  , ytdlpDownloadWithProgress
  , ytdlpDownloadTracked
  , ytdlpDownloadTrackedWithProgress
  , ytdlpBinaryPath
  ) where

import Prelude

import Command.Command (trackProcess)
import Command.Ytdlp.Flags (buildFlags, inputUrlString)
import Command.Ytdlp.Progress (attachProgress)
import Command.Ytdlp.Types
  ( ProgressHandler
  , YtdlpCookieSource(..)
  , YtdlpInput(..)
  , YtdlpProcess(..)
  , YtdlpProgress
  , YtdlpResult
  , processGetResult
  , processKillable
  )
import Constants (mp4)
import Control.Monad.Error.Class (catchError, throwError)
import Data.Array (catMaybes, uncons)
import Data.Either (Either(..))
import Data.Maybe (Maybe(..), maybe)
import Data.Nullable (Nullable, toMaybe)
import Data.Time.Duration (Milliseconds(..))
import Data.Traversable (traverse)
import Domain.ProcessStatus (ProcessStatus(..))
import Effect (Effect)
import Effect.Aff (Aff, apathize, delay, effectCanceler, makeAff)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Effect.Exception (Error, error)
import Foreign (Foreign)
import InMemoryDB (Filename, KillableProcess(..), Store, lookupProcessStatus, unregisterProcess)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Node.FS.Aff (rm)
import Node.Process (lookupEnv)
import Node.Stream as Stream

data YtdlpDownloadResult
  = YtdlpDownloadResult YtdlpResult
  | YtdlpDownloadProcess YtdlpProcess

foreign import data YtdlpSubprocess :: Type

foreign import _execYtdlp :: String -> Foreign -> Effect YtdlpSubprocess
foreign import _spawnStreamingYtdlp :: String -> Foreign -> Effect YtdlpSubprocess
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
ytdlpDownload = downloadWithProgress Nothing Nothing

ytdlpDownloadWithProgress :: ProgressHandler -> YtdlpInput -> Aff YtdlpDownloadResult
ytdlpDownloadWithProgress onProgress = downloadWithProgress Nothing (Just onProgress)

-- | Download as part of a tracked compute job. The library-launched
-- | subprocess is registered so the cancel endpoint can terminate only this
-- | computation.
ytdlpDownloadTracked :: Store -> YtdlpInput -> Aff YtdlpDownloadResult
ytdlpDownloadTracked store = downloadWithProgress (Just store) Nothing

ytdlpDownloadTrackedWithProgress :: Maybe Store -> ProgressHandler -> YtdlpInput -> Aff YtdlpDownloadResult
ytdlpDownloadTrackedWithProgress maybeStore onProgress = downloadWithProgress maybeStore (Just onProgress)

downloadWithProgress :: Maybe Store -> Maybe ProgressHandler -> YtdlpInput -> Aff YtdlpDownloadResult
downloadWithProgress maybeStore maybeOnProgress input@(YtdlpInput { filename, streaming }) = do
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
  tryCookies maybeStore maybeOnProgress input streaming runtimeCookies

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

tryCookies :: Maybe Store -> Maybe ProgressHandler -> YtdlpInput -> Boolean -> Array YtdlpCookieSource -> Aff YtdlpDownloadResult
tryCookies maybeStore maybeOnProgress input@(YtdlpInput { filename }) streaming cookies =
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
    ( \{ head: cookie, tail: rest } -> do
        cancelledBeforeAttempt <- isCancelled maybeStore filename
        if cancelledBeforeAttempt then cancelledError
        else
          catchError
            ( if streaming then streamingDownload maybeStore maybeOnProgress cookie input
              else syncDownload maybeStore maybeOnProgress cookie input
            )
            ( \_ -> do
                cancelledAfterAttempt <- isCancelled maybeStore filename
                if cancelledAfterAttempt then cancelledError
                else tryCookies maybeStore maybeOnProgress input streaming rest
            )
    )
    (uncons cookies)
  where
  cancelledError = liftEffect $ throwMinsiError (YtdlpError "Computation cancelled")

isCancelled :: Maybe Store -> Filename -> Aff Boolean
isCancelled Nothing _ = pure false
isCancelled (Just store) filename = do
  status <- liftEffect $ lookupProcessStatus filename store
  pure $ case status of
    Just { processStatus: Cancelled } -> true
    _ -> false

-- | Release just this attempt's handle; concurrent downloads using the same
-- | filename keep their own registrations.
untrackProcess :: Maybe Store -> Filename -> YtdlpProcess -> Aff Unit
untrackProcess Nothing _ _ = pure unit
untrackProcess (Just store) filename process =
  liftEffect $ unregisterProcess filename (processKillable process) store

syncDownload :: Maybe Store -> Maybe ProgressHandler -> YtdlpCookieSource -> YtdlpInput -> Aff YtdlpDownloadResult
syncDownload maybeStore maybeOnProgress cookie input@(YtdlpInput { filename }) = do
  subprocess <- liftEffect $ startYtdlp maybeOnProgress cookie input
  let process = mkProcess subprocess
  trackProcess maybeStore filename (processKillable process)
  result <- catchError (processGetResult process) \e -> do
    untrackProcess maybeStore filename process
    throwError e
  untrackProcess maybeStore filename process
  if result.failed || result.exitCode /= 0 then liftEffect $ throwMinsiError (YtdlpError result.stderr)
  else pure $ YtdlpDownloadResult result

streamingDownload :: Maybe Store -> Maybe ProgressHandler -> YtdlpCookieSource -> YtdlpInput -> Aff YtdlpDownloadResult
streamingDownload maybeStore maybeOnProgress cookie input@(YtdlpInput { filename }) = do
  subprocess <- liftEffect $ startYtdlp maybeOnProgress cookie input
  let process = mkProcess subprocess
  trackProcess maybeStore filename (processKillable process)
  spawned <- waitSpawned subprocess
  case spawned of
    Left err -> do
      untrackProcess maybeStore filename process
      liftEffect $ throwMinsiError (YtdlpError ("[Yt-dlp] 🚫 Stream spawned with Error: " <> show err))
    Right _ -> liftEffect $ log "[Yt-dlp] ✅ Stream spawned successfully"
  liftEffect $ log "[Yt-dlp] ⏳ Wait 1s to check stream health"
  delay (Milliseconds 1000.0)
  stderrStream <- liftEffect $ pure $ toMaybe (_subprocessStderr subprocess)
  case stderrStream of
    Nothing -> pure unit
    Just stream -> do
      isErrored <- liftEffect $ Stream.errored stream
      if isErrored then do
        untrackProcess maybeStore filename process
        liftEffect $ throwMinsiError (YtdlpError "[Yt-dlp] 🚫 Error Standard Output: errored")
      else liftEffect $ log "[Yt-dlp] ✅ Error Standard output not errored"
  stdoutStream <- liftEffect $ pure $ toMaybe (_subprocessStdout subprocess)
  case stdoutStream of
    Nothing -> do
      untrackProcess maybeStore filename process
      liftEffect $ throwMinsiError (YtdlpError "[Yt-dlp] 🚫 Missing stardard output stream for process")
    Just _ -> liftEffect $ log "[Yt-dlp] ✅ Process has a standard ouput stream"
  pure $ YtdlpDownloadProcess process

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
  case maybeOnProgress of
    Nothing -> pure unit
    Just onProgress ->
      maybe (pure unit) (attachProgress onProgress) (toMaybe (_subprocessStderr subprocess))
  pure subprocess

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
  , handle: KillableProcess { killForced: \_ -> liftEffect $ _killYtdlp "SIGKILL" subprocess }
  }
