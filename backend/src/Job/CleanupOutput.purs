module Job.CleanupOutput where

import Prelude

import Data.Array (mapMaybe, nub)

import Constants (outputPath, outputSuffixes)
import Data.DateTime.Instant (unInstant)
import Data.Foldable (any, for_, traverse_)
import Data.Maybe (Maybe(..), maybe)
import Data.String (stripSuffix)
import Data.String.Pattern (Pattern(..))
import Data.String.Utils (endsWith)
import Data.Time.Duration (Milliseconds(..))
import Data.Traversable (traverse)
import Effect (Effect)
import Effect.Aff (Aff, delay, launchAff_, apathize, catchError)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Effect.Now (now)
import Domain.ProcessStatus (isFinished)
import InMemoryDB (Store, deleteFinished, lookupProcessStatus)
import Node.FS.Stats (isFile, modifiedTimeMs)
import Node.FS.Sync (readdir, stat, rm)
import Node.Path (FilePath, basename, resolve)

-- | Delete files in public/output older than the given number of milliseconds,
-- | measured from their last modification time.
-- | No-op if the directory does not exist.
cleanupOutputFolder :: Store -> Milliseconds -> Aff Unit
cleanupOutputFolder store maxAge =
  catchError run \_ -> liftEffect $ log "[CleanupOutput] Output directory not found or not readable, skipping."
  where
  run = do
    { currentMs, maxAgeMs, filePaths } <- liftEffect resolveCleanupContext
    traverse_ (sweepFile store currentMs maxAgeMs) filePaths
  resolveCleanupContext = do
    dir <- outputPath
    entries <- readdir dir
    currentInstant <- now
    let (Milliseconds currentMs) = unInstant currentInstant
    let maxAgeMs = case maxAge of Milliseconds n -> n
    filePaths <- traverse (\name -> resolve [ dir ] name) entries
    pure { currentMs, maxAgeMs, filePaths }

-- | The output names a file in public/output may belong to, one per known
-- | suffix it ends with. A file can have several owners: "abc_FooGif.mp4" is
-- | the video of "abc_FooGif" and the GIF of "abc_Foo". Empty for files that
-- | are not outputs of a job.
outputNamesFromFile :: String -> Array String
outputNamesFromFile fileName =
  nub $ mapMaybe (\suffix -> stripSuffix (Pattern suffix) fileName >>= nonEmpty) outputSuffixes
  where
  nonEmpty n = if n == "" then Nothing else Just n

-- | Expire one file: leave it if the job of any output name it may belong to
-- | is pending (it expires on a later sweep); otherwise delete it when old
-- | enough and, if it was deleted, forget the finished jobs of all those names.
sweepFile :: Store -> Number -> Number -> FilePath -> Aff Unit
sweepFile store currentMs maxAgeMs filePath =
  apathize do
    let outputNames = outputNamesFromFile (basename filePath)
    jobs <- liftEffect $ traverse (\n -> lookupProcessStatus n store) outputNames
    if any (maybe false (not <<< isFinished <<< _.processStatus)) jobs then pure unit
    else do
      deleted <- deleteIfOld currentMs maxAgeMs filePath
      when deleted $ liftEffect $ for_ outputNames (\n -> deleteFinished n store)

tryDeleteIfOld :: Number -> Number -> FilePath -> Aff Unit
tryDeleteIfOld currentMs maxAgeMs filePath = apathize $ void $ deleteIfOld currentMs maxAgeMs filePath

-- | Delete the file when older than the max age; says whether it was deleted.
deleteIfOld :: Number -> Number -> FilePath -> Aff Boolean
deleteIfOld currentMs maxAgeMs filePath =
  liftEffect do
    s <- stat filePath
    let (Milliseconds fileMs) = modifiedTimeMs s
    if isFile s && (currentMs - fileMs) > maxAgeMs && not (endsWith ".gitignore" filePath) then do
      log ("[CleanupOutput] Delete (older than 1h): " <> filePath)
      rm filePath
      pure true
    else pure false

-- | Run the cleanup job in the background: every hour, delete files in
-- | public/output older than 1 hour. Call once at server start.
runCleanupJob :: Store -> Effect Unit
runCleanupJob store =
  launchAff_ $ loop
  where
  loop :: Aff Unit
  loop = do
    cleanupOutputFolder store (Milliseconds 3600000.0)
    delay (Milliseconds 3600000.0)
    loop
