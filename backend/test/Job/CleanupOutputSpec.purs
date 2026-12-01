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
import Job.CleanupOutput (outputNamesFromFile, sweepFile, tryDeleteIfOld)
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

  describe "outputNamesFromFile" do
    it "strips the known output suffixes" do
      outputNamesFromFile "abc_Foo.mp4" `shouldEqual` [ "abc_Foo" ]
      outputNamesFromFile "abc_Foo.mp3" `shouldEqual` [ "abc_Foo" ]
      outputNamesFromFile "abc_Foo.md" `shouldEqual` [ "abc_Foo" ]
      outputNamesFromFile "abc_Foo_temp.mp4" `shouldEqual` [ "abc_Foo", "abc_Foo_temp" ]
      outputNamesFromFile "abc_Foo_reversed_full.mp4" `shouldEqual` [ "abc_Foo", "abc_Foo_reversed_full" ]

    it "returns every candidate owner when the suffixes overlap" do
      outputNamesFromFile "abc_FooGif.mp4" `shouldEqual` [ "abc_Foo", "abc_FooGif" ]

    it "gives nothing for files that are not job outputs" do
      outputNamesFromFile ".gitignore" `shouldEqual` []
      outputNamesFromFile "notes.pdf" `shouldEqual` []
      outputNamesFromFile ".mp4" `shouldEqual` []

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

      it "keeps a file whose other candidate owner has a pending job" \dir -> do
        store <- liftEffect initStore
        liftEffect $ insert "abc_Foo" Nothing Succeed store
        liftEffect $ insert "abc_FooGif" Nothing (Pending "running") store
        let file = concat [ dir, "abc_FooGif.mp4" ]
        liftEffect $ writeTextFile UTF8 file "x"
        sweepFile store 1.0e15 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` true)
        liftEffect (isNothing <$> lookupProcessStatus "abc_Foo" store) >>= (_ `shouldEqual` false)

      it "forgets the finished jobs of every candidate owner when deleting" \dir -> do
        store <- liftEffect initStore
        liftEffect $ insert "abc_Foo" Nothing Succeed store
        liftEffect $ insert "abc_FooGif" Nothing Succeed store
        let file = concat [ dir, "abc_FooGif.mp4" ]
        liftEffect $ writeTextFile UTF8 file "x"
        sweepFile store 1.0e15 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` false)
        liftEffect (isNothing <$> lookupProcessStatus "abc_Foo" store) >>= (_ `shouldEqual` true)
        liftEffect (isNothing <$> lookupProcessStatus "abc_FooGif" store) >>= (_ `shouldEqual` true)

      it "deletes an expired file that has no job" \dir -> do
        store <- liftEffect initStore
        let file = concat [ dir, "abc_Foo.md" ]
        liftEffect $ writeTextFile UTF8 file "x"
        sweepFile store 1.0e15 1000.0 file
        liftEffect (exists file) >>= (_ `shouldEqual` false)
