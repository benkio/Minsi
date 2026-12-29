module Dom.HTMLMediaElement where

import Data.Number (floor)
import Effect (Effect)
import Prelude
import Web.HTML.HTMLMediaElement (HTMLMediaElement, currentTime, load, pause, setSrc)

setMediaSrcAndLoad :: String -> HTMLMediaElement -> Effect Unit
setMediaSrcAndLoad url media = do
  pause media
  setSrc url media
  load media

-- | The media position in whole milliseconds (floored, the rounding the request applies to every
-- | subtitle cell), so a position written into a subtitle cell is the value Apply will read.
currentPositionMs :: HTMLMediaElement -> Effect Number
currentPositionMs media = (\seconds -> floor (seconds * 1000.0)) <$> currentTime media
