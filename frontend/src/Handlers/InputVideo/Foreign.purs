module Handlers.InputVideo.Foreign where

import Prelude

import Components.HtmlComponents (loadComponents, resultPreviewToMaybeVideo)
import Components.HtmlComponents.Lenses (_resultPreview)
import Data.Either (either)
import Data.Lens (view)
import Data.Maybe (Maybe(..), fromMaybe, isJust, maybe)
import Data.Nullable (Nullable, toMaybe, toNullable)
import Data.Foldable (traverse_)
import Data.Number (isNaN)
import Dom.HTMLVideoElement (getVideoTagCurrentTime, getVideoTagDuration, isVideoTagReady)
import Effect (Effect)
import Effect.Console (error, log)
import Effect.Exception (message, throwException, try)

type EmbedVideoConfig =
  { resultPreviewId :: String
  , videoId :: String
  , width :: Int
  , height :: Int
  , startTime :: Int
  }

-- | Thin bindings to the YouTube IFrame API; Foreign.js holds the player.
foreign import data YtPlayer :: Type

foreign import _getPlayer :: Effect (Nullable YtPlayer)
foreign import _setPlayer :: Nullable YtPlayer -> Effect Unit
foreign import _newPlayer :: EmbedVideoConfig -> Effect YtPlayer
foreign import _hasMethod :: String -> YtPlayer -> Boolean
foreign import _currentVideoId :: YtPlayer -> Effect (Nullable String)
foreign import _loadVideoById :: YtPlayer -> String -> Int -> Effect Unit
foreign import _getCurrentTime :: YtPlayer -> Effect Number
foreign import _getDuration :: YtPlayer -> Effect Number
foreign import _destroy :: YtPlayer -> Effect Unit

-- | The current IFrame player, if any.
currentPlayer :: Effect (Maybe YtPlayer)
currentPlayer = toMaybe <$> _getPlayer

-- | Runs an action on the current IFrame player, or answers the fallback when
-- | there is none.
withPlayer :: forall a. a -> (YtPlayer -> Effect a) -> Effect a
withPlayer fallback action = currentPlayer >>= maybe (pure fallback) action

-- | Logs a failure of the action and answers the fallback instead.
orLogged :: forall a. String -> a -> Effect a -> Effect a
orLogged label fallback action =
  try action >>= either (\e -> error (label <> ": " <> message e) *> pure fallback) pure

-- | Logs a failure of the action and rethrows it.
rethrowLogged :: forall a. String -> Effect a -> Effect a
rethrowLogged label action =
  try action >>= either (\e -> error (label <> ": " <> message e) *> throwException e) pure

-- | A duration the player reports once it is ready (NaN or 0 before that).
readyDuration :: Number -> Maybe Number
readyDuration duration = if not (isNaN duration) && duration > 0.0 then Just duration else Nothing

-- | Embeds the video: reuses the existing player unless it already shows this
-- | video, creates one when there is none.
embedIFrameVideo :: EmbedVideoConfig -> Effect Unit
embedIFrameVideo config = currentPlayer >>= maybe createPlayer reusePlayer
  where
  createPlayer = do
    player <- rethrowLogged "Error creating YouTube player" (_newPlayer config)
    _setPlayer (toNullable (Just player))
    log "Player created successfully"

  reusePlayer player = do
    current <- loadedVideoId player
    if current == Just config.videoId then log "Video ID is the same, skipping reload"
    else loadVideo player

  loadVideo player = do
    log "Create YT Player"
    rethrowLogged "Error loading video" (_loadVideoById player config.videoId config.startTime)
    log "Video loaded using loadVideoById"

-- | The id of the video the player shows; Nothing when it cannot be read.
loadedVideoId :: YtPlayer -> Effect (Maybe String)
loadedVideoId player
  | _hasMethod "getVideoData" player = either (const Nothing) toMaybe <$> try (_currentVideoId player)
  | otherwise = pure Nothing

destroyIFramePlayer :: Effect Unit
destroyIFramePlayer = do
  currentPlayer >>= traverse_ destroy
  _setPlayer (toNullable Nothing)
  where
  destroy player =
    when (_hasMethod "destroy" player) $
      orLogged "Error destroying YT player" unit (_destroy player)

getIFramePlayerCurrentTime :: Effect Number
getIFramePlayerCurrentTime = withPlayer 0.0 \player ->
  if _hasMethod "getCurrentTime" player then orLogged "Error calling getCurrentTime" 0.0 (_getCurrentTime player)
  else pure 0.0

getIFrameVideoDuration :: Effect Number
getIFrameVideoDuration = withPlayer fallbackDuration \player ->
  if _hasMethod "getDuration" player then
    fromMaybe fallbackDuration <<< readyDuration <$> orLogged "Error calling getDuration" 0.0 (_getDuration player)
  else pure fallbackDuration
  where
  fallbackDuration = 100.0

isIFramePlayerReady :: Effect Boolean
isIFramePlayerReady = withPlayer false \player ->
  if _hasMethod "getDuration" player && _hasMethod "getCurrentTime" player then
    either (const false) (isJust <<< readyDuration) <$> try (_getDuration player)
  else pure false

getPlayerCurrentTime :: Effect Number
getPlayerCurrentTime = do
  components <- loadComponents
  let resultPreview = view _resultPreview components
  maybe getIFramePlayerCurrentTime getVideoTagCurrentTime (resultPreviewToMaybeVideo resultPreview)

getVideoDuration :: Effect Number
getVideoDuration = do
  components <- loadComponents
  let resultPreview = view _resultPreview components
  maybe getIFrameVideoDuration getVideoTagDuration (resultPreviewToMaybeVideo resultPreview)

isPlayerReady :: Effect Boolean
isPlayerReady = do
  components <- loadComponents
  let resultPreview = view _resultPreview components
  maybe isIFramePlayerReady isVideoTagReady (resultPreviewToMaybeVideo resultPreview)
