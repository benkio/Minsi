-- | Spec obligations for ApplyStatusPollingTimesOut and ApplyUploadTimesOut
-- | (specs/minsi-ui.allium). Apply wraps the upload in
-- | `withTimeout uploadTimeout UploadTimeout` and the status polling in
-- | `withTimeout statusPollingTimeout StatusTimeout`; the budgets are checked
-- | here as values and the timeout behaviour with tiny budgets (the real
-- | 150 s budgets are not waited for).
module Test.Endpoints.ApplyTimeoutsSpec where

import Prelude

import Data.Either (Either(..))
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff, delay, try)
import Effect.Class (liftEffect)
import Effect.Exception (message, name)
import Effect.Ref as Ref
import Endpoints.Timeout (statusPollingTimeout, uploadTimeout, withTimeout)
import MinsiErrors (ErrorSeverity(..), MinsiError(..), getErrorSeverity, throwMinsiError)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

outcome :: forall a. Show a => Aff a -> Aff String
outcome act = do
  r <- try act
  pure case r of
    Left e -> name e <> ": " <> message e <> " (" <> severity (getErrorSeverity e) <> ")"
    Right v -> "ok " <> show v
  where
  severity = case _ of
    Fatal -> "fatal"
    Critical -> "critical"
    Standard -> "standard"

-- | A step that never answers within any of the tiny budgets used here.
stalled :: Aff Int
stalled = delay (Milliseconds 5000.0) $> 0

spec :: Spec Unit
spec = do
  describe "config defaults (minsi-ui.allium)" do
    -- obligation: config-default.status_polling_timeout
    it "config-default.status_polling_timeout is 150 seconds" $
      statusPollingTimeout `shouldEqual` Milliseconds 150000.0

    -- obligation: config-default.upload_timeout
    it "config-default.upload_timeout is 150 seconds" $
      uploadTimeout `shouldEqual` Milliseconds 150000.0

  describe "ApplyUploadTimesOut" do
    -- obligation: temporal.ApplyUploadTimesOut
    -- obligation: rule-success.ApplyUploadTimesOut
    it "temporal.ApplyUploadTimesOut: a stalled upload ends the run with a critical upload_timeout" do
      r <- outcome (withTimeout (Milliseconds 20.0) UploadTimeout stalled)
      r `shouldEqual` "UploadTimeout: Uploading the local file did not finish in time (critical)"

    -- obligation: rule-failure.ApplyUploadTimesOut.1
    it "rule-failure.ApplyUploadTimesOut.1: an upload acknowledged within the budget never times out" do
      r <- outcome (withTimeout (Milliseconds 500.0) UploadTimeout (delay (Milliseconds 5.0) $> 200))
      r `shouldEqual` "ok 200"

    it "temporal.ApplyUploadTimesOut: the stalled upload is abandoned, so it cannot continue the run later" do
      continued <- liftEffect $ Ref.new false
      _ <- try (withTimeout (Milliseconds 10.0) UploadTimeout (delay (Milliseconds 40.0) *> liftEffect (Ref.write true continued)))
      delay (Milliseconds 80.0)
      liftEffect (Ref.read continued) >>= (_ `shouldEqual` false)

  describe "ApplyStatusPollingTimesOut" do
    -- obligation: temporal.ApplyStatusPollingTimesOut
    -- obligation: rule-success.ApplyStatusPollingTimesOut
    it "temporal.ApplyStatusPollingTimesOut: polling that never reaches an outcome ends the run with a critical status_timeout" do
      r <- outcome (withTimeout (Milliseconds 20.0) StatusTimeout stalled)
      r `shouldEqual` "StatusTimeout: Processing did not finish in time (critical)"

    -- obligation: rule-failure.ApplyStatusPollingTimesOut.1
    it "rule-failure.ApplyStatusPollingTimesOut.1: a run that already reached its outcome does not time out" do
      r <- outcome (withTimeout (Milliseconds 500.0) StatusTimeout (pure 1))
      r `shouldEqual` "ok 1"

    it "temporal.ApplyStatusPollingTimesOut: a failure reported within the budget is reported as itself, not as a timeout" do
      r <- outcome (withTimeout (Milliseconds 500.0) StatusTimeout (liftEffect (throwMinsiError (ComputeFailed "Gif Creation: boom")) :: Aff Int))
      r `shouldEqual` "ComputeFailed: Compute failed: Gif Creation: boom (critical)"
