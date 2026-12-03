module Command.Id3v2 where

import Prelude

import Command.ExecaHelpers (discardOnThrow)

import Config (currentVersion)
import Constants (mp3)
import Conversion.Cover (coverPathForArtist)
import Data.Either (Either(..))
import Data.Maybe (Maybe(..))
import Data.Nullable (Nullable, null, toNullable)
import Effect (Effect)
import Effect.Aff (Aff, makeAff, nonCanceler)
import Effect.Class (liftEffect)
import Effect.Exception (error)
import Node.Buffer (Buffer)
import Node.FS.Sync (readFile)
import Node.Path (FilePath)

-- | node-id3 picture payload for the APIC front-cover frame.
type CoverImage =
  { mime :: String
  , type :: { id :: Int, name :: String }
  , description :: String
  , imageBuffer :: Buffer
  }

-- | The tags Minsi writes. `encodingTechnology` is the node-id3 alias for the
-- | TSSE frame, previously written with `id3v2 --TSSE`. `image` is the APIC
-- | front-cover frame; it is null when no cover is available.
type Id3Tags =
  { title :: String
  , artist :: String
  , encodingTechnology :: String
  , image :: Nullable CoverImage
  }

-- | Shape returned by node-id3 when reading an in-memory tag buffer.
type ReadId3Tags =
  { title :: String
  , artist :: String
  , image :: Nullable CoverImage
  , raw :: { "TSSE" :: String }
  }

id3Tags :: String -> String -> Id3Tags
id3Tags artist title =
  { title
  , artist
  , encodingTechnology: "Minsi-" <> currentVersion
  , image: null
  }

-- | Attach a PNG as the ID3 front-cover picture (node-id3's `image` alias
-- | for APIC).
id3TagsWithCover :: String -> String -> Buffer -> Id3Tags
id3TagsWithCover artist title imageBuffer =
  (id3Tags artist title)
    { image =
        toNullable $ Just
          { mime: "image/png"
          , type: { id: 3, name: "front cover" }
          , description: "Cover"
          , imageBuffer
          }
    }

-- | Write MP3 tags using node-id3 instead of the external `id3v2` binary.
-- | A known artist's cover is loaded from `public/covers/<prefix>.png` at
-- | runtime and written as an APIC frame; unknown artists get no cover.
addId3Tags :: FilePath -> String -> String -> Aff Unit
addId3Tags filename artist title = do
  filepathMp3 <- liftEffect $ mp3 filename
  maybeCoverPath <- liftEffect $ coverPathForArtist artist
  tags <- liftEffect case maybeCoverPath of
    Nothing -> pure $ id3Tags artist title
    Just coverPath -> id3TagsWithCover artist title <$> readFile coverPath
  discardOnThrow filepathMp3 (writeId3Tags tags filepathMp3)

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
