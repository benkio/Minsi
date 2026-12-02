-- | Test support: run a test against a throw-away output folder.
-- |
-- | `Constants.outputPath` resolves `../public/output` against the process
-- | working directory. Production code has no injectable output folder, so the
-- | tests build `<tmp>/backend` and `<tmp>/public/output`, switch the working
-- | directory to `<tmp>/backend` for the duration of the test and restore it
-- | afterwards. The repository's real `public/output` is never touched.
module Test.Support.TempOutput
  ( withTempOutput
  , outputFile
  , writeOutputFile
  , ageFile
  ) where

import Prelude

import Data.DateTime.Instant (instant, toDateTime)
import Data.Maybe (fromJust)
import Data.Time.Duration (Milliseconds(..))
import Effect (Effect)
import Effect.Aff (Aff, bracket)
import Effect.Class (liftEffect)
import Node.Encoding (Encoding(..))
import Node.FS.Sync (mkdir, mkdtemp, rm', utimes, writeTextFile)
import Node.Path (FilePath, concat)
import Node.Process (chdir, cwd)
import Partial.Unsafe (unsafePartial)

type TempOutput = { root :: FilePath, previousCwd :: FilePath, output :: FilePath }

-- | Runs the body with the working directory set so that the service's output
-- | folder is a fresh, empty temporary directory (passed to the body).
withTempOutput :: (FilePath -> Aff Unit) -> Aff Unit
withTempOutput body = bracket acquire release (body <<< _.output)
  where
  acquire :: Aff TempOutput
  acquire = liftEffect do
    previousCwd <- cwd
    root <- mkdtemp "/tmp/minsi-propagate-"
    let
      backendDir = concat [ root, "backend" ]
      publicDir = concat [ root, "public" ]
      output = concat [ publicDir, "output" ]
    mkdir backendDir
    mkdir publicDir
    mkdir output
    chdir backendDir
    pure { root, previousCwd, output }

  release :: TempOutput -> Aff Unit
  release { root, previousCwd } = liftEffect do
    chdir previousCwd
    rm' root { force: true, recursive: true, maxRetries: 0, retryDelay: 100 }

outputFile :: FilePath -> String -> FilePath
outputFile output name = concat [ output, name ]

writeOutputFile :: FilePath -> String -> String -> Effect Unit
writeOutputFile output name content = writeTextFile UTF8 (outputFile output name) content

-- | Sets the file's modification time to the epoch, i.e. far past any retention.
ageFile :: FilePath -> Effect Unit
ageFile path = utimes path epoch epoch
  where
  epoch = toDateTime (unsafePartial $ fromJust $ instant (Milliseconds 0.0))
