module Job.CleanupOutput where

import Prelude

import Constants (outputPath)
import Data.DateTime.Instant (unInstant)
import Data.Foldable (traverse_)
import Data.String.Utils (endsWith)
import Data.Time.Duration (Milliseconds(..))
import Data.Traversable (traverse)
import Effect (Effect)
import Effect.Aff (Aff, delay, launchAff_, apathize, catchError)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Effect.Now (now)
import Node.FS.Stats (isFile, modifiedTimeMs)
import Node.FS.Sync (readdir, stat, rm)
import Node.Path (FilePath, resolve)

-- | Delete files in public/output older than the given number of milliseconds,
-- | measured from their last modification time.
-- | No-op if the directory does not exist.
cleanupOutputFolder :: Milliseconds -> Aff Unit
cleanupOutputFolder maxAge =
  catchError run \_ -> liftEffect $ log "[CleanupOutput] Output directory not found or not readable, skipping."
  where
  run = do
    { currentMs, maxAgeMs, filePaths } <- liftEffect resolveCleanupContext
    traverse_ (tryDeleteIfOld currentMs maxAgeMs) filePaths
  resolveCleanupContext = do
    dir <- outputPath
    entries <- readdir dir
    currentInstant <- now
    let (Milliseconds currentMs) = unInstant currentInstant
    let maxAgeMs = case maxAge of Milliseconds n -> n
    filePaths <- traverse (\name -> resolve [ dir ] name) entries
    pure { currentMs, maxAgeMs, filePaths }

tryDeleteIfOld :: Number -> Number -> FilePath -> Aff Unit
tryDeleteIfOld currentMs maxAgeMs filePath =
  apathize $ liftEffect do
    s <- stat filePath
    let (Milliseconds fileMs) = modifiedTimeMs s
    if isFile s && (currentMs - fileMs) > maxAgeMs && not (endsWith ".gitignore" filePath) then log ("[CleanupOutput] Delete (older than 1h): " <> filePath) *> rm filePath
    else pure unit

-- | Run the cleanup job in the background: every hour, delete files in
-- | public/output older than 1 hour. Call once at server start.
runCleanupJob :: Effect Unit
runCleanupJob =
  launchAff_ $ loop
  where
  loop :: Aff Unit
  loop = do
    cleanupOutputFolder (Milliseconds 3600000.0)
    delay (Milliseconds 3600000.0)
    loop
