module Test.Job.CleanupOutputSpec where

import Prelude

import Data.DateTime.Instant (instant, toDateTime, unInstant)
import Data.Time.Duration (Milliseconds(..))
import Effect.Class (liftEffect)
import Effect.Now (now)
import Partial.Unsafe (unsafePartial)
import Data.Maybe (Maybe(..), fromJust, isNothing)
import Domain.ProcessStatus (ProcessStatus(..))
import InMemoryDB (initStore, insert, lookupProcessStatus)
import Job.CleanupOutput (outputNameFromFile, sweepFile, tryDeleteIfOld)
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

  describe "outputNameFromFile" do
    it "strips the known output suffixes" do
      outputNameFromFile "abc_Foo.mp4" `shouldEqual` Just "abc_Foo"
      outputNameFromFile "abc_FooGif.mp4" `shouldEqual` Just "abc_Foo"
      outputNameFromFile "abc_Foo.mp3" `shouldEqual` Just "abc_Foo"
      outputNameFromFile "abc_Foo.md" `shouldEqual` Just "abc_Foo"
      outputNameFromFile "abc_Foo_uploaded.mp4" `shouldEqual` Just "abc_Foo"
      outputNameFromFile "abc_Foo_reversed_full.mp4" `shouldEqual` Just "abc_Foo"
      outputNameFromFile "abc_Foo_temp.mp4" `shouldEqual` Just "abc_Foo"

    it "gives Nothing for files that are not job outputs" do
      outputNameFromFile ".gitignore" `shouldEqual` Nothing
      outputNameFromFile "notes.pdf" `shouldEqual` Nothing
      outputNameFromFile ".mp4" `shouldEqual` Nothing

  describe "sweepFile" do
    around withTempDir do
      it "forgets the finished job of an expired file" \dir -> do
        store <- liftEffect initStore
        liftEffect $ insert "abc_Foo" Nothing Succeed store
        let file = concat [ dir, "abc_Foo.mp4" ]
        liftEffect $ writeTextFile UTF8 file "x"
        sweepFile store 1.0e15 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` false)
        liftEffect (isNothing <$> lookupProcessStatus "abc_Foo" store) >>= (_ `shouldEqual` true)

      it "keeps the job when the file is not expired" \dir -> do
        store <- liftEffect initStore
        liftEffect $ insert "abc_Foo" Nothing Succeed store
        let file = concat [ dir, "abc_Foo.mp4" ]
        liftEffect $ writeTextFile UTF8 file "x"
        sweepFile store 0.0 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` true)
        liftEffect (isNothing <$> lookupProcessStatus "abc_Foo" store) >>= (_ `shouldEqual` false)

      it "defers deleting files of a pending job and keeps the job" \dir -> do
        store <- liftEffect initStore
        liftEffect $ insert "abc_Foo" Nothing (Pending "running") store
        let file = concat [ dir, "abc_FooGif.mp4" ]
        liftEffect $ writeTextFile UTF8 file "x"
        sweepFile store 1.0e15 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` true)
        liftEffect (map _.processStatus <$> lookupProcessStatus "abc_Foo" store)
          >>= (_ `shouldEqual` Just (Pending "running"))

      it "deletes an expired file that has no job" \dir -> do
        store <- liftEffect initStore
        let file = concat [ dir, "abc_Foo.md" ]
        liftEffect $ writeTextFile UTF8 file "x"
        sweepFile store 1.0e15 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` false)
