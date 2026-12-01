module Test.Job.CleanupOutputSpec where

import Prelude

import Data.DateTime.Instant (instant, toDateTime, unInstant)
import Data.Maybe (fromJust)
import Data.Time.Duration (Milliseconds(..))
import Effect.Class (liftEffect)
import Effect.Now (now)
import Partial.Unsafe (unsafePartial)
import Job.CleanupOutput (tryDeleteIfOld)
import Node.Encoding (Encoding(..))
import Node.FS.Sync (exists, mkdtemp, mkdir, rm', utimes, writeTextFile)
import Node.Path (concat)
import Test.Spec (Spec, around, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Effect.Aff (Aff, bracket)

-- | Run the body inside a fresh temporary directory, removing it afterwards.
withTempDir :: (String -> Aff Unit) -> Aff Unit
withTempDir =
  bracket
    (liftEffect $ mkdtemp "/tmp/minsi-cleanup-")
    (\dir -> liftEffect $ rm' dir { force: true, recursive: true, maxRetries: 0, retryDelay: 100 })

spec :: Spec Unit
spec = do
  describe "tryDeleteIfOld" do
    around withTempDir do
      it "deletes a file older than the max age" \dir -> do
        let file = concat [ dir, "old.mp4" ]
        liftEffect $ writeTextFile UTF8 file "x"
        -- "now" is far in the future, so the file's age exceeds the max age
        tryDeleteIfOld 1.0e15 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` false)

      it "measures age from the modification time, not the creation time" \dir -> do
        let file = concat [ dir, "rewritten.mp4" ]
        liftEffect $ writeTextFile UTF8 file "x"
        -- freshly created, but last modified long ago
        let longAgo = toDateTime (unsafePartial $ fromJust $ instant (Milliseconds 0.0))
        liftEffect $ utimes file longAgo longAgo
        currentMs <- liftEffect $ (\i -> let Milliseconds n = unInstant i in n) <$> now
        tryDeleteIfOld currentMs 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` false)

      it "keeps a file younger than the max age" \dir -> do
        let file = concat [ dir, "fresh.mp4" ]
        liftEffect $ writeTextFile UTF8 file "x"
        tryDeleteIfOld 0.0 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` true)

      it "never deletes .gitignore files" \dir -> do
        let file = concat [ dir, ".gitignore" ]
        liftEffect $ writeTextFile UTF8 file "*"
        tryDeleteIfOld 1.0e15 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` true)

      it "never deletes directories" \dir -> do
        let sub = concat [ dir, "nested" ]
        liftEffect $ mkdir sub
        tryDeleteIfOld 1.0e15 1000.0 sub
        liftEffect (exists sub) >>= (_ `shouldEqual` true)

      it "ignores paths that do not exist" \dir ->
        tryDeleteIfOld 1.0e15 1000.0 (concat [ dir, "missing.mp4" ])
