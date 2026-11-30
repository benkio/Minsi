module Command.Ytdlp.Flags where

import Prelude

import Command.Ytdlp.Progress (progressMarker)
import Command.Ytdlp.Types (YtdlpCookieSource(..), YtdlpInput(..))
import Constants (mp4)
import Conversion.Time (millisecondsToSecondsString)
import Conversion.VideoUrlExtraction (toCanonicalYoutubeWatchUrl)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Nullable (toNullable)
import Data.URL (toString)
import Effect (Effect)
import Foreign (Foreign)
import Unsafe.Coerce (unsafeCoerce)

-- | Structured progress lines: a marker prefix followed by the progress object
-- | as JSON, parsed by `Command.Ytdlp.Progress`.
progressTemplate :: String
progressTemplate = "download:" <> progressMarker <> "%(progress)j"

-- | Progress flags are opt-in: without a handler nobody consumes the extra
-- | lines, and they would only be buffered.
onlyWhen :: forall a. Boolean -> a -> Maybe a
onlyWhen condition value = if condition then Just value else Nothing

inputUrlString :: YtdlpInput -> String
inputUrlString (YtdlpInput { url }) = toString (fromMaybe url (toCanonicalYoutubeWatchUrl url))

-- | `withProgress` adds the structured progress flags.
-- | youtube-dl-exec's argument builder (dargs) drops Nullable values and
-- | turns booleans into --flag/--no-flag, so the record can be passed as-is.
buildFlags :: Boolean -> YtdlpCookieSource -> YtdlpInput -> Effect Foreign
buildFlags withProgress cookieSource (YtdlpInput { filename, maybeStart, maybeEnd, streaming }) = do
  filepath <- mp4 filename
  pure $ unsafeCoerce
    { output: if streaming then "-" else filepath
    , format: "bv*[ext=mp4][protocol!=m3u8][protocol!=m3u8_native]+ba[ext=m4a]/b[ext=mp4][protocol!=m3u8][protocol!=m3u8_native]"
    , mergeOutputFormat: "mp4"
    , forceKeyframesAtCuts: true
    , forceOverwrites: true
    , jsRuntimes: "node"
    , noWarnings: true
    , newline: toNullable $ onlyWhen withProgress true
    , color: toNullable $ onlyWhen withProgress "never"
    , progressTemplate: toNullable $ onlyWhen withProgress progressTemplate
    , downloadSections: toNullable $ case maybeStart, maybeEnd of
        Just start, Just end -> Just ("*" <> millisecondsToSecondsString start (Just '.') <> "-" <> millisecondsToSecondsString end (Just '.'))
        _, _ -> Nothing
    , cookies: toNullable $ case cookieSource of
        CookieFile path -> Just path
        _ -> Nothing
    , cookiesFromBrowser: toNullable $ case cookieSource of
        BrowserCookies browser -> Just browser
        _ -> Nothing
    }
