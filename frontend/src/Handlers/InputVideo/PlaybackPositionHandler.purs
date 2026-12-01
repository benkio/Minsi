module Handlers.InputVideo.PlaybackPositionHandler where

import Conversion.Time (formatClock)
import Effect (Effect)
import Handlers.InputVideo.Foreign (getPlayerCurrentTime, isPlayerReady)
import Prelude
import Web.DOM.Node (setTextContent, textContent)
import Web.HTML.HTMLParagraphElement as HP

updatePlaybackPosition :: HP.HTMLParagraphElement -> Effect Unit
updatePlaybackPosition playbackPosition = do
  playerReady <- isPlayerReady
  currentTime <- getPlayerCurrentTime
  let
    node = HP.toNode playbackPosition
    newValue = formatClock (currentTime * 1000.0)
  oldValue <- textContent node
  when (playerReady && oldValue /= newValue) $ setTextContent newValue node
