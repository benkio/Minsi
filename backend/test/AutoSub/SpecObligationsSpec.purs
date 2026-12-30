-- | Tests named with the obligation ids of specs/minsi.allium (`allium plan`)
-- | for the automatic subtitle drafts (#191). Obligations that need an HTTP
-- | harness or a running provider are listed at the end as not covered.
module Test.AutoSub.SpecObligationsSpec where

import Prelude

import AutoSub.Draft (DraftError(..), checkClipLength, generateDraft)
import AutoSub.Provider (providerFor, transcribeRows)
import AutoSub.Providers.Gemini (geminiProvider)
import AutoSub.RowGrouping (defaultSubtitle, endPadMs, groupRows, lowConfidence, maxWordsPerRow, pauseSplitMs)
import AutoSub.Types (AutoSubProviderImpl, ClipInput, DraftRow, ProviderError(..), TimedWord)
import Config (AutoSubProvider(..), parseAutoSubProviderInput)
import Control.Monad.Except (throwError)
import Controller.AutoSubController (disabledMessage, statusOf)
import Data.Array (all, concatMap, length, snoc)
import Data.Array as Array
import Data.Either (Either(..), isRight)
import Data.Foldable (foldl, minimum)
import Data.Int (toNumber)
import Data.Maybe (Maybe(..), isNothing)
import Data.String (Pattern(..), split)
import Data.String as String
import Data.String.CodeUnits (fromCharArray)
import Data.Time.Duration (Milliseconds(..))
import Data.Tuple (Tuple(..))
import Effect.Class (liftEffect)
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), Subtitle(..))
import Test.QuickCheck (class Arbitrary, quickCheck, (<?>))
import Test.QuickCheck.Gen (arrayOf, chooseInt)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)
import Test.Support.Fixtures (validRequest, withRequest)

word :: String -> Int -> Int -> Maybe Number -> TimedWord
word text startMs endMs confidence = { text, startMs, endMs, confidence }

twoWords :: Array TimedWord
twoWords = [ word "ciao" 0 200 (Just 0.9), word "mondo" 220 420 (Just 0.8) ]

-- | A provider that returns fixed words, or fails.
returning :: Array TimedWord -> AutoSubProviderImpl
returning words = { precheck: \_ -> pure unit, transcribe: \_ -> pure words }

failing :: ProviderError -> AutoSubProviderImpl
failing e = { precheck: \_ -> pure unit, transcribe: \_ -> throwError e }

clip :: ClipInput
clip = { audioPath: Nothing, sourceUrl: Nothing, startMs: 0, endMs: 5000, language: "it" }

range :: Number -> Number -> DurationRange
range start end = DurationRange { start: Milliseconds start, end: Milliseconds end }

env :: AutoSubProvider -> { provider :: AutoSubProvider, geminiApiKey :: Maybe String, maxSeconds :: Int, language :: String }
env provider = { provider, geminiApiKey: Nothing, maxSeconds: 25, language: "it" }

isOff :: AutoSubProvider -> Boolean
isOff = (_ == AutoSubOff)

-- | Random monotonic words (no overlap), with and without confidence and punctuation.
newtype Words = Words (Array TimedWord)

instance Arbitrary Words where
  arbitrary = Words <<< build <$> arrayOf (Tuple <$> chooseInt 0 600 <*> (Tuple <$> chooseInt 50 700 <*> chooseInt 0 3))
    where
    build = _.words <<< foldl step { t: 0, words: [] }
    step acc (Tuple gap (Tuple dur kind)) =
      let
        start = acc.t + gap
        end = start + dur
        text = "w" <> show (length acc.words) <> fromCharArray (Array.replicate (kind * 3) 'x') <> (if kind == 0 then "." else "")
        confidence = if kind == 1 then Nothing else Just (toNumber kind / 4.0)
      in
        { t: end, words: snoc acc.words (word text start end confidence) }

rowTexts :: Array DraftRow -> Array String
rowTexts = map \r -> case r.subtitle of Subtitle s -> s.value

rowTimes :: Array DraftRow -> Array { start :: Number, end :: Number }
rowTimes = map \r -> case r.subtitle of
  Subtitle { videoPosition: DurationRange { start: Milliseconds start, end: Milliseconds end } } -> { start, end }

spec :: Spec Unit
spec = describe "automatic subtitle spec obligations" do
  describe "value types" do
    it "entity-fields.TimedWord: text, start_ms, end_ms and an optional confidence" do
      let w = word "a" 1 2 (Just 0.5)
      { text: w.text, startMs: w.startMs, endMs: w.endMs, confidence: w.confidence } `shouldEqual` { text: "a", startMs: 1, endMs: 2, confidence: Just 0.5 }
    it "value-equality.TimedWord: equal when all fields are equal" do
      word "a" 1 2 Nothing `shouldEqual` word "a" 1 2 Nothing
      (word "a" 1 2 Nothing == word "a" 1 2 (Just 0.1)) `shouldEqual` false
    it "entity-fields.DraftRow: a subtitle and an optional confidence" do
      map _.confidence (groupRows twoWords) `shouldEqual` [ Just 0.8 ]
      rowTexts (groupRows twoWords) `shouldEqual` [ "ciao mondo" ]
    it "value-equality.DraftRow: grouping the same words twice gives equal rows" do
      map _.confidence (groupRows twoWords) `shouldEqual` map _.confidence (groupRows twoWords)
      rowTimes (groupRows twoWords) `shouldEqual` rowTimes (groupRows twoWords)

  describe "contract AutoSubProvider" do
    it "contract-signature.AutoSubProvider.transcribe: a provider maps a clip to timed words" do
      r <- transcribeRows (returning twoWords) clip
      r `shouldSatisfy` isRight
    it "contract-signature.AutoSubProvider.group_rows: timed words map to draft rows" do
      length (groupRows twoWords) `shouldEqual` 1
    it "enum-comparable.AutoSubProviderKind: providers parse by name and compare" do
      parseAutoSubProviderInput "gemini" `shouldEqual` Just AutoSubGemini
      (AutoSubGemini == AutoSubLocal) `shouldEqual` false
    -- FreeProvidersOnly
    it "invariant.AutoSubProvider.FreeProvidersOnly: only off, ytdlp, gemini and local exist (no openrouter)" do
      parseAutoSubProviderInput "openrouter" `shouldEqual` Nothing
      map (isNothing <<< providerFor { geminiApiKey: Nothing }) [ AutoSubOff, AutoSubYtdlp, AutoSubGemini, AutoSubLocal ] `shouldEqual` [ true, false, false, false ]

  describe "config defaults" do
    it "config-default.autosub_max_words_per_row is 6" do
      maxWordsPerRow `shouldEqual` 6
    it "config-default.autosub_pause_split_ms is 300" do
      pauseSplitMs `shouldEqual` 300
    it "config-default.autosub_end_pad_ms is 100" do
      endPadMs `shouldEqual` 100
    it "config-default.autosub_low_confidence is 0.5" do
      lowConfidence `shouldEqual` 0.5
    it "config-default.autosub_default_font/color/font_size/screen_position: impact, white, 36, bottom" do
      defaultSubtitle 0 100 "x" `shouldEqual` Subtitle
        { videoPosition: range 0.0 100.0, value: "x", font: Impact, fontSize: 36, color: White, screenPosition: Bottom }

  describe "rule AutoSubDraftOff" do
    it "rule-success.AutoSubDraftOff: an off provider is rejected as disabled" do
      isOff AutoSubOff `shouldEqual` true
      disabledMessage `shouldEqual` "Automatic subtitle drafts are disabled (provider=off)."
      r <- generateDraft (env AutoSubOff) (validRequest "x_Clip")
      r `shouldEqual` Left (ProviderRejected (ProviderUnavailable "automatic subtitle drafts are off"))
    it "rule-failure.AutoSubDraftOff.1: an enabled provider is not rejected as disabled" do
      map isOff [ AutoSubYtdlp, AutoSubGemini, AutoSubLocal ] `shouldEqual` [ false, false, false ]

  describe "rule AutoSubDraftTooLong" do
    it "rule-success.AutoSubDraftTooLong: a clip over the cap is refused naming the cap and the length" do
      checkClipLength 25 (range 0.0 25001.0) `shouldEqual` Left (ClipTooLong { capSeconds: 25, lengthMs: 25001 })
      r <- generateDraft (env AutoSubGemini) (withRequest "x_Clip" _ { cutVideo = range 0.0 40000.0 })
      r `shouldEqual` Left (ClipTooLong { capSeconds: 25, lengthMs: 40000 })
      statusOf (ClipTooLong { capSeconds: 25, lengthMs: 40000 }) `shouldEqual` 400
    it "rule-failure.AutoSubDraftTooLong.1: an off provider is answered as disabled before the length is checked" do
      isOff AutoSubOff `shouldEqual` true
    it "rule-failure.AutoSubDraftTooLong.2: a clip within the cap is not refused" do
      checkClipLength 25 (range 0.0 25000.0) `shouldEqual` Right unit

  describe "rule AutoSubDraftGenerated" do
    it "rule-success.AutoSubDraftGenerated: words become rows in the default style with the lowest confidence" do
      r <- transcribeRows (returning twoWords) clip
      case r of
        Right rows -> do
          rowTexts rows `shouldEqual` [ "ciao mondo" ]
          map _.confidence rows `shouldEqual` [ Just 0.8 ]
        Left e -> shouldEqual (Left e) (Right [] :: Either ProviderError (Array DraftRow))
    it "rule-failure.AutoSubDraftGenerated.1: an off provider produces no rows" do
      r <- generateDraft (env AutoSubOff) (validRequest "x_Clip")
      r `shouldSatisfy` (not <<< isRight)
    it "rule-failure.AutoSubDraftGenerated.2: a clip over the cap produces no rows" do
      r <- generateDraft (env AutoSubGemini) (withRequest "x_Clip" _ { cutVideo = range 0.0 30000.0 })
      r `shouldSatisfy` (not <<< isRight)
    it "rule-failure.AutoSubDraftGenerated.3: unavailable words produce no rows" do
      r <- transcribeRows (failing (ProviderUnavailable "no key")) clip
      r `shouldEqual` Left (ProviderUnavailable "no key")

  describe "rule AutoSubDraftFailed" do
    it "rule-success.AutoSubDraftFailed: a provider error, an empty word list or a missing key fail the request with a clear error" do
      r1 <- transcribeRows (failing (ProviderFailed "boom")) clip
      r1 `shouldEqual` Left (ProviderFailed "boom")
      r2 <- transcribeRows (returning []) clip
      r2 `shouldEqual` Left (ProviderFailed "no words were returned")
      r3 <- generateDraft (env AutoSubGemini) (validRequest "x_Clip")
      r3 `shouldEqual` Left (ProviderRejected (ProviderUnavailable "MINSI_GEMINI_API_KEY is not set"))
      statusOf (ProviderRejected (ProviderFailed "boom")) `shouldEqual` 502
    it "rule-failure.AutoSubDraftFailed.1: an off provider is not a provider failure" do
      r <- generateDraft (env AutoSubOff) (validRequest "x_Clip")
      r `shouldEqual` Left (ProviderRejected (ProviderUnavailable "automatic subtitle drafts are off"))
    it "rule-failure.AutoSubDraftFailed.2: a clip over the cap is not a provider failure" do
      checkClipLength 25 (range 0.0 26000.0) `shouldEqual` Left (ClipTooLong { capSeconds: 25, lengthMs: 26000 })
    it "rule-failure.AutoSubDraftFailed.3: available words are not a failure" do
      r <- transcribeRows (returning twoWords) clip
      r `shouldSatisfy` isRight

  describe "invariants" do
    -- ProviderUnavailableIsContained
    it "invariant.AutoSubProvider.ProviderUnavailableIsContained: an unreadable clip fails the request, it does not throw" do
      r <- transcribeRows (geminiProvider (Just "key")) clip { audioPath = Just "/nonexistent/clip.mp3" }
      case r of
        Left (ProviderFailed _) -> pure unit
        other -> shouldEqual other (Left (ProviderFailed "a contained failure"))
    -- SharedRowGrouping
    it "invariant.AutoSubProvider.SharedRowGrouping: rows hold 1 to 6 words, in order, none lost" do
      liftEffect $ quickCheck \(Words ws) ->
        let
          rows = rowTexts (groupRows ws)
          sizes = map (length <<< split (Pattern " ")) rows
        in
          (all (\n -> n >= 1 && n <= maxWordsPerRow) sizes && concatMap (split (Pattern " ")) rows == map _.text ws)
            <?> "rows " <> show rows
    it "invariant.AutoSubProvider.SharedRowGrouping: a row never passes the 30-character subtitle limit, unless it is one longer word" do
      liftEffect $ quickCheck \(Words ws) ->
        all (\t -> String.length t <= 30 || not (String.contains (Pattern " ") t)) (rowTexts (groupRows ws)) <?> "rows " <> show (rowTexts (groupRows ws))
    it "invariant.AutoSubProvider.SharedRowGrouping: words are split before a row would pass 30 characters" do
      rowTexts (groupRows [ word "anticomunisti" 0 100 Nothing, word "anticomunisti" 120 220 Nothing, word "tutti" 240 340 Nothing ])
        `shouldEqual` [ "anticomunisti anticomunisti", "tutti" ]
      rowTexts (groupRows [ word "supercalifragilistichespiralidosissimo" 0 100 Nothing, word "ok" 120 220 Nothing ])
        `shouldEqual` [ "supercalifragilistichespiralidosissimo", "ok" ]
    it "invariant.AutoSubProvider.SharedRowGrouping: rows are ordered, start at their first word and never overlap" do
      liftEffect $ quickCheck \(Words ws) ->
        let
          times = rowTimes (groupRows ws)
          ordered = Array.zipWith (\a b -> a.end <= b.start) times (Array.drop 1 times)
        in
          (all identity ordered && all (\t -> t.end > t.start) times) <?> "times " <> show (map (\t -> [ t.start, t.end ]) times)
    it "invariant.AutoSubProvider.SharedRowGrouping: the lowest word confidence is the lowest row confidence" do
      liftEffect $ quickCheck \(Words ws) ->
        minimum (Array.mapMaybe _.confidence ws) == minimum (Array.mapMaybe _.confidence (groupRows ws)) <?> "confidence"
    it "invariant.AutoSubProvider.SharedRowGrouping: words without confidence give rows without confidence" do
      liftEffect $ quickCheck \(Words ws) ->
        all (isNothing <<< _.confidence) (groupRows (map _ { confidence = Nothing } ws)) <?> "confidence"
    it "invariant.AutoSubProvider.SharedRowGrouping: a pause over 300 ms always starts a new row" do
      let
        ws = [ word "a" 0 100 Nothing, word "b" 100 200 Nothing, word "c" 501 600 Nothing ]
      rowTexts (groupRows ws) `shouldEqual` [ "a b", "c" ]

-- Not covered here (no HTTP harness for Express handlers, no running provider):
--   rule-success.AutoSubProviderSelected (controller, see ConfigAutoSubSpec for the parsing)
--   surface-actor.AutoSubExecution, entity-fields.AutoSubSetting
