module Command.Id3v2 where

import Prelude

import Config (currentVersion)
import Constants (mp3)
import Data.Either (Either(..))
import Effect (Effect)
import Effect.Aff (Aff, makeAff, nonCanceler)
import Effect.Class (liftEffect)
import Effect.Exception (error)
import Node.Buffer (Buffer)
import Node.Path (FilePath)

-- | The tags Minsi writes. `encodingTechnology` is the node-id3 alias for the
-- | TSSE frame, previously written with `id3v2 --TSSE`.
type Id3Tags =
  { title :: String
  , artist :: String
  , encodingTechnology :: String
  }

-- | Shape returned by node-id3 when reading an in-memory tag buffer.
type ReadId3Tags =
  { title :: String
  , artist :: String
  , raw :: { "TSSE" :: String }
  }

id3Tags :: String -> String -> Id3Tags
id3Tags artist title =
  { title
  , artist
  , encodingTechnology: "Minsi-" <> currentVersion
  }

-- | Write MP3 tags using node-id3 instead of the external `id3v2` binary.
addId3Tags :: FilePath -> String -> String -> Aff Unit
addId3Tags filename artist title = do
  filepathMp3 <- liftEffect $ mp3 filename
  writeId3Tags (id3Tags artist title) filepathMp3

writeId3Tags :: Id3Tags -> FilePath -> Aff Unit
writeId3Tags tags filepath = makeAff \done -> do
  _writeId3Tags tags filepath
    (\err -> done (Left (error err)))
    (done (Right unit))
  pure nonCanceler

foreign import _writeId3Tags :: Id3Tags -> FilePath -> (String -> Effect Unit) -> Effect Unit -> Effect Unit

-- | In-memory equivalents, useful for testing tag writing without a real MP3.
writeId3TagsToBuffer :: Id3Tags -> Buffer -> Buffer
writeId3TagsToBuffer = _writeId3TagsToBuffer

readId3Tags :: Buffer -> ReadId3Tags
readId3Tags = _readId3Tags

foreign import _writeId3TagsToBuffer :: Id3Tags -> Buffer -> Buffer
foreign import _readId3Tags :: Buffer -> ReadId3Tags
