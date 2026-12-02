module Test.Command.ExecaHelpersSpec where

import Prelude

import Command.ExecaHelpers (discardOnThrow, discardOutputOnFailure, execaResultToEither, isSuccessExit)
import Control.Monad.Error.Class (throwError, try)
import Data.Either (either, isLeft, isRight)
import Data.Maybe (Maybe(..))
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Exception (error, message)
import Node.Encoding (Encoding(..))
import Node.FS.Sync as FS
import Node.ChildProcess.Types (Exit(..), stringSignal)
import Node.Library.Execa (ExecaResult)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

mkResult :: Exit -> String -> String -> ExecaResult
mkResult exit cmd stderr =
  { originalMessage: Nothing
  , message: ""
  , shortMessage: ""
  , escapedCommand: cmd
  , exit
  , exitCode: Nothing
  , pid: Nothing
  , signal: Nothing
  , signalDescription: Nothing
  , stdout: ""
  , stderr
  , stdinError: Nothing
  , stdoutError: Nothing
  , stderrError: Nothing
  , timedOut: false
  , canceled: false
  , killed: false
  }

spec :: Spec Unit
spec = do
  describe "isSuccessExit" do
    it "returns true for Normally 0" $
      isSuccessExit (Normally 0) `shouldEqual` true

    it "returns false for Normally non-zero" $
      isSuccessExit (Normally 1) `shouldEqual` false

    it "returns false for BySignal" $
      isSuccessExit (BySignal (stringSignal "SIGTERM")) `shouldEqual` false

  describe "execaResultToEither" do
    it "returns Right for successful exit" $
      isRight (execaResultToEither "test" (mkResult (Normally 0) "cmd" "")) `shouldEqual` true

    it "returns Left for failed exit with stderr and command info" do
      let result = execaResultToEither "download" (mkResult (Normally 1) "ffmpeg -i foo" "file not found")
      isLeft result `shouldEqual` true

    it "returns Left for signal exit" $
      isLeft (execaResultToEither "test" (mkResult (BySignal (stringSignal "SIGKILL")) "cmd" "killed")) `shouldEqual` true

  describe "discardOutputOnFailure" do
    let
      withPartial :: Aff ExecaResult -> Aff { outcome :: Boolean, thrown :: Boolean, exists :: Boolean }
      withPartial run = do
        dir <- liftEffect $ FS.mkdtemp "/tmp/minsi-discard-"
        let path = dir <> "/out.mp3"
        liftEffect $ FS.writeTextFile UTF8 path "partial"
        r <- try (discardOutputOnFailure path run)
        present <- liftEffect $ FS.exists path
        pure
          { outcome: either (const false) (\x -> isSuccessExit x.exit) r
          , thrown: isLeft r
          , exists: present
          }
    it "keeps the output on success" do
      r <- withPartial (pure (mkResult (Normally 0) "cmd" ""))
      r `shouldEqual` { outcome: true, thrown: false, exists: true }
    it "removes the output after a failed exit and returns the result" do
      r <- withPartial (pure (mkResult (Normally 1) "cmd" "bad"))
      r `shouldEqual` { outcome: false, thrown: false, exists: false }
    it "removes the output after a signal kill (timeout)" do
      r <- withPartial (pure (mkResult (BySignal (stringSignal "SIGTERM")) "cmd" ""))
      r.exists `shouldEqual` false
    it "removes the output and rethrows when the run throws" do
      r <- withPartial (throwError (error "boom"))
      r `shouldEqual` { outcome: false, thrown: true, exists: false }
    it "does not fail when there is no output file" do
      r <- try (discardOutputOnFailure "/tmp/minsi-no-such-file.mp3" (pure (mkResult (Normally 1) "cmd" "")))
      isRight r `shouldEqual` true

  describe "discardOnThrow" do
    let
      withFile :: Aff Unit -> Aff { thrown :: Maybe String, exists :: Boolean }
      withFile run = do
        dir <- liftEffect $ FS.mkdtemp "/tmp/minsi-discard-throw-"
        let path = dir <> "/out.md"
        liftEffect $ FS.writeTextFile UTF8 path "truncated"
        r <- try (discardOnThrow path run)
        present <- liftEffect $ FS.exists path
        pure { thrown: either (Just <<< message) (const Nothing) r, exists: present }
    it "keeps the file on success" do
      r <- withFile (pure unit)
      r `shouldEqual` { thrown: Nothing, exists: true }
    it "removes the file and rethrows the same error on failure" do
      r <- withFile (throwError (error "disk full"))
      r `shouldEqual` { thrown: Just "disk full", exists: false }
    it "does not mask the error when the file is absent" do
      r <- try (discardOnThrow "/tmp/minsi-no-such-file.md" (throwError (error "x") :: Aff Unit))
      either message (const "") r `shouldEqual` "x"
