module Command.Ffmpeg.Gif where

import Prelude

import Command.Command (runTrackedCommand)
import Command.Ffmpeg.Base (baseFlagsInput, baseFlagsOutput)
import Constants (mp4, gif, srt)
import Conversion.Time (millisecondsToSecondsString)
import Data.Array (mapWithIndex, null, singleton)
import Data.Foldable (fold)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Effect (Effect)
import Effect.Aff (Aff, apathize, finally)
import Effect.Class (liftEffect)
import Effect.Console (log)
import InMemoryDB (Store)
import MinsiErrors (MinsiError(..))
import Model.State.State (Color(..), DurationRange(..), Subtitle(..), Position(..), State(..))
import Node.Encoding (Encoding(..))
import Node.FS.Sync (rm, writeTextFile)
import Node.Library.Execa (ExecaResult)
import Node.Path (FilePath)

makeGifTimeout :: Maybe Milliseconds
makeGifTimeout = Just (Milliseconds 60000.0)

makeGif :: Store -> State -> Aff (Array ExecaResult)
makeGif store (State { filename, subtitles })
  | (not <<< null) subtitles = finally (subtitleGifCleanup filename) (singleton <$> makeSubtitleGif store filename subtitles)
  | otherwise = singleton <$> makePlainGif store filename

makePlainGif :: Store -> FilePath -> Aff ExecaResult
makePlainGif store filename = do
  { filepathMp4, filepathGif } <- liftEffect $ resolvePlainGifPaths filename
  apathize (liftEffect $ log ("[Gif] Delete " <> show filepathGif) *> rm filepathGif)
  let args = addFfmpegPlainGifArgs filepathMp4 filepathGif
  process <- runTrackedCommand store filename makeGifTimeout args FfmpegGifError "ffmpeg"
  process.getResult
  where
  resolvePlainGifPaths fn = do
    p <- mp4 fn
    g <- gif fn
    pure { filepathMp4: p, filepathGif: g }

addFfmpegPlainGifArgs :: FilePath -> FilePath -> Array String
addFfmpegPlainGifArgs mp4 gif =
  baseFlagsInput <> [ "-i", mp4, "-an" ] <> baseFlagsOutput <> [ gif ]

makeSubtitleGif :: Store -> FilePath -> Array Subtitle -> Aff ExecaResult
makeSubtitleGif store filename subtitles = do
  { filepathMp4, filepathGif, filepathSrt } <- liftEffect $ resolveSubtitleGifPaths filename
  apathize (liftEffect $ log ("[Gif] Delete " <> show filepathGif) *> rm filepathGif)
  liftEffect $ writeSrtFile filename (makeSrtsString subtitles)
  let args = addFfmpegSubtitleGifArgs filepathMp4 filepathGif filepathSrt
  process <- runTrackedCommand store filename makeGifTimeout args FfmpegGifError "ffmpeg"
  process.getResult
  where
  resolveSubtitleGifPaths fn = do
    p <- mp4 fn
    g <- gif fn
    s <- srt fn
    pure { filepathMp4: p, filepathGif: g, filepathSrt: s }

addFfmpegSubtitleGifArgs :: FilePath -> FilePath -> FilePath -> Array String
addFfmpegSubtitleGifArgs mp4 gif srt =
  baseFlagsInput <> [ "-i", mp4, "-an", "-vf", subtitleArg ] <> baseFlagsOutput <> [ gif ]
  where
  subtitleArg = "subtitles=" <> srt

-- Can't really support multiple font dirs 🤔
-- "subtitles="<>srt<>":fontsdir='"<>${fontDirectory}<> "'",

subtitleGifCleanup :: String -> Aff Unit
subtitleGifCleanup filename = liftEffect $
  log ("[Gif] Execute Command: deleteSrt " <> show filename) *> srt filename >>= rm

-- Extra Files -------------------------------------------------

writeSrtFile :: FilePath -> String -> Effect Unit
writeSrtFile filename srtContent = do
  f <- srt filename
  log $ "[Gif] Execute Command: write file " <> show f <> " with content " <> srtContent
  writeTextFile UTF8 f srtContent

-- SRT String Creation -------------------------------------

makeSrtsString :: Array Subtitle -> String
makeSrtsString = fold <<< mapWithIndex (\i s -> makeSrtString (i + 1) s)

makeSrtString :: Int -> Subtitle -> String
makeSrtString index (Subtitle { videoPosition: (DurationRange { start: start, end: end }), value: value, font: font, fontSize: fontSize, color: color, screenPosition: screenPosition }) =
  show index <> "\n"
    <> startStr
    <> " --> "
    <> endStr
    <> "\n"
    <> positionStr
    <> fontStr
    <> "\n"
    <> "\n"
  where
  startStr = millisecondsToSecondsString start Nothing
  endStr = millisecondsToSecondsString end Nothing
  -- libass defaults to a black outline, which makes black text look much
  -- heavier than the sample meme style. Override it only for black subtitles
  -- and leave every other fill colour exactly as it was. FFmpeg's SRT decoder
  -- drops override tags unless an alignment tag precedes them, so bottom
  -- subtitles need an explicit \an2 for the override to survive.
  positionStr =
    if screenPosition == Top then "{\\an8}"
    else if color == Black then "{\\an2}"
    else ""
  blackOutlineFix = if color == Black then "{\\3c&H00FFFFFF&\\shad0}" else ""
  fontStr = "<font face=\"" <> show font <> "\" size=\"" <> show fontSize <> "px\" color=\"" <> show color <> "\">" <> blackOutlineFix <> value <> "</font>"
